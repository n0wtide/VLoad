
import Foundation

enum WatchBridgeTests {
    static func run() async throws {
        let root = try PhoneFixtures.directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try PhoneFixtures.store(root)
        let wire = WatchSyncProtocol.self
        let payload = PhoneFixtures.payload()
        let id = payload.session.id
        let message: [String: Any] = [wire.messageTypeKey: wire.sessionSyncType, wire.sessionIdKey: id,
                                      wire.payloadJsonKey: try wire.encodeJSONString(payload)]
        guard let incoming = try PhoneWatchMessage(message) else { preconditionFailure("missing Watch message") }
        try PhoneFixtures.fault("""
            CREATE TRIGGER no_receipts BEFORE INSERT ON watch_receipts
            BEGIN SELECT RAISE(ABORT, 'injected write failure'); END;
            """, at: root)
        await rejects("SY-06 failed durable watch ingest") { try await incoming.ingest(in: store) }
        check(try await store.watchSnapshot().acknowledgedSessionIDs.isEmpty, "SY-06 no ACK on write failure")
        try PhoneFixtures.fault("DROP TRIGGER no_receipts", at: root)
        check(try await incoming.ingest(in: store) == .saved, "SY-07 first ingress")
        check(try await incoming.ingest(in: store) == .duplicate, "SY-07 duplicate ingress")
        let edited = try await store.editSession(id: id, expectedRevision: 1, patch: SessionPatch(srpe: .set(7)))
        check(try await incoming.ingest(in: store) == .duplicate, "SY-01 original retry after phone edit")
        check(try await store.session(id: id) == edited, "SY-01 retry preserves v2")
        let conflicting = PhoneFixtures.payload(rating: 4)
        try PhoneFixtures.fault("""
            CREATE TRIGGER no_conflicts BEFORE INSERT ON conflicts
            BEGIN SELECT RAISE(ABORT, 'injected conflict write failure'); END;
            """, at: root)
        await rejects("SY-06 cannot quarantine") { try await store.ingest(IncomingWatchSession(payload: conflicting)) }
        check(try await !store.watchSnapshot().acknowledgedSessionIDs.contains(id), "SY-06 stale ACK suppressed")
        try PhoneFixtures.fault("DROP TRIGGER no_conflicts", at: root)
        check(try await store.ingest(IncomingWatchSession(payload: conflicting)) == .quarantined, "SY-07 durable conflicting original")
        check(try await store.list().items.count == 1, "SY-07 duplicate and conflict do not duplicate history")

        for index in 2...66 { _ = try await store.ingest(IncomingWatchSession(payload: PhoneFixtures.payload(index))) }
        let first = try await store.watchSnapshot().acknowledgedSessionIDs
        check(first.count == 64 && !first.contains(id), "SY-08 bounded ACK batch")
        _ = try await incoming.ingest(in: store)
        let next = try await store.watchSnapshot().acknowledgedSessionIDs
        check(next.first == id && next.count == 64, "SY-08 retry re-prioritizes dropped ID")
        try oversizeSnapshot()
    }

    private static func oversizeSnapshot() throws {
        let wire = WatchSyncProtocol.self
        let installation = UUID()
        let identity = WatchSnapshotIdentity(installation: installation, revision: 8)
        let before = WatchSnapshotIdentity(installation: installation, revision: 7)
        let after = WatchSnapshotIdentity(installation: installation, revision: 9)
        let projects = (1...600).map { index in
            let label = (0..<8).map { PayloadCodec.digest(Data("\(index)-\($0)".utf8)) }.joined()
            let problem = SyncProblemInput(id: PhoneFixtures.id(index), gymId: PhoneFixtures.gym.id, gradeCode: "red",
                                           gradeLabel: label, wallAngle: .vertical)
            return RelayLine(problem: problem, lastAttempt: PhoneFixtures.now, priorAttempts: 1)
        }
        let ack = PhoneFixtures.id(9999)
        let publication = try wire.snapshotPublication(identity: identity, projects: projects, gyms: [PhoneFixtures.gym],
                                                       ackedSessionIDs: [ack], ackedGymIDs: [])
        let normal = try wire.snapshotPublication(identity: after, projects: [], gyms: [PhoneFixtures.gym],
                                                  ackedSessionIDs: [], ackedGymIDs: [])
        let encoded = try PropertyListSerialization.data(fromPropertyList: publication.context, format: .binary, options: 0)
        let decoded = try PropertyListSerialization.propertyList(from: encoded, options: [], format: nil) as? [String: Any]
        check(decoded.flatMap(WatchSnapshotIdentity.init(context:)) == identity, "SY-09 snapshot survives property list bridging")
        // P0-1: Watch SE (arm64_32) bridges small plist integers as Int/NSNumber; reject Bool.
        check(WatchSnapshotIdentity(context: [wire.snapshotIDKey: identity.id, wire.snapshotRevisionKey: Int(identity.revision)]) == identity,
              "P0-1 Int bridging")
        check(WatchSnapshotIdentity(context: [wire.snapshotIDKey: identity.id, wire.snapshotRevisionKey: NSNumber(value: identity.revision)]) == identity,
              "P0-1 NSNumber bridging")
        check(WatchSnapshotIdentity(context: [wire.snapshotIDKey: "\(installation.uuidString):1", wire.snapshotRevisionKey: true]) == nil,
              "P0-1 reject Bool as revision")
        for value: Int64 in [0, 1, 4_294_967_296] {
            let version = WatchSnapshotIdentity(installation: installation, revision: value)
            check(WatchSnapshotIdentity(context: [wire.snapshotIDKey: version.id,
                                                   wire.snapshotRevisionKey: NSNumber(value: value)]) == version,
                  "Integer snapshot revision must survive NSNumber bridging")
        }
        check(publication.context[wire.contextProblemsKey] == nil && publication.context[wire.contextGymsLzfseKey] == nil &&
              publication.context[wire.contextAckedSessionIdsKey] as? [String] == [ack] &&
              publication.context[wire.snapshotTransferRequiredKey] as? Bool == true, "SY-09 ACK-only overflow context")
        check(normal.file == nil && normal.context[wire.contextProblemsKey] != nil && normal.context[wire.contextGymsLzfseKey] != nil,
              "SY-09 normal inline path")
        guard let file = publication.file else { preconditionFailure("SY-09 expected file fallback") }
        let decodedFile = try PropertyListDecoder().decode(WatchSnapshotFile.self, from: PropertyListEncoder().encode(file))
        let catalog = try decodedFile.catalog()
        check(catalog.projects == projects && catalog.gyms == [PhoneFixtures.gym], "SY-09 complete compression round trip")

        var contextFirst = WatchSnapshotInbox()
        check(contextFirst.announce(identity, at: PhoneFixtures.now, inline: nil).ready == nil, "SY-09 retains prior catalogue while waiting")
        check(contextFirst.receive(decodedFile) == decodedFile, "SY-09 context before file")
        check(contextFirst.receive(decodedFile) == nil, "SY-09 duplicate file")
        check(!contextFirst.announce(before, at: PhoneFixtures.now, inline: nil).accepted, "SY-09 stale context")

        var fileFirst = WatchSnapshotInbox()
        check(fileFirst.receive(decodedFile) == nil && fileFirst.applied == nil, "SY-09 do not apply unannounced file")
        fileFirst = try JSONDecoder().decode(WatchSnapshotInbox.self, from: JSONEncoder().encode(fileFirst))
        check(fileFirst.announce(identity, at: PhoneFixtures.now, inline: nil).ready == decodedFile,
              "SY-09 staged file survives restart and matches announcement")
        _ = fileFirst.announce(after, at: PhoneFixtures.now, inline: nil)
        check(fileFirst.receive(decodedFile) == nil, "SY-09 superseded file")

        let overlay = PhoneFixtures.payload(701, route: 601)
        let effective = RelayLine.merging(catalog.projects, sessions: [overlay])
        check(effective.count == projects.count + 1 && effective.contains(where: { $0.id == overlay.problems[0].id }),
              "SY-09 still-pending local session overlays complete snapshot")
    }
}

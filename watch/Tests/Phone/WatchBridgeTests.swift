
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
    }
}

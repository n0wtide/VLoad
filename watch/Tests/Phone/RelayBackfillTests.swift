import Foundation

enum RelayBackfillTests {
    static func run() async throws {
        let root = try PhoneFixtures.directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = PhoneFixtures.payload(1, start: "2026-12-19T10:00:00.000Z")
        let boundary = PhoneFixtures.payload(2)
        let later = PhoneFixtures.payload(3, start: "2026-12-19T11:00:00.001Z")
        let line = RelayLine(problem: first.problems[0],
                             lastAttempt: try SessionValidator.date(boundary.attempts[0].recordedAt), priorAttempts: 6)

        func library(_ name: String, seeded: Bool = false) throws -> PhoneStore {
            let folder = root.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if seeded { try JSONEncoder().encode([line]).write(to: folder.appendingPathComponent("projects.json")) }
            return try PhoneStore(databaseURL: PhoneFixtures.url(folder), clock: { PhoneFixtures.now }, legacyRoot: folder)
        }
        func verify(_ store: PhoneStore, _ count: Int, gap: Int?) async throws {
            let history = try await store.historicalTries(problemID: line.id)
            check(try await store.libraryStats().possibleRelayOverlaps == 0, "Edits do not create false overlap warnings")
            let directory = try await store.relayDirectory()
            let snapshot = try await store.watchSnapshot()
            let seeds = try await store.exportLibrary().body.relaySeeds
            check(history.knownCount == count && history.isExact == (gap == nil), "History and precision")
            check(directory.lines.first?.priorAttempts == count && snapshot.projects == directory.lines, "Relay and Watch")
            check(directory.partial.contains(line.id) == (gap != nil), "Only unresolved routes are partial")
            check(seeds.map(\.missingTries) == (gap.map { [$0] } ?? []), "Persist just the outstanding gap")
        }

        let watch = try library("watch", seeded: true)
        let original = try await watch.exportLibrary().body
        _ = try await watch.ingest(IncomingWatchSession(payload: later))
        try await verify(watch, 9, gap: 6)
        let watchRoot = root.appendingPathComponent("watch")
        try PhoneFixtures.fault("""
            CREATE TRIGGER reject_gap BEFORE INSERT ON relay_seeds
            BEGIN SELECT RAISE(ABORT, 'simulated gap write failure'); END;
            """, at: watchRoot)
        await rejects("Rollback receipt and session if the gap cannot be written") {
            try await watch.ingest(IncomingWatchSession(payload: first))
        }
        try PhoneFixtures.fault("DROP TRIGGER reject_gap", at: watchRoot)
        check(try await watch.list().items.count == 1, "No partial session commit")
        check(try await watch.watchSnapshot().acknowledgedSessionIDs == [later.session.id], "No early ACK")
        try await verify(watch, 9, gap: 6)
        _ = try await watch.ingest(IncomingWatchSession(payload: first))
        try await verify(watch, 9, gap: 3)
        let revision = try await watch.revision()
        check(try await watch.ingest(IncomingWatchSession(payload: first)) == .duplicate, "Duplicate before resolution")
        check(try await watch.revision() == revision, "Duplicate leaves the residual alone")
        let edited = try await watch.editAttempt(sessionID: first.session.id, attemptID: first.attempts[0].id,
                                                  expectedRevision: 1, patch: AttemptPatch(attemptCount: 2))
        try await verify(watch, 8, gap: 3)
        let undone = try await watch.setUndone(sessionID: first.session.id, attemptID: first.attempts[0].id,
                                               undone: true, expectedRevision: edited.localRevision)
        try await verify(watch, 6, gap: 3)
        _ = try await watch.setUndone(sessionID: first.session.id, attemptID: first.attempts[0].id,
                                     undone: false, expectedRevision: undone.localRevision)
        let transfer = LibraryTransferService(store: watch)
        let data = try PayloadCodec.encode(await transfer.exportLibrary())
        try await transfer.verifyExport(data)
        let restored = try library("replace")
        let receiver = LibraryTransferService(store: restored)
        _ = try await receiver.restore(data, mode: .replace, expectedStoreRevision: restored.revision())
        try await verify(restored, 8, gap: 3)

        let batch = try library("batch")
        for payload in [later, boundary, first] { _ = try await batch.ingest(IncomingWatchSession(payload: payload)) }
        _ = try await batch.editAttempt(sessionID: first.session.id, attemptID: first.attempts[0].id,
                                        expectedRevision: 1, patch: AttemptPatch(attemptCount: 2))
        let incoming = try await batch.exportLibrary().body
        // An older release could export the full seed alongside newly delivered history.
        let stale = LibraryBody(gyms: incoming.gyms, sessions: incoming.sessions, archives: [],
                                relaySeeds: original.relaySeeds, conflicts: [])
        let previous = try library("previous")
        _ = try await previous.restoreLibrary(stale, mode: .replace, expectedRevision: previous.revision())
        var upgraded = stale
        upgraded.recaps = RecapLibrary(tests: stale.sessions.map(\.id).sorted())
        check(try await previous.libraryStats().possibleRelayOverlaps == 1, "Flag legacy overlap for review")
        check(try await previous.exportLibrary().body == upgraded, "Review only adds v1 test membership")

        let merged = try library("merge", seeded: true)
        for (store, body) in [(merged, incoming), (batch, original)] {
            let report = try await store.restoreLibrary(body, mode: .merge, expectedRevision: store.revision())
            check(report.conflictIDs.isEmpty, "Exact backfill in either direction")
            let stable = try await store.revision()
            _ = try await store.restoreLibrary(body, mode: .merge, expectedRevision: stable)
            check(try await store.revision() == stable, "Merging an older archive twice is idempotent")
            try await verify(store, 8, gap: nil)
        }
        _ = try await restored.ingest(IncomingWatchSession(payload: boundary))
        try await verify(restored, 8, gap: nil)
        let unknown = PhoneFixtures.payload(4, attempt: PhoneFixtures.attempt(400, route: 100, tries: nil))
        _ = try await watch.ingest(IncomingWatchSession(payload: unknown))
        try await verify(watch, 8, gap: 3)
        let evidence = try await watch.exportLibrary().body.conflicts
        check(evidence.count == 1 && evidence[0].kind == "relay-gap", "Ambiguous history leaves evidence")
        check(try PayloadCodec.decode(RelaySeed.self, from: evidence[0].incoming).missingTries == 3, "Prior gap retained")
        let uncertain = try library("uncertain")
        _ = try await uncertain.ingest(IncomingWatchSession(payload: unknown))
        let pending = try await uncertain.previewImport(original)
        check(pending.conflictIDs == [line.id], "Preview warns before merging ambiguous history")
        let excess = PhoneFixtures.payload(5, attempt: PhoneFixtures.attempt(500, route: 100, tries: 8))
        _ = try await uncertain.ingest(IncomingWatchSession(payload: excess))
        _ = try await uncertain.restoreLibrary(original, mode: .merge, expectedRevision: uncertain.revision())
        check(try await uncertain.relay().first?.priorAttempts == 8, "Excess detail is never truncated")
        check(try await uncertain.exportLibrary().body.conflicts.count == 1, "Merge keeps the old snapshot")
    }
}

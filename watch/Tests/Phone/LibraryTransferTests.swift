
import Foundation

enum LibraryTransferTests {
    static func run() async throws {
        let sourceRoot = try PhoneFixtures.directory()
        let targetRoot = try PhoneFixtures.directory()
        defer {
            try? FileManager.default.removeItem(at: sourceRoot)
            try? FileManager.default.removeItem(at: targetRoot)
        }
        let f = PhoneFixtures.fixture()
        let source = try PhoneFixtures.store(sourceRoot)
        let target = try PhoneFixtures.store(targetRoot)
        let from = LibraryTransferService(store: source)
        let to = LibraryTransferService(store: target)
        for payload in [f.current, f.previous] {
            _ = try await source.ingest(IncomingWatchSession(payload: payload))
        }
        guard let line = try await source.relay().first else { preconditionFailure("IO-01 missing relay") }
        try await source.archiveProblem(id: line.id, expectedLastAttempt: line.lastAttempt)
        let archive = try await from.exportLibrary()
        let data = try PayloadCodec.encode(archive)
        let preview = try await to.inspectImport(data)
        check(preview.relayCount == 1 && preview.counts.relaySeeds == 0, "Restore preview counts live routes, not seeds")
        try await from.verifyExport(data)
        let stats = try await source.libraryStats()
        check(stats.verifiedAt == PhoneFixtures.now && stats.addedSinceExport == 0, "Verified export evidence")
        check(preview.addedSessions == 2 && preview.counts.attempts == 13 && preview.counts.archives == 1, "IO-01 preview")
        let report = try await to.restore(data, mode: .replace, expectedStoreRevision: preview.storeRevision)
        check(report.counts == archive.counts, "IO-01 isolated replace counts")
        let restoredBody = try await to.exportLibrary().body
        let sourceRelay = try await source.relay()
        check(restoredBody == archive.body && restoredBody.sessions.flatMap { $0.payload.attempts }.contains { $0.undoneAt != nil },
              "IO-01 exact snapshot including undo")
        check(try await target.relay() == sourceRelay, "IO-01 relay rebuilt")
        let repeatPreview = try await to.inspectImport(data)
        _ = try await to.restore(data, mode: .merge, expectedStoreRevision: repeatPreview.storeRevision)
        let stableRevision = try await target.revision()
        check(repeatPreview.identicalSessions == 2 && stableRevision == repeatPreview.storeRevision, "IO-02 idempotent")

        await rejects("IO-03 malformed JSON") { try await to.inspectImport(Data("{".utf8)) }
        var object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        object["bodySHA256"] = String(repeating: "0", count: 64)
        let corrupted = try JSONSerialization.data(withJSONObject: object)
        await rejects("IO-03 bad digest") { try await to.restore(corrupted, mode: .merge, expectedStoreRevision: stableRevision) }
        object["schemaVersion"] = 99
        let future = try JSONSerialization.data(withJSONObject: object)
        await rejects("IO-04 newer export schema") { try await to.inspectImport(future) }
        check(try await target.revision() == stableRevision, "IO-03/04 invalid input leaves library intact")

        let id = f.current.session.id
        _ = try await source.editSession(id: id, expectedRevision: 1, patch: SessionPatch(notes: .set("branch A")))
        let local = try await target.editSession(id: id, expectedRevision: 1, patch: SessionPatch(notes: .set("branch B")))
        let divergedArchive = try await from.exportLibrary()
        let diverged = try PayloadCodec.encode(divergedArchive)
        let conflict = try await to.inspectImport(diverged)
        check(conflict.conflictIDs == [id], "IO-05 preview identifies fork")
        _ = try await to.restore(diverged, mode: .merge, expectedStoreRevision: conflict.storeRevision)
        let retained = try await target.session(id: id)
        check(retained == local, "IO-05 conflict preserves local edit")
        let postMerge = try await to.exportLibrary()
        check(postMerge.body.conflicts.contains { $0.entityID == id }, "IO-05 preserves conflict bytes")

        let before = try await target.revision()
        await rejects("IO-06 candidate build verification failure") {
            try await target.restoreLibrary(archive.body, mode: .replace, expectedRevision: before, verifyCandidate: {
                throw PhoneStoreError.recovery("injected candidate failure")
            })
        }
        await rejects("IO-06 failure after rename") {
            try await target.restoreLibrary(archive.body, mode: .replace, expectedRevision: before, verifyReopened: {
                throw PhoneStoreError.recovery("injected reopen failure")
            })
        }
        let reopened = try PhoneFixtures.store(targetRoot)
        check(try await reopened.session(id: id) == local, "IO-06 disk reopened with original database")
        check(try await reopened.revision() == before, "IO-06 revision restored")

        // Frozen SHA-256 vector for Swift canonical key order and UTF-8 encoding.
        check(PayloadCodec.digest(try PayloadCodec.encode(["b": 2, "a": 1])) ==
              "43258cff783fe7036d8a43033f830adfc60ec037382473548ac742b888292777", "IO canonical JSON digest")
    }
}

import Foundation

enum RecapTests {
    static func run() async throws {
        let first = try PhoneFixtures.directory()
        let second = try PhoneFixtures.directory()
        defer {
            try? FileManager.default.removeItem(at: first)
            try? FileManager.default.removeItem(at: second)
        }
        let store = try PhoneFixtures.store(first)
        let target = try PhoneFixtures.store(second)
        let f = PhoneFixtures.fixture()
        let today = f.current.session.id
        let earlier = f.previous.session.id
        var note = Recap(session: nil)
        note.input = "周二练完右肩有点紧，第二天好了"
        note = try await store.saveRecap(note)
        let reopened = try PhoneFixtures.store(first)
        check(try await reopened.recaps().entries.first?.input == note.input, "unlinked draft survives restart")
        for payload in [f.current, f.previous] { _ = try await store.ingest(IncomingWatchSession(payload: payload)) }
        let unchanged = try await store.session(id: today)
        let context = try await store.recapContext(today)
        check(context.ids == [today, earlier] && !context.guidePrompt.contains(today), "relative session references")
        check(!context.guidePrompt.contains("138") && !context.guidePrompt.contains(PhoneFixtures.gym.name), "no HR or gym")
        let valid = Dictionary(uniqueKeysWithValues: zip(RecapGuide.topics, RecapGuide.basic))
        check(try RecapGuide.decode(String(decoding: PayloadCodec.encode(valid), as: UTF8.self)) == RecapGuide.basic,
              "fixed checklist order")
        await rejects("wrong topics") { try RecapGuide.decode("{}") }
        try await store.scheduleGuide(earlier)
        check(try await store.claimGuide(retry: false) == nil, "ignore backfilled older session")
        try await store.scheduleGuide(today)
        try await store.scheduleGuide(today)
        check(try await store.claimGuide(retry: true, enabledAt: .distantFuture) == nil, "no retroactive consent")
        check(try await store.claimGuide(retry: false) == today, "one scheduled job")
        check(try await store.claimGuide(retry: false) == nil, "no duplicate")
        try await store.failGuide(today, retry: true)
        check(try await store.claimGuide(retry: true) == today, "resume after interrupted background")
        check(try await store.openGuide(today).model == nil, "available offline")
        check(try await !store.completeGuide(today, questions: RecapGuide.basic, model: "test"), "late guide ignored")
        check(try await store.guideState(today) == "opened", "no notification after opening")
        note.session = today
        note.keepInput()
        try await review(note, context: context)
        note.observations = [
            RecapObservation(topic: "恢复记录", text: "右肩已恢复", source: note.messages[0].id, target: earlier, recovery: .resolved),
            RecapObservation(text: "时间未定", source: note.messages[0].id, target: nil)
        ]
        note.confirm()
        let saved = try await store.saveRecap(note)
        await rejects("stale edit") { try await store.saveRecap(note) }
        check(!saved.observations[1].confirmed, "unassigned observation stays draft")
        check(try await store.recaps().linked(to: earlier).first?.id == saved.id, "linked cross-session")
        check(try await store.session(id: today) == unchanged, "watch facts unchanged")
        let archive = try await store.exportLibrary()
        let bytes = try PayloadCodec.encode(archive)
        let transfer = LibraryTransferService(store: target)
        let preview = try await transfer.inspectImport(bytes)
        check(preview.counts.observations == 2 && preview.counts.messages == 1, "preview includes recap")
        _ = try await transfer.restore(bytes, mode: .replace, expectedStoreRevision: preview.storeRevision)
        let revision = try await target.revision()
        check(try await target.claimGuide(retry: true) == nil, "restore never schedules guide")
        _ = try await transfer.restore(bytes, mode: .merge, expectedStoreRevision: revision)
        check(try await target.revision() == revision, "recap re-import idempotent")
        check(try await target.recaps() == archive.body.recapData, "messages and targets round trip")
        var changed = saved
        changed.observations[0].target = today
        changed = try await target.saveRecap(changed)
        check(try await target.recaps().linked(to: earlier).isEmpty, "old link disappears after edit")
        let fork = try await transfer.inspectImport(bytes)
        check(fork.conflictIDs == [saved.id.uuidString], "recap divergence")
        _ = try await transfer.restore(bytes, mode: .merge, expectedStoreRevision: fork.storeRevision)
        check(try await target.exportLibrary().body.conflicts.contains { $0.kind == "import-recap" }, "preserves both branches")
        let before = try await target.revision()
        await rejects("recap replacement rollback") {
            try await target.restoreLibrary(archive.body, mode: .replace, expectedRevision: before, verifyReopened: {
                throw PhoneStoreError.recovery("forced rollback")
            })
        }
        check(try await target.recaps().entries.first?.revision == changed.revision, "rollback preserves changes")
        try await target.deleteRecap(changed)
        check(try await target.recaps().entries.isEmpty, "delete and cascade")
        try await target.scheduleGuide(today)
        check(try await target.claimGuide(retry: false) == today, "ready to customize")
        check(try await target.completeGuide(today, questions: RecapGuide.basic, model: "stub"), "publish once")
        check(try await !target.completeGuide(today, questions: RecapGuide.basic, model: "stub"), "duplicate completion")
        check(try await target.openGuide(today).model == "stub", "ready content cached for deep link")
        var legacy = archive.body
        legacy.recaps = nil
        let old = try LibraryExport(format: LibraryExport.formatID, schemaVersion: 1, exportId: UUID(),
                                    exportedAt: archive.exportedAt, appVersion: "0.1.0", counts: LibraryCounts(legacy),
                                    body: legacy, bodySHA256: PayloadCodec.digest(PayloadCodec.encode(legacy)))
        let v1 = try PayloadCodec.encode(old)
        let prior = try await transfer.inspectImport(v1)
        _ = try await transfer.restore(v1, mode: .replace, expectedStoreRevision: prior.storeRevision)
        check(try await target.recaps().tests == [today, earlier].sorted(), "v1 history remains test-only")
        await rejects("test data not shared") { try await target.recapContext(today) }
        try await target.scheduleGuide(today)
        check(try await target.claimGuide(retry: true) == nil, "test data cannot trigger guide")
        var bad = saved
        bad.observations[0].target = "unknown"
        await rejects("dangling target") { try bad.validate(sessions: [today]) }
    }

    private static func review(_ entry: Recap, context: RecapContext) async throws {
        let question = #"{"question":"还有其他训练吗？","items":[]}"#
        func apply(_ text: String, _ original: Recap, ask: Bool = true) throws -> Recap {
            try RecapReview.apply(text, to: original, context: context, model: "stub", allowQuestion: ask)
        }
        let one = try apply(question, entry)
        let two = try apply(question, one)
        await rejects("no third question") { try apply(question, two) }
        await rejects("skip respected") { try apply(question, one, ask: false) }
        let output = #"{"summary":"已恢复","inference":"可能和强度有关","items":[{"source":0,"quote":"右肩","target":1,"topic":"恢复记录","text":"右肩紧，第二天好了","recovery":"已经恢复"}]}"#
        let draft = try apply(output, one)
        check(draft.state == .draft && !draft.observations[0].confirmed, "model cannot confirm")
        check(draft.observations[0].target == context.ids[1] && draft.messages.last?.kind == .inference, "separate inference")
        check(draft.userMessages == entry.userMessages && draft.messages.last?.model == "stub", "model provenance")
        for invalid in [output.replacingOccurrences(of: "右肩", with: "左脚"),
                        output.replacingOccurrences(of: "target\":1", with: "target\":999"),
                        output.replacingOccurrences(of: "source\":0", with: "source\":-1"),
                        "DELETE FROM sessions"] {
            await rejects("invalid advice") { try apply(invalid, entry) }
        }
    }
}

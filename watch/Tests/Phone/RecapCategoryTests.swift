import Foundation

enum RecapCategoryTests {
    static func run() async throws {
        let root = try PhoneFixtures.directory()
        let copy = try PhoneFixtures.directory()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: copy)
        }
        let store = try PhoneFixtures.store(root)
        let target = try PhoneFixtures.store(copy)
        let texts = ["新鞋磨脚", "软鞋踩点舒服", "硬鞋踩小点稳"]
        var saved = [Recap]()
        for i in 0..<3 {
            let payload = PhoneFixtures.payload(i + 1)
            _ = try await store.ingest(IncomingWatchSession(payload: payload))
            var entry = Recap(session: payload.session.id)
            entry.input = texts[i]
            entry.keepInput()
            let item = RecapObservation(text: texts[i], source: entry.messages[0].id, target: entry.session,
                                        candidate: "攀岩鞋使用体验", meaning: "鞋型与脚感")
            entry.observations.append(item)
            entry.observations.append(RecapObservation(text: texts[i], source: item.source, target: entry.session,
                                                       candidate: "攀岩鞋 使用体验"))
            entry.confirm()
            saved.append(try await store.saveRecap(entry))
            let library = try await store.recaps()
            check(library.categories.count == 1 && library.count(library.categories[0]) == i + 1, "one vote per session")
            check(library.isEstablished(library.categories[0]) == (i == 2), "automatic on third distinct session")
        }
        let before = try await store.recaps()
        let category = before.categories[0]
        var test = before
        test.tests.append(PhoneFixtures.id(1))
        check(!test.isEstablished(category), "test session excluded")
        let data = try PayloadCodec.encode(await store.exportLibrary())
        let transfer = LibraryTransferService(store: target)
        for mode in [ImportMode.replace, .merge, .merge] {
            _ = try await transfer.restore(data, mode: mode, expectedStoreRevision: target.revision())
            let restored = try await target.recaps()
            check(restored == before && restored.count(category) == 3, "backup never double counts")
        }
        var edited = before
        try edited.rename(category.id, to: "鞋与脚感")
        let synonym = RecapCategory(name: "鞋感")
        edited.categories.append(synonym)
        try edited.merge(synonym.id, into: category.id)
        let updated = try await store.updateCategories(edited.categories, replacing: before.categories)
        check(updated.count(updated.categories[0]) == 3 && updated.categories[0].keys.contains("鞋感"), "aliases preserved")
        check(Set(updated.evidence.map(\.original)) == Set(texts), "all originals remain")
        _ = try await store.updateCategories(before.categories, replacing: updated.categories)
        try await store.deleteRecap(saved[0])
        check(try await store.recaps().count(category) == 2, "recalculate after delete")
        var moved = saved[1]
        for i in moved.observations.indices { moved.observations[i].target = saved[2].session }
        _ = try await store.saveRecap(moved)
        check(try await store.recaps().count(category) == 1, "recalculate after reassignment")
    }
}


import Foundation

enum PhoneStoreTests {
    static func run() async throws {
        let root = try PhoneFixtures.directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try PhoneFixtures.store(root)
        let db = try SQLiteDatabase(url: PhoneFixtures.url(root), create: false)
        defer { db.close() }
        let tables = try db.query("SELECT name FROM sqlite_master WHERE type = 'table'").compactMap { $0["name"].string }
        check(Set(tables).isSuperset(of: ["sessions", "session_summaries", "problem_refs", "attempt_refs", "gyms",
                                         "problem_archives", "relay_seeds", "backup_jobs", "watch_receipts",
                                         "migration_log", "conflicts", "store_meta"]), "DB-01 tables")
        check(try db.query("PRAGMA user_version").first?["user_version"].int == 2, "DB-01 schema version")
        check(try await store.gyms().count == 18, "DB-01 seeds")
        let reopen = try PhoneFixtures.store(root)
        let seeds = try await store.gyms()
        check(try await reopen.gyms() == seeds, "DB-02 seed idempotence")

        let first = PhoneFixtures.payload(1)
        let second = PhoneFixtures.payload(2, route: 101, gym: PhoneFixtures.otherGym, rating: 8, notes: "saved")
        let third = PhoneFixtures.payload(3, route: 102, start: "2026-12-18T11:00:00.000Z")
        for payload in [first, third, second] { _ = try await store.ingest(IncomingWatchSession(payload: payload)) }
        var query = SessionQuery(limit: 1)
        var found: [String] = []
        repeat {
            let page = try await store.list(query)
            found += page.items.map(\.id)
            query.cursor = page.nextCursor
        } while query.cursor != nil
        check(found == [second.session.id, first.session.id, third.session.id], "DB-03 stable cursor including ties")
        let filtered = try await store.list(SessionQuery(gymID: PhoneFixtures.gym.id, missingSRPEOnly: true, missingNotesOnly: true))
        check(filtered.items.map(\.id) == [first.session.id, third.session.id], "DB-04 gym and missing fields")
        check(filtered.items.first?.gymSnapshot == PhoneFixtures.gym, "Cards retain historical branch and grade palette")

        try db.executeScript("""
            CREATE TRIGGER fail_watch_receipt BEFORE INSERT ON watch_receipts
            BEGIN SELECT RAISE(ABORT, 'injected receipt failure'); END;
            """)
        let rollback = PhoneFixtures.payload(4, route: 103)
        await rejects("DB-05 injected rollback") { try await store.ingest(IncomingWatchSession(payload: rollback)) }
        for (table, key) in [("sessions", "id"), ("session_summaries", "session_id"), ("problem_refs", "session_id"),
                             ("attempt_refs", "session_id"), ("watch_receipts", "entity_id")] {
            check(try db.query("SELECT 1 FROM \(table) WHERE \(key)=?", [.text(rollback.session.id)]).isEmpty, "DB-05 \(table)")
        }
        try db.execute("DROP TRIGGER fail_watch_receipt")
        check(try await reopen.session(id: second.session.id).payload == second, "DB-06 reopen")
        try db.verifyIntegrity()
    }
}

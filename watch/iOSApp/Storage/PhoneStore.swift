
import Foundation

actor PhoneStore: SessionRepository, GymRepository, WatchIngesting, SessionEditing, BackupQueue {
    var database: SQLiteDatabase
    let databaseURL: URL
    let clock: @Sendable () -> Date
    var backupTarget: String?
    var suppressedReceipts: [String: Set<String>] = [:]
    private var listeners: [UUID: AsyncStream<StoreChange>.Continuation] = [:]

    init(databaseURL: URL, clock: @escaping @Sendable () -> Date = { Date() },
         seedGyms: [GymRecord] = DefaultGyms.all, legacyRoot: URL? = nil) throws {
        self.databaseURL = databaseURL
        self.clock = clock
        let db = try SQLiteDatabase(url: databaseURL)
        try SQLiteMigrations.apply(to: db)
        try LegacyMigration.run(database: db, root: legacyRoot, seedGyms: seedGyms, now: clock())
        if try db.meta("recap_baseline") == nil {
            try db.transaction {
                try db.execute("INSERT OR IGNORE INTO test_sessions SELECT id FROM sessions")
                try db.setMeta("recap_baseline", "1")
            }
        }
        try db.refreshSummaries()
        try db.verifyIntegrity()
        try db.execute("UPDATE backup_jobs SET state = 'pending', lease_id = NULL WHERE lease_id IS NOT NULL")
        database = db
    }

    func changes() -> AsyncStream<StoreChange> {
        let id = UUID()
        return AsyncStream(bufferingPolicy: .bufferingNewest(64)) { continuation in
            listeners[id] = continuation
            continuation.onTermination = { [weak self] _ in Task { await self?.removeListener(id) } }
        }
    }

    private func removeListener(_ id: UUID) { listeners.removeValue(forKey: id) }

    func publish(_ change: StoreChange) {
        for listener in listeners.values { listener.yield(change) }
    }

    func revision() throws -> Int64 { try database.revision() }

    func migrationIssues() throws -> [String] {
        try database.query("SELECT path, detail FROM migration_log WHERE result != 'imported' ORDER BY path").map {
            try "\($0.text("path")): \($0.text("detail"))"
        }
    }
}

extension SQLiteDatabase {
    func meta(_ key: String) throws -> String? {
        try query("SELECT value FROM store_meta WHERE key = ?", [.text(key)]).first?["value"].string
    }

    func setMeta(_ key: String, _ value: String) throws {
        try execute("INSERT OR REPLACE INTO store_meta VALUES (?, ?)", [.text(key), .text(value)])
    }

    func revision() throws -> Int64 {
        guard let text = try meta("revision"), let revision = Int64(text) else {
            throw PhoneStoreError.recovery("Missing store revision")
        }
        return revision
    }

    @discardableResult
    func bumpRevision() throws -> Int64 {
        let current = try revision()
        guard current < Int64.max else { throw PhoneStoreError.recovery("Store revision is exhausted") }
        try setMeta("revision", String(current + 1))
        return current + 1
    }

    func quarantine(_ conflict: StoredConflict) throws {
        try execute("INSERT OR IGNORE INTO conflicts VALUES (?, ?, ?, ?, ?)",
                    [.text(conflict.kind), .text(conflict.entityID), .text(conflict.reason),
                     .text(PayloadCodec.digest(conflict.incoming)), .blob(conflict.incoming)])
    }

    func receipt(kind: String, id: String) throws {
        try execute("INSERT OR REPLACE INTO watch_receipts(kind, entity_id) VALUES (?, ?)", [.text(kind), .text(id)])
    }
}

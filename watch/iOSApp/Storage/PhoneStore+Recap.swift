import Foundation

extension SQLiteDatabase {
    func recapLibrary() throws -> RecapLibrary {
        var entries = try query("SELECT record FROM recaps ORDER BY id").map { try $0.decode(Recap.self, "record") }
        let messages = try Dictionary(grouping: query("SELECT * FROM recap_messages ORDER BY ordinal")) { try $0.text("recap_id") }
        let observations = try Dictionary(grouping: query("SELECT * FROM recap_observations ORDER BY ordinal")) { try $0.text("recap_id") }
        for i in entries.indices {
            let id = entries[i].id.uuidString
            entries[i].messages = try (messages[id] ?? []).map { try $0.decode(RecapMessage.self, "record") }
            entries[i].observations = try (observations[id] ?? []).map { try $0.decode(RecapObservation.self, "record") }
        }
        return try RecapLibrary(entries: entries,
            categories: query("SELECT record FROM recap_categories ORDER BY id").map { try $0.decode(RecapCategory.self, "record") },
            tests: query("SELECT id FROM test_sessions ORDER BY id COLLATE BINARY").map { try $0.text("id") })
    }

    func installRecaps(_ data: RecapLibrary, over old: RecapLibrary) throws {
        for id in data.tests where !old.tests.contains(id) {
            try execute("INSERT OR IGNORE INTO test_sessions VALUES (?)", [.text(id)])
        }
        for entry in data.entries where !old.entries.contains(entry) { try writeRecap(entry) }
        for category in data.categories where !old.categories.contains(category) {
            try execute("INSERT OR REPLACE INTO recap_categories VALUES (?, ?)",
                        [.text(category.id.uuidString), .blob(try PayloadCodec.encode(category))])
        }
    }

    func writeRecap(_ entry: Recap) throws {
        var header = entry
        header.messages = []
        header.observations = []
        let id = SQLValue.text(entry.id.uuidString)
        // Replacing the header cascades to both ordered child collections in the same transaction.
        try execute("INSERT OR REPLACE INTO recaps VALUES (?, ?)", [id, .blob(try PayloadCodec.encode(header))])
        for (index, message) in entry.messages.enumerated() {
            try execute("INSERT INTO recap_messages VALUES (?, ?, ?)",
                        [id, .integer(Int64(index)), .blob(try PayloadCodec.encode(message))])
        }
        for (index, observation) in entry.observations.enumerated() {
            try execute("INSERT INTO recap_observations VALUES (?, ?, ?)",
                        [id, .integer(Int64(index)), .blob(try PayloadCodec.encode(observation))])
        }
    }
}

extension PhoneStore {
    func recaps() throws -> RecapLibrary { try database.recapLibrary() }

    func recapSessions() throws -> [RecapSession] {
        try database.query("""
            SELECT s.id, s.started_ms, a.gym_name, t.id AS test FROM sessions s
            JOIN session_summaries a ON a.session_id = s.id LEFT JOIN test_sessions t ON s.id = t.id
            ORDER BY s.started_ms DESC, s.id DESC
            """).map {
                try RecapSession(id: $0.text("id"), date: Date(storeMS: $0.int("started_ms")),
                                 gym: $0.text("gym_name"), test: $0["test"].string != nil)
            }
    }

    private func checkRecapRevision(_ entry: Recap) throws {
        let row = try database.query("SELECT record FROM recaps WHERE id = ?", [.text(entry.id.uuidString)]).first
        let old = try row?.decode(Recap.self, "record")
        guard (old?.revision ?? 0) == entry.revision, entry.revision < Int64.max - 1 else {
            throw PhoneStoreError.staleRevision
        }
    }

    @discardableResult
    func saveRecap(_ entry: Recap) throws -> Recap {
        try database.transaction {
            try checkRecapRevision(entry)
            var value = entry
            value.revision += 1
            let sessions = try database.query("SELECT id FROM sessions").map { try $0.text("id") }
            try value.validate(sessions: Set(sessions))
            if let id = value.session {
                if try !database.query("SELECT id FROM test_sessions WHERE id = ?", [.text(id)]).isEmpty {
                    value.testOnly = true
                }
                try database.execute("UPDATE recap_preparation SET state = 'opened' WHERE session_id = ?", [.text(id)])
            }
            try database.writeRecap(value)
            if value.state == .confirmed {
                let old = try recaps()
                var updated = old
                updated.discoverCategories()
                try database.installRecaps(updated, over: old)
            }
            try database.bumpRevision()
            return value
        }
    }

    func deleteRecap(_ entry: Recap) throws {
        try database.transaction {
            try checkRecapRevision(entry)
            try database.execute("DELETE FROM recaps WHERE id = ?", [.text(entry.id.uuidString)])
            try database.bumpRevision()
        }
    }
}

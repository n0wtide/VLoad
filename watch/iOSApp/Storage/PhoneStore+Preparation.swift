import Foundation

extension PhoneStore {
    func scheduleGuide(_ id: String) throws {
        guard try recapSessions().first(where: { !$0.test })?.id == id,
              try !recaps().entries.contains(where: { $0.session == id }) else { return }
        try database.transaction {
            try database.execute("UPDATE recap_preparation SET state = 'superseded' WHERE session_id != ? AND state IN ('pending','running','retry')", [.text(id)])
            try database.execute("INSERT OR IGNORE INTO recap_preparation(session_id, state) VALUES (?, 'pending')", [.text(id)])
        }
    }

    func claimGuide(retry: Bool, enabledAt: Date = .distantPast) throws -> String? {
        let states = retry ? "('pending','retry','running')" : "('pending')"
        guard let id = try database.query("SELECT session_id FROM recap_preparation WHERE state IN \(states)").first?["session_id"].string,
              try recapSessions().first(where: { !$0.test })?.id == id,
              try session(id: id).createdAt >= enabledAt,
              try !recaps().entries.contains(where: { $0.session == id }) else { return nil }
        try database.execute("UPDATE recap_preparation SET state = 'running' WHERE session_id = ?", [.text(id)])
        return id
    }

    func failGuide(_ id: String, retry: Bool) throws {
        try database.execute("UPDATE recap_preparation SET state = ? WHERE session_id = ? AND state = 'running'",
                             [.text(retry ? "retry" : "failed"), .text(id)])
    }

    func completeGuide(_ id: String, questions: [String], model: String) throws -> Bool {
        guard questions.count == 5, try guideState(id) == "running",
              try !recaps().entries.contains(where: { $0.session == id }),
              try recapSessions().first(where: { !$0.test })?.id == id else { return false }
        try database.execute("UPDATE recap_preparation SET state = 'ready', checklist = ?, model = ? WHERE session_id = ?",
                             [.blob(try PayloadCodec.encode(questions)), .text(model), .text(id)])
        return true
    }

    func guideState(_ id: String) throws -> String? {
        try database.query("SELECT state FROM recap_preparation WHERE session_id = ?", [.text(id)]).first?["state"].string
    }

    func openGuide(_ id: String) throws -> RecapMessage {
        let row = try database.query("SELECT * FROM recap_preparation WHERE session_id = ?", [.text(id)]).first
        let questions = try row?["checklist"].bytes.map { try PayloadCodec.decode([String].self, from: $0) }
        try database.execute("""
            INSERT INTO recap_preparation(session_id, state) VALUES (?, 'opened')
            ON CONFLICT(session_id) DO UPDATE SET state = 'opened'
            """, [.text(id)])
        return RecapMessage(kind: .checklist, text: (questions ?? RecapGuide.basic).joined(separator: "\n"),
                            model: row?["model"].string)
    }
}

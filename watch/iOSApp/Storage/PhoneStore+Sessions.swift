
import Foundation

extension PhoneStore {
    func list(_ query: SessionQuery = SessionQuery()) throws -> SessionPage {
        var predicates: [String] = []
        var bindings: [SQLValue] = []
        if let gym = query.gymID {
            predicates.append("s.gym_id = ?")
            bindings.append(.text(gym))
        }
        if query.missingSRPEOnly { predicates.append("s.srpe IS NULL") }
        if query.missingNotesOnly { predicates.append("s.has_notes = 0") }
        if let cursor = query.cursor {
            predicates.append("(s.started_ms, s.id) < (?, ?)")
            bindings += [.integer(cursor.startedAtMS), .text(cursor.id)]
        }
        let condition = predicates.isEmpty ? "" : "WHERE " + predicates.joined(separator: " AND ")
        let limit = min(200, max(1, query.limit))
        let rows = try database.query("""
            SELECT s.id, s.gym_id, s.started_ms, s.has_notes, s.gym_snapshot_json, a.summary_json,
                   b.state, b.last_error, b.last_success_ms
            FROM sessions s JOIN session_summaries a ON s.id = a.session_id
            LEFT JOIN backup_jobs b ON b.entity_id = s.id AND b.kind = 'session' AND b.target_id = ?
            \(condition) ORDER BY s.started_ms DESC, s.id DESC LIMIT ?
            """, [.optional(backupTarget)] + bindings + [.integer(Int64(limit + 1))])
        let items = try rows.prefix(limit).map { row in
            try SessionListItem(id: row.text("id"), gymID: row.text("gym_id"),
                                gymSnapshot: row.decode(GymRecord.self, "gym_snapshot_json"),
                                startedAt: Date(storeMS: row.int("started_ms")),
                                overview: row.decode(SessionOverview.self, "summary_json"),
                                hasNotes: row.int("has_notes") != 0, backup: backupState(row))
        }
        let next = rows.count > limit ? items.last.map { SessionCursor(startedAtMS: $0.startedAt.storeMS, id: $0.id) } : nil
        return SessionPage(items: items, nextCursor: next)
    }

    func libraryStats() throws -> LibraryStats {
        guard let row = try database.query("""
            SELECT COUNT(*) AS sessions, COUNT(*) - COUNT(srpe) AS missing,
                (SELECT COUNT(*) FROM attempt_refs WHERE is_undone = 0) AS records,
                (SELECT COUNT(*) FROM gyms WHERE id NOT IN ('upper-template','banana-template')) AS gyms,
                (SELECT COUNT(*) FROM conflicts) AS conflicts
            FROM sessions
            """).first else { throw PhoneStoreError.recovery("无法读取本机训练库统计") }
        let count = try Int(row.int("sessions"))
        let exported = try database.meta("verified_export_sessions").flatMap(Int.init)
        return try LibraryStats(sessions: count, records: Int(row.int("records")), missingRatings: Int(row.int("missing")),
                                gyms: Int(row.int("gyms")), conflicts: Int(row.int("conflicts")),
                                possibleRelayOverlaps: database.possibleRelayOverlaps(),
                                verifiedAt: database.meta("verified_export_at").flatMap(VLoadDateCodec.date),
                                addedSinceExport: exported.map { max(0, count - $0) },
                                receivedAt: database.meta("watch_received_at").flatMap(VLoadDateCodec.date))
    }

    func lastSessionID(problemID: String) throws -> String? {
        try database.query("""
            SELECT session_id FROM problem_refs WHERE problem_id = ? AND last_active_ms IS NOT NULL
            ORDER BY last_active_ms DESC, session_id DESC LIMIT 1
            """, [.text(problemID)]).first?["session_id"].string
    }

    func historicalTries(problemID: String) throws -> TryTotal {
        let attempts = try sessions(referencing: problemID).flatMap { $0.payload.attempts }.filter {
            $0.problemId.caseInsensitiveCompare(problemID) == .orderedSame && $0.undoneAt == nil
        }
        var total = TryTotal(attempts)
        if let seed = try database.seeds().first(where: { $0.line.id.caseInsensitiveCompare(problemID) == .orderedSame }) {
            let sum = total.knownCount.addingReportingOverflow(seed.missingTries)
            total.knownCount = sum.overflow ? Int.max : sum.partialValue
            if sum.overflow { total.lowerBoundRecords += 1 }
            total.unknownRecords += 1
        }
        return total
    }

    func session(id: String) throws -> SessionDocument {
        guard let document = try database.document(id) else { throw PhoneStoreError.missing("找不到场次") }
        return document
    }

    func sessions(referencing problemID: String) throws -> [SessionDocument] {
        try database.query("""
            SELECT s.* FROM problem_refs p JOIN sessions s ON s.id = p.session_id
            WHERE p.problem_id = ? ORDER BY s.started_ms, s.id
            """, [.text(problemID)]).map(database.document(from:))
    }

    func analyzeSession(_ id: String) throws -> (SessionDocument, SessionAnalysis) {
        let document = try session(id: id)
        let start = try SessionValidator.date(document.payload.session.startedAt)
        let earlier = try database.earlierAttempts(for: id, startedBefore: start.storeMS)
        let archived = Set(try database.archives().map { $0.problemID.lowercased() })
        let analysis = try SessionAnalytics().analyze(document, earlierAttempts: earlier, archivedProblemIDs: archived)
        return (document, analysis)
    }

    func ingest(_ incoming: IncomingWatchSession) throws -> IngestResult {
        let payload = incoming.payload
        let id = payload.session.id
        suppressedReceipts["session", default: []].insert(id.lowercased())
        try SessionValidator.validate(payload)
        let digest = try PayloadCodec.digest(PayloadCodec.encode(payload))
        let result = try database.transaction {
            let result: IngestResult
            if let current = try database.document(id) {
                let original = current.originalWatchPayload ?? current.payload
                if try PayloadCodec.digest(PayloadCodec.encode(original)) == digest {
                    result = .duplicate
                } else {
                    let bytes = try (incoming.originalBytes ?? PayloadCodec.encode(payload))
                    try database.quarantine(StoredConflict(kind: "watch-session", entityID: id,
                                                           reason: "Same session ID, different source payload", incoming: bytes))
                    result = .quarantined
                }
            } else {
                let now = clock()
                let gym: GymRecord
                if let stored = try database.storedGym(payload.session.gymId) {
                    gym = stored.record
                } else if let custom = incoming.customGym, custom.id == payload.session.gymId {
                    try SessionValidator.validate(custom)
                    try storeGym(custom, origin: "watch", archived: false, revision: 1, now: now)
                    try database.receipt(kind: "gym", id: custom.id)
                    gym = custom
                } else {
                    throw PhoneStoreError.missing("缺少场次对应的岩馆 \(payload.session.gymId)")
                }
                let document = SessionDocument(payload: payload, gymSnapshot: gym, originalWatchPayload: payload,
                                               localRevision: 1, watchVersion: payload.session.syncVersion,
                                               createdAt: now, modifiedAt: now, origin: .watch)
                try database.write(document, originalBytes: incoming.originalBytes)
                let backfill = RelayBackfill([document])
                for seed in try database.seeds() {
                    let result = try backfill.reconcile(seed)
                    if let conflict = result.conflict { try database.quarantine(conflict) }
                    guard result.remaining != seed else { continue }
                    if let remaining = result.remaining {
                        try database.writeSeed(remaining)
                    } else {
                        try database.removeSeed(seed)
                    }
                }
                try queueSession(document)
                result = .saved
            }
            try database.receipt(kind: "session", id: id)
            try database.setMeta("watch_received_at", VLoadDateCodec.isoString(from: clock()))
            if result != .duplicate { try database.bumpRevision() }
            return result
        }
        suppressedReceipts["session"]?.remove(id.lowercased())
        if incoming.customGym != nil { publish(.gym) }
        publish(.session(id: id, affectsRelay: true))
        return result
    }

    func editSession(id: String, expectedRevision: Int64, patch: SessionPatch) throws -> SessionDocument {
        try edit(id, expectedRevision: expectedRevision, affectsRelay: patch.gym != nil) { current in
            var target: GymRecord?
            if let move = patch.gym, move.targetGymID != current.payload.session.gymId {
                guard let gym = try database.storedGym(move.targetGymID), !gym.isArchived else {
                    throw PhoneStoreError.missing("目标岩馆不可用")
                }
                for problem in current.payload.problems {
                    let refs = try database.query("SELECT 1 FROM problem_refs WHERE problem_id = ? AND session_id != ? LIMIT 1",
                                                  [.text(problem.id), .text(id)])
                    let seeded = try database.query("SELECT 1 FROM relay_seeds WHERE problem_id = ?", [.text(problem.id)])
                    let archived = try database.query("SELECT 1 FROM problem_archives WHERE problem_id = ?", [.text(problem.id)])
                    guard refs.isEmpty, seeded.isEmpty, archived.isEmpty else {
                        throw PhoneStoreError.conflict("该线路已在其他历史记录中使用，无法单场改馆")
                    }
                    if move.gradeMapping[problem.gradeCode] == nil {
                        let oldBand = current.gymSnapshot.gradeBands.first { $0.code == problem.gradeCode }
                        let newBand = gym.record.gradeBands.first { $0.code == problem.gradeCode }
                        guard let oldBand, oldBand == newBand else {
                            throw PhoneStoreError.invalid("请为 \(problem.gradeLabel) 选择目标色带")
                        }
                    }
                }
                target = gym.record
            }
            return (try SessionEditor.apply(patch, to: current.payload, target: target), target ?? current.gymSnapshot)
        }
    }

    func editAttempt(sessionID: String, attemptID: String, expectedRevision: Int64, patch: AttemptPatch) throws -> SessionDocument {
        try edit(sessionID, expectedRevision: expectedRevision, affectsRelay: true) { current in
            if patch.gradeCode != nil || patch.wallAngle != nil,
               let attempt = current.payload.attempts.first(where: { $0.id == attemptID }) {
                let refs = try database.query("SELECT 1 FROM problem_refs WHERE problem_id = ? AND session_id != ? LIMIT 1",
                                              [.text(attempt.problemId), .text(sessionID)])
                let seeded = try database.query("SELECT 1 FROM relay_seeds WHERE problem_id = ? LIMIT 1", [.text(attempt.problemId)])
                let archived = try database.query("SELECT 1 FROM problem_archives WHERE problem_id = ? LIMIT 1", [.text(attempt.problemId)])
                guard refs.isEmpty, seeded.isEmpty, archived.isEmpty else {
                    throw PhoneStoreError.conflict("该线路已在其他历史记录中使用，无法单场修改色带或仰角")
                }
            }
            return (try SessionEditor.apply(patch, to: current, attemptID: attemptID), current.gymSnapshot)
        }
    }

    func setUndone(sessionID: String, attemptID: String, undone: Bool, expectedRevision: Int64) throws -> SessionDocument {
        try edit(sessionID, expectedRevision: expectedRevision, affectsRelay: true) { current in
            (try SessionEditor.setUndone(undone, at: clock(), in: current.payload, attemptID: attemptID), current.gymSnapshot)
        }
    }

    private func edit(_ id: String, expectedRevision: Int64, affectsRelay: Bool,
                      transform: (SessionDocument) throws -> (SyncSessionPayload, GymRecord)) throws -> SessionDocument {
        let (document, changed) = try database.transaction {
            let current = try session(id: id)
            guard current.localRevision == expectedRevision else { throw PhoneStoreError.staleRevision }
            let (candidate, gym) = try transform(current)
            guard candidate != current.payload || gym != current.gymSnapshot else { return (current, false) }
            let fields = candidate.session
            guard current.localRevision < Int64.max, fields.syncVersion < Int.max else {
                throw PhoneStoreError.invalid("场次版本已达上限")
            }
            let payload = SyncSessionPayload(
                session: fields.replacing(gymID: fields.gymId, srpe: fields.srpe, notes: fields.notes,
                                          syncVersion: fields.syncVersion + 1),
                problems: candidate.problems, attempts: candidate.attempts
            )
            let document = SessionDocument(payload: payload, gymSnapshot: gym, originalWatchPayload: current.originalWatchPayload,
                                           localRevision: current.localRevision + 1, watchVersion: current.watchVersion,
                                           createdAt: current.createdAt, modifiedAt: max(clock(), current.modifiedAt), origin: current.origin,
                                           originalWatchBytes: current.originalWatchBytes)
            try database.write(document)
            try queueSession(document)
            try database.bumpRevision()
            return (document, true)
        }
        if changed { publish(.session(id: id, affectsRelay: affectsRelay)) }
        return document
    }
}

extension SQLiteDatabase {
    func possibleRelayOverlaps() throws -> Int {
        let seeds = try seeds()
        guard !seeds.isEmpty else { return 0 }
        let documents = try query("""
            SELECT * FROM sessions WHERE id IN (
                SELECT p.session_id FROM relay_seeds r
                JOIN problem_refs p ON p.problem_id = r.problem_id
                WHERE r.prior_attempts > 0
            )
            """).map(document(from:))
        let history = RelayBackfill(documents)
        return seeds.filter { history.mayOverlap($0) }.count
    }

    func document(_ id: String) throws -> SessionDocument? {
        try query("SELECT * FROM sessions WHERE id = ?", [.text(id)]).first.map(document(from:))
    }

    func documents() throws -> [SessionDocument] {
        try query("SELECT * FROM sessions ORDER BY id").map(document(from:))
    }

    func document(from row: SQLRow) throws -> SessionDocument {
        guard let origin = SessionOrigin(rawValue: try row.text("origin")) else {
            throw PhoneStoreError.recovery("Invalid session origin")
        }
        return try SessionDocument(
            payload: row.decode(SyncSessionPayload.self, "payload_json"), gymSnapshot: row.decode(GymRecord.self, "gym_snapshot_json"),
            originalWatchPayload: row["original_watch_json"].bytes.map { try PayloadCodec.decode(SyncSessionPayload.self, from: $0) },
            localRevision: row.int("local_revision"), watchVersion: row["watch_version"].int.map { Int($0) },
            createdAt: Date(storeMS: row.int("created_ms")), modifiedAt: Date(storeMS: row.int("modified_ms")), origin: origin,
            originalWatchBytes: row["original_watch_json"].bytes
        )
    }

    /// Called inside a transaction so the document and all its projections advance together.
    func write(_ document: SessionDocument, originalBytes: Data? = nil) throws {
        let payload = document.payload
        let session = payload.session
        try SessionValidator.validate(payload)
        guard document.gymSnapshot.id == session.gymId else { throw PhoneStoreError.invalid("Mismatched gym snapshot") }
        for problem in payload.problems {
            let mismatch = try query("""
                SELECT gym_id FROM problem_refs WHERE problem_id = ? AND session_id != ? AND gym_id != ?
                UNION ALL SELECT gym_id FROM problem_archives WHERE problem_id = ? AND gym_id != ? LIMIT 1
                """, [.text(problem.id), .text(session.id), .text(session.gymId), .text(problem.id), .text(session.gymId)])
            let seed = try query("SELECT line_json FROM relay_seeds WHERE problem_id = ?", [.text(problem.id)]).first
                .map { try $0.decode(RelayLine.self, "line_json") }
            guard mismatch.isEmpty, seed?.problem.gymId.map({ $0 == session.gymId }) ?? true else {
                throw PhoneStoreError.conflict("Problem is already linked to another gym: \(problem.id)")
            }
        }
        let encoded = try PayloadCodec.encode(payload)
        let original = try document.originalWatchPayload.map(PayloadCodec.encode)
        let start = try SessionValidator.date(session.startedAt).storeMS
        let end = try session.endedAt.map { try SessionValidator.date($0).storeMS }
        try execute("""
            INSERT INTO sessions VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                gym_id=excluded.gym_id, started_ms=excluded.started_ms, ended_ms=excluded.ended_ms,
                duration_sec=excluded.duration_sec, srpe=excluded.srpe, has_notes=excluded.has_notes,
                payload_json=excluded.payload_json, gym_snapshot_json=excluded.gym_snapshot_json,
                sync_version=excluded.sync_version, local_revision=excluded.local_revision,
                original_watch_json=COALESCE(sessions.original_watch_json, excluded.original_watch_json),
                watch_version=COALESCE(sessions.watch_version, excluded.watch_version),
                payload_digest=excluded.payload_digest, watch_digest=COALESCE(sessions.watch_digest, excluded.watch_digest),
                modified_ms=excluded.modified_ms
            """, [.text(session.id), .text(session.gymId), .integer(start), .optional(end),
                  .optional(session.durationSec.map(Int64.init)), .optional(session.srpe.map(Int64.init)),
                  .integer(session.notes?.isEmpty == false ? 1 : 0), .blob(encoded), .optional(originalBytes ?? document.originalWatchBytes ?? original),
                  .blob(try PayloadCodec.encode(document.gymSnapshot)), .integer(Int64(session.syncVersion)),
                  .integer(document.localRevision), .optional(document.watchVersion.map(Int64.init)), .text(PayloadCodec.digest(encoded)),
                  .optional(original.map(PayloadCodec.digest)), .integer(document.createdAt.storeMS),
                  .integer(document.modifiedAt.storeMS), .text(document.origin.rawValue)])
        let previousProblems = try query("SELECT problem_id FROM problem_refs WHERE session_id = ?", [.text(session.id)])
            .map { try $0.text("problem_id") }
        try execute("DELETE FROM problem_refs WHERE session_id = ?", [.text(session.id)])
        let times = try payload.attempts.map { try SessionValidator.date($0.recordedAt).storeMS }
        var last: [String: Int64] = [:]
        for (index, attempt) in payload.attempts.enumerated() where attempt.undoneAt == nil {
            last[attempt.problemId] = max(last[attempt.problemId] ?? Int64.min, times[index])
        }
        for problem in payload.problems {
            let firstSeen = try problem.firstSeenAt.map { try SessionValidator.date($0).storeMS }
            try execute("INSERT INTO problem_refs VALUES (?, ?, ?, ?, ?)",
                        [.text(session.id), .text(problem.id), .text(session.gymId), .optional(firstSeen), .optional(last[problem.id])])
        }
        for (index, attempt) in payload.attempts.enumerated() {
            try execute("INSERT INTO attempt_refs VALUES (?, ?, ?, ?, ?, ?)",
                        [.text(attempt.id), .text(session.id), .text(attempt.problemId), .integer(times[index]),
                         .integer(Int64(index)), .integer(attempt.undoneAt == nil ? 0 : 1)])
        }
        try writeSummary(document)
        let affectedProblems = Set((previousProblems + payload.problems.map(\.id)).map { $0.lowercased() })
        try refreshLaterSummaries(forProblems: affectedProblems, after: start)
    }

    func earlierAttempts(for sessionID: String, startedBefore startMS: Int64) throws -> [String: Date] {
        var earlier: [String: Date] = [:]
        for row in try query("""
            SELECT a.problem_id, MIN(a.recorded_ms) AS first_ms
            FROM attempt_refs a JOIN sessions s ON s.id = a.session_id
            WHERE a.is_undone = 0 AND s.started_ms < ?
              AND a.problem_id IN (SELECT problem_id FROM problem_refs WHERE session_id = ?)
            GROUP BY a.problem_id
            """, [.integer(startMS), .text(sessionID)]) {
            let key = try row.text("problem_id").lowercased()
            earlier[key] = try Date(storeMS: row.int("first_ms"))
        }
        for row in try query("""
            SELECT problem_id, through_ms FROM relay_seeds
            WHERE through_ms < ?
              AND problem_id IN (SELECT problem_id FROM problem_refs WHERE session_id = ?)
            """, [.integer(startMS), .text(sessionID)]) {
            let key = try row.text("problem_id").lowercased()
            let date = try Date(storeMS: row.int("through_ms"))
            earlier[key] = earlier[key].map { min($0, date) } ?? date
        }
        return earlier
    }

    func writeSummary(_ document: SessionDocument) throws {
        let start = try SessionValidator.date(document.payload.session.startedAt)
        let earlier = try earlierAttempts(for: document.id, startedBefore: start.storeMS)
        let summary = try SessionAnalytics().analyze(document, earlierAttempts: earlier, archivedProblemIDs: []).overview
        try execute("INSERT OR REPLACE INTO session_summaries VALUES (?, ?, ?, ?, ?)",
                    [.text(document.id), .integer(document.localRevision), .integer(Int64(SessionAnalytics.version)),
                     .blob(try PayloadCodec.encode(summary)), .text(document.gymSnapshot.name)])
    }

    func refreshLaterSummaries(forProblems problemIDs: Set<String>, after startMS: Int64) throws {
        guard !problemIDs.isEmpty else { return }
        let sortedIDs = problemIDs.sorted()
        var seenSessions = Set<String>()
        var startIndex = 0
        while startIndex < sortedIDs.count {
            let endIndex = min(startIndex + 500, sortedIDs.count)
            let batch = Array(sortedIDs[startIndex..<endIndex])
            let placeholders = Array(repeating: "?", count: batch.count).joined(separator: ", ")
            let rows = try query("""
                SELECT DISTINCT s.* FROM sessions s
                JOIN problem_refs p ON p.session_id = s.id
                WHERE s.started_ms > ? AND p.problem_id IN (\(placeholders))
                ORDER BY s.started_ms, s.id
                """, [.integer(startMS)] + batch.map(SQLValue.text))
            for row in rows {
                let doc = try document(from: row)
                if seenSessions.insert(doc.id.lowercased()).inserted {
                    try writeSummary(doc)
                }
            }
            startIndex = endIndex
        }
    }

    func refreshSummaries() throws {
        try transaction {
            let stale = try query("""
                SELECT s.* FROM sessions s LEFT JOIN session_summaries a ON s.id = a.session_id
                WHERE a.source_revision IS NULL OR a.source_revision != s.local_revision OR a.analytics_version != ?
                """, [.integer(Int64(SessionAnalytics.version))])
            for row in stale { try writeSummary(document(from: row)) }
        }
    }
}


import Foundation

extension PhoneStore {
    func relay() throws -> [RelayLine] { try database.relay() }

    func archives() throws -> [ProblemArchive] { try database.archives() }

    func relayDirectory() throws -> (lines: [RelayLine], archives: [ProblemArchive], partial: Set<String>) {
        let sessions = try database.documents()
        let seeds = try database.seeds()
        let rows = PhoneRelayEngine().compute(sessions: sessions, seeds: seeds, archivedProblemIDs: [])
        var partial = Set(seeds.map { $0.line.id.lowercased() })
        for session in sessions {
            for attempt in session.payload.attempts where attempt.undoneAt == nil && !TryTotal([attempt]).isExact {
                partial.insert(attempt.problemId.lowercased())
            }
        }
        return try (rows, database.archives(), partial)
    }

    func archiveProblem(id: String, expectedLastAttempt: Date) throws {
        let changed = try database.transaction {
            if try database.query("SELECT 1 FROM problem_archives WHERE problem_id = ?", [.text(id)]).first != nil {
                return false
            }
            guard let line = try relay().first(where: { $0.id.caseInsensitiveCompare(id) == .orderedSame }),
                  line.lastAttempt.storeMS == expectedLastAttempt.storeMS else {
                throw PhoneStoreError.conflict("线路已变化，请重新选择")
            }
            let revision = try database.bumpRevision()
            let archive = ProblemArchive(problemID: id, gymID: line.problem.gymId, archivedAt: clock(),
                                         localRevision: revision, reason: nil)
            try database.writeArchive(archive)
            try queueArchive(archive)
            return true
        }
        if changed { publish(.relay) }
    }

    func restoreProblem(id: String) throws {
        let changed = try database.transaction {
            guard try database.execute("DELETE FROM problem_archives WHERE problem_id = ?", [.text(id)]) > 0 else { return false }
            try database.execute("DELETE FROM backup_jobs WHERE kind = 'archive' AND entity_id = ?", [.text(id)])
            try database.bumpRevision()
            return true
        }
        if changed { publish(.relay) }
    }

    func watchSnapshot() throws -> PhoneWatchSnapshot {
        func receipts(_ kind: String) throws -> [String] {
            let suppressed = suppressedReceipts[kind] ?? []
            return Array(try database.query("SELECT entity_id FROM watch_receipts WHERE kind = ? ORDER BY sequence DESC", [.text(kind)])
                .map { try $0.text("entity_id") }.lazy.filter { !suppressed.contains($0.lowercased()) }.prefix(WatchSyncProtocol.maximumACKs))
        }
        let catalog = try gyms().filter(\.isWorkoutGym)
        let activeGyms = Set(catalog.map(\.id))
        return try PhoneWatchSnapshot(revision: database.revision(), gyms: catalog,
                                      projects: relay().filter { line in line.problem.gymId.map(activeGyms.contains) ?? false },
                                      acknowledgedSessionIDs: receipts("session"), acknowledgedGymIDs: receipts("gym"))
    }
}

extension SQLiteDatabase {
    func archives() throws -> [ProblemArchive] {
        try query("SELECT * FROM problem_archives ORDER BY problem_id").map { row in
            try ProblemArchive(problemID: row.text("problem_id"), gymID: row["gym_id"].string,
                               archivedAt: Date(storeMS: row.int("archived_ms")), localRevision: row.int("local_revision"),
                               reason: row["reason"].string)
        }
    }

    func writeArchive(_ archive: ProblemArchive) throws {
        try execute("INSERT INTO problem_archives VALUES (?, ?, ?, ?, ?)",
                    [.text(archive.problemID), .optional(archive.gymID), .integer(archive.archivedAt.storeMS),
                     .integer(archive.localRevision), .optional(archive.reason)])
    }

    func seeds() throws -> [RelaySeed] {
        try query("SELECT * FROM relay_seeds ORDER BY problem_id").map { row in
            try RelaySeed(line: row.decode(RelayLine.self, "line_json"), through: Date(storeMS: row.int("through_ms")),
                          missingTries: Int(row.int("prior_attempts")), origin: row.text("origin"))
        }
    }

    func removeSeed(_ seed: RelaySeed) throws {
        try execute("DELETE FROM relay_seeds WHERE problem_id = ?", [.text(seed.line.id)])
        try refreshLaterSummaries(forProblems: [seed.line.id.lowercased()], after: seed.through.storeMS)
    }

    func writeSeed(_ seed: RelaySeed) throws {
        try execute("INSERT OR REPLACE INTO relay_seeds VALUES (?, ?, ?, ?, ?)",
                    [.text(seed.line.id), .blob(try PayloadCodec.encode(seed.line)), .integer(seed.through.storeMS),
                     .integer(Int64(seed.missingTries)), .text(seed.origin)])
        try refreshLaterSummaries(forProblems: [seed.line.id.lowercased()], after: seed.through.storeMS)
    }

    func relay() throws -> [RelayLine] {
        try PhoneRelayEngine().compute(sessions: documents(), seeds: seeds(), archivedProblemIDs: Set(archives().map(\.problemID)))
    }
}

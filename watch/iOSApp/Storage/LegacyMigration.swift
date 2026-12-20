
import Foundation
import SQLite3

struct LegacyPhoneSessionEntry: Codable {
    enum Status: String, Codable { case queued, synced, failed }
    let payload: SyncSessionPayload
    let status: Status
    let error: String?
    let climbsUploaded: Bool?
}

struct LegacyPendingGym: Codable {
    enum Operation: String, Codable { case create, calibrate, createThenCalibrate }
    let gym: GymRecord
    let operation: Operation
}

struct LegacyArchives: Codable {
    let pending: Set<String>
    let confirmed: Set<String>
}

enum LegacyMigration {
    struct Entry: Codable {
        let path: String
        let fingerprint: String?
        let result: String
        let detail: String?
    }

    struct Report: Codable {
        let entries: [Entry]
        let counts: LibraryCounts
        let activeRecords: Int
        let undoneRecords: Int
        let projectingLines: Int
    }

    static func run(database db: SQLiteDatabase, root: URL?, seedGyms: [GymRecord], now: Date) throws {
        guard try db.meta("legacy_migrated") == nil else { return }
        try db.transaction {
            for gym in seedGyms {
                guard try db.storedGym(gym.id) == nil else { continue }
                try db.writeGym(StoredGym(record: gym, origin: "seed", localRevision: 1, modifiedAt: now, isArchived: false))
            }
            var entries: [Entry] = []
            if let root {
                try migrateFiles(db, root: root, now: now, entries: &entries)
                let sessions = try db.documents()
                let body = try LibraryBody(gyms: db.storedGyms(), sessions: sessions, archives: db.archives(),
                                           relaySeeds: db.seeds(), conflicts: [])
                let attempts = sessions.flatMap { $0.payload.attempts }
                let undone = attempts.filter { $0.undoneAt != nil }.count
                let report = try Report(entries: entries, counts: LibraryCounts(body), activeRecords: attempts.count - undone,
                                        undoneRecords: undone, projectingLines: db.relay().count)
                let directory = root.appendingPathComponent("MigrationReports", isDirectory: true)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try PayloadCodec.encode(report).write(to: directory.appendingPathComponent("phone-store-v1.json"), options: .atomic)
            }
            try db.verifyIntegrity()
            try db.bumpRevision()
            try db.setMeta("legacy_migrated", "1")
            try db.setMeta("installation_id", UUID().uuidString)
        }
    }

    private static func migrateFiles(_ db: SQLiteDatabase, root: URL, now: Date, entries: inout [Entry]) throws {
        let decoder = JSONDecoder() // Legacy RelayLine dates use Foundation's reference-date seconds.
        func read(_ path: String, apply: (Data) throws -> Data?) throws {
            let data: Data
            do {
                data = try Data(contentsOf: root.appendingPathComponent(path))
            } catch CocoaError.fileReadNoSuchFile {
                return
            } catch {
                try log(path, nil, error.localizedDescription, nil)
                return
            }
            try db.execute("SAVEPOINT legacy_file")
            var metadata: Data?
            var issue: String?
            do {
                metadata = try apply(data)
            } catch {
                try db.execute("ROLLBACK TO legacy_file")
                try db.execute("RELEASE legacy_file")
                if let failure = error as? SQLiteFailure, failure.code != SQLITE_CONSTRAINT { throw error }
                issue = error.localizedDescription
                try db.quarantine(StoredConflict(kind: "legacy", entityID: path, reason: error.localizedDescription, incoming: data))
                try log(path, PayloadCodec.digest(data), issue, nil)
                return
            }
            try db.execute("RELEASE legacy_file")
            try log(path, PayloadCodec.digest(data), issue, metadata)
        }

        func log(_ path: String, _ fingerprint: String?, _ issue: String?, _ metadata: Data?) throws {
            let entry = Entry(path: path, fingerprint: fingerprint, result: issue == nil ? "imported" : "needs-review", detail: issue)
            entries.append(entry)
            try db.execute("INSERT INTO migration_log VALUES (?, ?, ?, ?, ?)",
                           [.text(path), .optional(fingerprint), .text(entry.result), .optional(issue), .optional(metadata)])
        }

        func paths(in folder: String) throws -> [String] {
            do {
                let directory = root.appendingPathComponent(folder, isDirectory: true)
                return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
                    .filter { $0.pathExtension == "json" }.map { folder + "/" + $0.lastPathComponent }.sorted()
            } catch CocoaError.fileReadNoSuchFile {
                return []
            }
        }

        func writeGym(_ gym: GymRecord, _ origin: String = "legacy") throws {
            try db.writeGym(StoredGym(record: gym, origin: origin, localRevision: 1, modifiedAt: now, isArchived: false))
        }

        for catalog in ["custom-gyms-catalog.json", "gyms-cache.json"] {
            try read(catalog) { bytes in
                for gym in try decoder.decode([GymRecord].self, from: bytes) {
                    if let existing = try db.storedGym(gym.id), existing.origin == "seed", existing.record == gym {
                        continue
                    }
                    try writeGym(gym)
                }
                return nil
            }
        }
        for path in try paths(in: "pending-gyms") {
            try read(path) { bytes in
                let pending = try decoder.decode(LegacyPendingGym.self, from: bytes)
                try writeGym(pending.gym)
                return try PayloadCodec.encode(pending.operation)
            }
        }
        for path in try paths(in: "session-queue") {
            try read(path) { bytes in
                let old = try decoder.decode(LegacyPhoneSessionEntry.self, from: bytes)
                let payload = old.payload
                try SessionValidator.validate(payload)
                if let existing = try db.document(payload.session.id) {
                    guard existing.payload == payload else { throw PhoneStoreError.conflict("Different legacy session with the same ID") }
                    return bytes
                }
                let gymID = payload.session.gymId
                let gym: GymRecord
                if let stored = try db.storedGym(gymID) {
                    gym = stored.record
                } else {
                    gym = GymRecord(id: gymID, name: gymID, gradeBands: [])
                    try writeGym(gym, "legacy-placeholder")
                }
                let original = payload.session.source == "watch" && payload.session.syncVersion == 1
                let document = SessionDocument(payload: payload, gymSnapshot: gym, originalWatchPayload: original ? payload : nil,
                                               localRevision: 1, watchVersion: original ? 1 : nil,
                                               createdAt: now, modifiedAt: now, origin: .legacy)
                try db.write(document)
                return bytes
            }
        }
        let sessions = try db.documents()
        try read("projects.json") { bytes in
            let lines = try decoder.decode([RelayLine].self, from: bytes).sorted(by: RelayLine.newestFirst)
            var visited = Set<String>()
            for line in lines where visited.insert(line.id.lowercased()).inserted {
                try SessionValidator.uuid(line.id)
                guard line.lastAttempt.timeIntervalSince1970.isFinite,
                      abs(line.lastAttempt.timeIntervalSince1970) < 1e12 else {
                    throw PhoneStoreError.invalid("Invalid legacy relay timestamp")
                }
                let gymID = line.problem.gymId
                if let gymID, try db.storedGym(gymID) == nil {
                    try writeGym(GymRecord(id: gymID, name: gymID, gradeBands: []), "legacy-placeholder")
                }
                if let gymID, try !db.query("SELECT 1 FROM problem_refs WHERE problem_id = ? AND gym_id != ? LIMIT 1",
                                            [.text(line.id), .text(gymID)]).isEmpty {
                    throw PhoneStoreError.conflict("Legacy relay line belongs to a different gym")
                }
                let known = PhoneRelayEngine().knownTries(for: line, in: sessions)
                let gap = max(0, line.priorAttempts - known)
                let hasHistory = sessions.contains { $0.payload.problems.contains { $0.id == line.id } }
                if gap > 0 || !hasHistory {
                    try db.writeSeed(RelaySeed(line: line, through: line.lastAttempt, missingTries: gap, origin: "legacy"))
                }
            }
            return nil
        }
        try read("archives.json") { bytes in
            let archives = try decoder.decode(LegacyArchives.self, from: bytes)
            var seenArchives = Set<String>()
            for id in archives.pending.union(archives.confirmed).sorted() where seenArchives.insert(id.lowercased()).inserted {
                try SessionValidator.uuid(id)
                let history = try db.query("SELECT gym_id FROM problem_refs WHERE problem_id = ? LIMIT 1", [.text(id)])
                let gymID = try history.first?["gym_id"].string ?? db.seeds().first(where: { $0.line.id.caseInsensitiveCompare(id) == .orderedSame })?.line.problem.gymId
                try db.writeArchive(ProblemArchive(problemID: id, gymID: gymID, archivedAt: now, localRevision: 1, reason: "legacy"))
            }
            return bytes
        }
    }
}

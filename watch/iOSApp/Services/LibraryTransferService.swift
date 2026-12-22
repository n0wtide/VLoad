
import Darwin
import Foundation

struct LibraryTransferService: LibraryTransferring {
    let store: PhoneStore

    func exportLibrary() async throws -> LibraryExport { try await store.exportLibrary() }

    func inspectImport(_ data: Data) async throws -> ImportPreview {
        try await store.previewImport(Self.decode(data).body)
    }

    func restore(_ data: Data, mode: ImportMode, expectedStoreRevision: Int64) async throws -> ImportReport {
        try await store.restoreLibrary(Self.decode(data).body, mode: mode, expectedRevision: expectedStoreRevision)
    }

    func verifyExport(_ data: Data) async throws {
        let archive = try Self.decode(data)
        _ = try await store.previewImport(archive.body)
        try await store.recordVerifiedExport(archive)
    }

    static func decode(_ data: Data) throws -> LibraryExport {
        struct Header: Decodable { let format: String; let schemaVersion: Int }
        let header = try PayloadCodec.decode(Header.self, from: data)
        guard header.format == LibraryExport.formatID, [1, LibraryExport.supportedVersion].contains(header.schemaVersion) else {
            throw PhoneStoreError.invalid("不支持的备份格式或版本")
        }
        let archive = try PayloadCodec.decode(LibraryExport.self, from: data)
        guard (archive.body.recaps == nil) == (header.schemaVersion == 1),
              archive.counts == LibraryCounts(archive.body),
              try PayloadCodec.digest(PayloadCodec.encode(archive.body)) == archive.bodySHA256 else {
            throw PhoneStoreError.invalid("备份数量或 SHA-256 校验失败")
        }
        try validate(archive.body)
        return archive
    }

    static func validate(_ body: LibraryBody) throws {
        try body.recapData.validate(sessions: Set(body.sessions.map(\.id)))
        var gyms = Set<String>()
        var sessions = Set<String>()
        var attempts = Set<String>()
        var problemGyms: [String: String] = [:]
        var archives = Set<String>()
        var seeds = Set<String>()
        for gym in body.gyms {
            try SessionValidator.validate(gym.record)
            guard gyms.insert(gym.record.id).inserted, gym.localRevision > 0 else {
                throw PhoneStoreError.invalid("备份包含重复岩馆或非法版本")
            }
        }
        for document in body.sessions {
            try SessionValidator.validate(document.payload)
            try SessionValidator.validate(document.gymSnapshot)
            let payload = document.payload
            guard sessions.insert(document.id.lowercased()).inserted, document.localRevision > 0,
                  document.createdAt <= document.modifiedAt,
                  document.gymSnapshot.id == payload.session.gymId, gyms.contains(payload.session.gymId) else {
                throw PhoneStoreError.invalid("备份包含非法场次")
            }
            if let original = document.originalWatchPayload {
                try SessionValidator.validate(original)
                guard original.session.id == document.id, original.session.syncVersion == document.watchVersion,
                      original.session.syncVersion <= payload.session.syncVersion else {
                    throw PhoneStoreError.invalid("原始 Watch 包与场次不匹配")
                }
                if let bytes = document.originalWatchBytes {
                    guard try PayloadCodec.decode(SyncSessionPayload.self, from: bytes) == original else {
                        throw PhoneStoreError.invalid("原始 Watch 字节与快照不匹配")
                    }
                }
            } else if document.watchVersion != nil || document.originalWatchBytes != nil {
                throw PhoneStoreError.invalid("备份缺少原始 Watch 包")
            }
            for problem in payload.problems {
                let key = problem.id.lowercased()
                if let known = problemGyms[key], known != payload.session.gymId {
                    throw PhoneStoreError.invalid("备份包含跨馆线路")
                }
                problemGyms[key] = payload.session.gymId
            }
            for attempt in payload.attempts {
                guard attempts.insert(attempt.id.lowercased()).inserted else {
                    throw PhoneStoreError.invalid("备份包含跨场重复记录")
                }
            }
        }
        for archive in body.archives {
            try SessionValidator.uuid(archive.id)
            let key = archive.id.lowercased()
            guard archives.insert(key).inserted, archive.localRevision > 0,
                  archive.gymID.map(gyms.contains) ?? true,
                  archive.gymID.map({ problemGyms[key] == nil || problemGyms[key] == $0 }) ?? true else {
                throw PhoneStoreError.invalid("备份包含非法归档")
            }
        }
        for seed in body.relaySeeds {
            try SessionValidator.uuid(seed.line.id)
            let key = seed.line.id.lowercased()
            guard seeds.insert(key).inserted, (0...seed.line.priorAttempts).contains(seed.missingTries),
                  seed.through.storeMS == seed.line.lastAttempt.storeMS,
                  seed.line.problem.gymId.map(gyms.contains) ?? true,
                  seed.line.problem.gymId.map({ problemGyms[key] == nil || problemGyms[key] == $0 }) ?? true else {
                throw PhoneStoreError.invalid("备份包含非法待续线")
            }
        }
    }
}

private struct LibraryMerge {
    let body: LibraryBody
    let added: Int
    let identical: Int
    let updated: Int
    let conflictIDs: [String]

    init(local: LibraryBody, incoming: LibraryBody) throws {
        var gyms = Dictionary(uniqueKeysWithValues: local.gyms.map { ($0.record.id, $0) })
        var sessions = Dictionary(uniqueKeysWithValues: local.sessions.map { ($0.id.lowercased(), $0) })
        var archives = Dictionary(uniqueKeysWithValues: local.archives.map { ($0.id.lowercased(), $0) })
        var seeds = Dictionary(uniqueKeysWithValues: local.relaySeeds.map { ($0.line.id.lowercased(), $0) })
        var conflicts = local.conflicts + incoming.conflicts
        var conflictIDs = Set<String>()
        var added = 0
        var identical = 0
        var updated = 0

        func conflict<T: Encodable>(_ kind: String, _ id: String, _ value: T) throws {
            conflictIDs.insert(id)
            conflicts.append(StoredConflict(kind: kind, entityID: id, reason: "Import differs from local history",
                                            incoming: try PayloadCodec.encode(value)))
        }

        for item in incoming.gyms {
            let id = item.record.id
            if let current = gyms[id] {
                if current.record != item.record || current.isArchived != item.isArchived { try conflict("import-gym", id, item) }
            } else {
                gyms[id] = item
            }
        }

        var attemptOwners: [String: String] = [:]
        var problemGyms: [String: String] = [:]
        for document in local.sessions {
            for attempt in document.payload.attempts { attemptOwners[attempt.id.lowercased()] = document.id.lowercased() }
            for problem in document.payload.problems { problemGyms[problem.id.lowercased()] = document.payload.session.gymId }
        }
        for item in local.archives {
            if let gymID = item.gymID { problemGyms[item.id.lowercased()] = gymID }
        }
        for item in local.relaySeeds {
            if let gymID = item.line.problem.gymId { problemGyms[item.line.id.lowercased()] = gymID }
        }
        for item in incoming.sessions.sorted(by: { $0.id < $1.id }) {
            let id = item.id.lowercased()
            let current = sessions[id]
            if let current {
                if current.payload == item.payload && current.gymSnapshot == item.gymSnapshot {
                    identical += 1
                    continue
                }
                let sameSource = current.originalWatchPayload.map { $0 == item.originalWatchPayload } ?? false
                if sameSource && current.payload.session.syncVersion > item.payload.session.syncVersion { continue }
                guard sameSource, current.payload == current.originalWatchPayload,
                      current.payload.session.syncVersion < item.payload.session.syncVersion,
                      current.localRevision < Int64.max else {
                    try conflict("import-session", item.id, item)
                    continue
                }
            }
            let gymID = item.payload.session.gymId
            let attemptClash = item.payload.attempts.contains { attempt in
                attemptOwners[attempt.id.lowercased()].map { $0 != id } ?? false
            }
            let gymClash = item.payload.problems.contains { problem in
                let key = problem.id.lowercased()
                guard let known = problemGyms[key], known != gymID else { return false }
                // The same safe reassignment can be imported if no other local entity owns this route.
                return local.sessions.contains { document in
                    document.id.lowercased() != id && document.payload.problems.contains { $0.id.lowercased() == key }
                } || archives[key] != nil || seeds[key] != nil || current == nil
            }
            guard !attemptClash, !gymClash else {
                try conflict("import-session", item.id, item)
                continue
            }
            if let current {
                updated += 1
                for attempt in current.payload.attempts { attemptOwners.removeValue(forKey: attempt.id.lowercased()) }
                sessions[id] = SessionDocument(payload: item.payload, gymSnapshot: item.gymSnapshot,
                                               originalWatchPayload: current.originalWatchPayload,
                                               localRevision: current.localRevision + 1, watchVersion: current.watchVersion,
                                               createdAt: current.createdAt, modifiedAt: max(current.modifiedAt, item.modifiedAt),
                                               origin: current.origin, originalWatchBytes: current.originalWatchBytes)
            } else {
                added += 1
                sessions[id] = item
            }
            for attempt in item.payload.attempts { attemptOwners[attempt.id.lowercased()] = id }
            for problem in item.payload.problems { problemGyms[problem.id.lowercased()] = gymID }
        }
        for item in incoming.archives {
            let id = item.id.lowercased()
            if let current = archives[id] {
                if current.gymID != item.gymID || current.reason != item.reason { try conflict("import-archive", item.id, item) }
            } else if item.gymID.map({ problemGyms[id] != nil && problemGyms[id] != $0 }) == true {
                try conflict("import-archive", item.id, item)
            } else {
                archives[id] = item
            }
        }
        let allSessions = sessions.values.sorted { $0.id < $1.id }
        let localIDs = Set(local.sessions.map { $0.id.lowercased() })
        let incomingIDs = Set(incoming.sessions.map { $0.id.lowercased() })
        let addedToLocal = RelayBackfill(allSessions.filter { !localIDs.contains($0.id.lowercased()) })
        let addedToIncoming = RelayBackfill(allSessions.filter { !incomingIDs.contains($0.id.lowercased()) })

        func reconcile(_ seed: RelaySeed, with history: RelayBackfill) throws -> RelaySeed? {
            let result = try history.reconcile(seed)
            if let conflict = result.conflict {
                conflicts.append(conflict)
                conflictIDs.insert(conflict.entityID)
            }
            return result.remaining
        }

        // Compare residuals only after both snapshots account for the same accepted sessions.
        let localSeeds = seeds
        for (id, seed) in localSeeds {
            seeds[id] = try reconcile(seed, with: addedToLocal)
        }
        for item in incoming.relaySeeds {
            let id = item.line.id.lowercased()
            if item.line.problem.gymId.map({ problemGyms[id] != nil && problemGyms[id] != $0 }) == true {
                try conflict("import-relay-seed", item.line.id, item)
                continue
            }
            let remaining = try reconcile(item, with: addedToIncoming)
            if let current = localSeeds[id] {
                if current.line != item.line || seeds[id] != remaining {
                    try conflict("import-relay-seed", item.line.id, item)
                }
            } else {
                seeds[id] = remaining
            }
        }
        var recapData = local.recapData
        let accepted = Set(allSessions.map(\.id))
        recapData.tests = Set(recapData.tests + incoming.recapData.tests).intersection(accepted).sorted()
        for entry in incoming.recapData.entries {
            let current = recapData.entries.first { $0.id == entry.id }
            if current == entry { continue }
            if current != nil || (try? entry.validate(sessions: accepted)) == nil {
                try conflict("import-recap", entry.id.uuidString, entry)
            } else {
                recapData.entries.append(entry)
            }
        }
        for category in incoming.recapData.categories where !recapData.categories.contains(category) {
            if recapData.categories.contains(where: { $0.id == category.id || !$0.keys.isDisjoint(with: category.keys) }) {
                try conflict("import-recap-category", category.id.uuidString, category)
            } else {
                recapData.categories.append(category)
            }
        }
        recapData.discoverCategories()
        // Quarantine by incoming bytes as SQLite does, retaining the first reason.
        var fingerprints = Set<[String]>()
        let distinctConflicts = conflicts.filter {
            fingerprints.insert([$0.kind, $0.entityID, PayloadCodec.digest($0.incoming)]).inserted
        }.sorted { lhs, rhs in
            [lhs.kind, lhs.entityID, PayloadCodec.digest(lhs.incoming)]
                .lexicographicallyPrecedes([rhs.kind, rhs.entityID, PayloadCodec.digest(rhs.incoming)])
        }
        body = LibraryBody(gyms: gyms.values.sorted { $0.record.id < $1.record.id }, sessions: allSessions,
                           archives: archives.values.sorted { $0.id < $1.id },
                           relaySeeds: seeds.values.sorted { $0.line.id < $1.line.id }, conflicts: distinctConflicts,
                           recaps: recapData.sorted())
        self.added = added
        self.identical = identical
        self.updated = updated
        self.conflictIDs = conflictIDs.sorted()
    }
}

extension PhoneStore {
    func exportLibrary() throws -> LibraryExport {
        try makeExport(database.libraryBody())
    }

    func recordVerifiedExport(_ archive: LibraryExport) throws {
        try database.transaction {
            try database.setMeta("verified_export_at", archive.exportedAt)
            try database.setMeta("verified_export_sessions", String(archive.counts.sessions))
        }
    }

    private func makeExport(_ body: LibraryBody) throws -> LibraryExport {
        try LibraryExport(format: LibraryExport.formatID, schemaVersion: LibraryExport.supportedVersion,
                          exportId: UUID(), exportedAt: VLoadDateCodec.isoString(from: clock()),
                          appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0",
                          counts: LibraryCounts(body), body: body, bodySHA256: PayloadCodec.digest(PayloadCodec.encode(body)))
    }

    func previewImport(_ body: LibraryBody) throws -> ImportPreview {
        let current = try database.libraryBody()
        let merge = try LibraryMerge(local: current, incoming: body)
        let pending = PhoneRelayEngine().compute(sessions: body.sessions, seeds: body.relaySeeds,
                                                 archivedProblemIDs: Set(body.archives.map(\.problemID)))
        return try ImportPreview(relayCount: pending.count, counts: LibraryCounts(body),
                                 currentCounts: LibraryCounts(current), storeRevision: revision(),
                                 addedSessions: merge.added, identicalSessions: merge.identical, updatedSessions: merge.updated,
                                 conflictIDs: merge.conflictIDs)
    }

    func restoreLibrary(_ body: LibraryBody, mode: ImportMode, expectedRevision: Int64,
                        verifyCandidate: () throws -> Void = {}, verifyReopened: () throws -> Void = {}) throws -> ImportReport {
        guard try revision() == expectedRevision else { throw PhoneStoreError.staleRevision }
        try LibraryTransferService.validate(body)
        let current = try database.libraryBody()
        switch mode {
        case .merge:
            let merge = try LibraryMerge(local: current, incoming: body)
            if merge.body != current {
                try database.transaction {
                    try database.installMerge(merge.body, over: current)
                    try database.verifyIntegrity()
                    _ = try database.relay()
                    try verifyCandidate()
                    if let backupTarget { try database.reconcileBackup(backupTarget) }
                    try database.bumpRevision()
                }
                publish(.library)
            }
            return ImportReport(counts: LibraryCounts(merge.body), conflictIDs: merge.conflictIDs, recoveryCopy: nil)
        case .replace:
            let recovery = try replaceLibrary(body, current: current, verifyCandidate: verifyCandidate,
                                              verifyReopened: verifyReopened)
            publish(.library)
            return ImportReport(counts: LibraryCounts(body), conflictIDs: [], recoveryCopy: recovery)
        }
    }

    private func replaceLibrary(_ body: LibraryBody, current: LibraryBody,
                                verifyCandidate: () throws -> Void, verifyReopened: () throws -> Void) throws -> URL? {
        let files = FileManager.default
        let directory = databaseURL.deletingLastPathComponent()
        let id = UUID().uuidString
        let staging = directory.appendingPathComponent("restore-\(id)", isDirectory: true)
        let candidateURL = staging.appendingPathComponent("candidate.sqlite")
        let previousURL = staging.appendingPathComponent("previous.sqlite")
        try files.createDirectory(at: staging, withIntermediateDirectories: false)
        var keepRecoveryDirectory = false
        defer { if !keepRecoveryDirectory { try? files.removeItem(at: staging) } }

        let candidate = try SQLiteDatabase(url: candidateURL)
        defer { candidate.close() }
        try SQLiteMigrations.apply(to: candidate)
        let liveRevision = try revision()
        let installation = try database.meta("installation_id") ?? UUID().uuidString
        try candidate.transaction {
            try candidate.installMerge(body, over: LibraryBody(gyms: [], sessions: [], archives: [], relaySeeds: [], conflicts: []))
            try candidate.setMeta("revision", String(liveRevision))
            try candidate.bumpRevision()
            try candidate.setMeta("installation_id", installation)
            try candidate.setMeta("legacy_migrated", "1")
            try candidate.setMeta("recap_baseline", "1")
            if let backupTarget { try candidate.reconcileBackup(backupTarget) }
        }
        try candidate.verifyIntegrity()
        let reconstructed = try candidate.libraryBody()
        let normalizedBody = try body.sorted().withCanonicalOriginals()
        guard try PayloadCodec.digest(PayloadCodec.encode(reconstructed)) == PayloadCodec.digest(PayloadCodec.encode(normalizedBody)) else {
            throw PhoneStoreError.recovery("候选库的备份内容校验失败")
        }
        _ = try candidate.relay()
        try verifyCandidate()
        try candidate.checkpoint()
        candidate.close()

        var recoveryCopy: URL?
        if !current.recapData.entries.isEmpty || !current.recapData.categories.isEmpty ||
            !current.sessions.isEmpty || !current.archives.isEmpty || !current.relaySeeds.isEmpty ||
            !current.conflicts.isEmpty || current.gyms.contains(where: { $0.origin != "seed" }) {
            let backup = directory.appendingPathComponent("before-restore-\(id).json")
            let data = try PayloadCodec.encode(makeExport(current))
            try data.write(to: backup, options: .atomic)
            _ = try LibraryTransferService.decode(Data(contentsOf: backup))
            recoveryCopy = backup
        }

        try database.checkpoint()
        try files.copyItem(at: databaseURL, to: previousURL)
        database.close()
        var swapped = false
        do {
            Self.removeWALSidecars(for: databaseURL)
            try Self.renameDatabase(candidateURL, to: databaseURL)
            swapped = true
            let opened = try SQLiteDatabase(url: databaseURL, create: false)
            do {
                try opened.verifyIntegrity()
                try verifyReopened()
            } catch {
                opened.close()
                throw error
            }
            database = opened
        } catch {
            do {
                if swapped {
                    Self.removeWALSidecars(for: databaseURL)
                    try Self.renameDatabase(previousURL, to: databaseURL)
                }
                database = try SQLiteDatabase(url: databaseURL, create: false)
                try database.verifyIntegrity()
            } catch {
                keepRecoveryDirectory = true
                throw PhoneStoreError.recovery("无法恢复现役库，保留恢复目录 \(staging.lastPathComponent)：\(error.localizedDescription)")
            }
            throw error
        }
        suppressedReceipts.removeAll()
        return recoveryCopy
    }

    private static func removeWALSidecars(for url: URL) {
        let files = FileManager.default
        for suffix in ["-wal", "-shm"] {
            try? files.removeItem(atPath: url.path + suffix)
        }
    }

    private static func renameDatabase(_ source: URL, to destination: URL) throws {
        let status = source.path.withCString { sourcePath in
            destination.path.withCString { rename(sourcePath, $0) }
        }
        guard status == 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
    }
}

private extension LibraryBody {
    func withCanonicalOriginals() throws -> Self {
        let normalized = try sessions.map { session in
            var document = session
            if document.originalWatchBytes == nil, let original = document.originalWatchPayload {
                document.originalWatchBytes = try PayloadCodec.encode(original)
            }
            return document
        }
        return Self(gyms: gyms, sessions: normalized, archives: archives, relaySeeds: relaySeeds,
                    conflicts: conflicts, recaps: recapData.sorted())
    }

    func sorted() -> Self {
        Self(gyms: gyms.sorted { $0.record.id < $1.record.id },
             sessions: sessions.sorted { $0.id < $1.id },
             archives: archives.sorted { $0.id.lowercased() < $1.id.lowercased() },
             relaySeeds: relaySeeds.sorted { $0.line.id.lowercased() < $1.line.id.lowercased() },
             conflicts: conflicts.sorted {
                 [$0.kind, $0.entityID, PayloadCodec.digest($0.incoming)]
                     .lexicographicallyPrecedes([$1.kind, $1.entityID, PayloadCodec.digest($1.incoming)])
             }, recaps: recapData.sorted())
    }
}

private extension SQLiteDatabase {
    func libraryBody() throws -> LibraryBody {
        let conflicts = try query("SELECT * FROM conflicts ORDER BY kind, entity_id, fingerprint").map { row in
            guard let bytes = row["incoming"].bytes else { throw PhoneStoreError.recovery("Missing quarantined bytes") }
            return try StoredConflict(kind: row.text("kind"), entityID: row.text("entity_id"),
                                      reason: row.text("reason"), incoming: bytes)
        }
        return try LibraryBody(gyms: storedGyms(), sessions: documents(), archives: archives(),
                               relaySeeds: seeds(), conflicts: conflicts, recaps: recapLibrary())
    }

    func installMerge(_ body: LibraryBody, over current: LibraryBody) throws {
        let oldGyms = Dictionary(uniqueKeysWithValues: current.gyms.map { ($0.record.id, $0) })
        let oldSessions = Dictionary(uniqueKeysWithValues: current.sessions.map { ($0.id, $0) })
        let oldArchives = Dictionary(uniqueKeysWithValues: current.archives.map { ($0.id, $0) })
        let oldSeeds = Dictionary(uniqueKeysWithValues: current.relaySeeds.map { ($0.line.id, $0) })
        for gym in body.gyms where oldGyms[gym.record.id] != gym { try writeGym(gym) }
        for document in body.sessions where oldSessions[document.id] != document { try write(document) }
        for archive in body.archives where oldArchives[archive.id] == nil { try writeArchive(archive) }
        let retained = Set(body.relaySeeds.map { $0.line.id.lowercased() })
        for seed in current.relaySeeds where !retained.contains(seed.line.id.lowercased()) { try removeSeed(seed) }
        for seed in body.relaySeeds where oldSeeds[seed.line.id] != seed { try writeSeed(seed) }
        for conflict in body.conflicts { try quarantine(conflict) }
        try installRecaps(body.recapData, over: current.recapData)
    }
}

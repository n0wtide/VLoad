
import Foundation

extension PhoneStore {
    func gyms(includeArchived: Bool = false) throws -> [GymRecord] {
        try database.storedGyms().filter { includeArchived || !$0.isArchived }.map(\.record)
            .sorted { lhs, rhs in
                let order = lhs.name.localizedStandardCompare(rhs.name)
                return order == .orderedSame ? lhs.id < rhs.id : order == .orderedAscending
            }
    }

    func gym(id: String) throws -> GymRecord? { try database.storedGym(id)?.record }

    func gymEntry(id: String) throws -> StoredGym? { try database.storedGym(id) }

    func save(_ gym: GymRecord, expectedRevision: Int64? = nil) throws {
        try SessionValidator.validate(gym)
        let changed = try database.transaction {
            let current = try database.storedGym(gym.id)
            guard current?.localRevision == expectedRevision else { throw PhoneStoreError.staleRevision }
            guard current?.record != gym else { return false }
            try storeGym(gym, origin: current?.origin ?? "local", archived: current?.isArchived ?? false,
                         revision: try nextGymRevision(current), now: clock())
            try database.bumpRevision()
            return true
        }
        if changed { publish(.gym) }
    }

    func setArchived(gymID: String, archived: Bool) throws {
        let change = try database.transaction {
            guard let gym = try database.storedGym(gymID) else { throw PhoneStoreError.missing("找不到岩馆") }
            guard gym.isArchived != archived else { return false }
            try storeGym(gym.record, origin: gym.origin, archived: archived, revision: try nextGymRevision(gym), now: clock())
            try database.bumpRevision()
            return true
        }
        if change { publish(.gym) }
    }

    func ingestGym(_ gym: GymRecord) throws -> IngestResult {
        suppressedReceipts["gym", default: []].insert(gym.id.lowercased())
        try SessionValidator.validate(gym)
        let result = try database.transaction {
            let result: IngestResult
            if let current = try database.storedGym(gym.id) {
                if current.record == gym {
                    result = .duplicate
                } else {
                    try database.quarantine(StoredConflict(kind: "watch-gym", entityID: gym.id,
                                                           reason: "Same gym ID, different record", incoming: PayloadCodec.encode(gym)))
                    result = .quarantined
                }
            } else {
                try storeGym(gym, origin: "watch", archived: false, revision: 1, now: clock())
                result = .saved
            }
            try database.receipt(kind: "gym", id: gym.id)
            if result != .duplicate { try database.bumpRevision() }
            return result
        }
        suppressedReceipts["gym"]?.remove(gym.id.lowercased())
        publish(.gym)
        return result
    }

    func storeGym(_ gym: GymRecord, origin: String, archived: Bool, revision: Int64, now: Date) throws {
        let stored = StoredGym(record: gym, origin: origin, localRevision: revision, modifiedAt: now, isArchived: archived)
        try database.writeGym(stored)
        try queueGym(stored)
    }

    private func nextGymRevision(_ current: StoredGym?) throws -> Int64 {
        let revision = current?.localRevision ?? 0
        guard revision < Int64.max else { throw PhoneStoreError.invalid("Gym revision is exhausted") }
        return revision + 1
    }
}

extension SQLiteDatabase {
    func storedGym(_ id: String) throws -> StoredGym? {
        try query("SELECT * FROM gyms WHERE id = ?", [.text(id)]).first.map(storedGym(from:))
    }

    func storedGyms() throws -> [StoredGym] {
        try query("SELECT * FROM gyms ORDER BY id").map(storedGym(from:))
    }

    private func storedGym(from row: SQLRow) throws -> StoredGym {
        try StoredGym(record: row.decode(GymRecord.self, "record_json"), origin: row.text("origin"),
                      localRevision: row.int("local_revision"), modifiedAt: Date(storeMS: row.int("modified_ms")),
                      isArchived: row.int("is_archived") != 0)
    }

    func writeGym(_ gym: StoredGym) throws {
        try SessionValidator.validate(gym.record)
        try execute("""
            INSERT INTO gyms VALUES (?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET record_json=excluded.record_json, origin=excluded.origin,
                local_revision=excluded.local_revision, modified_ms=excluded.modified_ms, is_archived=excluded.is_archived
            """, [.text(gym.record.id), .blob(try PayloadCodec.encode(gym.record)), .text(gym.origin),
                  .integer(gym.localRevision), .integer(gym.modifiedAt.storeMS), .integer(gym.isArchived ? 1 : 0)])
    }
}

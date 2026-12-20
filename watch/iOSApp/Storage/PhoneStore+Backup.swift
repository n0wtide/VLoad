
import Foundation

extension PhoneStore {
    func configureBackup(target: String?) throws {
        try database.transaction {
            try database.execute("""
                UPDATE backup_jobs SET state='pending', lease_id=NULL WHERE lease_id IS NOT NULL
                """)
            if let target { try database.reconcileBackup(target) }
        }
        backupTarget = target
        publish(.backup)
    }

    func retryBackup(sessionID: String? = nil) throws {
        guard let target = backupTarget else { return }
        let filter = sessionID == nil ? "" : "AND kind = 'session' AND entity_id = ?"
        try database.execute("""
            UPDATE backup_jobs SET state='pending', next_retry_ms=NULL, last_error=NULL
            WHERE target_id=? AND lease_id IS NULL AND state IN ('pending','failed','unsupported') \(filter)
            """, [.text(target)] + (sessionID.map { [.text($0)] } ?? []))
        publish(.backup)
    }

    func claimNext(now: Date) throws -> BackupRequest? {
        guard let target = backupTarget else { return nil }
        let request: BackupRequest? = try database.transaction {
            guard let row = try database.query("""
                SELECT j.* FROM backup_jobs j WHERE j.target_id = ? AND j.lease_id IS NULL
                  AND j.state IN ('pending','failed') AND (j.next_retry_ms IS NULL OR j.next_retry_ms <= ?)
                ORDER BY CASE j.kind WHEN 'gym' THEN 0 WHEN 'session' THEN 1 ELSE 2 END, j.sort_ms, j.entity_id LIMIT 1
                """, [.text(target), .integer(now.storeMS)]).first else { return nil }
            guard let kind = BackupKind(rawValue: try row.text("kind")), let body = row["body"].bytes else {
                throw PhoneStoreError.recovery("Invalid backup job")
            }
            let ticket = try BackupTicket(kind: kind, entityID: row.text("entity_id"), targetID: target,
                                          revision: row.int("wanted_revision"), version: Int(row.int("wanted_version")),
                                          digest: row.text("wanted_digest"), leaseID: UUID())
            try database.execute("""
                UPDATE backup_jobs SET state='uploading', lease_id=?
                WHERE kind=? AND entity_id=? AND target_id=?
                """, [.text(ticket.leaseID.uuidString), .text(kind.rawValue), .text(ticket.entityID), .text(target)])
            let gym = try row["gym_json"].bytes.map { try PayloadCodec.decode(GymRecord.self, from: $0) }
            return BackupRequest(ticket: ticket, body: body, gym: gym)
        }
        if request != nil { publish(.backup) }
        return request
    }

    func nextBackupRetry() throws -> Date? {
        guard let target = backupTarget else { return nil }
        let row = try database.query("""
            SELECT MIN(next_retry_ms) AS next FROM backup_jobs
            WHERE target_id = ? AND state = 'failed' AND lease_id IS NULL
            """, [.text(target)]).first
        return row?["next"].int.map(Date.init(storeMS:))
    }

    func acknowledge(_ ticket: BackupTicket, at date: Date) throws {
        guard ticket.targetID == backupTarget else { return }
        let count = try database.execute("""
            UPDATE backup_jobs SET state='confirmed', acked_revision=?, acked_digest=?, last_success_ms=?,
              lease_id=NULL, next_retry_ms=NULL, last_error=NULL, retry_count=0
            WHERE \(Self.ticketPredicate)
            """, [.integer(ticket.revision), .text(ticket.digest), .integer(date.storeMS)] + ticketBindings(ticket))
        if count != 0 { publish(.backup) }
    }

    func release(_ ticket: BackupTicket) throws {
        guard ticket.targetID == backupTarget else { return }
        let count = try database.execute("""
            UPDATE backup_jobs SET state='pending', lease_id=NULL
            WHERE \(Self.ticketPredicate)
            """, ticketBindings(ticket))
        if count != 0 { publish(.backup) }
    }

    func fail(_ ticket: BackupTicket, reason: BackupFailure) throws {
        guard ticket.targetID == backupTarget else { return }
        let bindings = ticketBindings(ticket)
        guard let retry = try database.query("SELECT retry_count FROM backup_jobs WHERE " + Self.ticketPredicate, bindings).first
            .map({ try $0.int("retry_count") }) else { return }
        let delays = [15.0, 60.0, 300.0, 1_800.0]
        let state: String
        let next: Date?
        switch reason {
        case .retry:
            state = "failed"
            next = clock().addingTimeInterval(delays[Int(min(retry, Int64(delays.count - 1)))])
        case .conflict: state = "conflict"; next = nil
        case .unsupported: state = "unsupported"; next = nil
        }
        let count = try database.execute("""
            UPDATE backup_jobs SET state=?, retry_count=?, next_retry_ms=?, last_error=?, lease_id=NULL
            WHERE \(Self.ticketPredicate)
            """, [.text(state), .integer(min(retry + 1, Int64(delays.count))),
                  .optional(next?.storeMS), .optional(reason.errorDescription)] + bindings)
        if count != 0 { publish(.backup) }
    }

    private static let ticketPredicate = """
        kind=? AND entity_id=? AND target_id=? AND wanted_revision=? AND wanted_digest=? AND lease_id=?
        """

    private func ticketBindings(_ ticket: BackupTicket) -> [SQLValue] {
        [.text(ticket.kind.rawValue), .text(ticket.entityID), .text(ticket.targetID),
         .integer(ticket.revision), .text(ticket.digest), .text(ticket.leaseID.uuidString)]
    }

    func backupState(_ row: SQLRow) -> BackupState {
        guard backupTarget != nil else { return .disabled }
        switch row["state"].string {
        case "confirmed": return row["last_success_ms"].int.map { .confirmed(Date(storeMS: $0)) } ?? .pending
        case "uploading": return .uploading
        case "failed": return .failed(row["last_error"].string ?? "")
        case "conflict": return .conflict(row["last_error"].string ?? "")
        case "unsupported": return .unsupported
        default: return .pending
        }
    }

    func queueGym(_ gym: StoredGym) throws {
        if let target = backupTarget { try database.queueGym(gym, target: target) }
    }

    func queueSession(_ document: SessionDocument) throws {
        if let target = backupTarget { try database.queueSession(document, target: target) }
    }

    func queueArchive(_ archive: ProblemArchive) throws {
        if let target = backupTarget { try database.queueArchive(archive, target: target) }
    }
}

extension SQLiteDatabase {
    func reconcileBackup(_ target: String) throws {
        for gym in try storedGyms() where gym.origin != "seed" { try queueGym(gym, target: target) }
        for session in try documents() { try queueSession(session, target: target) }
        for archive in try archives() { try queueArchive(archive, target: target) }
    }

    func queueGym(_ gym: StoredGym, target: String) throws {
        let body = try PayloadCodec.encode(gym.record)
        try queue(.gym, id: gym.record.id, target: target, revision: gym.localRevision, version: 1,
                  body: body, gym: nil, sort: gym.modifiedAt.storeMS)
    }

    func queueSession(_ document: SessionDocument, target: String) throws {
        let session = document.payload.session
        let currentGym = try storedGym(session.gymId)?.record ?? document.gymSnapshot
        try queue(.session, id: document.id, target: target, revision: document.localRevision, version: session.syncVersion,
                  body: PayloadCodec.encode(document.payload), gym: PayloadCodec.encode(currentGym),
                  sort: SessionValidator.date(session.startedAt).storeMS)
    }

    func queueArchive(_ archive: ProblemArchive, target: String) throws {
        try queue(.archive, id: archive.id, target: target, revision: archive.localRevision, version: 1,
                  body: PayloadCodec.encode(archive), gym: nil, sort: archive.archivedAt.storeMS)
    }

    private func queue(_ kind: BackupKind, id: String, target: String, revision: Int64, version: Int, body: Data,
                       gym: Data?, sort: Int64) throws {
        try execute("""
            INSERT INTO backup_jobs(kind, entity_id, target_id, wanted_revision, wanted_version, wanted_digest, state, sort_ms, body, gym_json)
            VALUES (?, ?, ?, ?, ?, ?, 'pending', ?, ?, ?)
            ON CONFLICT(kind, entity_id, target_id) DO UPDATE SET
              wanted_revision=excluded.wanted_revision, wanted_version=excluded.wanted_version, wanted_digest=excluded.wanted_digest,
              body=excluded.body, gym_json=excluded.gym_json, sort_ms=excluded.sort_ms, state='pending',
              retry_count=0, next_retry_ms=NULL, last_error=NULL, lease_id=NULL
            WHERE backup_jobs.wanted_revision != excluded.wanted_revision OR backup_jobs.wanted_digest != excluded.wanted_digest
            """, [.text(kind.rawValue), .text(id), .text(target), .integer(revision), .integer(Int64(version)),
                  .text(PayloadCodec.digest(body)), .integer(sort), .blob(body), .optional(gym)])
    }
}

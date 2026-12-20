
import Foundation

enum PhoneStoreError: LocalizedError {
    case invalid(String)
    case missing(String)
    case staleRevision
    case conflict(String)
    case recovery(String)

    var errorDescription: String? {
        switch self {
        case .invalid(let message), .missing(let message), .conflict(let message), .recovery(let message):
            return message
        case .staleRevision:
            return "数据已更改，请刷新后重试"
        }
    }
}

enum StoreChange {
    case session(id: String, affectsRelay: Bool)
    case gym
    case relay
    case backup
    case library

    var affectsWatch: Bool {
        switch self {
        case .session(_, let affectsRelay): return affectsRelay
        case .gym, .relay, .library: return true
        case .backup: return false
        }
    }
}

protocol SessionRepository {
    func list(_ query: SessionQuery) async throws -> SessionPage
    func session(id: String) async throws -> SessionDocument
    func sessions(referencing problemID: String) async throws -> [SessionDocument]
}

protocol GymRepository {
    func gyms(includeArchived: Bool) async throws -> [GymRecord]
    func gym(id: String) async throws -> GymRecord?
    func save(_ gym: GymRecord, expectedRevision: Int64?) async throws
    func setArchived(gymID: String, archived: Bool) async throws
}

protocol WatchIngesting {
    func ingest(_ incoming: IncomingWatchSession) async throws -> IngestResult
    func ingestGym(_ gym: GymRecord) async throws -> IngestResult
}

protocol SessionEditing {
    func editSession(id: String, expectedRevision: Int64, patch: SessionPatch) async throws -> SessionDocument
    func editAttempt(sessionID: String, attemptID: String, expectedRevision: Int64, patch: AttemptPatch) async throws -> SessionDocument
    func setUndone(sessionID: String, attemptID: String, undone: Bool, expectedRevision: Int64) async throws -> SessionDocument
    func archiveProblem(id: String, expectedLastAttempt: Date) async throws
    func restoreProblem(id: String) async throws
}

protocol RelayComputing {
    func compute(sessions: [SessionDocument], seeds: [RelaySeed], archivedProblemIDs: Set<String>) -> [RelayLine]
}

@MainActor
protocol WatchRelayBridging {
    func publish(_ snapshot: PhoneWatchSnapshot) throws
    func refreshConnectionState()
    func retryPendingPublication()
}

protocol BackupQueue {
    func claimNext(now: Date) async throws -> BackupRequest?
    func acknowledge(_ ticket: BackupTicket, at date: Date) async throws
    func release(_ ticket: BackupTicket) async throws
    func fail(_ ticket: BackupTicket, reason: BackupFailure) async throws
}

protocol LibraryTransferring {
    func exportLibrary() async throws -> LibraryExport
    func inspectImport(_ data: Data) async throws -> ImportPreview
    func restore(_ data: Data, mode: ImportMode, expectedStoreRevision: Int64) async throws -> ImportReport
}

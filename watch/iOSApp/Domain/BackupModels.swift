
import Foundation

enum WindowsBackupMode: String, Codable, CaseIterable {
    case disabled, manual, automatic
}

enum BackupKind: String, Codable {
    case gym, session, archive
}

enum BackupState: Equatable {
    case disabled, pending, uploading, confirmed(Date), failed(String), conflict(String), unsupported
}

struct BackupTicket: Equatable {
    let kind: BackupKind
    let entityID: String
    let targetID: String
    let revision: Int64
    let version: Int
    let digest: String
    let leaseID: UUID
}

struct BackupRequest {
    let ticket: BackupTicket
    let body: Data
    let gym: GymRecord?
}

struct BackupReceipt {
    let entityID: String
}

enum BackupFailure: LocalizedError {
    case retry(String)
    case conflict(String)
    case unsupported

    var errorDescription: String? {
        switch self {
        case .retry(let message), .conflict(let message): return message
        case .unsupported: return "服务器不支持此类备份"
        }
    }
}

struct BackupCapabilities {
    var protectsSessionVersions = false
    var supportsArchive = false
}

protocol WindowsBackupAdapting {
    func checkConnection() async throws
    func capabilities() async throws -> BackupCapabilities
    func upload(_ request: BackupRequest, capabilities: BackupCapabilities) async throws -> BackupReceipt
}

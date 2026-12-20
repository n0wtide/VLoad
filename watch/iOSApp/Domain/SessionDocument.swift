
import Foundation

enum SessionOrigin: String, Codable {
    case watch, legacy, `import`
}

struct SessionDocument: Codable, Equatable, Identifiable {
    let payload: SyncSessionPayload
    let gymSnapshot: GymRecord
    let originalWatchPayload: SyncSessionPayload?
    let localRevision: Int64
    let watchVersion: Int?
    let createdAt: Date
    let modifiedAt: Date
    let origin: SessionOrigin
    var originalWatchBytes: Data? = nil

    var id: String { payload.session.id }
}

struct IncomingWatchSession {
    let payload: SyncSessionPayload
    var customGym: GymRecord? = nil
    var originalBytes: Data? = nil
}

enum IngestResult: Equatable {
    case saved, duplicate, quarantined
}

struct StoredGym: Codable, Equatable {
    let record: GymRecord
    let origin: String
    let localRevision: Int64
    let modifiedAt: Date
    let isArchived: Bool
}

struct ProblemArchive: Codable, Equatable, Identifiable {
    let problemID: String
    let gymID: String?
    let archivedAt: Date
    let localRevision: Int64
    let reason: String?

    var id: String { problemID }
}

struct RelaySeed: Codable, Equatable {
    let line: RelayLine
    let through: Date
    let missingTries: Int
    let origin: String
}

struct PhoneWatchSnapshot {
    let revision: Int64
    let gyms: [GymRecord]
    let projects: [RelayLine]
    let acknowledgedSessionIDs: [String]
    let acknowledgedGymIDs: [String]
}

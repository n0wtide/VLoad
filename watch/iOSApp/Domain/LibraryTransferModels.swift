
import Foundation

struct StoredConflict: Codable, Equatable {
    let kind: String
    let entityID: String
    let reason: String
    let incoming: Data
}

struct LibraryBody: Codable, Equatable {
    let gyms: [StoredGym]
    let sessions: [SessionDocument]
    let archives: [ProblemArchive]
    let relaySeeds: [RelaySeed]
    let conflicts: [StoredConflict]
}

struct LibraryCounts: Codable, Equatable {
    let sessions: Int
    let gyms: Int
    let attempts: Int
    let archives: Int
    let relaySeeds: Int

    init(_ body: LibraryBody) {
        sessions = body.sessions.count
        gyms = body.gyms.count
        attempts = body.sessions.reduce(0) { $0 + $1.payload.attempts.count }
        archives = body.archives.count
        relaySeeds = body.relaySeeds.count
    }
}

struct LibraryExport: Codable {
    static let formatID = "com.ming9od.vload.backup"
    static let supportedVersion = 1

    let format: String
    let schemaVersion: Int
    let exportId: UUID
    let exportedAt: String
    let appVersion: String
    let counts: LibraryCounts
    let body: LibraryBody
    let bodySHA256: String
}

enum ImportMode { case merge, replace }

struct ImportPreview {
    let relayCount: Int
    let counts: LibraryCounts
    let currentCounts: LibraryCounts
    let storeRevision: Int64
    let addedSessions: Int
    let identicalSessions: Int
    let updatedSessions: Int
    let conflictIDs: [String]
}

struct ImportReport {
    let counts: LibraryCounts
    let conflictIDs: [String]
    let recoveryCopy: URL?
}


import Foundation

struct SessionCursor: Codable, Equatable {
    let startedAtMS: Int64
    let id: String
}

struct SessionQuery: Equatable {
    var gymID: String?
    var missingSRPEOnly = false
    var missingNotesOnly = false
    var limit = 50
    var cursor: SessionCursor?
}

struct SessionPage {
    let items: [SessionListItem]
    let nextCursor: SessionCursor?
}

struct SessionListItem: Identifiable {
    let id: String
    let gymID: String
    let gymSnapshot: GymRecord
    let startedAt: Date
    let overview: SessionOverview
    let hasNotes: Bool
    let backup: BackupState
}

struct LibraryStats {
    let sessions: Int
    let records: Int
    let missingRatings: Int
    let gyms: Int
    let conflicts: Int
    let possibleRelayOverlaps: Int
    let verifiedAt: Date?
    let addedSinceExport: Int?
    let receivedAt: Date?
}

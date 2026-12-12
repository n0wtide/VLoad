import Foundation

/// The attempt time orders the relay. Sync/retry timestamps must never move a route to the front.
struct RelayLine: Codable, Identifiable, Equatable {
    let problem: SyncProblemInput
    let lastAttempt: Date
    var id: String { problem.id }

    static func newestFirst(_ lhs: Self, _ rhs: Self) -> Bool {
        if lhs.lastAttempt == rhs.lastAttempt { return lhs.id < rhs.id }
        return lhs.lastAttempt > rhs.lastAttempt
    }

    /// Merge before filtering. A newer send or archive is a tombstone for an older project.
    static func merging(_ base: [Self], sessions: [SyncSessionPayload]) -> [Self] {
        var latest = Dictionary(base.map { ($0.id, $0) }, uniquingKeysWith: { a, b in
            newestFirst(a, b) ? a : b
        })
        for session in sessions {
            let attempts = Dictionary(grouping: session.attempts, by: \.problemId)
            for problem in session.problems {
                let history = attempts[problem.id] ?? []
                let time = history.last { $0.undoneAt == nil }?.recordedAt
                // An undone continuation leaves the original route and its timestamp untouched.
                if time == nil, history.allSatisfy(\.isContinuation), !history.isEmpty { continue }
                let date = VLoadDateCodec.date(time ?? problem.firstSeenAt ?? session.session.startedAt) ?? .distantPast
                if let existing = latest[problem.id], existing.lastAttempt > date { continue }
                latest[problem.id] = Self(problem: problem, lastAttempt: date)
            }
        }
        return latest.values.filter { $0.problem.status == .projecting }.sorted(by: newestFirst)
    }
}

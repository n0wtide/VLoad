import Foundation

/// The attempt time orders the relay. Sync/retry timestamps must never move a route to the front.
struct RelayLine: Codable, Identifiable, Equatable {
    let problem: SyncProblemInput
    let lastAttempt: Date
    let priorAttempts: Int
    var id: String { problem.id }

    init(problem: SyncProblemInput, lastAttempt: Date, priorAttempts: Int = 0) {
        self.problem = problem
        self.lastAttempt = lastAttempt
        self.priorAttempts = max(0, priorAttempts)
    }

    enum CodingKeys: String, CodingKey { case problem, lastAttempt, priorAttempts }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        problem = try c.decode(SyncProblemInput.self, forKey: .problem)
        lastAttempt = try c.decode(Date.self, forKey: .lastAttempt)
        priorAttempts = max(0, try c.decodeIfPresent(Int.self, forKey: .priorAttempts) ?? 0)
    }

    static func newestFirst(_ lhs: Self, _ rhs: Self) -> Bool {
        if lhs.lastAttempt == rhs.lastAttempt { return lhs.id < rhs.id }
        return lhs.lastAttempt > rhs.lastAttempt
    }

    /// Merge before filtering. A newer send or archive is a tombstone for an older project.
    static func merging(
        _ base: [Self], sessions: [SyncSessionPayload], settled: [SyncSessionPayload] = []
    ) -> [Self] {
        var latest = Dictionary(base.map { ($0.id, $0) }, uniquingKeysWith: { a, b in
            newestFirst(a, b) ? a : b
        })
        let ordered = sessions.sorted { lhs, rhs in
            let left = VLoadDateCodec.date(lhs.session.startedAt) ?? .distantPast
            let right = VLoadDateCodec.date(rhs.session.startedAt) ?? .distantPast
            if left == right { return lhs.session.id < rhs.session.id }
            return left < right
        }
        for session in ordered {
            let attempts = Dictionary(grouping: session.attempts, by: \.problemId)
            for problem in session.problems {
                let history = attempts[problem.id] ?? []
                let active = history.filter { $0.undoneAt == nil }
                let time = active.last?.recordedAt
                // An undone continuation leaves the original route and its timestamp untouched.
                if time == nil, history.allSatisfy(\.isContinuation), !history.isEmpty { continue }
                let date = VLoadDateCodec.date(time ?? problem.firstSeenAt ?? session.session.startedAt) ?? .distantPast
                let sessionCount = active.reduce(0) { $0 + $1.effectiveAttemptCount }
                if let existing = latest[problem.id] {
                    if existing.lastAttempt > date { continue }
                    let mergedTries = existing.lastAttempt == date
                        ? max(existing.priorAttempts, sessionCount)
                        : existing.priorAttempts + sessionCount
                    latest[problem.id] = Self(
                        problem: problem,
                        lastAttempt: date,
                        priorAttempts: mergedTries
                    )
                } else {
                    latest[problem.id] = Self(problem: problem, lastAttempt: date, priorAttempts: sessionCount)
                }
            }
        }
        // An out-of-order transfer can arrive after a newer send was already
        // acknowledged and filtered out of the projecting-only snapshot.
        for past in settled {
            for problem in past.problems where problem.status != .projecting {
                guard let pending = latest[problem.id], pending.problem.status == .projecting,
                      let time = past.attempts.last(where: { $0.problemId == problem.id && $0.undoneAt == nil }),
                      let sent = VLoadDateCodec.date(time.recordedAt), sent >= pending.lastAttempt else { continue }
                latest.removeValue(forKey: problem.id)
            }
        }
        return latest.values.filter { $0.problem.status == .projecting }.sorted(by: newestFirst)
    }
}

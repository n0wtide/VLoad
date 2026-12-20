
import Foundation

struct PhoneRelayEngine: RelayComputing {
    private struct Event {
        let date: Date
        let started: Date
        let sessionID: String
        let ordinal: Int
        let problem: SyncProblemInput
        let attempt: SyncAttemptInput
    }

    func compute(sessions: [SessionDocument], seeds: [RelaySeed], archivedProblemIDs: Set<String>) -> [RelayLine] {
        let ordered = events(sessions)
        var lines = Dictionary(seeds.map { ($0.line.id.lowercased(), RelayLine(problem: $0.line.problem,
                                                                 lastAttempt: $0.through, priorAttempts: $0.missingTries)) },
                               uniquingKeysWith: { first, _ in first })
        let seedByID = Dictionary(seeds.map { ($0.line.id.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })
        for event in ordered {
            let id = event.problem.id.lowercased()
            let previous = lines[id]
            let (sum, overflow) = (previous?.priorAttempts ?? 0).addingReportingOverflow(event.attempt.effectiveAttemptCount)
            let tries = overflow ? Int.max : sum
            if let seed = seedByID[id], seed.missingTries > 0, event.date < seed.through {
                lines[id] = RelayLine(problem: seed.line.problem, lastAttempt: seed.through, priorAttempts: tries)
                continue
            }
            var problem = event.problem
            problem.status = event.attempt.result == .sent ? .sent : .projecting
            lines[id] = RelayLine(problem: problem, lastAttempt: event.date, priorAttempts: tries)
        }
        let archived = Set(archivedProblemIDs.map { $0.lowercased() })
        return lines.values.filter { $0.problem.status == .projecting && !archived.contains($0.id.lowercased()) }
            .sorted(by: RelayLine.newestFirst)
    }

    func knownTries(for line: RelayLine, in sessions: [SessionDocument]) -> Int {
        TryTotal(events(sessions).filter { $0.problem.id.lowercased() == line.id.lowercased() && $0.date <= line.lastAttempt }.map(\.attempt)).knownCount
    }

    private func events(_ sessions: [SessionDocument]) -> [Event] {
        var result: [Event] = []
        for document in sessions {
            let payload = document.payload
            let start = VLoadDateCodec.date(payload.session.startedAt) ?? .distantPast
            let routes = Dictionary(payload.problems.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            for (ordinal, attempt) in payload.attempts.enumerated() {
                guard attempt.undoneAt == nil, let problem = routes[attempt.problemId],
                      let date = VLoadDateCodec.date(attempt.recordedAt) else { continue }
                let scoped = SyncProblemInput(id: problem.id, gymId: payload.session.gymId, gradeCode: problem.gradeCode,
                                              gradeLabel: problem.gradeLabel, nominalV: problem.nominalV,
                                              effectiveV: problem.effectiveV, wallAngle: problem.wallAngle,
                                              styles: problem.styles, techniques: problem.techniques, status: problem.status,
                                              firstSeenAt: problem.firstSeenAt)
                result.append(Event(date: date, started: start, sessionID: document.id, ordinal: ordinal,
                                    problem: scoped, attempt: attempt))
            }
        }
        return result.sorted { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date < rhs.date }
            if lhs.started != rhs.started { return lhs.started < rhs.started }
            if lhs.sessionID != rhs.sessionID { return lhs.sessionID < rhs.sessionID }
            return lhs.ordinal < rhs.ordinal
        }
    }
}

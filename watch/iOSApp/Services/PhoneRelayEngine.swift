
import Foundation

/// Only pass sessions absent from the library that supplied the seed.
/// Edits change the live total, never the number of original tries already represented.
struct RelayBackfill {
    private var attempts: [String: [SyncAttemptInput]] = [:]

    init(_ additions: [SessionDocument]) {
        for document in additions {
            let source = document.originalWatchPayload ?? document.payload
            for attempt in source.attempts where attempt.undoneAt == nil {
                attempts[attempt.problemId.lowercased(), default: []].append(attempt)
            }
        }
    }

    private func coveredAttempts(_ seed: RelaySeed) -> [SyncAttemptInput] {
        (attempts[seed.line.id.lowercased()] ?? []).filter {
            guard let date = VLoadDateCodec.date($0.recordedAt) else { return false }
            return date.storeMS <= seed.through.storeMS
        }
    }

    /// A pre-fix database may already contain both the gap and late Watch records.
    /// The snapshot has no attempt IDs, so flag these routes without rewriting their history.
    func mayOverlap(_ seed: RelaySeed) -> Bool {
        let alreadyDeducted = seed.line.priorAttempts - seed.missingTries
        return seed.missingTries > 0 && TryTotal(coveredAttempts(seed)).knownCount > alreadyDeducted
    }

    func reconcile(_ seed: RelaySeed) throws -> (remaining: RelaySeed?, conflict: StoredConflict?) {
        let covered = coveredAttempts(seed)
        guard !covered.isEmpty else { return (seed, nil) }
        let total = TryTotal(covered)
        var conflict: StoredConflict?
        if !total.isExact || total.knownCount > seed.missingTries {
            conflict = try StoredConflict(kind: "relay-gap", entityID: seed.line.id,
                                          reason: "旧累计与补传明细无法完全对应，请核对线路把数",
                                          incoming: PayloadCodec.encode(seed))
        }
        // The lower bound is known even for a legacy >7 bucket. Keep any unexplained remainder.
        let gap = max(0, seed.missingTries - total.knownCount)
        let remaining = gap == 0 ? nil : RelaySeed(line: seed.line, through: seed.through,
                                                   missingTries: gap, origin: seed.origin)
        return (remaining, conflict)
    }
}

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
            if let seed = seedByID[id], seed.missingTries > 0, event.date.storeMS < seed.through.storeMS {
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

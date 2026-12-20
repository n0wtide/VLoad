
import Foundation

enum TimelineEngine {
    static let longGapSeconds = 15 * 60
    static let persistenceTries = 7

    static func events(_ ordered: [SyncAttemptInput], problems: [SyncProblemInput], analyzed: [AnalyzedProblem],
                       bands: [GradeBand], start: Date, end: Date?, highest: GradeBand?,
                       earlier: [String: Date]) -> [TimelineEvent] {
        let routes = Dictionary(problems.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let stats = Dictionary(analyzed.map { ($0.problem.id, $0) }, uniquingKeysWith: { first, _ in first })
        let triesByRoute = stats.mapValues { TryTotal($0.attempts).knownCount }
        let endCount = ordered.filter { $0.undoneAt == nil && VLoadDateCodec.date($0.recordedAt) == end }.count
        let normalizedEarlier = Dictionary(earlier.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: min)
        var previous: Date?
        var seen = Set<String>()
        return ordered.compactMap { attempt in
            guard let date = VLoadDateCodec.date(attempt.recordedAt), let route = routes[attempt.problemId] else { return nil }
            let band = bands.first { $0.code == route.gradeCode }
            let undone = attempt.undoneAt != nil
            let gap = undone ? nil : previous.map { Int(date.timeIntervalSince($0)) }
            let continuation = SessionAnalytics.continuation(attempt, hasEarlierInSession: seen.contains(route.id),
                                                             earlierAttempt: normalizedEarlier[route.id.lowercased()])
            var badges: [EventBadge] = []
            if !undone {
                if stats[route.id]?.flash == true { badges.append(.flash) }
                if attempt.isContinuation { badges.append(.continuation) }
                if continuation == .previousSession && attempt.result == .sent { badges.append(.previousSessionSend) }
                if (triesByRoute[route.id] ?? 0) >= persistenceTries { badges.append(.persistence) }
                if let band, band.sortOrder == highest?.sortOrder, attempt.result == .sent { badges.append(.highestSend) }
                if let gap, gap >= longGapSeconds { badges.append(.longGap) }
                if endCount > 1 && date == end { badges.append(.endBatch) }
                previous = date
                seen.insert(route.id)
            }
            return TimelineEvent(id: attempt.id, problemID: route.id, timestamp: date,
                                 offsetSec: Int(date.timeIntervalSince(start)), gapSincePreviousSec: gap,
                                 band: band, angle: route.wallAngle, result: attempt.result,
                                 attempts: TryTotal([attempt]), continuation: continuation, isUndone: undone, badges: badges)
        }
    }

    static func pacing(_ active: [SyncAttemptInput], start: Date, end: Date?) -> SessionPacing? {
        guard let end, end > start else { return nil }
        let midpoint = start.addingTimeInterval(end.timeIntervalSince(start) / 2)
        let halves = Dictionary(grouping: active) { (VLoadDateCodec.date($0.recordedAt) ?? start) < midpoint }
        func rate(_ attempts: [SyncAttemptInput]) -> Double? {
            let tries = TryTotal(attempts)
            guard attempts.count >= 3, tries.isExact, tries.knownCount > 0 else { return nil }
            return 10 * Double(attempts.filter { $0.result == .sent }.count) / Double(tries.knownCount)
        }
        guard let first = rate(halves[true] ?? []), let second = rate(halves[false] ?? []) else { return nil }
        return SessionPacing(firstHalfSendsPerTenTries: first, secondHalfSendsPerTenTries: second)
    }
}

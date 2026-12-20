
import Foundation

enum HighlightEngine {
    static func highlights(_ overview: SessionOverview, problems: [AnalyzedProblem]) -> [SessionHighlight] {
        let ordered = problems.sorted { $0.problem.id < $1.problem.id }
        var result: [SessionHighlight] = []
        func add(_ kind: HighlightKind, _ route: AnalyzedProblem?, _ value: Int?, _ priority: Int, _ summary: String) {
            result.append(SessionHighlight(id: kind.rawValue, kind: kind, problemID: route?.problem.id,
                                           gradeCode: route?.problem.gradeCode, value: value, priority: priority, summary: summary))
        }
        if let old = ordered.first(where: { $0.sent && $0.continuation == .previousSession }) {
            add(.continuationSend, old, old.lastAttempt.effectiveAttemptCount, 5, "\(old.problem.gradeLabel) 跨场续磕通关")
        }
        if let highest = overview.highestSentBand,
           let route = ordered.first(where: { $0.sent && $0.band == highest && $0.problem.id != result.first?.problemID }) {
            add(.highestSend, route, nil, 4, "本场最高完攀 \(highest.label)")
        }
        if overview.flashCount >= 2 {
            add(.flashSummary, nil, overview.flashCount, 3, "\(overview.flashCount) 条 Flash")
        }
        // Already ordered by ID. Keep the first route on tied counts.
        var persistent: (AnalyzedProblem, TryTotal)?
        for route in ordered where !route.sent {
            let total = TryTotal(route.attempts)
            if total.knownCount > (persistent?.1.knownCount ?? 0) { persistent = (route, total) }
        }
        if let (route, tries) = persistent, tries.knownCount >= TimelineEngine.persistenceTries {
            let count = tries.isExact ? "\(tries.knownCount)" : "至少 \(tries.knownCount)"
            add(.persistence, route, tries.knownCount, 2, "\(route.problem.gradeLabel) 尝试 \(count) 把，留待下次")
        }
        if result.isEmpty {
            add(.sessionSummary, nil, overview.sentCount, 1,
                "\(overview.distinctProblemCount) 条线路，\(overview.sentCount) 条完攀")
        }
        return Array(result.prefix(3))
    }
}

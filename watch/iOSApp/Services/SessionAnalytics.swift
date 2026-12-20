
import Foundation

struct AnalyzedProblem {
    let problem: SyncProblemInput
    let band: GradeBand?
    let attempts: [SyncAttemptInput]
    let lastAttempt: SyncAttemptInput
    let continuation: ContinuationKind
    let hasEarlierSessionAttempt: Bool

    var sent: Bool { lastAttempt.result == .sent }
    var flash: Bool {
        sent && attempts.count == 1 && !lastAttempt.isContinuation && !hasEarlierSessionAttempt && lastAttempt.effectiveAttemptCount == 1
    }
}

protocol SessionAnalyzing {
    func analyze(_ document: SessionDocument, archivedProblemIDs: Set<String>) throws -> SessionAnalysis
}

struct SessionAnalytics: SessionAnalyzing {
    static let version = 2

    static func ordered(_ attempts: [SyncAttemptInput]) -> [SyncAttemptInput] {
        let dates: [Date] = attempts.map { VLoadDateCodec.date($0.recordedAt) ?? Date.distantPast }
        let indices = attempts.indices.sorted { lhs, rhs in
            if dates[lhs] == dates[rhs] { return lhs < rhs }
            return dates[lhs] < dates[rhs]
        }
        return indices.map { attempts[$0] }
    }

    func analyze(_ document: SessionDocument, archivedProblemIDs: Set<String>) throws -> SessionAnalysis {
        try analyze(document, earlierAttempts: [:], archivedProblemIDs: archivedProblemIDs)
    }

    func analyze(_ document: SessionDocument, earlierAttempts: [String: Date],
                 archivedProblemIDs: Set<String> = []) throws -> SessionAnalysis {
        let payload = document.payload
        let session = payload.session
        let start = try SessionValidator.date(session.startedAt)
        let end = try session.endedAt.map(SessionValidator.date)
        let bands = document.gymSnapshot.sortedGradeBands
        let ordered = Self.ordered(payload.attempts)
        let active = ordered.filter { $0.undoneAt == nil }
        let groups = Dictionary(grouping: active, by: \.problemId)
        let normalizedEarlier = Dictionary(earlierAttempts.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: min)
        let normalizedArchived = Set(archivedProblemIDs.map { $0.lowercased() })
        let problems = payload.problems.compactMap { problem -> AnalyzedProblem? in
            guard let attempts = groups[problem.id], let lastAttempt = attempts.last else { return nil }
            let priorDate = normalizedEarlier[problem.id.lowercased()]
            return AnalyzedProblem(problem: problem, band: bands.first { $0.code == problem.gradeCode },
                                   attempts: attempts, lastAttempt: lastAttempt,
                                   continuation: Self.continuation(lastAttempt, hasEarlierInSession: attempts.count > 1,
                                                                   earlierAttempt: priorDate),
                                   hasEarlierSessionAttempt: priorDate != nil)
        }
        let sent = problems.filter(\.sent)
        let highest = sent.compactMap(\.band).max { $0.sortOrder < $1.sortOrder }
        let tries = TryTotal(active)
        let elapsed = end.map { Int(max(0, $0.timeIntervalSince(start))) }
        let pause = elapsed.flatMap { total in session.durationSec.flatMap { $0 <= total ? total - $0 : nil } }
        let main = session.durationSec.flatMap { total in session.warmupDurationSec.flatMap { $0 <= total ? total - $0 : nil } }
        let overview = SessionOverview(
            elapsedSec: elapsed, activeSec: session.durationSec, pauseSec: pause,
            warmupSec: session.warmupDurationSec, mainTrainingSec: main,
            activeRecordCount: active.count, distinctProblemCount: problems.count,
            sentCount: sent.count, flashCount: sent.filter(\.flash).count,
            continuationSentCount: sent.filter { $0.lastAttempt.isContinuation }.count,
            crossSessionSentCount: sent.filter { $0.continuation == .previousSession }.count,
            unfinishedCount: problems.count - sent.count, totalTries: tries, highestSentBand: highest,
            avgHr: session.avgHr, maxHr: session.maxHr, activeKcal: session.activeKcal, hrZones: session.hrZones, srpe: session.srpe
        )
        let unknown = GradeBand(code: "unknown", colorName: "未知色标", gymGradeLabel: nil, label: "未知色标",
                                colorHex: "#808080", textColorHex: "#FFFFFF", nominalVMin: nil, nominalVMax: nil,
                                sortOrder: Int.max)
        let unknownProblems = problems.filter { $0.band == nil }
        var gradeStats = bands.map { band in bandStats(band, problems.filter { $0.band == band }) }
        if !unknownProblems.isEmpty { gradeStats.append(bandStats(unknown, unknownProblems)) }

        var issues: [DataQualityIssue] = []
        if !tries.isExact { issues.append(.incompleteTryCount) }
        if !unknownProblems.isEmpty { issues.append(.unknownGrade) }
        if active.isEmpty { issues.append(.noActiveRecords) }
        if document.origin == .legacy && problems.contains(where: { $0.problem.wallAngle == .vertical }) {
            issues.append(.legacyDefaultAngle)
        }
        return SessionAnalysis(
            overview: overview, gradeBands: gradeStats,
            timeline: TimelineEngine.events(ordered, problems: payload.problems, analyzed: problems, bands: bands,
                                            start: start, end: end, highest: highest, earlier: normalizedEarlier),
            profile: profile(problems), highlights: HighlightEngine.highlights(overview, problems: problems),
            issues: issues, pacing: TimelineEngine.pacing(active, start: start, end: end),
            pendingProblemIDs: problems.filter { !$0.sent && !normalizedArchived.contains($0.problem.id.lowercased()) }.map { $0.problem.id }
        )
    }

    static func continuation(_ attempt: SyncAttemptInput, hasEarlierInSession: Bool, earlierAttempt: Date?) -> ContinuationKind {
        guard attempt.isContinuation else { return .none }
        if let earlierAttempt, let timestamp = VLoadDateCodec.date(attempt.recordedAt), earlierAttempt < timestamp {
            return .previousSession
        }
        if hasEarlierInSession { return .sameSession }
        return .unknown
    }

    private func bandStats(_ band: GradeBand, _ problems: [AnalyzedProblem]) -> GradeBandStats {
        let sent = problems.filter(\.sent)
        let flash = sent.filter(\.flash).count
        let tries = TryTotal(problems.flatMap(\.attempts))
        let sentTries = TryTotal(sent.flatMap(\.attempts))
        return GradeBandStats(
            band: band, flashCount: flash, otherSentCount: sent.count - flash,
            continuationSentCount: sent.filter { $0.lastAttempt.isContinuation }.count,
            unfinishedCount: problems.count - sent.count, tries: tries,
            averageTriesPerProblem: tries.isExact && !problems.isEmpty ? Double(tries.knownCount) / Double(problems.count) : nil,
            averageTriesPerSend: sentTries.isExact && !sent.isEmpty ? Double(sentTries.knownCount) / Double(sent.count) : nil
        )
    }

    private func profile(_ problems: [AnalyzedProblem]) -> SessionProfile {
        func bucket(_ id: String, _ label: String, _ rows: [AnalyzedProblem]) -> ProfileBucket {
            ProfileBucket(id: id, label: label, attemptedProblems: rows.count,
                          sentProblems: rows.filter(\.sent).count, totalTries: TryTotal(rows.flatMap(\.attempts)))
        }
        let angles = WallAngle.allCases.map { angle in
            bucket(angle.rawValue, angle.chineseLabel, problems.filter { $0.problem.wallAngle == angle })
        }
        let styles = ClimbStyle.allCases.map { style in
            bucket(style.rawValue, Self.styleLabel(style), problems.filter { $0.problem.styles.contains(style) })
        } + [bucket("untagged", "未标注", problems.filter { $0.problem.styles.isEmpty })]
        let techniques = ClimbTechnique.allCases.map { technique in
            bucket(technique.rawValue, Self.techniqueLabel(technique), problems.filter { $0.problem.techniques.contains(technique) })
        } + [bucket("untagged", "未标注", problems.filter { $0.problem.techniques.isEmpty })]
        return SessionProfile(angles: angles, styles: styles, techniques: techniques)
    }

    static func styleLabel(_ style: ClimbStyle) -> String {
        switch style {
        case .coordination: return "协调"
        case .balance: return "平衡"
        case .power: return "力量"
        case .technique: return "技巧"
        case .endurance: return "耐力"
        }
    }

    static func techniqueLabel(_ technique: ClimbTechnique) -> String {
        switch technique {
        case .shoulderBack: return "肩背"
        case .tension: return "张力"
        default: return technique.rawValue.capitalized
        }
    }
}


import Foundation

struct TryTotal: Codable, Equatable {
    var knownCount = 0
    var lowerBoundRecords = 0
    var unknownRecords = 0

    var isExact: Bool { lowerBoundRecords == 0 && unknownRecords == 0 }

    init(_ attempts: [SyncAttemptInput] = []) {
        for attempt in attempts {
            let (sum, overflow) = knownCount.addingReportingOverflow(attempt.effectiveAttemptCount)
            knownCount = overflow ? Int.max : sum
            if overflow { lowerBoundRecords += 1 }
            if attempt.attemptCount == nil {
                if attempt.attemptBucket == .gt7 { lowerBoundRecords += 1 }
                if attempt.attemptBucket == .project { unknownRecords += 1 }
            }
        }
    }
}

struct SessionOverview: Codable, Equatable {
    let elapsedSec: Int?
    let activeSec: Int?
    let pauseSec: Int?
    let warmupSec: Int?
    let mainTrainingSec: Int?
    let activeRecordCount: Int
    let distinctProblemCount: Int
    let sentCount: Int
    let flashCount: Int
    let continuationSentCount: Int
    let crossSessionSentCount: Int
    let unfinishedCount: Int
    let totalTries: TryTotal
    let highestSentBand: GradeBand?
    let avgHr: Double?
    let maxHr: Double?
    let activeKcal: Double?
    let hrZones: [String: Double]?
    let srpe: Int?

    var sendRate: Double? {
        distinctProblemCount == 0 ? nil : Double(sentCount) / Double(distinctProblemCount)
    }
}

struct GradeBandStats: Identifiable {
    let band: GradeBand
    let flashCount: Int
    let otherSentCount: Int
    let continuationSentCount: Int
    let unfinishedCount: Int
    let tries: TryTotal
    let averageTriesPerProblem: Double?
    let averageTriesPerSend: Double?

    var id: String { band.id }
}

struct ProfileBucket: Identifiable {
    let id: String
    let label: String
    let attemptedProblems: Int
    let sentProblems: Int
    let totalTries: TryTotal

    var sendRate: Double? {
        attemptedProblems == 0 ? nil : Double(sentProblems) / Double(attemptedProblems)
    }
}

struct SessionProfile {
    let angles: [ProfileBucket]
    let styles: [ProfileBucket]
    let techniques: [ProfileBucket]
}

enum ContinuationKind: Equatable { case none, sameSession, previousSession, unknown }
enum EventBadge: Equatable { case flash, continuation, previousSessionSend, persistence, highestSend, longGap, endBatch }

struct TimelineEvent: Identifiable {
    let id: String
    let problemID: String
    let timestamp: Date
    let offsetSec: Int
    let gapSincePreviousSec: Int?
    let band: GradeBand?
    let angle: WallAngle
    let result: AttemptResult
    let attempts: TryTotal
    let continuation: ContinuationKind
    let isUndone: Bool
    let badges: [EventBadge]
}

struct SessionPacing {
    let firstHalfSendsPerTenTries: Double
    let secondHalfSendsPerTenTries: Double
}

enum HighlightKind: String, Codable {
    case highestSend, continuationSend, flashSummary, persistence, sessionSummary
}

struct SessionHighlight: Identifiable, Codable, Equatable {
    let id: String
    let kind: HighlightKind
    let problemID: String?
    let gradeCode: String?
    let value: Int?
    let priority: Int
    let summary: String
}

enum DataQualityIssue: Equatable {
    case incompleteTryCount, unknownGrade, legacyDefaultAngle, noActiveRecords
}

struct SessionAnalysis {
    let overview: SessionOverview
    let gradeBands: [GradeBandStats]
    let timeline: [TimelineEvent]
    let profile: SessionProfile
    let highlights: [SessionHighlight]
    let issues: [DataQualityIssue]
    let pacing: SessionPacing?
    let pendingProblemIDs: [String]
}

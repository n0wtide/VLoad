import Foundation

enum WorkoutPhase {
    case idle, starting, running, finishing
}

struct WorkoutSummary: Codable {
    let startedAt: Date
    let endedAt: Date
    var durationSec: Int
    let avgHr: Double?
    let maxHr: Double?
    let activeKcal: Double?

    init(startedAt: Date, endedAt: Date, avgHr: Double? = nil, maxHr: Double? = nil, activeKcal: Double? = nil) {
        self.startedAt = startedAt
        self.endedAt = max(startedAt, endedAt)
        durationSec = Int(self.endedAt.timeIntervalSince(startedAt).rounded())
        self.avgHr = avgHr
        self.maxHr = maxHr
        self.activeKcal = activeKcal
    }
}

struct ProjectCounter: Codable, Equatable {
    let line: RelayLine
    var count = 0
}

extension AttemptBucket {
    static func completed(in tries: Int) -> Self {
        switch tries {
        case ...1: return .flash
        case 2: return .two
        case 3: return .three
        case 4: return .four
        case 5: return .five
        case 6: return .six
        case 7: return .seven
        default: return .gt7
        }
    }

    func title(continuing: Bool) -> String {
        if continuing && self == .flash { return "1把" }
        if continuing && self == .project { return "仍未完攀" }
        if self == .gt7 { return "8把" }
        return chineseLabel
    }
}

struct ActiveClimbDraft: Codable {
    let id: String
    let gym: GymRecord
    let startedAt: Date
    var endedAt: Date?
    var summary: WorkoutSummary?
    var problems: [SyncProblemInput] = []
    var attempts: [SyncAttemptInput] = []

    // Optional additions keep the previous app's active-draft.json decodable.
    var pausedAt: Date?
    private(set) var pausedDuration: TimeInterval?
    var counter: ProjectCounter?
    private(set) var previousRoutes: [String: SyncProblemInput]?
    private(set) var undoSnapshot: SyncProblemInput?

    private var undoneID: String?

    init(id: String, gym: GymRecord, startedAt: Date) {
        self.id = id
        self.gym = gym
        self.startedAt = startedAt
    }

    var attemptCount: Int { attempts.filter { $0.undoneAt == nil }.count }
    var lastActive: SyncAttemptInput? { attempts.last { $0.undoneAt == nil } }
    var canRecord: Bool { endedAt == nil && pausedAt == nil }

    var sends: [String: Int] {
        let ids = Set(attempts.filter { $0.undoneAt == nil && $0.result == .sent }.map(\.problemId))
        var result: [String: Int] = [:]
        for problem in problems where ids.contains(problem.id) {
            result[problem.gradeCode, default: 0] += 1
        }
        return result
    }

    func elapsed(at now: Date) -> TimeInterval {
        max(0, (pausedAt ?? endedAt ?? now).timeIntervalSince(startedAt) - (pausedDuration ?? 0))
    }

    mutating func setPaused(_ paused: Bool, at date: Date) {
        guard endedAt == nil else { return }
        if paused {
            pausedAt = pausedAt ?? max(startedAt, date)
        } else if let pausedAt {
            pausedDuration = (pausedDuration ?? 0) + max(0, date.timeIntervalSince(pausedAt))
            self.pausedAt = nil
        }
    }

    func isCurrent(_ id: String) -> Bool {
        attempts.contains { $0.problemId == id && $0.undoneAt == nil }
    }

    func relay(from prior: [RelayLine]) -> [RelayLine] {
        let touched = Set(attempts.filter { $0.undoneAt == nil }.map(\.problemId))
        let candidates = prior.filter { $0.problem.gymId == gym.id && !touched.contains($0.id) }
        let current = problems.compactMap { route -> RelayLine? in
            guard route.status == .projecting,
                  let attempt = attempts.last(where: { $0.problemId == route.id && $0.undoneAt == nil }) else { return nil }
            return RelayLine(problem: route, lastAttempt: VLoadDateCodec.date(attempt.recordedAt) ?? startedAt)
        }
        return current.sorted(by: RelayLine.newestFirst) + candidates
    }

    func problem(for attemptID: String) -> SyncProblemInput? {
        guard let attempt = attempts.first(where: { $0.id == attemptID && $0.undoneAt == nil }) else { return nil }
        return problems.first { $0.id == attempt.problemId }
    }

    /// One local transaction per selection pair, never one problem per continuation.
    mutating func record(
        band: GradeBand, angle: WallAngle, bucket: AttemptBucket, continuing route: SyncProblemInput? = nil,
        at now: Date = Date()
    ) -> Bool {
        guard canRecord else { return false }
        let time = VLoadDateCodec.isoString(from: now)
        let attemptID = UUID().uuidString.lowercased()
        var problem: SyncProblemInput
        if let route {
            let current = problems.first { $0.id == route.id } ?? route
            guard current.gymId == gym.id, current.status == .projecting else { return false }
            problem = current
            if previousRoutes == nil { previousRoutes = [:] }
            previousRoutes?[attemptID] = current
        } else {
            guard gym.gradeBands.contains(band) else { return false }
            problem = SyncProblemInput(
                id: UUID().uuidString.lowercased(), gymId: gym.id, gradeCode: band.code,
                gradeLabel: band.label, nominalV: band.nominalVMidpoint, wallAngle: angle, firstSeenAt: time
            )
        }
        problem.status = bucket == .project ? .projecting : .sent
        if let index = problems.firstIndex(where: { $0.id == problem.id }) {
            problems[index] = problem
        } else {
            problems.append(problem)
        }
        attempts.append(SyncAttemptInput(
            id: attemptID, problemId: problem.id, attemptBucket: bucket,
            result: bucket == .project ? .unfinished : .sent, isContinuation: route != nil, recordedAt: time
        ))
        undoSnapshot = nil
        counter = nil
        return true
    }

    mutating func correct(_ id: String, band: GradeBand, angle: WallAngle, bucket: AttemptBucket) -> Bool {
        guard canRecord, lastActive?.id == id, let i = attempts.firstIndex(where: { $0.id == id }),
              let p = problems.firstIndex(where: { $0.id == attempts[i].problemId }) else { return false }
        if !attempts[i].isContinuation {
            guard gym.gradeBands.contains(band) else { return false }
            problems[p].wallAngle = angle
            if problems[p].gradeCode != band.code {
                problems[p].gradeCode = band.code
                problems[p].gradeLabel = band.label
                problems[p].nominalV = band.nominalVMidpoint
                problems[p].effectiveV = nil
            }
        }
        attempts[i].attemptBucket = bucket
        attempts[i].result = bucket == .project ? .unfinished : .sent
        problems[p].status = bucket == .project ? .projecting : .sent
        return true
    }

    mutating func toggle<T: Equatable>(
        _ value: T, in field: WritableKeyPath<SyncProblemInput, [T]>, for id: String
    ) -> Bool {
        guard canRecord, let attempt = lastActive, attempt.id == id,
              let p = problems.firstIndex(where: { $0.id == attempt.problemId }) else { return false }
        if let index = problems[p][keyPath: field].firstIndex(of: value) {
            problems[p][keyPath: field].remove(at: index)
        } else {
            guard problems[p][keyPath: field].count < 2 else { return false }
            problems[p][keyPath: field].append(value)
        }
        return true
    }

    mutating func undo() -> Bool {
        guard canRecord, counter == nil, let i = attempts.lastIndex(where: { $0.undoneAt == nil }),
              let p = problems.firstIndex(where: { $0.id == attempts[i].problemId }) else { return false }
        undoneID = attempts[i].id
        undoSnapshot = problems[p]
        attempts[i].undoneAt = VLoadDateCodec.isoString()
        if let previous = previousRoutes?[attempts[i].id] {
            problems[p] = previous
        } else {
            problems[p].status = .archived
        }
        return true
    }

    mutating func restore() -> Bool {
        guard canRecord, let snapshot = undoSnapshot,
              let p = problems.firstIndex(where: { $0.id == snapshot.id }),
              let i = attempts.lastIndex(where: { $0.id == undoneID && $0.undoneAt != nil }) else {
            return false
        }
        problems[p] = snapshot
        attempts[i].undoneAt = nil
        undoSnapshot = nil
        undoneID = nil
        return true
    }
}

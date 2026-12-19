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
    var minHr: Double?
    var totalKcal: Double?
    var temperatureC: Double?
    var humidity: Double?
    var workoutID: UUID?
    var warning: String?

    mutating func includeRestingEnergy(_ basal: Double?) {
        guard totalKcal == nil, let activeKcal, let basal, basal.isFinite, basal > 0 else { return }
        totalKcal = activeKcal + basal
    }

    init(startedAt: Date, endedAt: Date, avgHr: Double? = nil, maxHr: Double? = nil, activeKcal: Double? = nil) {
        self.startedAt = startedAt
        self.endedAt = max(startedAt, endedAt)
        durationSec = Int(self.endedAt.timeIntervalSince(startedAt).rounded())
        self.avgHr = avgHr
        self.maxHr = maxHr
        self.activeKcal = activeKcal
    }
}

enum Effort: Equatable, Codable {
    case skipped
    case rated(Int)

    var score: Int? {
        if case .rated(let value) = self { return value }
        return nil
    }

    var label: String {
        switch self {
        case .skipped: return "已跳过"
        case .rated(1...3): return "轻松"
        case .rated(4...6): return "适中"
        case .rated(7...8): return "困难"
        case .rated: return "竭尽全力"
        }
    }
}

struct ProjectCounter: Codable, Equatable {
    let line: RelayLine
    var count = 0
    var priorCount = 0

    var totalCount: Int { priorCount + count }

    init(line: RelayLine, count: Int = 0, priorCount: Int = 0) {
        self.line = line
        self.count = max(0, count)
        self.priorCount = max(0, priorCount)
    }

    enum CodingKeys: String, CodingKey { case line, count, priorCount }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        line = try c.decode(RelayLine.self, forKey: .line)
        count = max(0, try c.decodeIfPresent(Int.self, forKey: .count) ?? 0)
        priorCount = max(0, try c.decodeIfPresent(Int.self, forKey: .priorCount) ?? 0)
    }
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

struct RestInterval: Codable, Equatable {
    let id: UUID
    var deadline: Date
    var frozen: TimeInterval?

    func remaining(at date: Date) -> TimeInterval {
        max(0, frozen ?? deadline.timeIntervalSince(date))
    }
}

struct SegmentBoundary: Codable, Equatable {
    let date: Date
    let elapsed: TimeInterval
    let duration: TimeInterval
    let number: Int
}

struct ActiveClimbDraft: Codable {
    let id: String
    let gym: GymRecord
    let startedAt: Date
    var endedAt: Date?
    var summary: WorkoutSummary?
    var expectsWorkout: Bool?
    private(set) var effort: Effort?
    private(set) var finalized: Bool?
    var problems: [SyncProblemInput] = []
    var attempts: [SyncAttemptInput] = []

    // Optional additions keep the previous app's active-draft.json decodable.
    var pausedAt: Date?
    private(set) var rest: RestInterval?
    private(set) var segments: [SegmentBoundary]?
    private(set) var pausedDuration: TimeInterval?
    var counter: ProjectCounter?
    var savedCounters: [String: ProjectCounter]?
    private(set) var previousRoutes: [String: SyncProblemInput]?
    private(set) var previousCounters: [String: ProjectCounter]?
    // A manual correction replaces only the newly entered part. Live counter
    // settlement already includes its saved tries, even after reopening it.
    private var manualOffsets: [String: Int]?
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

    mutating func confirm(_ choice: Effort) -> Bool {
        guard endedAt != nil, summary != nil, finalized != true else { return false }
        if let value = choice.score, !(1...10).contains(value) { return false }
        effort = choice
        return true
    }

    mutating func freeze() -> Bool {
        guard endedAt != nil, summary != nil, effort != nil else { return false }
        finalized = true
        return true
    }

    var finalPayload: SyncSessionPayload? {
        guard finalized == true, let summary, let effort else { return nil }
        let session = SyncSessionInput(
            id: id, gymId: gym.id, startedAt: VLoadDateCodec.isoString(from: summary.startedAt),
            endedAt: VLoadDateCodec.isoString(from: summary.endedAt),
            durationSec: summary.durationSec, avgHr: summary.avgHr, maxHr: summary.maxHr,
            activeKcal: summary.activeKcal, srpe: effort.score, source: "watch"
        )
        return SyncSessionPayload(session: session, problems: problems, attempts: attempts)
    }

    func hasSavedCounter(for id: String) -> Bool {
        (savedCounters?[id]?.count ?? 0) > 0
    }

    enum RelaySelection: Equatable {
        case manual(staged: Int)
        case count
    }

    func selection(for line: RelayLine, held: Bool) -> RelaySelection {
        held ? .count : .manual(staged: savedCounters?[line.id]?.count ?? 0)
    }

    var pendingTries: Int {
        var total = savedCounters?.values.reduce(0) { $0 + $1.count } ?? 0
        if let counter, !hasSavedCounter(for: counter.line.id) { total += counter.count }
        return total
    }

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

    mutating func startRest(seconds: Int, at date: Date) -> Bool {
        guard canRecord, (15...1800).contains(seconds), seconds.isMultiple(of: 15) else { return false }
        rest = RestInterval(id: UUID(), deadline: date.addingTimeInterval(Double(seconds)))
        return true
    }

    @discardableResult
    mutating func endRest() -> Bool {
        guard rest != nil else { return false }
        rest = nil
        return true
    }

    mutating func markSegment(at date: Date) -> Bool {
        let total = elapsed(at: date)
        let seconds = total - (segments?.last?.elapsed ?? 0)
        guard canRecord, seconds > 0 else { return false }
        let boundary = SegmentBoundary(date: date, elapsed: total, duration: seconds, number: (segments?.count ?? 0) + 1)
        if segments == nil { segments = [] }
        segments?.append(boundary)
        return true
    }

    mutating func setPaused(_ paused: Bool, at date: Date) {
        guard endedAt == nil else { return }
        if paused {
            if pausedAt == nil, let remaining = rest?.remaining(at: date) {
                rest?.frozen = remaining
            }
            pausedAt = pausedAt ?? max(startedAt, date)
        } else if let pausedAt {
            if let remaining = rest?.frozen {
                rest?.deadline = date.addingTimeInterval(remaining)
                rest?.frozen = nil
            }
            pausedDuration = (pausedDuration ?? 0) + max(0, date.timeIntervalSince(pausedAt))
            self.pausedAt = nil
        }
    }

    func isCurrent(_ id: String) -> Bool {
        attempts.contains { $0.problemId == id && $0.undoneAt == nil }
    }

    func relay(from prior: [RelayLine]) -> [RelayLine] {
        let priorById = Dictionary(prior.map { ($0.id, $0) }, uniquingKeysWith: { a, b in
            RelayLine.newestFirst(a, b) ? a : b
        })
        let touched = Set(attempts.filter { $0.undoneAt == nil }.map(\.problemId))
        let candidates = prior.filter { $0.problem.gymId == gym.id && !touched.contains($0.id) }
        let current = problems.compactMap { route -> RelayLine? in
            guard route.status == .projecting,
                  let attempt = attempts.last(where: { $0.problemId == route.id && $0.undoneAt == nil }) else { return nil }
            let currentTries = attempts
                .filter { $0.problemId == route.id && $0.undoneAt == nil }
                .reduce(0) { $0 + $1.effectiveAttemptCount }
            let priorTries = priorById[route.id]?.priorAttempts ?? 0
            return RelayLine(
                problem: route,
                lastAttempt: VLoadDateCodec.date(attempt.recordedAt) ?? startedAt,
                priorAttempts: priorTries + currentTries
            )
        }
        return current.sorted(by: RelayLine.newestFirst) + candidates
    }

    mutating func startCounter(for line: RelayLine) -> Bool {
        guard canRecord, counter == nil else { return false }
        let saved = savedCounters?[line.id]?.count ?? 0
        counter = ProjectCounter(line: line, count: saved, priorCount: line.priorAttempts)
        return true
    }

    mutating func incrementCounter() -> Bool {
        guard canRecord, var active = counter else { return false }
        active.count += 1
        counter = active
        if savedCounters == nil { savedCounters = [:] }
        savedCounters?[active.line.id] = active
        return true
    }

    mutating func exitCounter() -> Bool {
        guard let active = counter else { return false }
        if active.count > 0 {
            if savedCounters == nil { savedCounters = [:] }
            savedCounters?[active.line.id] = active
        }
        counter = nil
        return true
    }

    /// Persist unsaved project-counter tries as unfinished continuation attempts before ending a workout.
    mutating func flushSavedCounters(at now: Date) {
        if counter != nil { _ = exitCounter() }
        guard let pending = savedCounters, !pending.isEmpty else { return }
        let time = VLoadDateCodec.isoString(from: now)
        for saved in pending.values.sorted(by: { $0.line.id < $1.line.id }) where saved.count > 0 {
            let current = problems.first { $0.id == saved.line.id } ?? saved.line.problem
            guard current.gymId == gym.id, current.status == .projecting else { continue }
            if !problems.contains(where: { $0.id == current.id }) {
                problems.append(current)
            }
            attempts.append(SyncAttemptInput(
                id: UUID().uuidString.lowercased(),
                problemId: current.id,
                attemptBucket: .completed(in: saved.count),
                result: .unfinished,
                isContinuation: true,
                recordedAt: time,
                attemptCount: saved.count
            ))
        }
        savedCounters = nil
    }

    func problem(for attemptID: String) -> SyncProblemInput? {
        guard let attempt = attempts.first(where: { $0.id == attemptID && $0.undoneAt == nil }) else { return nil }
        return problems.first { $0.id == attempt.problemId }
    }

    /// One local transaction per selection pair, never one problem per continuation.
    mutating func record(
        band: GradeBand, angle: WallAngle, bucket: AttemptBucket,
        result: AttemptResult? = nil, attemptCount: Int? = nil,
        continuing route: SyncProblemInput? = nil,
        at now: Date = Date()
    ) -> Bool {
        guard canRecord else { return false }
        let time = VLoadDateCodec.isoString(from: now)
        let attemptID = UUID().uuidString.lowercased()
        let resolvedResult = result ?? (bucket == .project ? .unfinished : .sent)
        let offset = route.flatMap { savedCounters?[$0.id]?.count } ?? 0
        let extra = counter == nil ? offset : 0
        let resolvedCount = (attemptCount ?? bucket.defaultCount).map { $0 + extra }
        guard counter == nil || counter?.line.id == route?.id, extra == 0 || resolvedCount != nil else { return false }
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
        problem.status = resolvedResult == .unfinished ? .projecting : .sent
        if let index = problems.firstIndex(where: { $0.id == problem.id }) {
            problems[index] = problem
        } else {
            problems.append(problem)
        }
        if let saved = savedCounters?.removeValue(forKey: problem.id) {
            if previousCounters == nil { previousCounters = [:] }
            previousCounters?[attemptID] = saved
            if extra > 0 {
                if manualOffsets == nil { manualOffsets = [:] }
                manualOffsets?[attemptID] = extra
            }
        }
        attempts.append(SyncAttemptInput(
            id: attemptID, problemId: problem.id, attemptBucket: resolvedCount.map(AttemptBucket.completed) ?? bucket,
            result: resolvedResult, isContinuation: route != nil, recordedAt: time,
            attemptCount: resolvedCount
        ))
        undoSnapshot = nil
        counter = nil
        return true
    }

    mutating func correct(
        _ id: String, band: GradeBand, angle: WallAngle, bucket: AttemptBucket,
        result: AttemptResult? = nil, attemptCount: Int? = nil
    ) -> Bool {
        guard canRecord, lastActive?.id == id, let i = attempts.firstIndex(where: { $0.id == id }),
              let p = problems.firstIndex(where: { $0.id == attempts[i].problemId }) else { return false }
        let resolvedResult = result ?? (bucket == .project ? .unfinished : .sent)
        let extra = manualOffsets?[id] ?? 0
        let resolvedCount = (attemptCount ?? bucket.defaultCount).map { $0 + extra }
        guard extra == 0 || resolvedCount != nil else { return false }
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
        attempts[i].attemptBucket = resolvedCount.map(AttemptBucket.completed) ?? bucket
        attempts[i].result = resolvedResult
        attempts[i].attemptCount = resolvedCount
        problems[p].status = resolvedResult == .unfinished ? .projecting : .sent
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
        let attemptID = attempts[i].id
        let problemID = problems[p].id
        // A later, still pending counter must not be orphaned by archiving its route.
        guard !hasSavedCounter(for: problemID) else { return false }
        undoneID = attemptID
        undoSnapshot = problems[p]
        attempts[i].undoneAt = VLoadDateCodec.isoString()
        if let previous = previousRoutes?[attemptID] {
            problems[p] = previous
        } else {
            problems[p].status = .archived
        }
        if let saved = previousCounters?[attemptID] {
            if savedCounters == nil { savedCounters = [:] }
            savedCounters?[problemID] = saved
        }
        return true
    }

    mutating func restore() -> Bool {
        guard canRecord, counter == nil, let snapshot = undoSnapshot,
              savedCounters?[snapshot.id] == previousCounters?[undoneID ?? ""],
              let p = problems.firstIndex(where: { $0.id == snapshot.id }),
              let i = attempts.lastIndex(where: { $0.id == undoneID && $0.undoneAt != nil }) else {
            return false
        }
        let attemptID = attempts[i].id
        problems[p] = snapshot
        attempts[i].undoneAt = nil
        if previousCounters?[attemptID] != nil {
            savedCounters?.removeValue(forKey: snapshot.id)
        }
        undoSnapshot = nil
        undoneID = nil
        return true
    }
}

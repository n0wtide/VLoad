
import Foundation

enum PhoneFixtures {
    static let now = VLoadDateCodec.date("2026-12-20T00:00:00.000Z")!
    static let gym = DefaultGyms.all.first { $0.id == "yanlang" }!
    static let otherGym = DefaultGyms.all.first { $0.id != "yanlang" && $0.isWorkoutGym }!

    static func id(_ number: Int) -> String {
        "00000000-0000-4000-8000-\(String(format: "%012d", number))"
    }

    static func directory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("vload-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        return url
    }

    static func url(_ root: URL) -> URL { root.appendingPathComponent("Store/vload.sqlite") }

    static func store(_ root: URL) throws -> PhoneStore {
        try PhoneStore(databaseURL: url(root), clock: { now })
    }

    static func route(_ number: Int, gym: GymRecord = gym, grade: String = "red", angle: WallAngle = .vertical,
                      styles: [ClimbStyle] = [], techniques: [ClimbTechnique] = []) -> SyncProblemInput {
        let band = gym.gradeBands.first { $0.code == grade }
        return SyncProblemInput(id: id(number), gymId: gym.id, gradeCode: grade, gradeLabel: band?.label ?? grade,
                                nominalV: band?.nominalVMidpoint, effectiveV: band?.nominalVMidpoint.map { $0 + 0.25 },
                                wallAngle: angle, styles: styles, techniques: techniques)
    }

    static func attempt(_ number: Int, route: Int, at: String = "2026-12-19T11:00:00.000Z", tries: Int? = 3,
                        result: AttemptResult = .unfinished, continuation: Bool = false,
                        undone: Bool = false, bucket: AttemptBucket? = nil) -> SyncAttemptInput {
        let resolved: AttemptBucket = result == .sent ? .completed(in: tries ?? 1) : .project
        return SyncAttemptInput(id: id(number), problemId: id(route), attemptBucket: bucket ?? resolved, result: result,
                                isContinuation: continuation, recordedAt: at,
                                undoneAt: undone ? VLoadDateCodec.isoString(from: now) : nil, attemptCount: tries)
    }

    static func payload(_ number: Int = 1, route: Int = 100, gym: GymRecord = gym,
                        start: String = "2026-12-19T11:00:00.000Z", attempt supplied: SyncAttemptInput? = nil,
                        rating: Int? = nil, notes: String? = nil) -> SyncSessionPayload {
        let attempt = supplied ?? self.attempt(1_000 + number, route: route, at: start)
        var problem = self.route(route, gym: gym)
        problem.status = attempt.result == .sent && attempt.undoneAt == nil ? .sent : .projecting
        return SyncSessionPayload(session: SyncSessionInput(id: id(number), gymId: gym.id, startedAt: start, srpe: rating, notes: notes),
                                  problems: [problem], attempts: [attempt])
    }

    static func document(_ payload: SyncSessionPayload, gym: GymRecord = gym) -> SessionDocument {
        SessionDocument(payload: payload, gymSnapshot: gym, originalWatchPayload: payload, localRevision: 1,
                        watchVersion: payload.session.syncVersion, createdAt: now, modifiedAt: now, origin: .watch)
    }

    static func fixture() -> (current: SyncSessionPayload, previous: SyncSessionPayload, orangeSendID: String) {
        let problems = [
            route(101, grade: "pink"),
            route(102, grade: "green", angle: .slab),
            route(103, grade: "yellow", styles: [.technique]),
            route(104, grade: "orange", angle: .slightOverhang, techniques: [.tension]),
            route(105, grade: "red", angle: .steepOverhang),
            route(106, grade: "purple", angle: .steepOverhang, styles: [.power], techniques: [.crimp]),
            route(107, grade: "yellow", angle: .slab),
            route(108, grade: "red", styles: [.balance]),
            route(109, grade: "blue", angle: .roof, techniques: [.tension]),
            route(110, grade: "purple", angle: .roof)
        ]
        let orangeSend = attempt(207, route: 104, at: "2026-12-19T11:47:00.000Z", tries: 2, result: .sent, continuation: true)
        let attempts = [
            attempt(201, route: 101, at: "2026-12-19T11:08:00.000Z", tries: 1, result: .sent),
            attempt(202, route: 102, at: "2026-12-19T11:14:00.000Z", tries: 1, result: .sent),
            attempt(203, route: 103, at: "2026-12-19T11:21:00.000Z", tries: 2, result: .sent),
            attempt(204, route: 104, at: "2026-12-19T11:29:00.000Z", tries: 3),
            attempt(205, route: 110, at: "2026-12-19T11:30:00.000Z", tries: 1, result: .sent, undone: true),
            attempt(206, route: 105, at: "2026-12-19T11:40:00.000Z", tries: 1, result: .sent, continuation: true),
            orangeSend,
            attempt(208, route: 106, at: "2026-12-19T12:02:00.000Z", tries: 4),
            attempt(209, route: 107, at: "2026-12-19T12:10:00.000Z", tries: 1, result: .sent),
            attempt(210, route: 108, at: "2026-12-19T12:23:00.000Z", tries: 3, result: .sent),
            attempt(211, route: 109, at: "2026-12-19T12:30:00.000Z", tries: 2),
            attempt(212, route: 106, at: "2026-12-19T12:36:00.000Z", tries: 5, continuation: true)
        ]
        let session = SyncSessionInput(id: id(1), gymId: gym.id, startedAt: "2026-12-19T11:00:00.000Z",
                                       endedAt: "2026-12-19T12:36:00.000Z", durationSec: 5_400,
                                       avgHr: 138, maxHr: 174, activeKcal: 486)
        let prior = attempt(213, route: 105, at: "2026-12-16T11:30:00.000Z", tries: 4)
        let previous = payload(2, route: 105, start: "2026-12-16T11:00:00.000Z", attempt: prior)
        let routes = problems.map { problem -> SyncProblemInput in
            var route = problem
            if attempts.last(where: { $0.problemId == route.id && $0.undoneAt == nil })?.result == .sent { route.status = .sent }
            return route
        }
        return (SyncSessionPayload(session: session, problems: routes, attempts: attempts), previous, orangeSend.id)
    }

    static func fault(_ sql: String, at root: URL) throws {
        let database = try SQLiteDatabase(url: url(root), create: false)
        defer { database.close() }
        try database.executeScript(sql)
    }
}

import Foundation

// Built with the app's production sources on the macOS CI runner.
@main
struct RecordingTests {
    static func main() throws {
        let gym = GymRecord(id: "yanlang", name: "岩浪", gradeBands: GymColorTemplate.yanlang.gradeBands)
        let purple = gym.gradeBands[5]
        let red = gym.gradeBands[4]
        let start = Date(timeIntervalSince1970: 1_790_000_000)
        var first = ActiveClimbDraft(id: "one", gym: gym, startedAt: start)
        let now = start.addingTimeInterval(120)
        first.setPaused(true, at: now)
        precondition(!first.record(band: red, angle: .slab, bucket: .flash))
        precondition(first.elapsed(at: now.addingTimeInterval(40)) == 120)
        first.setPaused(false, at: now.addingTimeInterval(45))
        precondition(first.elapsed(at: now.addingTimeInterval(60)) == 135)

        precondition(first.record(band: purple, angle: .roof, bucket: .flash, at: now.addingTimeInterval(60)))
        let id = first.lastActive!.id
        precondition(first.sends == [purple.code: 1])
        precondition(first.correct(id, band: red, angle: .vertical, bucket: .project))
        precondition(first.sends.isEmpty && first.attemptCount == 1)
        precondition(first.toggle(.power, in: \.styles, for: id))
        precondition(first.toggle(.balance, in: \.styles, for: id))
        precondition(!first.toggle(.technique, in: \.styles, for: id))
        precondition(first.toggle(.balance, in: \.styles, for: id))
        precondition(first.toggle(.crimp, in: \.techniques, for: id))
        precondition(first.toggle(.pinch, in: \.techniques, for: id))
        precondition(!first.toggle(.sloper, in: \.techniques, for: id))
        precondition(first.undo() && first.attemptCount == 0 && first.problems[0].status == .archived)
        precondition(first.restore() && first.problems[0].status == .projecting)
        let original = first.problems[0]
        let queue = first.relay(from: [])
        precondition(queue.count == 1 && queue[0].problem == original)

        var second = ActiveClimbDraft(id: "two", gym: gym, startedAt: start.addingTimeInterval(1000))
        second.counter = ProjectCounter(line: queue[0], count: 8)
        let restored = try JSONDecoder().decode(ActiveClimbDraft.self, from: JSONEncoder().encode(second))
        precondition(restored.counter == second.counter && restored.attemptCount == 0)
        precondition(AttemptBucket.completed(in: 8) == .gt7 && AttemptBucket.completed(in: 24) == .gt7)
        precondition(AttemptBucket.completed(in: 1).title(continuing: true) == "1把")
        let later = start.addingTimeInterval(1100)
        precondition(second.record(band: purple, angle: .roof, bucket: .flash, continuing: original, at: later))
        let continuation = second.lastActive!
        precondition(second.counter == nil && continuation.problemId == original.id && continuation.isContinuation)
        precondition(second.sends == [red.code: 1] && second.relay(from: queue).isEmpty)
        precondition(second.correct(continuation.id, band: purple, angle: .roof, bucket: .five))
        precondition(second.problems[0].wallAngle == .vertical && second.problems[0].gradeCode == red.code)
        precondition(second.toggle(.power, in: \.styles, for: continuation.id))
        precondition(second.undo() && second.relay(from: queue) == queue && second.problems == [original])
        precondition(second.restore() && second.relay(from: queue).isEmpty && second.problems[0].styles.isEmpty)
        precondition(!second.record(band: red, angle: .vertical, bucket: .flash, continuing: original))
        precondition(second.undo())
        precondition(second.record(band: red, angle: .vertical, bucket: .project, continuing: original, at: later))
        precondition(second.problems.count == 1 && second.relay(from: queue).count == 1)
        precondition(second.record(band: red, angle: .vertical, bucket: .two, continuing: original, at: later.addingTimeInterval(60)))
        precondition(second.problems.count == 1 && second.attemptCount == 2)
        precondition(second.undo() && second.undo() && second.restore())
        precondition(second.lastActive?.attemptBucket == .project)
        precondition(second.correct(second.lastActive!.id, band: red, angle: .vertical, bucket: .flash))

        func payload(_ draft: ActiveClimbDraft) -> SyncSessionPayload {
            let session = SyncSessionInput(id: draft.id, gymId: gym.id, startedAt: VLoadDateCodec.isoString(from: draft.startedAt))
            return SyncSessionPayload(session: session, problems: draft.problems, attempts: draft.attempts)
        }
        precondition(RelayLine.merging([], sessions: [payload(first)]).count == 1)
        precondition(RelayLine.merging([], sessions: [payload(second), payload(first)]).isEmpty)
        precondition(RelayLine.merging([], sessions: [payload(first)], settled: [payload(second)]).isEmpty)
        let context = try WatchSyncProtocol.buildPhoneContext(
            projects: queue, gyms: [gym], ackedSessionIds: ["one"], ackedGymIds: []
        )
        let restoredLines = try WatchSyncProtocol.decompressProjects(context[WatchSyncProtocol.contextProblemsKey] as! Data)
        precondition(restoredLines == queue)
        var other = ActiveClimbDraft(id: "three", gym: GymRecord(id: "upper", name: "UPPER", gradeBands: [red]), startedAt: now)
        precondition(other.relay(from: queue).isEmpty)
        precondition(!other.record(band: red, angle: .slab, bucket: .flash, continuing: original))
        let legacy = try JSONSerialization.jsonObject(with: JSONEncoder().encode(first)) as! [String: Any]
        let oldFields = legacy.filter { ["id", "gym", "startedAt", "problems", "attempts"].contains($0.key) }
        let old = try JSONDecoder().decode(ActiveClimbDraft.self, from: JSONSerialization.data(withJSONObject: oldFields))
        precondition(old.lastActive?.id == id && old.canRecord)
        print("Recording checks passed: timing, tags, undo, relays, corrections, old drafts, LZFSE")
    }
}

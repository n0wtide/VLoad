import Foundation

// Built with the app's production sources on the macOS CI runner.
@main
struct RecordingTests {
    static func main() async throws {
        await checkGestures()
        precondition(TrainingClock.text(0) == "00:00.00")
        precondition(TrainingClock.text(9.999) == "00:09.99")
        precondition(TrainingClock.text(2743.281) == "45:43.28")
        precondition(TrainingClock.text(3599.999) == "59:59.99")
        precondition(TrainingClock.text(3600) == "01:00:00")
        precondition(TrainingClock.text(3723.99) == "01:02:03")
        precondition(TrainingClock.text(3723.99, dim: true) == "01:02")
        precondition(TrainingClock.text(2743.281, dim: true) == "00:45")
        precondition(TrainingClock.text(360000) == "100:00:00")
        let gym = GymRecord(id: "yanlang", name: "岩浪", gradeBands: GymColorTemplate.yanlang.gradeBands)
        let purple = gym.gradeBands[5]
        let red = gym.gradeBands[4]
        let start = Date(timeIntervalSince1970: 1_790_000_000)
        precondition(TrainingClock.restTitle(0) == "休息" && TrainingClock.restTitle(120) == "2分钟")
        precondition(TrainingClock.restTitle(15) == "15秒" && TrainingClock.restTitle(1785) == "29分45秒")
        let midnight = Date(timeIntervalSince1970: 0)
        let day = TrainingClock.activityDay(midnight, zone: TimeZone(secondsFromGMT: -3600)!)
        precondition(day.calendar?.identifier == .gregorian && day.era == 1)
        precondition(day.year == 1969 && day.month == 12 && day.day == 31)
        var summary = WorkoutSummary(startedAt: start, endedAt: start.addingTimeInterval(30), activeKcal: 75)
        summary.includeRestingEnergy(nil)
        summary.includeRestingEnergy(0)
        precondition(summary.totalKcal == nil)
        summary.includeRestingEnergy(3.5)
        summary.includeRestingEnergy(1)
        precondition(summary.totalKcal == 78.5)
        var stopwatch = ActiveClimbDraft(id: "clock", gym: gym, startedAt: start)
        var training = stopwatch
        precondition(!training.startRest(seconds: 0, at: start) && training.rest == nil)
        precondition(training.startRest(seconds: 60, at: start))
        let priorRest = training.rest?.id
        precondition(training.startRest(seconds: 120, at: start) && training.rest?.id != priorRest)
        precondition(training.markSegment(at: start.addingTimeInterval(33.25)))
        training.setPaused(true, at: start.addingTimeInterval(35))
        precondition(!training.markSegment(at: start.addingTimeInterval(36)))
        training = try JSONDecoder().decode(ActiveClimbDraft.self, from: JSONEncoder().encode(training))
        precondition(training.rest?.remaining(at: start.addingTimeInterval(65)) == 85)
        training.setPaused(false, at: start.addingTimeInterval(65))
        precondition(training.markSegment(at: start.addingTimeInterval(69.375)))
        precondition(training.segments?.last?.number == 2 && training.segments?.last?.duration == 6.125)
        precondition(training.rest?.remaining(at: start.addingTimeInterval(69)) == 81)
        precondition(training.endRest() && !training.endRest())
        try checkCheckout(training, at: start.addingTimeInterval(80))
        stopwatch.setPaused(true, at: start.addingTimeInterval(3599.875))
        let resume = start.addingTimeInterval(3614.875)
        precondition(TrainingClock.text(stopwatch.elapsed(at: resume)) == "59:59.87")
        stopwatch.setPaused(false, at: resume)
        precondition(TrainingClock.text(stopwatch.elapsed(at: resume.addingTimeInterval(0.125))) == "01:00:00")
        print("Stopwatch checks passed: hundredths, hour rollover, pause, resume, dim")
        var first = ActiveClimbDraft(id: "one", gym: gym, startedAt: start)
        let now = start.addingTimeInterval(120)
        first.setPaused(true, at: now)
        precondition(!first.record(band: red, angle: .slab, bucket: .flash))
        precondition(first.elapsed(at: now.addingTimeInterval(40)) == 120)
        first.setPaused(false, at: now.addingTimeInterval(45))
        precondition(first.elapsed(at: now.addingTimeInterval(60)) == 135)

        precondition(first.record(band: purple, angle: .roof, bucket: .flash, at: now.addingTimeInterval(60)))
        let id = first.lastActive!.id
        precondition(first.sends == [purple.code: 1] && first.lastActive?.attemptCount == 1)
        precondition(first.correct(id, band: red, angle: .vertical, bucket: .three, result: .unfinished, attemptCount: 3))
        precondition(first.sends.isEmpty && first.attemptCount == 1 && first.lastActive?.result == .unfinished && first.lastActive?.attemptCount == 3)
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
        precondition(queue.count == 1 && queue[0].problem == original && queue[0].priorAttempts == 3)

        // Unfinished 6-10 tries store exact attemptCount alongside gt7 bucket, and counter inherits prior tries across exit/re-entry.
        precondition(first.record(band: purple, angle: .slab, bucket: .completed(in: 9), result: .unfinished, attemptCount: 9, at: now.addingTimeInterval(90)))
        let highTries = first.lastActive!
        precondition(highTries.attemptBucket == .gt7 && highTries.result == .unfinished && highTries.attemptCount == 9)
        precondition(first.undo())

        var second = ActiveClimbDraft(id: "two", gym: gym, startedAt: start.addingTimeInterval(1000))
        precondition(second.startCounter(for: queue[0]))
        precondition(second.counter?.priorCount == 3 && second.counter?.totalCount == 3)
        precondition(second.incrementCounter() && second.incrementCounter())
        precondition(second.counter?.totalCount == 5)
        precondition(second.pendingTries == 2)
        precondition(second.exitCounter() && second.counter == nil)
        precondition(second.hasSavedCounter(for: original.id) && second.pendingTries == 2)
        precondition(second.startCounter(for: queue[0]))
        precondition(second.counter?.count == 2 && second.counter?.priorCount == 3 && second.counter?.totalCount == 5)
        let restored = try JSONDecoder().decode(ActiveClimbDraft.self, from: JSONEncoder().encode(second))
        precondition(restored.counter == second.counter && restored.savedCounters == second.savedCounters && restored.attemptCount == 0)
        precondition(AttemptBucket.completed(in: 8) == .gt7 && AttemptBucket.completed(in: 24) == .gt7)
        precondition(AttemptBucket.completed(in: 1).title(continuing: true) == "1把")
        let later = start.addingTimeInterval(1100)
        let history = RelayLine(problem: original, lastAttempt: now, priorAttempts: 6)
        var manual = ActiveClimbDraft(id: "staged", gym: gym, startedAt: start)
        precondition(manual.selection(for: history, held: false) == .manual(staged: 0))
        precondition(manual.record(band: red, angle: .vertical, bucket: .four, result: .unfinished, continuing: original))
        precondition(manual.relay(from: [history])[0].priorAttempts == 10 && manual.lastActive?.attemptCount == 4)
        precondition(manual.undo())
        precondition(manual.startCounter(for: history) && manual.incrementCounter() && manual.incrementCounter())
        precondition(manual.exitCounter())
        precondition(manual.selection(for: history, held: false) == .manual(staged: 2))
        precondition(manual.selection(for: history, held: true) == .count)
        precondition(manual.record(band: purple, angle: .roof, bucket: .four, result: .unfinished, continuing: original))
        let edited = manual.lastActive!.id
        precondition(manual.pendingTries == 0 && manual.lastActive?.attemptBucket == .six)
        precondition(manual.relay(from: [history])[0].priorAttempts == 12 && manual.problems == [original])
        manual = try JSONDecoder().decode(ActiveClimbDraft.self, from: JSONEncoder().encode(manual))
        precondition(manual.correct(edited, band: purple, angle: .roof, bucket: .three, result: .unfinished))
        precondition(manual.relay(from: [history])[0].priorAttempts == 11)
        precondition(manual.correct(edited, band: purple, angle: .roof, bucket: .six))
        precondition(manual.lastActive?.attemptCount == 8 && manual.lastActive?.attemptBucket == .gt7)
        precondition(manual.attemptCount == 1 && manual.problems[0].styles == original.styles)
        precondition(manual.undo() && manual.pendingTries == 2 && manual.relay(from: [history]) == [history])
        precondition(manual.restore() && manual.pendingTries == 0 && manual.relay(from: [history]).isEmpty)
        manual.flushSavedCounters(at: later)
        precondition(manual.attemptCount == 1 && manual.lastActive?.attemptCount == 8)
        precondition(second.record(band: purple, angle: .roof, bucket: .flash, result: .sent, attemptCount: 2, continuing: original, at: later))
        let continuation = second.lastActive!
        precondition(second.counter == nil && second.savedCounters?[original.id] == nil)
        precondition(!second.hasSavedCounter(for: original.id) && second.pendingTries == 0)
        precondition(continuation.problemId == original.id && continuation.isContinuation && continuation.attemptCount == 2)
        precondition(second.sends == [red.code: 1] && second.relay(from: queue).isEmpty)
        precondition(second.correct(continuation.id, band: purple, angle: .roof, bucket: .five))
        precondition(second.problems[0].wallAngle == .vertical && second.problems[0].gradeCode == red.code && second.lastActive?.attemptCount == 5)
        precondition(second.toggle(.power, in: \.styles, for: continuation.id))
        precondition(second.undo() && second.relay(from: queue) == queue && second.problems == [original])
        precondition(second.savedCounters?[original.id]?.count == 2)
        precondition(second.pendingTries == 2)
        precondition(second.restore() && second.relay(from: queue).isEmpty && second.problems[0].styles.isEmpty)
        precondition(second.savedCounters?[original.id] == nil)
        precondition(!second.record(band: red, angle: .vertical, bucket: .flash, continuing: original))
        precondition(second.undo())
        precondition(second.record(band: red, angle: .vertical, bucket: .four, result: .unfinished, attemptCount: 4, continuing: original, at: later))
        precondition(second.problems.count == 1 && second.relay(from: queue).count == 1 && second.relay(from: queue)[0].priorAttempts == 9)
        precondition(second.record(band: red, angle: .vertical, bucket: .two, continuing: original, at: later.addingTimeInterval(60)))
        precondition(second.problems.count == 1 && second.attemptCount == 2)
        precondition(second.undo() && second.undo() && second.restore())
        precondition(second.lastActive?.attemptBucket == .six && second.lastActive?.result == .unfinished && second.lastActive?.attemptCount == 6)
        precondition(second.correct(second.lastActive!.id, band: red, angle: .vertical, bucket: .flash))

        // Flushing unsaved project counter tries on workout end writes an unfinished continuation attempt.
        var flushDraft = ActiveClimbDraft(id: "flush", gym: gym, startedAt: start.addingTimeInterval(2000))
        precondition(flushDraft.startCounter(for: queue[0]) && flushDraft.incrementCounter() && flushDraft.incrementCounter())
        precondition(flushDraft.exitCounter())
        flushDraft.flushSavedCounters(at: start.addingTimeInterval(2100))
        precondition(flushDraft.pendingTries == 0)
        precondition(flushDraft.attemptCount == 1 && flushDraft.lastActive?.result == .unfinished && flushDraft.lastActive?.attemptCount == 2 && flushDraft.savedCounters == nil)

        func payload(_ draft: ActiveClimbDraft) -> SyncSessionPayload {
            let session = SyncSessionInput(id: draft.id, gymId: gym.id, startedAt: VLoadDateCodec.isoString(from: draft.startedAt))
            return SyncSessionPayload(session: session, problems: draft.problems, attempts: draft.attempts)
        }
        let mergedFirst = RelayLine.merging([], sessions: [payload(first)])
        precondition(mergedFirst.count == 1 && mergedFirst[0].priorAttempts == 3)
        // Re-merging the same session must not double-count priorAttempts.
        let mergedIdempotent = RelayLine.merging(mergedFirst, sessions: [payload(first)])
        precondition(mergedIdempotent.count == 1 && mergedIdempotent[0].priorAttempts == 3)
        // Merging a later unfinished session accumulates priorAttempts across sessions.
        let mergedAccum = RelayLine.merging(mergedFirst, sessions: [payload(flushDraft)])
        precondition(mergedAccum.count == 1 && mergedAccum[0].priorAttempts == 5)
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
        // Legacy RelayLine without priorAttempts decodes with priorAttempts == 0.
        let legacyLineDict = (try JSONSerialization.jsonObject(with: JSONEncoder().encode(queue[0])) as! [String: Any])
            .filter { $0.key != "priorAttempts" }
        let decodedLegacyLine = try JSONDecoder().decode(RelayLine.self, from: JSONSerialization.data(withJSONObject: legacyLineDict))
        precondition(decodedLegacyLine.priorAttempts == 0)
        print("Recording checks passed: timing, tags, undo, relays, corrections, unfinished counts, counters, old drafts, LZFSE")
    }

    private static func checkCheckout(_ training: ActiveClimbDraft, at end: Date) throws {
        let disk = SyncDisk(folder: "WatchTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: disk.root) }
        let checkout = WorkoutCheckout(disk: disk)
        let destination = disk.root.appendingPathComponent("pending.json")
        var draft = training
        precondition(!draft.confirm(.rated(5)) && !draft.freeze())
        draft.endedAt = end
        var summary = WorkoutSummary(startedAt: draft.startedAt, endedAt: end)
        summary.workoutID = UUID()
        summary.durationSec = Int(draft.elapsed(at: end))
        draft.summary = summary
        precondition(!draft.freeze() && draft.finalPayload == nil && !draft.confirm(.rated(11)))
        precondition(draft.confirm(.rated(5)) && draft.confirm(.skipped))
        var skipped = draft
        precondition(skipped.freeze() && skipped.finalPayload?.session.srpe == nil)
        let skipURL = disk.root.appendingPathComponent("skip.json")
        let skip = try checkout.enqueue(skipped, gym: nil, at: skipURL)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(skip.payload.session)) as! [String: Any]
        precondition(json["srpe"] == nil && !FileManager.default.fileExists(atPath: checkout.jobURL(draft.id).path))
        precondition(draft.confirm(.rated(8)) && draft.finalPayload == nil)
        draft = try JSONDecoder().decode(ActiveClimbDraft.self, from: JSONEncoder().encode(draft))
        precondition(draft.effort == .rated(8) && draft.freeze() && !draft.confirm(.rated(7)))
        let queued = try checkout.enqueue(draft, gym: nil, at: destination)
        let replay = try checkout.enqueue(skipped, gym: nil, at: destination)
        precondition(queued.id == draft.id && replay.payload.session.srpe == 8 && replay.payload.session.durationSec == 50)
        try disk.remove(at: destination)
        let job = try disk.read(EffortJob.self, at: checkout.jobURL(draft.id))
        let segments = try disk.read([SegmentBoundary].self, at: checkout.segmentsURL(draft.id))
        precondition(job.score == 8 && job.workoutID == summary.workoutID && segments == draft.segments)
        // Two old unsent scores survive a restart and independent phone ACKs.
        let previous = EffortJob(id: "previous", workoutID: UUID(), score: 6)
        try disk.write(previous, at: checkout.jobURL(previous.id))
        let pending = disk.load(EffortJob.self, from: checkout.jobs) { _ in preconditionFailure() }
        precondition(pending.count == 2 && pending.contains(job) && pending.contains(previous))
        precondition(previous.syncID == "climbprobe.effort.previous" && previous.syncID != job.syncID)
        try disk.remove(at: checkout.jobURL(previous.id))
        let remaining = disk.load(EffortJob.self, from: checkout.jobs) { _ in preconditionFailure() }
        precondition(remaining == [job])
        print("Checkout checks passed: skip, confirm, relaunch, freeze, replay, independent HealthKit job and splits")
    }

    @MainActor
    private static func checkGestures() async {
        let hold = RecordingHold()
        precondition(RecordingHold.fraction(elapsed: .milliseconds(500), duration: .milliseconds(500)) == 1)
        // Sample the 500–600 ms window without depending on CI scheduler latency.
        let start = ContinuousClock.now
        hold.track(.zero, delay: .milliseconds(600), at: start) { preconditionFailure("cancelled outline") }
        let sample = start.advanced(by: .milliseconds(525))
        precondition(hold.progress(closingAt: .milliseconds(500), at: sample) == 1 && hold.phase == .waiting)
        precondition(hold.progress(at: sample) < 1)
        hold.reset()
        var fired = 0
        let small = CGSize(width: 4, height: 3)
        let drag = CGSize(width: 30, height: 4)
        hold.track(.zero, delay: .milliseconds(450)) { fired += 1 }
        precondition(hold.release(small) && fired == 0)
        func track(_ delta: CGSize) {
            hold.track(delta, delay: .milliseconds(30)) { fired += 1 }
        }

        track(.zero)
        precondition(hold.release(small)) // immediate tap
        precondition(hold.progress() == 0)
        track(.zero)
        track(small)
        guard let armed = hold.timer else { preconditionFailure("hold did not arm") }
        await armed.value
        precondition(hold.phase == .fired && fired == 1) // still touching
        precondition(hold.progress() == 1)
        track(small)
        precondition(hold.timer == nil)
        precondition(!hold.release(.zero) && fired == 1)

        track(.zero)
        guard let dragged = hold.timer else { preconditionFailure("drag did not arm") }
        track(drag)
        precondition(hold.progress() == 0)
        track(.zero)
        await dragged.value
        precondition(dragged.isCancelled && hold.timer == nil)
        precondition(!hold.release(.zero) && fired == 1)
        track(.zero)
        guard let interrupted = hold.timer else { preconditionFailure("interruption did not arm") }
        hold.reset() // interruption
        await interrupted.value
        precondition(interrupted.isCancelled && fired == 1 && hold.phase == .idle)
        precondition(hold.progress() == 0)
        precondition(!RecordingSwipe.moved(CGSize(width: 11.9, height: 0)))
        precondition(RecordingSwipe.moved(CGSize(width: 12, height: 0)))

        func flips(_ x: Int, _ y: Int, _ projected: Int) -> Bool {
            RecordingSwipe.commits(CGSize(width: x, height: y), predicted: CGSize(width: projected, height: y), width: 162)
        }
        precondition(flips(30, 4, 30) && flips(-18, 3, -80))
        precondition(!flips(28, 26, 85) && !flips(12, 1, 92) && !flips(-18, 1, 80))
        precondition(RecordingSwipe.direction(CGSize(width: 18, height: 17)) == nil)
        precondition(RecordingSwipe.direction(CGSize(width: 2, height: 23)) == .vertical)
        func lands(_ rings: Bool, _ dy: Int, _ predicted: Int) -> Bool {
            RecordingSwipe.landsOnRings(from: rings, delta: CGSize(width: 3, height: dy),
                                        predicted: CGSize(width: 3, height: predicted), height: 197)
        }
        precondition(lands(false, -65, -68) && !lands(true, 65, 68))
        precondition(!lands(false, 80, 100) && lands(true, -80, -100))
        precondition(!lands(false, -40, -43) && lands(true, 40, 43))
        precondition(lands(false, -20, -100) && !lands(true, 20, 100))
        precondition(!lands(false, -70, -10) && lands(true, 70, -10))
        precondition(!lands(false, -10, -105) && lands(true, 10, 105))
        for distance in 0...130 {
            let dy = CGFloat(distance)
            let up = RecordingSwipe.progress(from: false, translation: -dy, height: 197)
            let down = RecordingSwipe.progress(from: true, translation: dy, height: 197)
            precondition(abs(up + down - 1) < 0.000001 && (0...1).contains(up))
            if dy <= 12 { precondition(up == 0) }
            if dy == 13 { precondition(up > 0 && up < 0.02) }
            if dy >= 113 { precondition(up == 1) }
        }
        print("Gesture checks passed: hold before release, no double fire, tap, slide, interrupt, swipe intent")
    }
}

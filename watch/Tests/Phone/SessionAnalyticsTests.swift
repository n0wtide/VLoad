
import Foundation

enum SessionAnalyticsTests {
    static func run() async throws {
        let f = PhoneFixtures.fixture()
        let root = try PhoneFixtures.directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try PhoneFixtures.store(root)
        // Deliver the previous session last to exercise locally reconstructed continuation evidence.
        _ = try await store.ingest(IncomingWatchSession(payload: f.current))
        _ = try await store.ingest(IncomingWatchSession(payload: f.previous))
        let id = f.current.session.id
        let (document, baseline) = try await store.analyzeSession(id)
        let overview = baseline.overview
        check(f.current.attempts.count == 12 && overview.activeRecordCount == 11 && overview.distinctProblemCount == 9 &&
              overview.sentCount == 7 && overview.totalTries.knownCount == 25 && overview.unfinishedCount == 2, "AN-01 §7.9 totals")
        check(overview.flashCount == 3 && overview.continuationSentCount == 2 && overview.crossSessionSentCount == 1 &&
              overview.sendRate == 7.0 / 9.0, "AN-02 same-session and cross-session continuation")
        check(baseline.timeline.first { $0.id == f.orangeSendID }?.continuation == .sameSession, "AN-02 orange D")
        let precision = TryTotal([
            PhoneFixtures.attempt(1, route: 101, tries: nil, result: .sent, bucket: .gt7),
            PhoneFixtures.attempt(2, route: 101, tries: nil, bucket: .project),
            PhoneFixtures.attempt(3, route: 101, tries: nil, result: .sent, bucket: .three),
            PhoneFixtures.attempt(4, route: 101, tries: 9, result: .sent)
        ])
        check(precision.knownCount == 20 && precision.lowerBoundRecords == 1 && precision.unknownRecords == 1 &&
              !precision.isExact, "AN-03 exact, lower-bound and unknown tries")
        check(overview.elapsedSec == 5_760 && overview.activeSec == 5_400 && overview.pauseSec == 360 &&
              overview.warmupSec == nil && overview.mainTrainingSec == nil, "AN-04 independent durations")
        check(baseline.gradeBands.map(\.band) == PhoneFixtures.gym.sortedGradeBands &&
              baseline.gradeBands.last?.tries.knownCount == 0 && overview.highestSentBand?.code == "red", "AN-05 color order")
        check(baseline.gradeBands.first { $0.band.code == "orange" }?.averageTriesPerSend == 5, "AN-05 per-problem mean")
        check(baseline.timeline.compactMap(\.gapSincePreviousSec).max() == 900 &&
              baseline.timeline.filter(\.isUndone).count == 1, "AN-06 §7.9 timeline")
        let empty = EmptyHeartRateProvider()
        check(await empty.series(from: PhoneFixtures.now, to: PhoneFixtures.now) == .noSamples &&
              overview.avgHr == 138 && overview.maxHr == 174 && overview.activeKcal == 486 && overview.hrZones == nil,
              "AN-07 summary without samples")
        check(baseline.profile.angles.first { $0.id == "vertical" }?.attemptedProblems == 3 &&
              baseline.profile.techniques.first { $0.id == "tension" }?.attemptedProblems == 2 &&
              baseline.profile.techniques.last?.attemptedProblems == 6, "AN-08 profile and untagged")
        let multi = PhoneFixtures.route(120, styles: [.power, .balance], techniques: [.pinch, .crimp])
        let multiPayload = SyncSessionPayload(session: f.current.session, problems: [multi],
                                              attempts: [PhoneFixtures.attempt(999, route: 120)])
        let multiAnalysis = try SessionAnalytics().analyze(PhoneFixtures.document(multiPayload), archivedProblemIDs: [])
        check(multiAnalysis.profile.styles.filter { $0.attemptedProblems == 1 }.count == 2, "AN-08 multi-tagged problem")
        let repeated = try await store.analyzeSession(id).1
        check(baseline.highlights == repeated.highlights && baseline.highlights.first?.kind == .continuationSend &&
              baseline.highlights.count <= 3, "AN-09 stable prioritized highlights")
        let pending = try await store.relay()
        check(pending.count == 2 && pending.first { $0.id == PhoneFixtures.id(106) }?.priorAttempts == 9 &&
              pending.first { $0.id == PhoneFixtures.id(109) }?.priorAttempts == 2, "§7.9 purple and blue")

        let undone = try await store.setUndone(sessionID: id, attemptID: f.orangeSendID, undone: true, expectedRevision: document.localRevision)
        let correction = try await store.analyzeSession(id).1.overview
        check(correction.activeRecordCount == 10 && correction.distinctProblemCount == 9 && correction.sentCount == 6 &&
              correction.unfinishedCount == 3 && correction.totalTries.knownCount == 23 && correction.continuationSentCount == 1,
              "§7.9 undo orange D")
        check(try await store.relay().first { $0.id == PhoneFixtures.id(104) }?.priorAttempts == 3, "§7.9 undo restores relay")
        _ = try await store.setUndone(sessionID: id, attemptID: f.orangeSendID, undone: false, expectedRevision: undone.localRevision)
        check(try await store.analyzeSession(id).1.overview == overview, "§7.9 restore matches original")
        check(try await store.relay() == pending, "§7.9 restore relay")
    }
}

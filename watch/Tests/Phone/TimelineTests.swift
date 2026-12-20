
import Foundation

enum TimelineTests {
    static func run() throws {
        let f = PhoneFixtures.fixture()
        let end = f.current.session.endedAt!
        let lateA = PhoneFixtures.attempt(400, route: 104, at: end, tries: 1)
        let lateB = PhoneFixtures.attempt(399, route: 104, at: end, tries: 1)
        let lateUndone = PhoneFixtures.attempt(398, route: 104, at: end, tries: 9, undone: true)
        let unordered = [lateA, f.current.attempts[3], lateUndone, lateB]
        let input = SyncSessionPayload(session: f.current.session, problems: f.current.problems, attempts: unordered)
        let analysis = try SessionAnalytics().analyze(PhoneFixtures.document(input), archivedProblemIDs: [])
        let events = analysis.timeline
        check(events.map(\.id) == [unordered[1].id, lateA.id, lateUndone.id, lateB.id], "AN-06 chronology and ordinal ties")
        check(events[1].badges.contains(.endBatch) && events[1].badges.contains(.longGap) &&
              events[2].gapSincePreviousSec == nil && events[3].gapSincePreviousSec == 0, "AN-06 undo excluded from active gaps")
        check(analysis.pacing == nil, "AN-06 sparse halves do not produce efficiency comparison")
    }
}

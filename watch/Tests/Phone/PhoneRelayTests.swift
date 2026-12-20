
import Foundation

enum PhoneRelayTests {
    static func run() async throws {
        let root = try PhoneFixtures.directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try PhoneFixtures.store(root)
        let old = PhoneFixtures.payload()
        let id = old.problems[0].id
        let nextTime = "2026-12-20T10:00:00.000Z"
        let continuation = PhoneFixtures.attempt(501, route: 100, at: nextTime, tries: 2, continuation: true)
        let next = PhoneFixtures.payload(2, start: nextTime, attempt: continuation)
        let engine = PhoneRelayEngine()
        let documents = [PhoneFixtures.document(next), PhoneFixtures.document(old)]
        check(engine.compute(sessions: documents, seeds: [], archivedProblemIDs: []).first?.priorAttempts == 5, "RL-01 3 + 2")
        let finish = PhoneFixtures.attempt(501, route: 100, at: nextTime, tries: 2, result: .sent, continuation: true)
        let finished = PhoneFixtures.payload(2, start: nextTime, attempt: finish)
        _ = try await store.ingest(IncomingWatchSession(payload: finished))
        _ = try await store.ingest(IncomingWatchSession(payload: old))
        check(try await store.relay().isEmpty, "RL-02 old retry cannot revive sent route")
        let undone = try await store.setUndone(sessionID: finished.session.id, attemptID: finish.id, undone: true, expectedRevision: 1)
        guard let line = try await store.relay().first else { preconditionFailure("RL-03 missing restored line") }
        check(line.priorAttempts == 3 && line.lastAttempt == VLoadDateCodec.date(old.attempts[0].recordedAt), "RL-03 restored historical timestamp")
        try await store.archiveProblem(id: id, expectedLastAttempt: line.lastAttempt)
        let reopened = try PhoneFixtures.store(root)
        _ = try await reopened.ingest(IncomingWatchSession(payload: old))
        check(try await reopened.relay().isEmpty, "RL-04 archived and replayed")
        try await reopened.restoreProblem(id: id)
        check(try await reopened.relay().first == line, "RL-04 restore archive")
        _ = try await reopened.editAttempt(sessionID: old.session.id, attemptID: old.attempts[0].id, expectedRevision: 1,
                                           patch: AttemptPatch(attemptCount: 6))
        check(try await reopened.relay().first?.priorAttempts == 6, "RL-05 recomputed after edit")
        let otherGym = PhoneFixtures.payload(3, gym: PhoneFixtures.otherGym)
        await rejects("RL-06 same route in another gym") { try await reopened.ingest(IncomingWatchSession(payload: otherGym)) }
        let distinct = PhoneFixtures.payload(4, route: 140, gym: PhoneFixtures.otherGym)
        _ = try await reopened.ingest(IncomingWatchSession(payload: distinct))
        let lines = try await reopened.relay()
        check(Set(lines.compactMap { $0.problem.gymId }) == [PhoneFixtures.gym.id, PhoneFixtures.otherGym.id] &&
              lines.count == 2 && undone.localRevision == 2, "RL-06 isolated gyms")
    }
}

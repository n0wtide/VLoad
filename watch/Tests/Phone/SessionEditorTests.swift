
import Foundation

enum SessionEditorTests {
    static func run() async throws {
        let root = try PhoneFixtures.directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try PhoneFixtures.store(root)
        let payload = PhoneFixtures.payload()
        let id = payload.session.id
        let attempt = payload.attempts[0].id
        _ = try await store.ingest(IncomingWatchSession(payload: payload))
        let v2 = try await store.editSession(id: id, expectedRevision: 1, patch: SessionPatch(srpe: .set(10), notes: .set("  notes  ")))
        check(v2.payload.session.srpe == 10 && v2.payload.session.notes == "notes", "ED-01 range and trim")
        await rejects("ED-01 out of range") {
            try await store.editSession(id: id, expectedRevision: v2.localRevision, patch: SessionPatch(srpe: .set(11)))
        }
        let clear = try await store.editSession(id: id, expectedRevision: v2.localRevision, patch: SessionPatch(srpe: .clear, notes: .clear))
        let json = try JSONSerialization.jsonObject(with: PayloadCodec.encode(clear.payload.session)) as? [String: Any]
        let v1JSON = try JSONSerialization.jsonObject(with: PayloadCodec.encode(payload.session)) as? [String: Any]
        check(json?["srpe"] is NSNull && json?["notes"] is NSNull && v1JSON?["srpe"] == nil, "ED-02 explicit null")
        let unchanged = try await store.editSession(id: id, expectedRevision: clear.localRevision, patch: SessionPatch())
        check(unchanged == clear, "ED-02 empty edit preserves version")
        let stale = await rejects("ED-03 stale revision") {
            try await store.editSession(id: id, expectedRevision: 1, patch: SessionPatch(srpe: .set(3)))
        }
        guard case .staleRevision? = stale as? PhoneStoreError else { preconditionFailure("ED-03 stale editor") }

        let correction = try await store.editAttempt(
            sessionID: id, attemptID: attempt, expectedRevision: clear.localRevision,
            patch: AttemptPatch(gradeCode: "orange", attemptCount: 9, result: .sent,
                                styles: [.balance, .balance, .power], techniques: [.crimp, .crimp])
        )
        let changed = correction.payload
        check(changed.attempts[0].attemptBucket == .gt7 && changed.attempts[0].attemptCount == 9 &&
              changed.problems[0].status == .sent, "ED-04 attempt correction")
        check(changed.problems[0].nominalV == 3.5 && changed.problems[0].effectiveV == nil &&
              correction.gymSnapshot == PhoneFixtures.gym, "ED-05 grade and snapshot")
        check(changed.problems[0].styles == [.balance, .power] && changed.problems[0].techniques == [.crimp], "ED-06 deduplicate")
        await rejects("ED-06 maximum tags") {
            try await store.editAttempt(sessionID: id, attemptID: attempt, expectedRevision: correction.localRevision,
                                        patch: AttemptPatch(styles: [.power, .balance, .technique]))
        }

        let undone = try await store.setUndone(sessionID: id, attemptID: attempt, undone: true, expectedRevision: correction.localRevision)
        let reopened = try PhoneFixtures.store(root)
        check(try await reopened.analyzeSession(id).1.overview.activeRecordCount == 0, "ED-07 reopened undo")
        let restored = try await reopened.setUndone(sessionID: id, attemptID: attempt, undone: false, expectedRevision: undone.localRevision)
        check(restored.payload.attempts[0].undoneAt == nil && restored.payload.problems[0].status == .sent, "ED-07 restore")

        let target = PhoneFixtures.otherGym
        let targetBand = target.gradeBands[0].code
        let move = SessionPatch(gym: GymReassignment(targetGymID: target.id, gradeMapping: ["orange": targetBand]))
        let moved = try await reopened.editSession(id: id, expectedRevision: restored.localRevision, patch: move)
        check(moved.payload.session.gymId == target.id && moved.payload.problems[0].gymId == target.id &&
              moved.gymSnapshot == target && moved.originalWatchPayload == payload, "ED-08 safe reassignment")
        let shared = PhoneFixtures.payload(2, gym: target)
        _ = try await reopened.ingest(IncomingWatchSession(payload: shared))
        await rejects("ED-08 cross-session reassignment") {
            try await reopened.editSession(id: id, expectedRevision: moved.localRevision,
                                           patch: SessionPatch(gym: GymReassignment(targetGymID: PhoneFixtures.gym.id,
                                                                                    gradeMapping: [targetBand: "red"])))
        }
        // P1-5: Cross-session shared route cannot change grade/angle in a single session, but can edit attemptCount.
        await rejects("P1-5 shared route grade change") {
            try await reopened.editAttempt(sessionID: id, attemptID: attempt, expectedRevision: moved.localRevision,
                                           patch: AttemptPatch(gradeCode: target.gradeBands[1].code))
        }
        await rejects("P1-5 shared route angle change") {
            try await reopened.editAttempt(sessionID: id, attemptID: attempt, expectedRevision: moved.localRevision,
                                           patch: AttemptPatch(wallAngle: .roof))
        }
        // P2-3: AttemptEditor rejects non-positive attemptCount early.
        await rejects("P2-3 non-positive attemptCount") {
            try SessionEditor.apply(AttemptPatch(attemptCount: 0), to: moved, attemptID: attempt)
        }
    }
}

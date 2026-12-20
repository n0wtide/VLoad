
import Foundation

enum SessionEditor {
    static func apply(_ patch: SessionPatch, to payload: SyncSessionPayload, target: GymRecord?) throws -> SyncSessionPayload {
        let session = payload.session
        let notes = patch.notes.applying(to: session.notes)
        let trimmedNotes = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        let savedNotes: String?
        if case .unchanged = patch.notes {
            savedNotes = session.notes
        } else {
            savedNotes = trimmedNotes.flatMap { $0.isEmpty ? nil : $0 }
        }

        var problems = payload.problems
        if let target, let reassignment = patch.gym {
            problems = try problems.map { problem in
                let code = reassignment.gradeMapping[problem.gradeCode] ?? problem.gradeCode
                let band = try band(code, in: target)
                var corrected = changeBand(problem, to: band)
                if problem.gymId != target.id { corrected.effectiveV = nil }
                return SyncProblemInput(
                    id: corrected.id, gymId: target.id, gradeCode: corrected.gradeCode,
                    gradeLabel: corrected.gradeLabel, nominalV: corrected.nominalV, effectiveV: corrected.effectiveV,
                    wallAngle: corrected.wallAngle, styles: corrected.styles, techniques: corrected.techniques,
                    status: corrected.status, firstSeenAt: corrected.firstSeenAt
                )
            }
        }
        return SyncSessionPayload(
            session: session.replacing(gymID: target?.id ?? session.gymId, srpe: patch.srpe.applying(to: session.srpe),
                                       notes: savedNotes, syncVersion: session.syncVersion),
            problems: problems, attempts: payload.attempts
        )
    }

    static func apply(_ patch: AttemptPatch, to document: SessionDocument, attemptID: String) throws -> SyncSessionPayload {
        let payload = document.payload
        let index = try attemptIndex(attemptID, in: payload)
        var attempts = payload.attempts
        let problemID = attempts[index].problemId
        var problems = payload.problems
        guard let problem = problems.firstIndex(where: { $0.id == problemID }) else {
            throw PhoneStoreError.invalid("Attempt has no problem")
        }
        if let count = patch.attemptCount {
            guard count > 0 else { throw PhoneStoreError.invalid("把数必须大于 0") }
            attempts[index].attemptCount = count
        }
        if let result = patch.result { attempts[index].result = result }
        if patch.result != nil || patch.attemptCount != nil {
            if attempts[index].result == .unfinished {
                // Retain known and lower-bound legacy counts when changing the result.
                if attempts[index].attemptCount != nil || attempts[index].attemptBucket.defaultCount == nil {
                    attempts[index].attemptBucket = .project
                } else if attempts[index].attemptBucket != .gt7 {
                    attempts[index].attemptCount = attempts[index].effectiveAttemptCount
                    attempts[index].attemptBucket = .project
                }
            } else {
                let count = attempts[index].effectiveAttemptCount
                guard count > 0 else { throw PhoneStoreError.invalid("完攀记录需要把数") }
                attempts[index].attemptBucket = .completed(in: count)
            }
        }
        if let grade = patch.gradeCode { problems[problem] = changeBand(problems[problem], to: try band(grade, in: document.gymSnapshot)) }
        if let angle = patch.wallAngle { problems[problem].wallAngle = angle }
        if let styles = patch.styles { problems[problem].styles = unique(styles) }
        if let techniques = patch.techniques { problems[problem].techniques = unique(techniques) }
        guard problems != payload.problems || attempts != payload.attempts else { return payload }
        return rebuilt(payload.session, problems: problems, attempts: attempts, problemID: problemID)
    }

    static func setUndone(_ undone: Bool, at now: Date, in payload: SyncSessionPayload, attemptID: String) throws -> SyncSessionPayload {
        let index = try attemptIndex(attemptID, in: payload)
        var attempts = payload.attempts
        guard (attempts[index].undoneAt != nil) != undone else { return payload }
        attempts[index].undoneAt = undone ? VLoadDateCodec.isoString(from: now) : nil
        return rebuilt(payload.session, problems: payload.problems, attempts: attempts, problemID: attempts[index].problemId)
    }

    private static func attemptIndex(_ id: String, in payload: SyncSessionPayload) throws -> Int {
        guard let index = payload.attempts.firstIndex(where: { $0.id == id }) else {
            throw PhoneStoreError.missing("找不到记录")
        }
        return index
    }

    private static func rebuilt(_ session: SyncSessionInput, problems: [SyncProblemInput],
                                attempts: [SyncAttemptInput], problemID: String) -> SyncSessionPayload {
        let active = SessionAnalytics.ordered(attempts).filter { $0.undoneAt == nil && $0.problemId == problemID }
        let status: ProblemStatus = active.last?.result == .sent ? .sent : .projecting
        let rebuilt = problems.map { problem -> SyncProblemInput in
            guard problem.id == problemID else { return problem }
            var updated = problem
            updated.status = status
            return updated
        }
        return SyncSessionPayload(session: session, problems: rebuilt, attempts: attempts)
    }

    private static func band(_ code: String, in gym: GymRecord) throws -> GradeBand {
        guard let band = gym.gradeBands.first(where: { $0.code == code }) else {
            throw PhoneStoreError.invalid("岩馆色标缺少 \(code)")
        }
        return band
    }

    private static func changeBand(_ problem: SyncProblemInput, to band: GradeBand) -> SyncProblemInput {
        var corrected = problem
        if corrected.gradeCode != band.code || corrected.nominalV != band.nominalVMidpoint {
            corrected.effectiveV = nil
        }
        corrected.gradeCode = band.code
        corrected.gradeLabel = band.label
        corrected.nominalV = band.nominalVMidpoint
        return corrected
    }

    private static func unique<T: Hashable>(_ values: [T]) -> [T] {
        var seen = Set<T>()
        return values.filter { seen.insert($0).inserted }
    }
}


import Foundation

enum SessionValidator {
    static func date(_ timestamp: String) throws -> Date {
        guard let date = VLoadDateCodec.date(timestamp) else {
            throw PhoneStoreError.invalid("Invalid timestamp: \(timestamp)")
        }
        return date
    }

    static func uuid(_ id: String) throws {
        guard UUID(uuidString: id) != nil else { throw PhoneStoreError.invalid("Invalid UUID: \(id)") }
    }

    static func validate(_ gym: GymRecord) throws {
        guard !gym.id.isEmpty, !gym.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !gym.id.contains("/"), gym.id != ".", gym.id != "..", gym.geofenceRadiusM > 0,
              gym.latitude.map({ (-90...90).contains($0) }) ?? true,
              gym.longitude.map({ (-180...180).contains($0) }) ?? true,
              (gym.latitude == nil) == (gym.longitude == nil),
              gym.hardnessOffset.isFinite,
              Set(gym.gradeBands.map(\.code)).count == gym.gradeBands.count,
              gym.gradeBands.allSatisfy({ band in
                  !band.code.isEmpty && [band.nominalVMin, band.nominalVMax].compactMap { $0 }.allSatisfy(\.isFinite)
              }) else {
            throw PhoneStoreError.invalid("Invalid gym: \(gym.id)")
        }
    }

    static func validate(_ payload: SyncSessionPayload) throws {
        let session = payload.session
        let start = try date(session.startedAt)
        let end = try session.endedAt.map(date)
        try uuid(session.id)
        guard !session.gymId.isEmpty, session.syncVersion >= 1,
              end.map({ $0 >= start }) ?? true,
              session.srpe.map({ (1...10).contains($0) }) ?? true,
              [session.durationSec, session.warmupDurationSec].compactMap({ $0 }).allSatisfy({ $0 >= 0 }),
              [session.avgHr, session.maxHr, session.activeKcal].compactMap({ $0 }).allSatisfy(validMeasurement),
              session.hrZones?.values.allSatisfy(validMeasurement) ?? true else {
            throw PhoneStoreError.invalid("Invalid session measurements or version")
        }

        var problemIDs = Set<String>()
        for problem in payload.problems {
            try uuid(problem.id)
            guard problemIDs.insert(problem.id.lowercased()).inserted,
                  problem.gymId == nil || problem.gymId == session.gymId,
                  problem.firstSeenAt.map({ VLoadDateCodec.date($0) != nil }) ?? true,
                  !problem.gradeCode.isEmpty, problem.styles.count <= 2, problem.techniques.count <= 2,
                  Set(problem.styles).count == problem.styles.count,
                  Set(problem.techniques).count == problem.techniques.count,
                  [problem.nominalV, problem.effectiveV].compactMap({ $0 }).allSatisfy(\.isFinite) else {
                throw PhoneStoreError.invalid("Invalid problem: \(problem.id)")
            }
        }

        let exactProblemIDs = Set(payload.problems.map(\.id))
        var attemptIDs = Set<String>()
        for attempt in payload.attempts {
            try uuid(attempt.id)
            _ = try date(attempt.recordedAt)
            if let undoneAt = attempt.undoneAt { _ = try date(undoneAt) }
            guard attemptIDs.insert(attempt.id.lowercased()).inserted,
                  exactProblemIDs.contains(attempt.problemId),
                  attempt.attemptCount.map({ $0 > 0 }) ?? true else {
                throw PhoneStoreError.invalid("Invalid attempt: \(attempt.id)")
            }
        }
    }

    private static func validMeasurement(_ value: Double) -> Bool {
        value.isFinite && value >= 0
    }
}

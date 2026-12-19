import Foundation

struct EffortJob: Codable, Equatable {
    let id: String
    let workoutID: UUID?
    let score: Int

    var syncID: String { "climbprobe.effort.\(id)" }
}

/// Files are atomic individually. A frozen draft is the retry point until all
/// three destinations exist. Phone ACKs only own the immutable session outbox.
struct WorkoutCheckout {
    let disk: SyncDisk

    var jobs: URL { disk.root.appendingPathComponent("effort-jobs", isDirectory: true) }

    func jobURL(_ id: String) -> URL {
        jobs.appendingPathComponent(id).appendingPathExtension("json")
    }

    func segmentsURL(_ id: String) -> URL {
        disk.root.appendingPathComponent("segments").appendingPathComponent(id).appendingPathExtension("json")
    }

    func enqueue(_ draft: ActiveClimbDraft, gym: GymRecord?, at destination: URL) throws -> QueuedWatchSession {
        // The first version placed in the outbox wins even on an upgrade.
        if FileManager.default.fileExists(atPath: destination.path) {
            return try disk.read(QueuedWatchSession.self, at: destination)
        }
        guard let payload = draft.finalPayload else { throw SyncInputError("请先确认耗能或跳过") }
        if let segments = draft.segments, !segments.isEmpty {
            try disk.write(segments, at: segmentsURL(draft.id))
        }
        if let score = payload.session.srpe, draft.expectsWorkout ?? (draft.summary?.workoutID != nil) {
            let job = EffortJob(id: draft.id, workoutID: draft.summary?.workoutID, score: score)
            try disk.write(job, at: jobURL(draft.id))
        }
        let pending = QueuedWatchSession(payload: payload, customGym: gym)
        try disk.write(pending, at: destination)
        return pending
    }
}

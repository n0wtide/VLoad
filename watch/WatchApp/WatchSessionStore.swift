import Foundation
import OSLog
import SwiftUI
import WatchConnectivity

struct ActiveClimbDraft: Codable {
    let id: String
    let gym: GymRecord
    let startedAt: Date
    var endedAt: Date?
    var summary: WorkoutSummary?
    var problems: [SyncProblemInput] = []
    var attempts: [SyncAttemptInput] = []

    var attemptCount: Int { attempts.filter { $0.undoneAt == nil }.count }
}

@MainActor
final class WatchSessionStore: NSObject, ObservableObject {
    @Published private(set) var gyms = DefaultGyms.all
    @Published private(set) var draft: ActiveClimbDraft?
    @Published private(set) var status = "同步已就绪"
    @Published private(set) var pendingSessions: [QueuedWatchSession] = []
    @Published private(set) var pendingGyms: [GymRecord] = []
    @Published private(set) var manualGymID: String?

    private let logger = Logger(subsystem: "com.ming9od.climbprobe.watchkitapp", category: "sync")
    private let disk = SyncDisk(folder: "VLoadWatch")
    private var cacheURL: URL { disk.root.appendingPathComponent("gyms-cache.json") }
    private var draftURL: URL { disk.root.appendingPathComponent("active-draft.json") }
    private var sessionsURL: URL { disk.root.appendingPathComponent("pending-sessions", isDirectory: true) }
    private var gymsURL: URL { disk.root.appendingPathComponent("pending-gyms", isDirectory: true) }

    var pendingCount: Int { pendingSessions.count + pendingGyms.count }
    var workoutGyms: [GymRecord] { gyms.filter(\.isWorkoutGym) }
    var manualGym: GymRecord? { workoutGyms.first { $0.id == manualGymID } }
    var hasManualGymSelectionForNextWorkout: Bool { manualGym != nil }

    override init() {
        super.init()
        do {
            gyms = try disk.read([GymRecord].self, at: cacheURL)
        } catch CocoaError.fileReadNoSuchFile {
        } catch {
            report(error)
        }
        pendingGyms = disk.load(GymRecord.self, from: gymsURL, onError: report)
        pendingSessions = disk.load(QueuedWatchSession.self, from: sessionsURL, onError: report)
        gyms = GymRecord.merging(gyms, with: pendingGyms)

        do {
            draft = try disk.read(ActiveClimbDraft.self, at: draftURL)
        } catch CocoaError.fileReadNoSuchFile {
        } catch {
            report(error)
        }

        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func selectGymForNextWorkout(_ gym: GymRecord?) {
        manualGymID = gym?.id
    }

    func startDraft(gym: GymRecord, at date: Date) -> Bool {
        guard draft == nil else { return false }
        let newDraft = ActiveClimbDraft(id: UUID().uuidString.lowercased(), gym: gym, startedAt: date)
        return saveDraft(newDraft)
    }

    func recordQuickAttempt(band: GradeBand, result: AttemptResult) {
        guard var next = draft, next.endedAt == nil else { return }
        let date = VLoadDateCodec.isoString()
        let problem = SyncProblemInput(
            id: UUID().uuidString.lowercased(), gymId: next.gym.id, gradeCode: band.code,
            gradeLabel: band.label, nominalV: band.nominalVMidpoint, wallAngle: .vertical,
            status: result == .sent ? .sent : .projecting, firstSeenAt: date
        )
        next.problems.append(problem)
        next.attempts.append(SyncAttemptInput(
            id: UUID().uuidString.lowercased(), problemId: problem.id,
            attemptBucket: result == .sent ? .flash : .project, result: result, recordedAt: date
        ))
        _ = saveDraft(next)
    }

    func undoLastAttempt() {
        guard var next = draft, next.endedAt == nil,
              let index = next.attempts.lastIndex(where: { $0.undoneAt == nil }) else { return }
        next.attempts[index].undoneAt = VLoadDateCodec.isoString()
        _ = saveDraft(next)
    }

    func markEnded(at date: Date) -> Date? {
        guard var next = draft else { return nil }
        if let endedAt = next.endedAt { return endedAt }
        let endedAt = max(date, next.startedAt)
        next.endedAt = endedAt
        return saveDraft(next) ? endedAt : nil
    }

    func complete(_ summary: WorkoutSummary) {
        guard var draft, draft.endedAt != nil else { return }
        do {
            // An existing outbox file can be newer than a draft left over after interrupted cleanup.
            if !pendingSessions.contains(where: { $0.id == draft.id }) {
                draft.summary = summary
                self.draft = draft
                do { try disk.write(draft, at: draftURL) } catch { report(error) }
                let payload = SyncSessionPayload(
                    session: SyncSessionInput(
                        id: draft.id, gymId: draft.gym.id,
                        startedAt: VLoadDateCodec.isoString(from: summary.startedAt),
                        endedAt: VLoadDateCodec.isoString(from: summary.endedAt),
                        durationSec: summary.durationSec, avgHr: summary.avgHr, maxHr: summary.maxHr,
                        activeKcal: summary.activeKcal, hrZones: nil, source: "watch"
                    ),
                    problems: draft.problems, attempts: draft.attempts
                )
                let pending = QueuedWatchSession(
                    payload: payload, customGym: pendingGyms.first(where: { $0.id == draft.gym.id })
                )
                try disk.write(pending, at: file(pending.id, in: sessionsURL))
                pendingSessions.append(pending)
            }
            try disk.remove(at: draftURL)
            manualGymID = nil
            self.draft = nil
            status = "场次已保存至手表待同步"
            retryPendingUploads()
        } catch {
            report(error)
        }
    }

    func addNewGym(name: String, template: GymColorTemplate, latitude: Double?, longitude: Double?) throws -> GymRecord {
        let gym = try GymRecord.custom(name: name, template: template, latitude: latitude, longitude: longitude)
        try disk.write(gym, at: file(gym.id, in: gymsURL))
        pendingGyms.append(gym)
        gyms = GymRecord.merging(gyms, with: [gym])
        status = "新馆已保存至手表待同步"
        retryPendingUploads()
        return gym
    }

    func retryPendingUploads() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        let link = WCSession.default
        let wire = WatchSyncProtocol.self
        do {
            for gym in pendingGyms.prefix(wire.maximumACKs) {
                send([
                    wire.messageTypeKey: wire.gymCreateType,
                    wire.gymIdKey: gym.id,
                    wire.gymJsonKey: try wire.encodeJSONString(gym)
                ], idKey: wire.gymIdKey, via: link)
            }
            for pending in pendingSessions.prefix(wire.maximumACKs) {
                var message: [String: Any] = [
                    wire.messageTypeKey: wire.sessionSyncType,
                    wire.sessionIdKey: pending.id,
                    wire.payloadJsonKey: try wire.encodeJSONString(pending.payload)
                ]
                if let gym = pendingGyms.first(where: { $0.id == pending.payload.session.gymId }) ?? pending.customGym {
                    message[wire.customGymJsonKey] = try wire.encodeJSONString(gym)
                }
                send(message, idKey: wire.sessionIdKey, via: link)
            }
        } catch {
            report(error)
        }
    }

    private func send(_ message: [String: Any], idKey: String, via link: WCSession) {
        let queued = link.outstandingUserInfoTransfers.contains { transfer in
            (transfer.userInfo[idKey] as? String) == (message[idKey] as? String)
        }
        if !queued { link.transferUserInfo(message) }
        if link.isReachable { link.sendMessage(message, replyHandler: nil, errorHandler: nil) }
    }

    private func receiveContext(_ context: [String: Any]) {
        let wire = WatchSyncProtocol.self
        let ackedGyms = Set(context[wire.contextAckedGymIdsKey] as? [String] ?? [])
        let ackedSessions = Set(context[wire.contextAckedSessionIdsKey] as? [String] ?? [])
        do {
            let previousGymCount = pendingGyms.count
            let compressed = context[wire.contextGymsLzfseKey] as? Data
            if compressed != nil || pendingGyms.contains(where: { ackedGyms.contains($0.id) }) {
                let incoming = try compressed.map { try wire.decompressGyms($0) } ?? gyms
                let updated = GymRecord.merging(incoming, with: pendingGyms.filter { !ackedGyms.contains($0.id) })
                try disk.write(updated, at: cacheURL)
                gyms = updated
                let cachedIDs = Set(updated.map(\.id))
                for gym in pendingGyms.filter({ ackedGyms.contains($0.id) && cachedIDs.contains($0.id) }) {
                    try disk.remove(at: file(gym.id, in: gymsURL))
                    pendingGyms.removeAll { $0.id == gym.id }
                }
            }

            var acknowledged = 0
            for pending in pendingSessions.filter({ ackedSessions.contains($0.id) }) {
                if draft?.id == pending.id {
                    try disk.remove(at: draftURL)
                    manualGymID = nil
                    draft = nil
                }
                try disk.remove(at: file(pending.id, in: sessionsURL))
                pendingSessions.removeAll { $0.id == pending.id }
                acknowledged += 1
            }
            if acknowledged > 0 { status = "iPhone 已接收 \(acknowledged) 场训练" }
            if acknowledged > 0 || pendingGyms.count < previousGymCount { retryPendingUploads() }
        } catch {
            report(error)
        }
    }

    private func saveDraft(_ next: ActiveClimbDraft) -> Bool {
        do {
            try disk.write(next, at: draftURL)
            draft = next
            return true
        } catch {
            report(error)
            return false
        }
    }

    private func file(_ id: String, in directory: URL) -> URL {
        directory.appendingPathComponent(id).appendingPathExtension("json")
    }

    private func report(_ error: Error) {
        status = "手表同步：\(error.localizedDescription)"
    }
}

extension WatchSessionStore: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            if let error {
                report(error)
            } else if activationState == .activated {
                receiveContext(session.receivedApplicationContext)
                retryPendingUploads()
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in receiveContext(applicationContext) }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            if session.isReachable { retryPendingUploads() }
        }
    }

    nonisolated func session(_ session: WCSession, didFinish userInfoTransfer: WCSessionUserInfoTransfer, error: Error?) {
        guard let error else { return }
        let info = userInfoTransfer.userInfo
        let pendingID = (info[WatchSyncProtocol.sessionIdKey] ?? info[WatchSyncProtocol.gymIdKey]) as? String
        Task { @MainActor in
            logger.error("WatchConnectivity transfer failed: \(error.localizedDescription)")
            if let pendingID,
               pendingSessions.contains(where: { $0.id == pendingID }) || pendingGyms.contains(where: { $0.id == pendingID }) {
                status = "传输失败，已保留待同步记录：\(error.localizedDescription)"
            }
        }
    }
}

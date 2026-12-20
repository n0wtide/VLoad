import Foundation
import OSLog
import SwiftUI
import WatchConnectivity

@MainActor
final class WatchSessionStore: NSObject, ObservableObject {
    @Published private(set) var gyms = DefaultGyms.all
    @Published private(set) var draft: ActiveClimbDraft?
    @Published private(set) var status = "同步已就绪"
    @Published private(set) var pendingSessions: [QueuedWatchSession] = []
    @Published private(set) var pendingGyms: [GymRecord] = []
    @Published private(set) var manualGymID: String?

    @Published private(set) var relay: [RelayLine] = []
    @Published var recordingError: String?
    private struct CompanionCache: Codable {
        let inbox: WatchSnapshotInbox
        let gyms: [GymRecord]
        let relay: [RelayLine]
    }

    private var snapshotInbox = WatchSnapshotInbox()
    private var companionURL: URL { disk.root.appendingPathComponent("phone-snapshot.json") }
    private var relayURL: URL { disk.root.appendingPathComponent("relay.json") }
    private var restAlert: Task<Void, Never>?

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
            let saved = try disk.read(CompanionCache.self, at: companionURL)
            snapshotInbox = saved.inbox
            gyms = saved.gyms
            relay = saved.relay
        } catch CocoaError.fileReadNoSuchFile {
            loadLegacyCatalogues()
        } catch {
            report(error)
            loadLegacyCatalogues()
        }
        pendingGyms = disk.load(GymRecord.self, from: gymsURL, onError: report)
        pendingSessions = disk.load(QueuedWatchSession.self, from: sessionsURL, onError: report)
        gyms = GymRecord.merging(gyms, with: pendingGyms)
        relay = RelayLine.merging(relay, sessions: pendingSessions.map(\.payload))

        do {
            draft = try disk.read(ActiveClimbDraft.self, at: draftURL)
        } catch CocoaError.fileReadNoSuchFile {
        } catch {
            recordingError = "未能读取上次训练，解锁后请重试"
            report(error)
        }

        scheduleRestAlert()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    private func loadLegacyCatalogues() {
        do {
            gyms = try disk.read([GymRecord].self, at: cacheURL)
        } catch CocoaError.fileReadNoSuchFile {
        } catch {
            report(error)
        }
        do {
            relay = try disk.read([RelayLine].self, at: relayURL)
        } catch CocoaError.fileReadNoSuchFile {
        } catch {
            report(error)
        }
    }

    func selectGymForNextWorkout(_ gym: GymRecord?) {
        manualGymID = gym?.id
    }

    func startDraft(gym: GymRecord, at date: Date) -> Bool {
        guard draft == nil else { return false }
        // Protected data can be temporarily unavailable at launch. Never
        // overwrite an unreadable workout with a new session.
        if FileManager.default.fileExists(atPath: draftURL.path) {
            recordingError = "上次训练仍在手表，请解锁后重新打开应用"
            return false
        }
        let newDraft = ActiveClimbDraft(id: UUID().uuidString.lowercased(), gym: gym, startedAt: date)
        return saveDraft(newDraft)
    }

    @discardableResult
    func update(_ change: (inout ActiveClimbDraft) -> Bool) -> Bool {
        guard var next = draft, next.endedAt == nil, change(&next) else { return false }
        return saveDraft(next)
    }

    func markEnded(at date: Date, expectsWorkout: Bool) -> Date? {
        guard var next = draft else { return nil }
        if let endedAt = next.endedAt { return endedAt }
        let endedAt = max(date, next.startedAt)
        next.endRest()
        next.flushSavedCounters(at: endedAt)
        next.endedAt = endedAt
        next.expectsWorkout = expectsWorkout
        return saveDraft(next) ? endedAt : nil
    }

    // Own the deadline independently of SwiftUI page transitions and AOD.
    // Persist consumption before playing so a wake or relaunch cannot repeat it.
    private func scheduleRestAlert() {
        restAlert?.cancel()
        guard let active = draft, active.canRecord, let rest = active.rest else { return }
        restAlert = Task { [weak self] in
            while rest.deadline.timeIntervalSinceNow > 0 {
                do { try await Task.sleep(for: .seconds(max(0, rest.deadline.timeIntervalSinceNow))) }
                catch { return }
            }
            guard !Task.isCancelled, let self, self.draft?.rest == rest, self.draft?.canRecord == true else { return }
            if self.update({ $0.endRest() }), Date().timeIntervalSince(rest.deadline) < 5 {
                feedback(.notification)
            }
        }
    }

    func reconcileRest() {
        guard let interval = draft?.rest, interval.frozen == nil, interval.deadline <= .now else { return }
        scheduleRestAlert()
    }

    private var checkout: WorkoutCheckout { WorkoutCheckout(disk: disk) }
    @Published private(set) var processingEffort = false
    @Published private(set) var effortStatus: String?
    @Published private(set) var hasPendingEffort = false

    func complete(_ summary: WorkoutSummary) {
        guard var next = draft, next.endedAt != nil else { return }
        if next.summary == nil {
            var summary = summary
            summary.durationSec = Int(next.elapsed(at: summary.endedAt).rounded())
            next.summary = summary
            guard saveDraft(next) else {
                // The durable ended draft remains retryable. Keep the HK result
                // in memory so confirming a score can retry the entire write.
                draft = next
                return
            }
        }
        resumeCheckout()
    }

    func includeRestingEnergy(_ energy: Double, for id: String) {
        guard var next = draft, next.id == id, next.finalized != true, next.summary?.totalKcal == nil else { return }
        next.summary?.includeRestingEnergy(energy)
        if next.summary?.totalKcal != nil { _ = saveDraft(next) }
    }

    func confirmEffort(_ value: Effort) -> Bool {
        guard var next = draft, next.confirm(value) else { return false }
        return saveDraft(next)
    }

    func closeSummary() {
        guard var next = draft, next.freeze(), saveDraft(next) else { return }
        resumeCheckout()
    }

    // A leftover draft can coexist with a durable outbox after interrupted cleanup.
    // A draft still being reviewed is never sent, including on launch and activation.
    func resumeCheckout() {
        guard let draft else { return }
        let existing = pendingSessions.contains { $0.id == draft.id }
        guard existing || draft.finalized == true else { return }
        do {
            if !existing {
                let pending = try checkout.enqueue(
                    draft, gym: pendingGyms.first { $0.id == draft.gym.id }, at: file(draft.id, in: sessionsURL)
                )
                pendingSessions.append(pending)
                relay = RelayLine.merging(relay, sessions: [pending.payload])
            }
            try disk.remove(at: draftURL)
            manualGymID = nil
            self.draft = nil
            status = "场次已保存至手表待同步"
            retryPendingUploads()
        } catch {
            recordingError = "场次仍在手表，请重试：\(error.localizedDescription)"
            report(error)
        }
    }

    func retryEfforts(using manager: ClimbWorkoutManager) {
        guard !processingEffort, draft == nil else { return }
        let jobs = disk.load(EffortJob.self, from: checkout.jobs, onError: report).sorted { $0.id < $1.id }
        guard !jobs.isEmpty else { return }
        effortStatus = "正在核对 \(jobs.count) 条耗能…"
        processingEffort = true
        Task {
            defer { processingEffort = false }
            var failed = 0
            var reason = ""
            for job in jobs {
                do {
                    try await manager.deliver(job)
                    do { try disk.remove(at: checkout.jobURL(job.id)) }
                    catch { throw SyncInputError("已关联，清理待办失败") }
                } catch {
                    failed += 1
                    if failed == 1 { reason = error.localizedDescription }
                    logger.error("Effort pending: \(error.localizedDescription)")
                }
            }
            hasPendingEffort = failed > 0
            effortStatus = failed == 0 ? "耗能已关联到健康训练" : "\(failed) 条耗能待关联 · \(reason)"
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
        if context[wire.snapshotIDKey] != nil {
            do { try receiveVersionedContext(context) } catch { report(error) }
            return
        }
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

            // Persist the relay before deleting the last durable copy of an acknowledged session.
            let remaining = pendingSessions.filter { !ackedSessions.contains($0.id) }
            if let data = context[wire.contextProblemsKey] as? Data {
                let snapshot = try wire.decompressProjects(data)
                let confirmed = pendingSessions.filter { ackedSessions.contains($0.id) }
                let next = RelayLine.merging(snapshot, sessions: remaining.map(\.payload), settled: confirmed.map(\.payload))
                try disk.write(next, at: relayURL)
                relay = next
            } else if remaining.count < pendingSessions.count {
                try disk.write(relay, at: relayURL)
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

    private func receiveVersionedContext(_ context: [String: Any]) throws {
        let wire = WatchSyncProtocol.self
        guard let identity = WatchSnapshotIdentity(context: context),
              let updated = (context[wire.contextUpdatedAtKey] as? String).flatMap(VLoadDateCodec.date),
              let requiresFile = context[wire.snapshotTransferRequiredKey] as? Bool else {
            throw SyncInputError("手机快照缺少有效身份")
        }
        let inline: WatchSnapshotFile?
        if requiresFile {
            inline = nil
        } else {
            guard let gyms = context[wire.contextGymsLzfseKey] as? Data,
                  let projects = context[wire.contextProblemsKey] as? Data else {
                throw SyncInputError("手机快照目录不完整")
            }
            inline = WatchSnapshotFile(identity: identity, gymsLzfse: gyms, projectsLzfse: projects)
        }

        var nextInbox = snapshotInbox
        let result = nextInbox.announce(identity, at: updated, inline: inline)
        guard result.accepted else { return }
        let ackedGyms = Set(context[wire.contextAckedGymIdsKey] as? [String] ?? [])
        let ackedSessions = Set(context[wire.contextAckedSessionIdsKey] as? [String] ?? [])
        let remainingGyms = pendingGyms.filter { !ackedGyms.contains($0.id) }
        let remainingSessions = pendingSessions.filter { !ackedSessions.contains($0.id) }
        try cacheSnapshot(result.ready, inbox: nextInbox, pendingGyms: remainingGyms, pendingSessions: remainingSessions)

        let previousGymCount = pendingGyms.count
        let previousSessionCount = pendingSessions.count
        for gym in pendingGyms.filter({ ackedGyms.contains($0.id) }) {
            try disk.remove(at: file(gym.id, in: gymsURL))
            pendingGyms.removeAll { $0.id == gym.id }
        }
        for session in pendingSessions.filter({ ackedSessions.contains($0.id) }) {
            if draft?.id == session.id {
                try disk.remove(at: draftURL)
                manualGymID = nil
                draft = nil
            }
            try disk.remove(at: file(session.id, in: sessionsURL))
            pendingSessions.removeAll { $0.id == session.id }
        }

        if requiresFile && nextInbox.applied != identity {
            status = "等待手机传输完整岩馆与接力目录"
        } else if previousSessionCount != pendingSessions.count {
            status = "iPhone 已接收 \(previousSessionCount - pendingSessions.count) 场训练"
        } else if result.ready != nil {
            status = "已更新手机岩馆与接力目录"
        }
        if previousGymCount != pendingGyms.count || previousSessionCount != pendingSessions.count { retryPendingUploads() }
    }

    private func receiveSnapshotFile(_ url: URL, identity: WatchSnapshotIdentity) throws {
        let snapshot = try PropertyListDecoder().decode(WatchSnapshotFile.self, from: Data(contentsOf: url))
        guard snapshot.identity == identity else { throw SyncInputError("手机快照文件身份不匹配") }
        var nextInbox = snapshotInbox
        let match = nextInbox.receive(snapshot)
        try cacheSnapshot(match, inbox: nextInbox, pendingGyms: pendingGyms, pendingSessions: pendingSessions)
        if match != nil { status = "已更新手机岩馆与接力目录" }
    }

    private func cacheSnapshot(_ file: WatchSnapshotFile?, inbox: WatchSnapshotInbox, pendingGyms: [GymRecord],
                               pendingSessions: [QueuedWatchSession]) throws {
        let catalog = try file?.catalog()
        let nextGyms = catalog.map { GymRecord.merging($0.gyms, with: pendingGyms) } ?? gyms
        let nextRelay = catalog.map { RelayLine.merging($0.projects, sessions: pendingSessions.map(\.payload)) } ?? relay
        // Both catalogues and their version become durable together before outbox cleanup.
        try disk.write(CompanionCache(inbox: inbox, gyms: nextGyms, relay: nextRelay), at: companionURL)
        snapshotInbox = inbox
        gyms = nextGyms
        relay = nextRelay
    }

    private func saveDraft(_ next: ActiveClimbDraft) -> Bool {
        do {
            try disk.write(next, at: draftURL)
            let reschedule = next.rest != draft?.rest
            draft = next
            if reschedule { scheduleRestAlert() }
            return true
        } catch {
            recordingError = "草稿未能保存：\(error.localizedDescription)"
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

    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        guard let metadata = file.metadata, let identity = WatchSnapshotIdentity(context: metadata) else { return }
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent("vload-received-\(UUID().uuidString)")
        do {
            // WatchConnectivity removes its temporary URL as soon as this callback returns.
            try FileManager.default.copyItem(at: file.fileURL, to: destination)
        } catch {
            try? FileManager.default.removeItem(at: destination)
            Task { @MainActor in report(error) }
            return
        }
        Task { @MainActor in
            defer { try? FileManager.default.removeItem(at: destination) }
            do { try receiveSnapshotFile(destination, identity: identity) }
            catch { report(error) }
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

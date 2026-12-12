import Foundation
import SwiftUI
import WatchConnectivity

struct PhoneSessionEntry: Codable, Identifiable {
    enum Status: String, Codable {
        case queued, synced, failed

        var label: String {
            switch self {
            case .queued: return "待同步"
            case .synced: return "已同步"
            case .failed: return "同步失败"
            }
        }
    }

    let payload: SyncSessionPayload
    var status: Status = .queued
    var error: String?

    var id: String { payload.session.id }
    var attemptCount: Int { payload.attempts.filter { $0.undoneAt == nil }.count }
}

private struct PendingGym: Codable, Equatable {
    enum Operation: String, Codable {
        case create, calibrate, createThenCalibrate
    }

    let gym: GymRecord
    let operation: Operation
}

@MainActor
final class iOSSyncCoordinator: NSObject, ObservableObject {
    @Published var serverAddress: String {
        didSet { UserDefaults.standard.set(serverAddress, forKey: Self.addressKey) }
    }
    @Published private(set) var gyms = DefaultGyms.all
    @Published private(set) var sessions: [PhoneSessionEntry] = []
    @Published private(set) var serverStatus = "请输入 Windows 服务地址"
    @Published private(set) var watchStatus = "正在连接手表"
    @Published private(set) var watchPaired = false
    @Published private(set) var watchInstalled = false
    @Published private(set) var watchReachable = false
    @Published private(set) var isSyncing = false

    private static let addressKey = "VLoadServerAddress"
    private let disk = SyncDisk(folder: "VLoadiOS")
    private var projectURL: URL { disk.root.appendingPathComponent("projects.json") }
    private var remoteProjects: [RelayLine] = []
    private var settledSessions: [SyncSessionPayload] {
        sessions.compactMap { $0.status == .synced ? $0.payload : nil }
    }
    private var cacheURL: URL { disk.root.appendingPathComponent("gyms-cache.json") }
    private var customCatalogURL: URL { disk.root.appendingPathComponent("custom-gyms-catalog.json") }
    private var gymsURL: URL { disk.root.appendingPathComponent("pending-gyms", isDirectory: true) }
    private var sessionsURL: URL { disk.root.appendingPathComponent("session-queue", isDirectory: true) }
    private var catalog = DefaultGyms.all
    private var customGymsCatalog: [GymRecord] = []
    private var recentSessionACKs: [String] = []
    private var recentGymACKs: [String] = []
    private var pendingGyms: [String: PendingGym] = [:]
    private var isForeground = false
    private var foregroundRetry: Task<Void, Never>?

    override init() {
        serverAddress = UserDefaults.standard.string(forKey: Self.addressKey) ?? ""
        super.init()
        do {
            catalog = try disk.read([GymRecord].self, at: cacheURL)
        } catch CocoaError.fileReadNoSuchFile {
        } catch {
            watchStatus = error.localizedDescription
        }
        do {
            customGymsCatalog = try disk.read([GymRecord].self, at: customCatalogURL)
        } catch CocoaError.fileReadNoSuchFile {
            customGymsCatalog = catalog.filter { $0.id.hasPrefix("custom-") }
        } catch {
            reportDiskError(error)
            customGymsCatalog = catalog.filter { $0.id.hasPrefix("custom-") }
        }
        for pending in disk.load(PendingGym.self, from: gymsURL, onError: reportDiskError) {
            pendingGyms[pending.gym.id] = pending
        }
        sessions = disk.load(PhoneSessionEntry.self, from: sessionsURL, onError: reportDiskError)
        sortSessions()
        do {
            remoteProjects = try disk.read([RelayLine].self, at: projectURL)
        } catch CocoaError.fileReadNoSuchFile {
            remoteProjects = RelayLine.merging([], sessions: settledSessions)
        } catch {
            reportDiskError(error)
        }
        refreshGyms()

        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        } else {
            watchStatus = "此设备不支持 WatchConnectivity"
        }
    }

    func setForeground(_ active: Bool) {
        guard isForeground != active else { return }
        isForeground = active
        foregroundRetry?.cancel()
        foregroundRetry = nil
        guard active else { return }
        refreshWatchState()
        sendWatchContext()
        foregroundRetry = Task { [weak self] in
            while !Task.isCancelled {
                await self?.syncAutomatically()
                do { try await Task.sleep(for: .seconds(20)) } catch { return }
            }
        }
    }

    func testConnection() async {
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        do {
            try await ServerSyncClient(address: serverAddress).checkHealth()
            serverStatus = "Windows 服务连接正常"
        } catch {
            serverStatus = error.localizedDescription
        }
    }

    func pullGymsFromServer() async {
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        do {
            let client = try ServerSyncClient(address: serverAddress)
            let remote = try await client.fetchGyms()
            try saveCatalog(remote)
            defer { sendWatchContext() }
            do {
                try saveProjects(await client.fetchProjects())
                serverStatus = "已拉取 \(remote.count) 家岩馆、\(remoteProjects.count) 条待续线路"
            } catch {
                serverStatus = "岩馆已更新，保留原续磕队列：\(error.localizedDescription)"
            }
        } catch {
            serverStatus = error.localizedDescription
        }
    }

    func addNewGym(name: String, template: GymColorTemplate, latitude: Double?, longitude: Double?) throws -> GymRecord {
        let gym = try GymRecord.custom(name: name, template: template, latitude: latitude, longitude: longitude)
        try savePendingGym(PendingGym(gym: gym, operation: .create))
        sendWatchContext()
        scheduleAutoSync()
        return gym
    }

    func calibrateGymLocation(gymID: String, latitude: Double, longitude: Double) throws {
        guard let gym = gyms.first(where: { $0.id == gymID }) else {
            throw SyncInputError("找不到该岩馆")
        }
        let calibrated = GymRecord(
            id: gym.id, name: gym.name, brand: gym.brand, branchName: gym.branchName,
            latitude: latitude, longitude: longitude, geofenceRadiusM: gym.geofenceRadiusM,
            gradeBands: gym.gradeBands, hardnessOffset: gym.hardnessOffset, notes: gym.notes,
            createdAt: gym.createdAt, updatedAt: gym.updatedAt
        )
        let operation = pendingGyms[gymID]?.operation
        let shouldCreate = operation == .create || operation == .createThenCalibrate
        try savePendingGym(PendingGym(gym: calibrated, operation: shouldCreate ? .createThenCalibrate : .calibrate))
        serverStatus = "已保存校准坐标，等待同步到服务器"
        sendWatchContext()
        scheduleAutoSync()
    }

    func syncAllPending() async {
        await sync(onlySession: nil)
    }

    func resyncSession(id: String) async {
        await sync(onlySession: id)
    }

    private func sync(onlySession id: String?) async {
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }

        let client: ServerSyncClient
        do {
            client = try ServerSyncClient(address: serverAddress)
        } catch {
            serverStatus = error.localizedDescription
            return
        }

        var firstError: String?
        var gymErrors: [String: String] = [:]
        for pending in pendingGyms.values.sorted(by: { $0.gym.id < $1.gym.id }) {
            guard !Task.isCancelled else { return }
            let gym = pending.gym
            do {
                if pending.operation != .calibrate { try await client.createGym(gym.createRequest) }
                let confirmed: GymRecord
                if pending.operation != .create {
                    confirmed = try await uploadCalibration(gym, via: client)
                } else {
                    confirmed = gym
                }

                // A calibration can be queued while an earlier request is suspended.
                guard pendingGyms[gym.id] == pending else { continue }
                try saveCatalog(GymRecord.merging(catalog, with: [confirmed]))
                try disk.remove(at: file(gym.id, in: gymsURL))
                pendingGyms.removeValue(forKey: gym.id)
                refreshGyms()
                sendWatchContext()
            } catch {
                guard !Task.isCancelled else { return }
                gymErrors[gym.id] = error.localizedDescription
                firstError = firstError ?? error.localizedDescription
            }
        }

        let targets = sessions.filter { entry in
            if let id { return entry.id == id }
            return entry.status != .synced
        }
        var synced = 0
        // Replay offline workouts in order so the last continuation wins.
        for var entry in targets.reversed() {
            guard !Task.isCancelled else { return }
            do {
                let gymID = entry.payload.session.gymId
                if let reason = gymErrors[gymID] {
                    throw SyncInputError("岩馆尚未同步：\(reason)")
                }
                if pendingGyms[gymID] != nil { continue }
                try await uploadSession(entry.payload, via: client)
                if entry.status != .synced {
                    try saveProjects(RelayLine.merging(remoteProjects, sessions: [entry.payload], settled: settledSessions))
                }
                entry.status = .synced
                entry.error = nil
                try saveSession(entry)
                synced += 1
            } catch {
                guard !Task.isCancelled else { return }
                firstError = firstError ?? error.localizedDescription
                if entry.status != .synced { entry.status = .failed }
                entry.error = error.localizedDescription
                do { try saveSession(entry) } catch { reportDiskError(error) }
            }
        }
        if synced > 0 { sendWatchContext() }
        serverStatus = firstError ?? (synced > 0 ? "已同步 \(synced) 场训练" : "同步队列已检查")
    }

    private func uploadCalibration(_ gym: GymRecord, via client: ServerSyncClient) async throws -> GymRecord {
        let changes = GymUpdateRequest(latitude: gym.latitude, longitude: gym.longitude)
        do {
            return try await client.updateGym(id: gym.id, changes: changes)
        } catch let error as ServerHTTPError where error.status == 404 {
            // The pending record retains the full local gym definition across a server restore.
            try await client.createGym(gym.createRequest)
            return try await client.updateGym(id: gym.id, changes: changes)
        }
    }

    private func uploadSession(_ payload: SyncSessionPayload, via client: ServerSyncClient) async throws {
        let gymID = payload.session.gymId
        do {
            try await client.syncSession(payload)
        } catch let error as ServerHTTPError where error.isMissingGym(gymID) {
            let gym = gyms.first { $0.id == gymID } ?? DefaultGyms.all.first { $0.id == gymID }
            guard let gym else { throw error }
            try await client.createGym(gym.createRequest)
            try await client.syncSession(payload)
        }
    }

    private func syncAutomatically() async {
        guard isForeground, !serverAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !pendingGyms.isEmpty || sessions.contains(where: { $0.status != .synced }) else { return }
        await syncAllPending()
    }

    private func scheduleAutoSync() {
        Task { await syncAutomatically() }
    }

    private func receive(_ message: [String: Any]) {
        let wire = WatchSyncProtocol.self
        do {
            switch message[wire.messageTypeKey] as? String {
            case wire.sessionSyncType:
                guard let id = message[wire.sessionIdKey] as? String,
                      UUID(uuidString: id)?.uuidString.lowercased() == id,
                      let json = message[wire.payloadJsonKey] as? String else {
                    throw SyncInputError("手表场次缺少有效 UUID 或载荷")
                }
                let payload = try wire.decodeJSONString(SyncSessionPayload.self, from: json)
                guard payload.session.id == id else { throw SyncInputError("手表场次 UUID 不一致") }
                if let customGym = message[wire.customGymJsonKey] as? String {
                    try receiveGym(customGym, expectedID: payload.session.gymId)
                    recentGymACKs = prioritizing(payload.session.gymId, in: recentGymACKs)
                }
                if !sessions.contains(where: { $0.id == id }) {
                    try saveSession(PhoneSessionEntry(payload: payload))
                }
                recentSessionACKs = prioritizing(id, in: recentSessionACKs)
                watchStatus = "已接收手表场次"
            case wire.gymCreateType:
                guard let id = message[wire.gymIdKey] as? String,
                      let json = message[wire.gymJsonKey] as? String else {
                    throw SyncInputError("手表新馆缺少标识或载荷")
                }
                try receiveGym(json, expectedID: id)
                recentGymACKs = prioritizing(id, in: recentGymACKs)
                watchStatus = "已接收手表新馆"
            default:
                return
            }
            sendWatchContext()
            scheduleAutoSync()
        } catch {
            watchStatus = "接收手表数据失败：\(error.localizedDescription)"
        }
    }

    private func receiveGym(_ json: String, expectedID: String) throws {
        let gym = try WatchSyncProtocol.decodeJSONString(GymRecord.self, from: json)
        guard gym.id == expectedID, gym.id.range(of: "^custom-[0-9a-f]{12}$", options: .regularExpression) != nil else {
            throw SyncInputError("手表新馆标识无效")
        }
        if !gyms.contains(where: { $0.id == gym.id }) {
            try savePendingGym(PendingGym(gym: gym, operation: .create))
        }
    }

    private func saveProjects(_ next: [RelayLine]) throws {
        try disk.write(next, at: projectURL)
        remoteProjects = next
    }

    private func sendWatchContext() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, watchPaired, watchInstalled else { return }
        do {
            let recentGymACKs = self.recentGymACKs
            let recentSessionACKs = self.recentSessionACKs
            let customIDs = gyms.lazy.map(\.id).filter { $0.hasPrefix("custom-") && !recentGymACKs.contains($0) }
            let sessionIDs = sessions.lazy.map(\.id).filter { !recentSessionACKs.contains($0) }
            let limit = WatchSyncProtocol.maximumACKs
            let pending = sessions.filter { $0.status != .synced }.map(\.payload)
            let context = try WatchSyncProtocol.buildPhoneContext(
                projects: RelayLine.merging(remoteProjects, sessions: pending, settled: settledSessions),
                gyms: gyms,
                ackedSessionIds: recentSessionACKs + Array(sessionIDs.prefix(limit - recentSessionACKs.count)),
                ackedGymIds: recentGymACKs + Array(customIDs.prefix(limit - recentGymACKs.count))
            )
            try WCSession.default.updateApplicationContext(context)
            if context[WatchSyncProtocol.contextGymsLzfseKey] == nil {
                watchStatus = "确认已推送，岩馆目录超过手表上下文容量"
            } else if context[WatchSyncProtocol.contextProblemsKey] == nil {
                watchStatus = "确认已推送，续磕队列超过手表上下文容量"
            }
        } catch {
            watchStatus = "推送手表失败：\(error.localizedDescription)"
        }
    }

    private func prioritizing(_ id: String, in recent: [String]) -> [String] {
        Array(([id] + recent.filter { $0 != id }).prefix(WatchSyncProtocol.maximumACKs))
    }

    private func refreshWatchState() {
        guard WCSession.isSupported() else { return }
        let link = WCSession.default
        watchPaired = link.isPaired
        watchInstalled = link.isWatchAppInstalled
        watchReachable = link.isReachable
    }

    private func saveCatalog(_ next: [GymRecord]) throws {
        let custom = GymRecord.merging(customGymsCatalog, with: next.filter { $0.id.hasPrefix("custom-") })
        if custom != customGymsCatalog || (!custom.isEmpty && !FileManager.default.fileExists(atPath: customCatalogURL.path)) {
            try disk.write(custom, at: customCatalogURL)
            customGymsCatalog = custom
        }
        try disk.write(next, at: cacheURL)
        catalog = next
        refreshGyms()
    }

    private func refreshGyms() {
        let known = GymRecord.merging(customGymsCatalog, with: catalog)
        gyms = GymRecord.merging(known, with: pendingGyms.values.map(\.gym))
    }

    private func savePendingGym(_ pending: PendingGym) throws {
        try disk.write(pending, at: file(pending.gym.id, in: gymsURL))
        pendingGyms[pending.gym.id] = pending
        refreshGyms()
    }

    private func saveSession(_ entry: PhoneSessionEntry) throws {
        try disk.write(entry, at: file(entry.id, in: sessionsURL))
        if let index = sessions.firstIndex(where: { $0.id == entry.id }) {
            sessions[index] = entry
        } else {
            sessions.append(entry)
            sortSessions()
        }
    }

    private func sortSessions() {
        sessions.sort { $0.payload.session.startedAt > $1.payload.session.startedAt }
    }

    private func file(_ id: String, in directory: URL) -> URL {
        directory.appendingPathComponent(id).appendingPathExtension("json")
    }

    private func reportDiskError(_ error: Error) {
        watchStatus = "iPhone 本地队列：\(error.localizedDescription)"
    }
}

extension iOSSyncCoordinator: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            refreshWatchState()
            if let error {
                watchStatus = error.localizedDescription
            } else if activationState == .activated {
                watchStatus = "手表连接已启用"
                sendWatchContext()
            }
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {
        Task { @MainActor in refreshWatchState() }
    }

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in
            refreshWatchState()
            sendWatchContext()
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            refreshWatchState()
            if watchReachable { sendWatchContext() }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        Task { @MainActor in receive(userInfo) }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        Task { @MainActor in receive(message) }
    }
}


import Foundation

enum PhoneWatchMessage {
    case session(IncomingWatchSession)
    case gym(GymRecord)

    init?(_ message: [String: Any]) throws {
        let wire = WatchSyncProtocol.self
        switch message[wire.messageTypeKey] as? String {
        case wire.sessionSyncType:
            guard let id = message[wire.sessionIdKey] as? String, let json = message[wire.payloadJsonKey] as? String else {
                throw PhoneStoreError.invalid("手表场次缺少标识或正文")
            }
            let bytes = Data(json.utf8)
            let payload = try PayloadCodec.decode(SyncSessionPayload.self, from: bytes)
            guard payload.session.id == id else { throw PhoneStoreError.invalid("手表场次 UUID 不一致") }
            let gym = try (message[wire.customGymJsonKey] as? String).map {
                try Self.decodeGym($0, id: payload.session.gymId)
            }
            self = .session(IncomingWatchSession(payload: payload, customGym: gym, originalBytes: bytes))
        case wire.gymCreateType:
            guard let id = message[wire.gymIdKey] as? String, let json = message[wire.gymJsonKey] as? String else {
                throw PhoneStoreError.invalid("手表新馆缺少标识或正文")
            }
            self = .gym(try Self.decodeGym(json, id: id))
        default:
            return nil
        }
    }

    func ingest(in store: any WatchIngesting) async throws -> IngestResult {
        switch self {
        case .session(let incoming): return try await store.ingest(incoming)
        case .gym(let gym): return try await store.ingestGym(gym)
        }
    }

    private static func decodeGym(_ json: String, id: String) throws -> GymRecord {
        let gym = try WatchSyncProtocol.decodeJSONString(GymRecord.self, from: json)
        guard gym.id == id, id.range(of: "^custom-[0-9a-f]{12}$", options: .regularExpression) != nil else {
            throw PhoneStoreError.invalid("手表新馆标识无效")
        }
        return gym
    }
}

#if os(iOS)
import Combine
import WatchConnectivity

@MainActor
final class WatchRelayBridge: NSObject, ObservableObject, WatchRelayBridging {
    @Published private(set) var paired = false
    @Published private(set) var installed = false
    @Published private(set) var reachable = false
    @Published private(set) var status = "等待手表连接"

    private let store: PhoneStore
    private var publication: Task<Void, Never>?
    private var publicationRequested = false

    private let installation: UUID
    private var latestIdentity: WatchSnapshotIdentity?
    private var transferred: WatchSnapshotIdentity?
    private var retryAfterTransferError: Task<Void, Never>?
    private let outgoingURL = SyncDisk(folder: "VLoadiOS").root.appendingPathComponent("WatchTransfers", isDirectory: true)

    init(store: PhoneStore) {
        self.store = store
        let key = "VLoadPhoneWatchSnapshotInstallation"
        if let existing = UserDefaults.standard.string(forKey: key).flatMap(UUID.init(uuidString:)) {
            installation = existing
        } else {
            let identity = UUID()
            UserDefaults.standard.set(identity.uuidString, forKey: key)
            installation = identity
        }
        super.init()
    }

    func start() {
        guard WCSession.isSupported() else { status = "此设备不支持手表连接"; return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func refreshConnectionState() {
        guard WCSession.isSupported() else { return }
        let link = WCSession.default
        paired = link.isPaired
        installed = link.isWatchAppInstalled
        reachable = link.isReachable
    }

    func retryPendingPublication() {
        publicationRequested = true
        guard publication == nil else { return }
        publication = Task { [weak self] in
            guard let self else { return }
            defer { self.publication = nil }
            while self.publicationRequested {
                self.publicationRequested = false
                do { try self.publish(await self.store.watchSnapshot()) }
                catch { self.status = "推送手表失败：\(error.localizedDescription)" }
            }
        }
    }

    func publish(_ snapshot: PhoneWatchSnapshot) throws {
        guard WCSession.isSupported() else { return }
        let link = WCSession.default
        guard link.activationState == .activated, link.isPaired, link.isWatchAppInstalled else { return }
        let wire = WatchSyncProtocol.self
        let identity = WatchSnapshotIdentity(installation: installation, revision: snapshot.revision)
        latestIdentity = identity
        let publication = try wire.snapshotPublication(identity: identity, projects: snapshot.projects, gyms: snapshot.gyms,
                                                       ackedSessionIDs: snapshot.acknowledgedSessionIDs,
                                                       ackedGymIDs: snapshot.acknowledgedGymIDs)
        try link.updateApplicationContext(publication.context)
        var matchingTransfer = false
        for transfer in link.outstandingFileTransfers {
            guard let metadata = transfer.file.metadata, let queued = WatchSnapshotIdentity(context: metadata) else { continue }
            if queued == identity { matchingTransfer = true }
            else { transfer.cancel() }
        }
        guard let file = publication.file, !matchingTransfer, transferred != identity else { return }

        let url = outgoingURL.appendingPathComponent("\(UUID().uuidString).snapshot")
        try FileManager.default.createDirectory(at: outgoingURL, withIntermediateDirectories: true)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try encoder.encode(file).write(to: url, options: .atomic)
        link.transferFile(url, metadata: [wire.snapshotIDKey: identity.id, wire.snapshotRevisionKey: identity.revision])
        status = "确认已发送，正在传输完整目录"
    }

    private func transferFinished(identity: WatchSnapshotIdentity, url: URL, error: Error?) {
        if url.deletingLastPathComponent().standardizedFileURL == outgoingURL.standardizedFileURL {
            try? FileManager.default.removeItem(at: url)
        }
        guard identity == latestIdentity else { return }
        if error == nil {
            transferred = identity
        } else {
            status = "完整目录传输待重试"
            guard retryAfterTransferError == nil else { return }
            retryAfterTransferError = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                guard let self else { return }
                self.retryAfterTransferError = nil
                self.retryPendingPublication()
            }
        }
    }

    private func receive(_ message: [String: Any]) async {
        do {
            guard let incoming = try PhoneWatchMessage(message) else { return }
            let result = try await incoming.ingest(in: store)
            if result == .saved, case .session(let session) = incoming {
                RecapNotifications.shared.received(session.payload.session.id, store: store)
            }
            status = result == .quarantined ? "已保留手表冲突数据，待核对" : "已保存手表数据"
        } catch {
            status = "接收手表数据失败：\(error.localizedDescription)"
        }
        retryPendingPublication()
    }
}

extension WatchRelayBridge: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            if let error { status = error.localizedDescription }
            refreshConnectionState()
            retryPendingPublication()
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {
        Task { @MainActor in refreshConnectionState() }
    }

    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in
            refreshConnectionState()
            retryPendingPublication()
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            refreshConnectionState()
            retryPendingPublication()
        }
    }

    nonisolated func session(_ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: Error?) {
        guard let metadata = fileTransfer.file.metadata, let identity = WatchSnapshotIdentity(context: metadata) else { return }
        let url = fileTransfer.file.fileURL
        Task { @MainActor in transferFinished(identity: identity, url: url, error: error) }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        Task { @MainActor in await receive(userInfo) }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        Task { @MainActor in await receive(message) }
    }
}
#endif

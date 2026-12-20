
import Combine
import Foundation

@MainActor
final class BackupSettingsViewModel: ObservableObject {
    @Published var address: String {
        didSet {
            defaults.set(address, forKey: "VLoadServerAddress")
            if address != oldValue { configure() }
        }
    }
    @Published var mode: WindowsBackupMode {
        didSet {
            defaults.set(mode.rawValue, forKey: "VLoadBackupMode")
            if mode != oldValue { configure() }
        }
    }
    @Published private(set) var status = "Windows 备份关闭"
    @Published private(set) var busy = false

    let transfer: LibraryTransferService

    private let defaults: UserDefaults
    private let store: PhoneStore
    private let worker: BackupWorker
    private var foreground = false
    private var configured = false
    private var configuration: Task<Void, Never>?
    private var automatic: Task<Void, Never>?
    private var requested = false
    private var waitingForRetry = false

    init(store: PhoneStore, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.store = store
        worker = BackupWorker(store: store)
        transfer = LibraryTransferService(store: store)
        address = defaults.string(forKey: "VLoadServerAddress") ?? ""
        mode = defaults.string(forKey: "VLoadBackupMode").flatMap(WindowsBackupMode.init(rawValue:)) ?? .disabled
    }

    func start() { configure() }

    func setForeground(_ active: Bool) {
        foreground = active
        if active {
            kick()
        } else {
            automatic?.cancel()
        }
    }

    func kick() {
        requested = true
        if waitingForRetry { automatic?.cancel() }
        guard mode == .automatic, configured, foreground, !busy, automatic == nil else { return }
        automatic = Task { [weak self] in
            guard let self else { return }
            await self.runAutomatically()
        }
    }

    private func runAutomatically() async {
        defer {
            waitingForRetry = false
            automatic = nil
            if requested { kick() }
        }
        while foreground && mode == .automatic && configured && !Task.isCancelled {
            requested = false
            do {
                try await worker.run()
                guard !requested else { continue }
                guard let retry = try await store.nextBackupRetry() else { return }
                let seconds = min(1_800, max(1, retry.timeIntervalSinceNow))
                waitingForRetry = true
                try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                waitingForRetry = false
            } catch is CancellationError {
                return
            } catch {
                status = error.localizedDescription
                return
            }
        }
    }

    private func configure() {
        configuration?.cancel()
        automatic?.cancel()
        configured = false
        let selectedMode = mode
        let selectedAddress = address
        configuration = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            do {
                let client: ServerSyncClient? = try selectedMode == .disabled ? nil : ServerSyncClient(address: selectedAddress)
                try await self.worker.configure(target: client?.baseURL.absoluteString, adapter: client)
                guard !Task.isCancelled else { return }
                self.configured = client != nil
                self.status = client == nil ? "Windows 备份关闭" : "Windows 副本备份已启用"
                self.kick()
            } catch {
                guard !Task.isCancelled else { return }
                try? await self.worker.configure(target: nil, adapter: nil)
                guard !Task.isCancelled else { return }
                self.status = error.localizedDescription
            }
        }
    }

    func checkConnection() async {
        guard !busy, mode != .disabled else { return }
        let selectedAddress = address
        do {
            let capability = try await ServerSyncClient(address: selectedAddress).capabilities()
            guard mode != .disabled, selectedAddress == address else { return }
            status = capability.protectsSessionVersions ? "已连接，支持服务器版本保护" : "已连接，旧版服务器的版本核对存在并发窗口"
        } catch {
            if mode != .disabled, selectedAddress == address { status = error.localizedDescription }
        }
    }

    func runBackup() async {
        guard !busy, mode != .disabled else { return }
        busy = true
        defer { busy = false; kick() }
        automatic?.cancel()
        await automatic?.value
        await configuration?.value
        guard configured, mode != .disabled else { return }
        do {
            try await store.retryBackup()
            try await worker.run()
            if mode != .disabled { status = "备份队列已处理，详见各场次状态" }
        } catch {
            if mode != .disabled { status = error.localizedDescription }
        }
    }
}


import Foundation

@MainActor
struct AppEnvironment {
    let store: PhoneStore
    let library: LibraryViewModel
    let gyms: GymDirectoryViewModel
    let relay: RelayViewModel
    let backup: BackupSettingsViewModel
    let watch: WatchRelayBridge
    let heartRate: any HeartRateProviding

    init(store: PhoneStore) {
        self.store = store
        library = LibraryViewModel(repository: store)
        gyms = GymDirectoryViewModel(store: store)
        relay = RelayViewModel(store: store)
        backup = BackupSettingsViewModel(store: store)
        watch = WatchRelayBridge(store: store)
        heartRate = HealthKitHeartRateProvider()
    }

    static func open() async throws -> Self {
        let root = SyncDisk(folder: "VLoadiOS").root
        let url = root.appendingPathComponent("Store", isDirectory: true).appendingPathComponent("vload.sqlite")
        let store = try await Task.detached(priority: .userInitiated) {
            try PhoneStore(databaseURL: url, legacyRoot: root)
        }.value
        return Self(store: store)
    }
}

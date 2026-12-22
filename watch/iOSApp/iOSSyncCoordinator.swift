
import Combine
import Foundation

/// Forward changes from the shared view models to the three phone tabs.
@MainActor
final class iOSSyncCoordinator: ObservableObject {
    let environment: AppEnvironment
    @Published private(set) var error: String?
    @Published private(set) var migrationIssues: [String] = []
    @Published private(set) var stats: LibraryStats?
    @Published private(set) var allGyms: [GymRecord] = []
    private var observations: Set<AnyCancellable> = []
    private var listener: Task<Void, Never>?

    init(environment: AppEnvironment) {
        self.environment = environment
        let changes = [environment.library.objectWillChange, environment.gyms.objectWillChange,
                       environment.backup.objectWillChange, environment.watch.objectWillChange, environment.relay.objectWillChange]
        for publisher in changes {
            publisher.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &observations)
        }
    }

    var gyms: [GymRecord] { environment.gyms.gyms }
    var watchPaired: Bool { environment.watch.paired }
    var watchInstalled: Bool { environment.watch.installed }
    var watchReachable: Bool { environment.watch.reachable }
    var watchStatus: String { environment.watch.status }

    func start() async {
        guard listener == nil else { return }
        let stream = await environment.store.changes()
        guard listener == nil else { return }
        listener = Task { [weak self] in
            for await change in stream {
                guard let self else { break }
                if change.affectsWatch { self.environment.watch.retryPendingPublication() }
                if case .backup = change {
                    // A receipt changes list badges but does not schedule another upload.
                } else {
                    self.environment.backup.kick()
                }
                await self.refresh(change)
            }
        }
        environment.watch.start()
        environment.backup.start()
        await refresh(.library)
    }

    deinit { listener?.cancel() }

    func setForeground(_ active: Bool) {
        environment.backup.setForeground(active)
        if active {
            RecapNotifications.shared.resume(environment.store, foreground: true)
            environment.watch.refreshConnectionState()
            environment.watch.retryPendingPublication()
        }
    }

    private func refresh(_ change: StoreChange) async {
        do {
            switch change {
            case .gym, .library:
                try await environment.gyms.refresh()
                allGyms = try await environment.store.gyms(includeArchived: true)
                migrationIssues = try await environment.store.migrationIssues()
                if let selected = environment.library.query.gymID, !allGyms.contains(where: { $0.id == selected }) {
                    environment.library.query.gymID = nil
                }
                if let selected = environment.relay.gymID, !allGyms.contains(where: { $0.id == selected }) {
                    environment.relay.gymID = nil
                }
                try await environment.relay.refresh()
            case .relay, .session(_, true):
                try await environment.relay.refresh()
            case .session(_, false):
                break
            case .backup:
                await environment.library.refresh()
                error = environment.library.error
                return
            }
            try await refreshStats()
            await environment.library.refresh()
            error = environment.library.error
        } catch {
            self.error = error.localizedDescription
        }
    }

    func refreshStats() async throws { stats = try await environment.store.libraryStats() }

    func addNewGym(name: String, template: GymColorTemplate, latitude: Double?, longitude: Double?) async throws -> GymRecord {
        try await environment.gyms.add(name: name, template: template, latitude: latitude, longitude: longitude)
    }

    func calibrateGymLocation(gymID: String, latitude: Double, longitude: Double) async throws {
        try await environment.gyms.calibrate(gymID, latitude: latitude, longitude: longitude)
    }
}

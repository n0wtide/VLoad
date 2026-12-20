
import Combine
import Foundation

/// Observable compatibility surface for the existing companion screens.
@MainActor
final class iOSSyncCoordinator: ObservableObject {
    let environment: AppEnvironment
    @Published private(set) var error: String?
    @Published private(set) var migrationIssues: [String] = []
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
        do { migrationIssues = try await environment.store.migrationIssues() }
        catch { self.error = error.localizedDescription }
    }

    deinit { listener?.cancel() }

    func setForeground(_ active: Bool) {
        environment.backup.setForeground(active)
        if active {
            environment.watch.refreshConnectionState()
            environment.watch.retryPendingPublication()
        }
    }

    private func refresh(_ change: StoreChange) async {
        do {
            switch change {
            case .gym, .library:
                try await environment.gyms.refresh()
                try await environment.relay.refresh()
            case .relay, .session(_, true):
                try await environment.relay.refresh()
            case .session(_, false), .backup:
                break
            }
            await environment.library.refresh()
            error = environment.library.error
        } catch {
            self.error = error.localizedDescription
        }
    }

    func addNewGym(name: String, template: GymColorTemplate, latitude: Double?, longitude: Double?) async throws -> GymRecord {
        try await environment.gyms.add(name: name, template: template, latitude: latitude, longitude: longitude)
    }

    func calibrateGymLocation(gymID: String, latitude: Double, longitude: Double) async throws {
        try await environment.gyms.calibrate(gymID, latitude: latitude, longitude: longitude)
    }
}

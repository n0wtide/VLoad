
import Foundation

actor BackupWorker {
    private let store: PhoneStore
    private let clock: @Sendable () -> Date
    private var adapter: (any WindowsBackupAdapting)?
    private var configuration = UUID()
    private var runID: UUID?

    init(store: PhoneStore, clock: @escaping @Sendable () -> Date = { Date() }) {
        self.store = store
        self.clock = clock
    }

    func configure(target: String?, adapter: (any WindowsBackupAdapting)?) async throws {
        configuration = UUID()
        let generation = configuration
        self.adapter = nil
        try await store.configureBackup(target: target)
        guard generation == configuration else { return }
        self.adapter = adapter
    }

    func run() async throws {
        guard runID == nil, let adapter else { return }
        let id = UUID()
        runID = id
        defer { runID = nil }
        let generation = configuration
        var capabilities: BackupCapabilities?
        while !Task.isCancelled && generation == configuration {
            guard let request = try await store.claimNext(now: clock()) else { return }
            guard generation == configuration, !Task.isCancelled else {
                try await store.release(request.ticket)
                return
            }
            do {
                if capabilities == nil { capabilities = try await adapter.capabilities() }
                try Task.checkCancellation()
                guard generation == configuration else { return }
                let receipt = try await adapter.upload(request, capabilities: capabilities ?? BackupCapabilities())
                guard receipt.entityID == request.ticket.entityID else {
                    throw BackupFailure.conflict("服务器返回的记录 ID 不一致")
                }
                guard generation == configuration else { return }
                try await store.acknowledge(request.ticket, at: clock())
            } catch {
                guard generation == configuration else { return }
                let cancelled = Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled
                if cancelled {
                    try await store.release(request.ticket)
                    return
                }
                try await store.fail(request.ticket, reason: (error as? BackupFailure) ?? .retry(error.localizedDescription))
            }
        }
    }
}

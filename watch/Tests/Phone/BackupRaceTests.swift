
import Foundation

private actor SuspendedBackupAdapter: WindowsBackupAdapting {
    private var calls = 0
    private var nextWaiter: CheckedContinuation<BackupRequest, Never>?
    private var response: CheckedContinuation<BackupReceipt, Error>?
    private var waiting: BackupRequest?

    func callsMade() -> Int { calls }
    func checkConnection() async throws {}
    func capabilities() async throws -> BackupCapabilities { BackupCapabilities() }

    func upload(_ request: BackupRequest, capabilities: BackupCapabilities) async throws -> BackupReceipt {
        calls += 1
        return try await withCheckedThrowingContinuation { continuation in
            response = continuation
            if let waiter = nextWaiter {
                nextWaiter = nil
                waiter.resume(returning: request)
            } else {
                waiting = request
            }
        }
    }

    func next() async -> BackupRequest {
        if let waiting {
            self.waiting = nil
            return waiting
        }
        return await withCheckedContinuation { nextWaiter = $0 }
    }

    func finish(_ id: String, error: BackupFailure? = nil) {
        let continuation = response
        response = nil
        if let error { continuation?.resume(throwing: error) }
        else { continuation?.resume(returning: BackupReceipt(entityID: id)) }
    }
}

enum BackupRaceTests {
    static func run() async throws {
        let root = try PhoneFixtures.directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try PhoneFixtures.store(root)
        let worker = BackupWorker(store: store, clock: { PhoneFixtures.now })
        let adapter = SuspendedBackupAdapter()
        let payload = PhoneFixtures.payload()
        let id = payload.session.id
        _ = try await store.ingest(IncomingWatchSession(payload: payload))
        try await worker.run()
        check(await adapter.callsMade() == 0, "SY-05 disabled backup sends no request")

        try await worker.configure(target: "server-a", adapter: adapter)
        let uploading = Task { try await worker.run() }
        let v1 = await adapter.next()
        check(v1.ticket.version == 1, "SY-02 initial request")
        let v2 = try await store.editSession(id: id, expectedRevision: 1, patch: SessionPatch(srpe: .set(5)))
        let v3 = try await store.editAttempt(sessionID: id, attemptID: payload.attempts[0].id, expectedRevision: v2.localRevision,
                                            patch: AttemptPatch(attemptCount: 9))
        await adapter.finish(id)
        let fresh = await adapter.next()
        check(fresh.ticket.version == 3 && fresh.ticket.leaseID != v1.ticket.leaseID, "SY-02 stale success left latest pending")

        let v4 = try await store.editSession(id: id, expectedRevision: v3.localRevision, patch: SessionPatch(notes: .set("offline")))
        await adapter.finish(id, error: .retry("old request failed"))
        let latest = await adapter.next()
        check(latest.ticket.version == 4 && latest.ticket.revision == v4.localRevision, "SY-03 stale failure leaves latest claimable")

        try await worker.configure(target: "server-b", adapter: adapter)
        await adapter.finish(id)
        try await uploading.value
        check(try await store.list().items.first?.backup == .pending, "SY-04 old target invalidated")
        let nextUpload = Task { try await worker.run() }
        let next = await adapter.next()
        check(next.ticket.targetID == "server-b" && next.ticket.version == 4, "SY-04 new target leases independently")
        await adapter.finish(id)
        try await nextUpload.value
        let document = try await store.session(id: id)
        check(try await store.list().items.first?.backup == .confirmed(PhoneFixtures.now) &&
              document.payload == v4.payload, "SY-07 latest receipt changes only backup state")

        // P1-2: Cancelling an in-flight backup releases the lease back to pending without backoff.
        let v5 = try await store.editSession(id: id, expectedRevision: document.localRevision, patch: SessionPatch(notes: .set("cancel test")))
        check(v5.localRevision == document.localRevision + 1, "P1-2 prepared v5")
        let cancelledTask = Task { try await worker.run() }
        _ = await adapter.next()
        cancelledTask.cancel()
        await adapter.finish(id, error: .retry("cancelled"))
        try await cancelledTask.value
        let retry = try await store.nextBackupRetry()
        check(try await store.list().items.first?.backup == .pending && retry == nil,
              "P1-2 cancelled backup releases lease cleanly")
    }
}

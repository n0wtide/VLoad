
import Foundation

enum LegacyMigrationTests {
    static func run() async throws {
        let root = try PhoneFixtures.directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let sessionDir = root.appendingPathComponent("session-queue")
        let gymsDir = root.appendingPathComponent("pending-gyms")
        for directory in [sessionDir, gymsDir] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        let encoder = JSONEncoder()
        let routeID = 100
        let first = PhoneFixtures.payload(1, route: routeID)
        let second = PhoneFixtures.payload(2, route: routeID, start: "2026-12-20T11:00:00.000Z")
        let third = PhoneFixtures.payload(3, route: 101)
        for (index, payload) in [first, second, third].enumerated() {
            let old = LegacyPhoneSessionEntry(payload: payload, status: [.queued, .synced, .failed][index],
                                              error: index == 2 ? "old error" : nil, climbsUploaded: index == 2 ? true : nil)
            try encoder.encode(old).write(to: sessionDir.appendingPathComponent("\(index).json"))
        }
        let original = try Data(contentsOf: sessionDir.appendingPathComponent("2.json"))
        try original.write(to: sessionDir.appendingPathComponent("duplicate.json"))
        try Data("{broken".utf8).write(to: sessionDir.appendingPathComponent("broken.json"))

        let operations: [LegacyPendingGym.Operation] = [.create, .calibrate, .createThenCalibrate]
        var custom: [GymRecord] = []
        for (index, operation) in operations.enumerated() {
            let gym = GymRecord(id: "custom-\(index)", name: "Local Gym \(index)", latitude: 22, longitude: 114,
                                gradeBands: GymColorTemplate.yanlang.gradeBands)
            custom.append(gym)
            try encoder.encode(LegacyPendingGym(gym: gym, operation: operation)).write(to: gymsDir.appendingPathComponent("\(index).json"))
        }
        try encoder.encode(DefaultGyms.all).write(to: root.appendingPathComponent("gyms-cache.json"))
        let oldLine = RelayLine(problem: first.problems[0], lastAttempt: VLoadDateCodec.date(first.attempts[0].recordedAt)!, priorAttempts: 8)
        let remoteOnly = RelayLine(problem: PhoneFixtures.route(190), lastAttempt: oldLine.lastAttempt, priorAttempts: 4)
        try encoder.encode([oldLine, remoteOnly]).write(to: root.appendingPathComponent("projects.json"))
        try encoder.encode(LegacyArchives(pending: [third.problems[0].id], confirmed: [third.problems[0].id.uppercased()]))
            .write(to: root.appendingPathComponent("archives.json"))

        let url = PhoneFixtures.url(root)
        let store = try PhoneStore(databaseURL: url, clock: { PhoneFixtures.now }, legacyRoot: root)
        let sessions = try await store.list().items
        check(sessions.count == 3, "MG-01 queued synced failed")
        for gym in custom { check(try await store.gym(id: gym.id) == gym, "MG-02 gym operations") }
        let db = try SQLiteDatabase(url: url, create: false)
        defer { db.close() }
        for (index, operation) in operations.enumerated() {
            let metadata = try db.query("SELECT metadata FROM migration_log WHERE path = ?", [.text("pending-gyms/\(index).json")]).first
            check(try metadata?.decode(LegacyPendingGym.Operation.self, "metadata") == operation, "MG-02 operation evidence")
        }
        let archived = try await store.archives()
        check(archived.map(\.id) == [third.problems[0].id], "MG-03 archives")
        let metadata = try db.query("SELECT metadata FROM migration_log WHERE path = 'session-queue/2.json'").first?["metadata"].bytes
        check(try JSONDecoder().decode(LegacyPhoneSessionEntry.self, from: metadata ?? Data()).climbsUploaded == true, "MG-03 climbsUploaded")
        check(try await store.migrationIssues().contains { $0.contains("broken.json") }, "MG-04 bad file is reported")
        check(try Data(contentsOf: sessionDir.appendingPathComponent("2.json")) == original, "MG-04 source bytes retained")
        let again = try PhoneStore(databaseURL: url, clock: { PhoneFixtures.now }, legacyRoot: root)
        check(try await again.list().items.count == 3, "MG-05 stable reopen")
        let relay = try await again.relay()
        check(relay.first { $0.id == oldLine.id }?.priorAttempts == 11, "MG-05/MG-06 gap + before/after history counted once")
        check(relay.first { $0.id == remoteOnly.id }?.priorAttempts == 4, "MG-06 remote-only line")
        // P1-3: Built-in seed gyms cached in gyms-cache.json retain seed origin.
        check(try await again.gymEntry(id: PhoneFixtures.gym.id)?.origin == "seed", "P1-3 seed origin preserved")
        // P1-1: Continuation send against a migrated relay_seed counts as previousSession.
        let seedFinish = PhoneFixtures.payload(9, route: 190, start: "2026-12-20T12:00:00.000Z",
                                               attempt: PhoneFixtures.attempt(901, route: 190, at: "2026-12-20T12:05:00.000Z",
                                                                              tries: 1, result: .sent, continuation: true))
        _ = try await again.ingest(IncomingWatchSession(payload: seedFinish))
        let summary = try await again.list().items.first { $0.id == seedFinish.session.id }?.overview
        check(try await again.analyzeSession(seedFinish.session.id).1.overview.crossSessionSentCount == 1 &&
              summary?.crossSessionSentCount == 1,
              "P1-1 relay_seed counts as earlier session in both detail and list summaries")
    }
}

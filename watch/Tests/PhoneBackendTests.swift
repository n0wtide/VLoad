
import Foundation

@main
struct PhoneBackendTests {
    @MainActor static func main() async throws {
        try await PlanTests.run()
        try await PlanTransportTests.run()
        try await RecapTests.run()
        try await RecapCategoryTests.run()
        try await PhoneStoreTests.run()
        try await LegacyMigrationTests.run()
        try await RelayBackfillTests.run()
        try await SessionEditorTests.run()
        try await SessionAnalyticsTests.run()
        try TimelineTests.run()
        try await PhoneRelayTests.run()
        try await BackupRaceTests.run()
        try await LibraryTransferTests.run()
        try await WatchBridgeTests.run()
        print("Phone backend checks passed")
        if CommandLine.arguments.count == 2 {
            try PhonePreview.render(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        }
    }
}

func check(_ condition: Bool, _ label: String, file: StaticString = #file, line: UInt = #line) {
    precondition(condition, label, file: file, line: line)
}

@discardableResult
func rejects<T>(_ label: String, _ operation: () async throws -> T) async -> Error {
    do {
        _ = try await operation()
        preconditionFailure("Expected failure: \(label)")
    } catch {
        return error
    }
}

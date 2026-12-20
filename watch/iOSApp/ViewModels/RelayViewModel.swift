
import Combine
import Foundation

@MainActor
final class RelayViewModel: ObservableObject {
    @Published private(set) var lines: [RelayLine] = []
    @Published private(set) var archived: [ProblemArchive] = []
    @Published var gymID: String?

    private let store: PhoneStore

    init(store: PhoneStore) { self.store = store }

    var filteredLines: [RelayLine] { lines.filter { gymID == nil || $0.problem.gymId == gymID } }

    func refresh() async throws {
        lines = try await store.relay()
        archived = try await store.archives()
    }

    func archive(_ line: RelayLine) async throws {
        try await store.archiveProblem(id: line.id, expectedLastAttempt: line.lastAttempt)
        try await refresh()
    }

    func restore(_ id: String) async throws {
        try await store.restoreProblem(id: id)
        try await refresh()
    }

    func isStale(_ line: RelayLine, now: Date = Date()) -> Bool {
        now.timeIntervalSince(line.lastAttempt) >= 30 * 24 * 60 * 60
    }
}

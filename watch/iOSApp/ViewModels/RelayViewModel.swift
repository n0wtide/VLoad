
import Combine
import Foundation

@MainActor
final class RelayViewModel: ObservableObject {
    @Published private(set) var lines: [RelayLine] = []
    @Published private(set) var archived: [ProblemArchive] = []
    @Published private(set) var archiveDetails: [String: RelayLine] = [:]
    @Published private(set) var partial: Set<String> = []
    @Published var gymID: String?

    private let store: PhoneStore

    init(store: PhoneStore) { self.store = store }

    var filteredLines: [RelayLine] { lines.filter { gymID == nil || $0.problem.gymId == gymID } }

    func refresh() async throws {
        let snapshot = try await store.relayDirectory()
        let ids = Set(snapshot.archives.map { $0.id.lowercased() })
        lines = snapshot.lines.filter { !ids.contains($0.id.lowercased()) }
        archived = snapshot.archives.sorted { $0.archivedAt > $1.archivedAt }
        archiveDetails = Dictionary(uniqueKeysWithValues: snapshot.lines.filter { ids.contains($0.id.lowercased()) }
            .map { ($0.id.lowercased(), $0) })
        partial = snapshot.partial
    }

    func tries(_ line: RelayLine) -> String {
        guard line.priorAttempts > 0 else { return "把数未知" }
        return (partial.contains(line.id.lowercased()) ? "≥" : "") + "\(line.priorAttempts) 把"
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

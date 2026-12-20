
import Combine
import Foundation

@MainActor
final class GymDirectoryViewModel: ObservableObject {
    @Published private(set) var gyms: [GymRecord] = []
    private let store: PhoneStore

    init(store: PhoneStore) { self.store = store }

    func refresh(includeArchived: Bool = false) async throws {
        gyms = try await store.gyms(includeArchived: includeArchived)
    }

    func add(name: String, template: GymColorTemplate, latitude: Double?, longitude: Double?) async throws -> GymRecord {
        let gym = try GymRecord.custom(name: name, template: template, latitude: latitude, longitude: longitude)
        try await save(gym, revision: nil)
        return gym
    }

    func save(_ gym: GymRecord, revision: Int64?) async throws {
        try await store.save(gym, expectedRevision: revision)
        try await refresh()
    }

    func setArchived(_ id: String, archived: Bool) async throws {
        try await store.setArchived(gymID: id, archived: archived)
        try await refresh()
    }

    func calibrate(_ id: String, latitude: Double, longitude: Double) async throws {
        guard let entry = try await store.gymEntry(id: id) else { throw PhoneStoreError.missing("找不到岩馆") }
        let gym = entry.record
        let updated = GymRecord(id: gym.id, name: gym.name, brand: gym.brand, branchName: gym.branchName,
                                latitude: latitude, longitude: longitude, geofenceRadiusM: gym.geofenceRadiusM,
                                gradeBands: gym.gradeBands, hardnessOffset: gym.hardnessOffset, notes: gym.notes,
                                createdAt: gym.createdAt, updatedAt: gym.updatedAt)
        try await save(updated, revision: entry.localRevision)
    }
}

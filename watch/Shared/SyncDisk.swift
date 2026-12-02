import Foundation

struct SyncDisk {
    let root: URL

    init(folder: String) {
        root = URL.applicationSupportDirectory.appendingPathComponent(folder, isDirectory: true)
    }

    func read<T: Decodable>(_ type: T.Type, at url: URL) throws -> T {
        try JSONDecoder().decode(type, from: Data(contentsOf: url))
    }

    func write<T: Encodable>(_ value: T, at url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
    }

    func remove(at url: URL) throws {
        do {
            try FileManager.default.removeItem(at: url)
        } catch CocoaError.fileNoSuchFile {
            // Retried cleanup has already succeeded.
        }
    }

    func load<T: Decodable>(_ type: T.Type, from directory: URL, onError: (Error) -> Void) -> [T] {
        do {
            let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            return files.filter { $0.pathExtension == "json" }.compactMap { url in
                do {
                    return try read(type, at: url)
                } catch {
                    onError(error)
                    return nil
                }
            }
        } catch CocoaError.fileReadNoSuchFile {
            return []
        } catch {
            onError(error)
            return []
        }
    }
}

extension GymRecord {
    static func custom(
        name: String, template: GymColorTemplate, latitude: Double?, longitude: Double?
    ) throws -> GymRecord {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw SyncInputError("请输入岩馆名称") }
        return GymRecord(
            id: GymSlugGenerator.makeCustomId(), name: name, brand: template.defaultBrand,
            latitude: latitude, longitude: longitude, gradeBands: template.gradeBands
        )
    }

    static func merging(_ base: [GymRecord], with updates: [GymRecord]) -> [GymRecord] {
        var gyms: [String: GymRecord] = [:]
        for gym in base + updates {
            gyms[gym.id] = gym
        }
        return gyms.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var coordinateText: String {
        guard let latitude, let longitude else { return "未录入坐标" }
        return String(format: "WGS-84: %.6f, %.6f (r=%dm)", latitude, longitude, geofenceRadiusM)
    }
}

struct SyncInputError: LocalizedError {
    let errorDescription: String?

    init(_ message: String) { errorDescription = message }
}

struct QueuedWatchSession: Codable {
    let payload: SyncSessionPayload
    let customGym: GymRecord?

    var id: String { payload.session.id }
}

import Foundation

public enum WatchSyncProtocol {
    public static let messageTypeKey = "type"
    public static let sessionSyncType = "session_sync_v1"
    public static let gymCreateType = "gym_create_v1"

    public static let sessionIdKey = "sessionId"
    public static let payloadJsonKey = "payloadJson"
    public static let customGymJsonKey = "customGymJson"
    public static let gymIdKey = "gymId"
    public static let gymJsonKey = "gymJson"

    static let contextProblemsKey = "problemsLzfse"
    public static let contextGymsLzfseKey = "gymsLzfse"
    public static let contextAckedSessionIdsKey = "ackedSessionIds"
    public static let contextAckedGymIdsKey = "ackedGymIds"
    public static let contextUpdatedAtKey = "updatedAt"
    static let maximumACKs = 64
    private static let contextByteBudget = 60 * 1024

    public static func encodeJSONString<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        let data = try encoder.encode(value)
        guard let str = String(data: data, encoding: .utf8) else {
            throw NSError(domain: "WatchSyncProtocol", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "UTF-8 encoding failed"
            ])
        }
        return str
    }

    public static func decodeJSONString<T: Decodable>(_ type: T.Type, from string: String) throws -> T {
        guard let data = string.data(using: .utf8) else {
            throw NSError(domain: "WatchSyncProtocol", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "UTF-8 decoding failed"
            ])
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    public static func compressGyms(_ gyms: [GymRecord]) throws -> Data {
        let raw = try JSONEncoder().encode(gyms)
        return try (raw as NSData).compressed(using: .lzfse) as Data
    }

    public static func decompressGyms(_ data: Data) throws -> [GymRecord] {
        let raw = try (data as NSData).decompressed(using: .lzfse) as Data
        return try JSONDecoder().decode([GymRecord].self, from: raw)
    }

    static func decompressProjects(_ data: Data) throws -> [RelayLine] {
        let raw = try (data as NSData).decompressed(using: .lzfse) as Data
        return try JSONDecoder().decode([RelayLine].self, from: raw)
    }

    static func buildPhoneContext(
        projects: [RelayLine],
        gyms: [GymRecord],
        ackedSessionIds: [String],
        ackedGymIds: [String]
    ) throws -> [String: Any] {
        var context: [String: Any] = [
            contextGymsLzfseKey: try compressGyms(gyms),
            contextProblemsKey: try (JSONEncoder().encode(projects) as NSData).compressed(using: .lzfse) as Data,
            contextAckedSessionIdsKey: Array(ackedSessionIds.prefix(maximumACKs)),
            contextAckedGymIdsKey: Array(ackedGymIds.prefix(maximumACKs)),
            contextUpdatedAtKey: VLoadDateCodec.isoString()
        ]
        // Omit whole catalogues only: a partial snapshot looks like completed routes on Watch.
        for key in [contextProblemsKey, contextGymsLzfseKey] {
            let encoded = try PropertyListSerialization.data(fromPropertyList: context, format: .binary, options: 0)
            guard encoded.count > contextByteBudget else { break }
            context.removeValue(forKey: key)
        }
        return context
    }
}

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
    static let snapshotIDKey = "snapshotID"
    static let snapshotRevisionKey = "snapshotRevision"
    static let snapshotTransferRequiredKey = "snapshotTransferRequired"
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

struct WatchSnapshotIdentity: Codable, Equatable {
    let installation: UUID
    let revision: Int64

    var id: String { "\(installation.uuidString):\(revision)" }

    init(installation: UUID, revision: Int64) {
        self.installation = installation
        self.revision = revision
    }

    init?(context: [String: Any]) {
        let wire = WatchSyncProtocol.self
        guard let id = context[wire.snapshotIDKey] as? String,
              let rawRevision = context[wire.snapshotRevisionKey],
              !(rawRevision is Bool),
              let revision = (rawRevision as? Int64)
                  ?? (rawRevision as? Int).map(Int64.init)
                  ?? (rawRevision as? NSNumber)?.int64Value,
              revision >= 0,
              let separator = id.firstIndex(of: ":"),
              let installation = UUID(uuidString: String(id[..<separator])) else { return nil }
        self.init(installation: installation, revision: revision)
        guard self.id == id else { return nil }
    }
}

struct WatchSnapshotFile: Codable, Equatable {
    let identity: WatchSnapshotIdentity
    let gymsLzfse: Data
    let projectsLzfse: Data

    func catalog() throws -> (gyms: [GymRecord], projects: [RelayLine]) {
        try (WatchSyncProtocol.decompressGyms(gymsLzfse), WatchSyncProtocol.decompressProjects(projectsLzfse))
    }
}

struct WatchSnapshotPublication {
    let context: [String: Any]
    let file: WatchSnapshotFile?
}

extension WatchSyncProtocol {
    static func snapshotPublication(identity: WatchSnapshotIdentity, projects: [RelayLine], gyms: [GymRecord],
                                    ackedSessionIDs: [String], ackedGymIDs: [String]) throws -> WatchSnapshotPublication {
        let file = try WatchSnapshotFile(
            identity: identity, gymsLzfse: compressGyms(gyms),
            projectsLzfse: (JSONEncoder().encode(projects) as NSData).compressed(using: .lzfse) as Data
        )
        var context: [String: Any] = [
            snapshotIDKey: identity.id, snapshotRevisionKey: identity.revision, snapshotTransferRequiredKey: false,
            contextGymsLzfseKey: file.gymsLzfse, contextProblemsKey: file.projectsLzfse,
            contextAckedSessionIdsKey: Array(ackedSessionIDs.prefix(maximumACKs)),
            contextAckedGymIdsKey: Array(ackedGymIDs.prefix(maximumACKs)),
            contextUpdatedAtKey: VLoadDateCodec.isoString()
        ]
        let encoded = try PropertyListSerialization.data(fromPropertyList: context, format: .binary, options: 0)
        guard encoded.count > contextByteBudget else { return WatchSnapshotPublication(context: context, file: nil) }
        context.removeValue(forKey: contextGymsLzfseKey)
        context.removeValue(forKey: contextProblemsKey)
        context[snapshotTransferRequiredKey] = true
        return WatchSnapshotPublication(context: context, file: file)
    }
}

/// Match the full file to the announced identity before changing either catalogue.
struct WatchSnapshotInbox: Codable {
    private(set) var announcement: WatchSnapshotIdentity?
    private(set) var applied: WatchSnapshotIdentity?
    private var announcedAt: Date?
    private var retiredInstallations: [UUID] = []
    private var waiting: [WatchSnapshotFile] = []

    mutating func announce(_ next: WatchSnapshotIdentity, at date: Date,
                           inline: WatchSnapshotFile?) -> (accepted: Bool, ready: WatchSnapshotFile?) {
        if let previous = announcement {
            if next.installation == previous.installation {
                guard next.revision >= previous.revision else { return (false, nil) }
            } else {
                guard !retiredInstallations.contains(next.installation), date >= (announcedAt ?? .distantPast) else {
                    return (false, nil)
                }
                retiredInstallations.append(previous.installation)
            }
        }
        announcement = next
        announcedAt = max(announcedAt ?? .distantPast, date)
        let retired = Set(retiredInstallations)
        waiting.removeAll { Self.isSuperseded($0.identity, by: next) || retired.contains($0.identity.installation) }
        if let inline, inline.identity == next {
            waiting.removeAll { $0.identity == next }
            applied = next
            return (true, inline)
        }
        // A repeated oversized announcement can carry new ACKs for the same durable snapshot.
        if applied == next { return (true, nil) }
        guard let index = waiting.firstIndex(where: { $0.identity == next }) else { return (true, nil) }
        let file = waiting.remove(at: index)
        applied = next
        return (true, file)
    }

    mutating func receive(_ file: WatchSnapshotFile) -> WatchSnapshotFile? {
        let identity = file.identity
        guard !retiredInstallations.contains(identity.installation), identity != applied else { return nil }
        if let announcement {
            if Self.isSuperseded(identity, by: announcement) { return nil }
            if announcement == identity {
                applied = identity
                return file
            }
        }
        waiting.removeAll { $0.identity == identity }
        waiting.append(file)
        if waiting.count > 4 { waiting.removeFirst(waiting.count - 4) }
        return nil
    }

    private static func isSuperseded(_ identity: WatchSnapshotIdentity, by next: WatchSnapshotIdentity) -> Bool {
        identity.installation == next.installation && identity.revision < next.revision
    }
}

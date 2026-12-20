
import Foundation

struct ServerHTTPError: LocalizedError {
    let status: Int
    let message: String?
    let detail: String

    var errorDescription: String? { "HTTP \(status) \(message ?? detail)" }

    func isMissingGym(_ id: String) -> Bool {
        status == 400 && (message == "Unknown gymId: \(id)" || message == "Missing gym: \(id)")
    }
}

struct ServerSyncClient: WindowsBackupAdapting {
    let baseURL: URL

    init(address: String) throws {
        let value = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parts = URLComponents(string: value),
              let scheme = parts.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = parts.host, !host.isEmpty, !host.contains(where: \.isWhitespace),
              parts.port.map({ (1...65535).contains($0) }) ?? true,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              parts.path.isEmpty || parts.path == "/",
              let url = parts.url else {
            throw SyncInputError("请输入服务根地址，例如 http://192.168.1.100:8787")
        }
        baseURL = url
    }

    func checkConnection() async throws { _ = try await capabilities() }

    func capabilities() async throws -> BackupCapabilities {
        struct Health: Decodable {
            let ok: Bool
            let migrationVersion: String?
            let protectsSessionVersions: Bool?
            let supportsArchive: Bool?
        }
        let health = try JSONDecoder().decode(Health.self, from: await request("api/health"))
        guard health.ok else { throw SyncInputError("服务器健康检查未通过") }
        let knownGuards = health.migrationVersion == "0004_sync_guards"
        return BackupCapabilities(protectsSessionVersions: health.protectsSessionVersions ?? knownGuards,
                                  supportsArchive: health.supportsArchive ?? knownGuards)
    }

    func upload(_ request: BackupRequest, capabilities: BackupCapabilities) async throws -> BackupReceipt {
        let id = request.ticket.entityID
        do {
            switch request.ticket.kind {
            case .gym:
                let gym = try PayloadCodec.decode(GymRecord.self, from: request.body)
                try await backupGym(gym)
            case .session:
                let payload = try PayloadCodec.decode(SyncSessionPayload.self, from: request.body)
                try await checkRemoteVersion(payload, guarded: capabilities.protectsSessionVersions)
                do {
                    try await uploadSession(request.body, id: id)
                } catch let error as ServerHTTPError where error.isMissingGym(payload.session.gymId) {
                    guard let gym = request.gym else { throw error }
                    try await backupGym(gym)
                    try await checkRemoteVersion(payload, guarded: capabilities.protectsSessionVersions)
                    try await uploadSession(request.body, id: id)
                }
            case .archive:
                guard capabilities.supportsArchive else { throw BackupFailure.unsupported }
                struct Response: Decodable { let ok: Bool; let id: String; let status: String }
                let reply = try JSONDecoder().decode(Response.self, from: await self.request("api/problems/\(id)/archive", method: "PUT"))
                guard reply.ok, reply.id == id, reply.status == "archived" else {
                    throw BackupFailure.conflict("服务器归档回执不一致")
                }
            }
        } catch let error as ServerHTTPError where error.status == 409 {
            throw BackupFailure.conflict(error.localizedDescription)
        }
        return BackupReceipt(entityID: id)
    }

    private func checkRemoteVersion(_ payload: SyncSessionPayload, guarded: Bool) async throws {
        struct Response: Decodable {
            struct Session: Decodable { let id: String; let gymId: String; let syncVersion: Int }
            let ok: Bool
            let session: Session
        }
        let session = payload.session
        do {
            let response = try JSONDecoder().decode(Response.self, from: await request("api/sessions/\(session.id)"))
            guard response.ok, response.session.id == session.id,
                  response.session.syncVersion <= session.syncVersion, response.session.gymId == session.gymId else {
                throw BackupFailure.conflict("Windows 已有较新版本或场次岩馆不一致")
            }
            // The baseline has no atomic compare-and-swap. GET only guards versions visible before the POST.
            if !guarded && response.session.syncVersion == session.syncVersion && session.syncVersion > 1 {
                // The baseline GET joins current problem rows instead of returning the original session snapshot.
                throw BackupFailure.conflict("旧版 Windows 无法验证同版本的编辑内容")
            }
        } catch let error as ServerHTTPError where error.status == 404 {
            return
        }
    }

    private func uploadSession(_ data: Data, id: String) async throws {
        struct Reply: Decodable { let ok: Bool; let sessionId: String }
        let reply = try JSONDecoder().decode(Reply.self, from: await request("api/sync/session", method: "POST", body: data))
        guard reply.ok, reply.sessionId == id else { throw BackupFailure.conflict("服务器场次回执不一致") }
    }

    private func backupGym(_ gym: GymRecord) async throws {
        struct Response: Decodable { let ok: Bool; let gym: GymRecord }
        do {
            let data = try await request("api/gyms", method: "POST", body: PayloadCodec.encode(gym.createRequest), expectedStatus: 201)
            let reply = try JSONDecoder().decode(Response.self, from: data)
            guard reply.ok, reply.gym.id == gym.id else { throw BackupFailure.conflict("服务器岩馆回执不一致") }
        } catch let error as ServerHTTPError where error.status == 409 {
            let fields = GymUpdateRequest(name: gym.name, brand: gym.brand, branchName: gym.branchName,
                                          latitude: gym.latitude, longitude: gym.longitude, geofenceRadiusM: gym.geofenceRadiusM,
                                          hardnessOffset: gym.hardnessOffset, notes: gym.notes)
            let data = try await request("api/gyms/\(gym.id)", method: "PUT", body: PayloadCodec.encode(fields))
            let reply = try JSONDecoder().decode(Response.self, from: data)
            guard reply.ok, reply.gym.id == gym.id else { throw BackupFailure.conflict("服务器岩馆回执不一致") }
        }
    }

    private func request(_ path: String, method: String = "GET", body: Data? = nil, expectedStatus: Int = 200) async throws -> Data {
        try Task.checkCancellation()
        let url = path.split(separator: "/").reduce(baseURL) { $0.appendingPathComponent(String($1)) }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        request.httpMethod = method
        request.httpBody = body
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw SyncInputError("服务器未返回 HTTP 响应") }
        guard response.statusCode == expectedStatus else {
            struct ErrorResponse: Decodable { let error: String }
            let message = (try? JSONDecoder().decode(ErrorResponse.self, from: data))?.error
            throw ServerHTTPError(status: response.statusCode, message: message, detail: String(decoding: data.prefix(300), as: UTF8.self))
        }
        return data
    }
}

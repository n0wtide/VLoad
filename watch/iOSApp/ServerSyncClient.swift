import Foundation

struct ServerHTTPError: LocalizedError {
    let status: Int
    let message: String?
    let detail: String

    var errorDescription: String? { "HTTP \(status) \(message ?? detail)" }

    func isMissingGym(_ id: String) -> Bool {
        guard status == 400, let message else { return false }
        return message == "Unknown gymId: \(id)" || message == "Missing gym: \(id)"
    }
}

struct ServerSyncClient {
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

    func checkHealth() async throws {
        struct Health: Decodable { let ok: Bool }
        let data = try await request("api/health")
        let health = try JSONDecoder().decode(Health.self, from: data)
        guard health.ok else { throw SyncInputError("服务器健康检查未通过") }
    }

    func fetchGyms() async throws -> [GymRecord] {
        struct GymList: Decodable { let gyms: [GymRecord] }
        let data = try await request("api/gyms")
        return try JSONDecoder().decode(GymList.self, from: data).gyms
    }

    func fetchProjects() async throws -> [RelayLine] {
        struct Row: Decodable {
            let line: RelayLine
            enum Keys: CodingKey { case lastAttemptAt, priorAttempts }

            init(from decoder: Decoder) throws {
                let route = try SyncProblemInput(from: decoder)
                let fields = try decoder.container(keyedBy: Keys.self)
                let last = try fields.decodeIfPresent(String.self, forKey: .lastAttemptAt)
                let prior = try fields.decodeIfPresent(Int.self, forKey: .priorAttempts) ?? 0
                let time = VLoadDateCodec.date(last ?? route.firstSeenAt ?? "")
                line = RelayLine(problem: route, lastAttempt: time ?? .distantPast, priorAttempts: prior)
            }
        }
        struct Response: Decodable { let problems: [Row] }
        let data = try await request("api/problems", query: [URLQueryItem(name: "status", value: "projecting")])
        return try JSONDecoder().decode(Response.self, from: data).problems.map(\.line)
    }

    // A conflict means this stable ID already exists on the server.
    func createGym(_ gym: GymCreateRequest) async throws {
        _ = try await request(
            "api/gyms", method: "POST", body: JSONEncoder().encode(gym), expectedStatuses: [201, 409]
        )
    }

    func updateGym(id: String, changes: GymUpdateRequest) async throws -> GymRecord {
        struct GymResponse: Decodable { let gym: GymRecord }
        let data = try await request("api/gyms/\(id)", method: "PUT", body: JSONEncoder().encode(changes))
        return try JSONDecoder().decode(GymResponse.self, from: data).gym
    }

    func syncSession(_ payload: SyncSessionPayload) async throws {
        _ = try await request("api/sync/session", method: "POST", body: JSONEncoder().encode(payload))
    }

    private func request(
        _ path: String, query: [URLQueryItem] = [], method: String = "GET", body: Data? = nil, expectedStatuses: Set<Int> = [200]
    ) async throws -> Data {
        let url = path.split(separator: "/").reduce(baseURL) { url, component in
            url.appendingPathComponent(String(component))
        }
        var request = URLRequest(url: query.isEmpty ? url : url.appending(queryItems: query), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        request.httpMethod = method
        request.httpBody = body
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse else {
            throw SyncInputError("服务器未返回 HTTP 响应")
        }
        guard expectedStatuses.contains(response.statusCode) else {
            struct ErrorResponse: Decodable { let error: String }
            let message = (try? JSONDecoder().decode(ErrorResponse.self, from: data))?.error
            let detail = String(decoding: data.prefix(300), as: UTF8.self)
            throw ServerHTTPError(status: response.statusCode, message: message, detail: detail)
        }
        return data
    }
}

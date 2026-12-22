import Foundation
import Security
import Combine

struct PlanTokens: Codable {
    let access_token: String
    let refresh_token: String?
    let id_token: String?
    let expires_in: Double
    let scope: String?
    let token_type: String

    func permissions(previous: String? = nil) throws -> String {
        let scopes = scope ?? previous ?? ""
        let grants = Set(scopes.split(separator: " ").map(String.init))
        guard token_type.lowercased() == "bearer", !access_token.isEmpty, expires_in > 0,
              grants.isSuperset(of: ["chatgpt.tokens.use.direct", "resource.invoke"]) else { throw PlanError.denied }
        return scopes
    }
}

struct PlanVault: Codable {
    struct Registration: Codable, Identifiable {
        let id: String
        let subject: String
    }
    var host = "urn:uuid:" + UUID().uuidString.lowercased()
    var accounts = [Registration]()
    var active: String?
    var tokens: PlanTokens?
    var expiry = Date.distantPast
    var confirmed = false
    var verifiedModel: String?
    var usageChecked: Bool?
    var medium: Bool?
    var model = ""
    var automatic = false
    var enabledAt: Date?

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "VLoad.ChatGPT",
         kSecAttrAccount as String: "local-session"]
    }

    static func load() throws -> Self {
        var query = Self.query
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            let vault = Self()
            try vault.save()
            return vault
        }
        guard status == errSecSuccess, let data = result as? Data,
              let vault = try? JSONDecoder().decode(Self.self, from: data) else { throw PlanError.storage }
        return vault
    }

    func save() throws {
        let values: [String: Any] = [
            kSecValueData as String: try JSONEncoder().encode(self),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        var status = SecItemUpdate(Self.query as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(Self.query.merging(values) { _, new in new } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw PlanError.storage }
    }
}

private final class NoPlanRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

@MainActor
final class PlanSession: ObservableObject {
    static let shared = PlanSession()
    @Published private var vault: PlanVault?
    @Published private(set) var models: [PlanModel] = []
    @Published private(set) var busy = false
    @Published var status = ""
    private let network: URLSession
    private let readVault: () throws -> PlanVault
    private let writeVault: (PlanVault) throws -> Void
    private var operation: Task<Void, Never>?
    var loggedIn: Bool { vault?.tokens != nil }
    var registrations: [String] { vault?.accounts.map(\.id) ?? [] }
    var accountNumber: Int { (registrations.firstIndex(of: vault?.active ?? "") ?? 0) + 1 }
    var model: String { vault?.model ?? "" }
    var confirmed: Bool { vault?.confirmed == true }
    var tested: Bool { loggedIn && confirmed && !model.isEmpty && vault?.verifiedModel == model }
    var ready: Bool { tested && vault?.usageChecked == true }
    var supportsMedium: Bool { models.first(where: { $0.id == model })?.supportsMedium == true }
    var medium: Bool { supportsMedium && vault?.medium == true }
    var automatic: Bool { ready && vault?.automatic == true }
    var automaticSince: Date? { automatic ? vault?.enabledAt : nil }

    init(configuration: URLSessionConfiguration = .ephemeral,
         readVault: @escaping () throws -> PlanVault = PlanVault.load,
         writeVault: @escaping (PlanVault) throws -> Void = { try $0.save() }) {
        network = URLSession(configuration: configuration, delegate: NoPlanRedirects(), delegateQueue: nil)
        self.readVault = readVault
        self.writeVault = writeVault
        reload()
    }

    func reload() {
        guard !busy else { return }
        do { vault = try readVault() }
        catch { vault = nil; models = []; status = PlanError.storage.rawValue }
    }

    private func save(_ value: PlanVault) throws {
        try writeVault(value)
        vault = value
    }

    func settings(model: String? = nil, confirmed: Bool? = nil, automatic: Bool? = nil,
                  usageChecked: Bool? = nil, medium: Bool? = nil) {
        guard var value = vault, !busy else { return }
        if let model, models.contains(where: { $0.slug == model }) {
            value.model = model
            value.medium = false
            value.verifiedModel = nil
            value.automatic = false
        }
        if let confirmed {
            value.confirmed = confirmed
            value.verifiedModel = nil
            value.automatic = false
        }
        if let automatic, ready {
            value.automatic = automatic
            value.enabledAt = automatic ? Date() : nil
        }
        if let usageChecked, tested {
            value.usageChecked = usageChecked
            if !usageChecked { value.automatic = false }
        }
        if let medium, supportsMedium { value.medium = medium }
        if value.verifiedModel == nil { value.usageChecked = false }
        do { try save(value); status = "" }
        catch { status = PlanError.storage.rawValue }
    }

    func perform(_ work: @escaping @MainActor () async throws -> String) {
        guard !busy else { return }
        status = ""
        operation = Task {
            do { status = try await work() }
            catch { status = Self.message(error) }
            operation = nil
        }
    }

    func cancel() { operation?.cancel() }

    static func message(_ error: Error) -> String {
        if error is CancellationError || (error as? URLError)?.code == .cancelled { return "已取消" }
        return (error as? PlanError)?.rawValue ?? "请求未完成，请检查网络或 VPN 后重试。"
    }

    private func oauth(_ fields: [String: String], revoke: Bool = false) async throws -> Data {
        let path = PlanAuthorization.issuer + "/api/accounts/oauth/" + (revoke ? "revoke" : "token")
        var request = URLRequest(url: URL(string: path)!, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(PlanAuthorization.form(fields).utf8)
        let (data, response) = try await network.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 400 { throw PlanError.expired }
        try PlanError.check(status)
        return data
    }

    func login(client: String?, browser: (String, String?) async throws -> (PlanAuthorization, String)) async throws -> String {
        guard !busy, var value = vault, !loggedIn else { throw PlanError.storage }
        busy = true
        defer { busy = false }
        let (auth, target) = try await browser(value.host, client)
        let fields = try auth.exchange(target)
        guard let issued = fields["client_id"] else { throw PlanError.callback }
        let data = try await oauth(fields)
        let tokens = try JSONDecoder().decode(PlanTokens.self, from: data)
        guard let id = tokens.id_token else { throw PlanError.identity }
        let (keys, response) = try await network.data(from: URL(string: PlanAuthorization.issuer + "/.well-known/jwks.json")!)
        try PlanError.check((response as? HTTPURLResponse)?.statusCode ?? 0)
        let subject = try auth.verify(id, keys: keys, issued: issued)
        if let known = value.accounts.first(where: { $0.id == issued }) {
            guard known.subject == subject else { throw PlanError.identity }
        } else {
            value.accounts.append(.init(id: issued, subject: subject))
        }
        try Task.checkCancellation()
        try save(value)
        _ = try tokens.permissions()
        value.active = issued
        value.tokens = tokens
        value.expiry = Date().addingTimeInterval(tokens.expires_in)
        try save(value)
        return try await catalog()
    }

    func logout() async throws -> String {
        guard !busy, var value = vault, let client = value.active else { throw PlanError.busy }
        busy = true
        defer { busy = false }
        let token = value.tokens?.refresh_token
        value.active = nil
        value.usageChecked = false
        value.medium = false
        value.tokens = nil
        value.confirmed = false
        value.verifiedModel = nil
        value.automatic = false
        value.model = ""
        try save(value)
        models = []
        if let token {
            for attempt in 0...1 {
                do {
                    if attempt == 1 { try await Task.sleep(nanoseconds: 1_000_000_000) }
                    _ = try await oauth(["client_id": client, "token": token, "token_type_hint": "refresh_token"], revoke: true)
                    return "已退出"
                } catch { continue }
            }
        }
        return "已退出本机。远端撤销未确认，可在 ChatGPT 设置中断开连接。"
    }

    private func authorized(_ path: String) async throws -> URLRequest {
        guard var value = vault, let old = value.tokens, let client = value.active else { throw PlanError.expired }
        var access = old.access_token
        _ = try old.permissions()
        if value.expiry.timeIntervalSinceNow < 90 {
            guard let refresh = old.refresh_token else { throw PlanError.expired }
            let data = try await oauth(["client_id": client, "refresh_token": refresh,
                                        "grant_type": "refresh_token", "resource": PlanAuthorization.resource])
            let new = try JSONDecoder().decode(PlanTokens.self, from: data)
            value.tokens = PlanTokens(access_token: new.access_token, refresh_token: new.refresh_token ?? refresh,
                                      id_token: old.id_token, expires_in: new.expires_in,
                                      scope: try new.permissions(previous: old.scope), token_type: new.token_type)
            value.expiry = Date().addingTimeInterval(new.expires_in)
            try save(value)
            access = new.access_token
        }
        try Task.checkCancellation()
        var request = URLRequest(url: URL(string: PlanAuthorization.resource + path)!)
        request.setValue("Bearer " + access, forHTTPHeaderField: "Authorization")
        return request
    }

    func refresh() async throws -> String {
        guard !busy else { throw PlanError.busy }
        busy = true
        defer { busy = false }
        return try await guardedRequest { try await self.catalog() }
    }

    private func catalog() async throws -> String {
        let request = try await authorized("/models")
        let (data, response) = try await network.data(for: request)
        try PlanError.check((response as? HTTPURLResponse)?.statusCode ?? 0)
        models = try JSONDecoder().decode(PlanModel.Catalog.self, from: data).visible
        if !model.isEmpty && !models.contains(where: { $0.slug == model }) { try invalidateModel() }
        guard !models.isEmpty else { throw PlanError.model }
        return "已获取 \(models.count) 个可用模型"
    }

    private func invalidateModel() throws {
        if var value = vault {
            value.verifiedModel = nil
            value.usageChecked = false
            value.model = ""
            value.automatic = false
            try save(value)
        }
        throw PlanError.model
    }

    func probe() async throws -> String {
        let result = try await guardedRequest { try await self.send("请只回复「连接成功」。", probe: true) }
        guard var value = vault else { throw PlanError.storage }
        value.verifiedModel = model
        try save(value)
        return "\(model) · 已完整接收\n\(result)"
    }

    func reply(_ input: String) async throws -> String {
        try await guardedRequest { try await self.send(input, probe: false) }
    }

    // A terminal authorization or allowance failure must stop unattended requests
    // for later workouts too. A transient transport interruption can be retried.
    private func guardedRequest(_ work: () async throws -> String) async throws -> String {
        do { return try await work() }
        catch let error as PlanError where [.denied, .expired, .quota].contains(error) {
            if var value = vault {
                value.automatic = false
                value.enabledAt = nil
                value.usageChecked = false
                value.verifiedModel = nil
                if error != .quota { value.confirmed = false }
                do { try save(value) }
                catch { vault = nil; models = []; throw PlanError.storage }
            }
            status = error.rawValue
            throw error
        }
    }

    private func send(_ input: String, probe: Bool) async throws -> String {
        guard !busy else { throw PlanError.busy }
        guard confirmed else { throw PlanError.cost }
        guard !model.isEmpty, probe || ready else { throw PlanError.model }
        busy = true
        defer { busy = false }
        if models.isEmpty { _ = try await catalog() }
        guard models.contains(where: { $0.slug == model }) else { throw PlanError.model }
        var request = try await authorized("/responses")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = [
            "model": model, "input": [["role": "user", "content": input]], "store": false, "stream": true
        ]
        if medium { body["reasoning"] = ["effort": "medium"] }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (bytes, response) = try await network.bytes(for: request)
        defer { bytes.task.cancel() }
        var stream = PlanStream()
        do {
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status != 200 {
                var body = Data()
                for try await byte in bytes.prefix(16_384) { body.append(byte) }
                let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
                let code = (json?["error"] as? [String: Any])?["code"] as? String
                try PlanError.check(status, code: code)
            }
            for try await line in bytes.lines {
                if let text = try stream.consume(line) { return text }
            }
            throw PlanError.interrupted
        } catch PlanError.model { try invalidateModel(); throw PlanError.model }
    }
}

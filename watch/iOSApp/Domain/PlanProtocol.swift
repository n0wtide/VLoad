import Foundation
import CryptoKit
import Security

enum PlanError: String, LocalizedError {
    case callback = "浏览器回调无效或已超时，请重新登录。"
    case identity = "无法核验账号，请重新登录。"
    case denied = "未授权使用 ChatGPT 订阅额度。"
    case storage = "无法访问本机钥匙串，请解锁后重试。"
    case expired = "授权已失效，请重新登录。"
    case cost = "请先在 ChatGPT 核对并关闭额外 credits。"
    case quota = "订阅额度受限或暂不可用，请查看 ChatGPT 用量。"
    case model = "请刷新列表并重新选择可用模型。"
    case interrupted = "未收到完整回复，可以稍后重试。"
    case invalid = "回复格式有误，已保留原文。"
    case busy = "另一项请求进行中，请稍后再试。"
    var errorDescription: String? { rawValue }

    static func check(_ status: Int, code: String? = nil) throws {
        if code?.hasPrefix("subscription_sharing_usage_") == true || status == 429 { throw PlanError.quota }
        if code == "model_not_found" || status == 404 { throw PlanError.model }
        switch status {
        case 200: return
        case 401: throw PlanError.expired
        case 403: throw PlanError.denied
        default: throw PlanError.interrupted
        }
    }
}

struct PlanModel: Decodable, Identifiable {
    let slug: String
    let display_name: String
    let visibility: String
    let supportsMedium: Bool

    private enum Keys: CodingKey { case slug, display_name, visibility, supported_reasoning_levels }
    init(from decoder: Decoder) throws {
        struct Level: Decodable { let effort: String }
        let values = try decoder.container(keyedBy: Keys.self)
        slug = try values.decode(String.self, forKey: .slug)
        display_name = try values.decode(String.self, forKey: .display_name)
        visibility = try values.decode(String.self, forKey: .visibility)
        let levels = (try? values.decode([Level].self, forKey: .supported_reasoning_levels))?.map(\.effort)
            ?? (try? values.decode([String].self, forKey: .supported_reasoning_levels)) ?? []
        supportsMedium = levels.contains("medium")
    }
    var id: String { slug }
    struct Catalog: Decodable {
        let models: [PlanModel]
        var visible: [PlanModel] { models.filter { $0.visibility == "list" && !$0.slug.isEmpty } }
    }
}

struct PlanStream {
    private var text = ""

    mutating func consume(_ line: String) throws -> String? {
        try Task.checkCancellation()
        guard line.hasPrefix("data:") else { return nil }
        let data = Data(line.dropFirst(5).utf8)
        guard let event = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = event["type"] as? String else { throw PlanError.interrupted }
        switch type {
        case "response.output_text.delta":
            guard let delta = event["delta"] as? String, text.utf8.count + delta.utf8.count <= 256_000
            else { throw PlanError.interrupted }
            text += delta
        case "response.completed":
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw PlanError.interrupted }
            return text
        case "error", "response.failed", "response.incomplete":
            let response = event["response"] as? [String: Any] ?? event
            let error = response["error"] as? [String: Any] ?? response
            try PlanError.check(400, code: error["code"] as? String)
        default: break
        }
        return nil
    }
}

struct PlanAuthorization {
    static let issuer = "https://auth.openai.com"
    static let resource = "https://api.openai.com/v1"
    let verifier = random()
    let nonce = random()
    let state = random()
    let redirect: String
    let client: String?

    private static func random() -> String {
        Data((0..<32).map { _ in UInt8.random(in: .min ... .max) }).base64URL
    }

    static func form(_ values: [String: String]) -> String {
        values.map { key, value in
            key + "=" + (value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")
        }.joined(separator: "&")
    }

    func url(host: String) throws -> URL {
        var params = [
            "client_id": client ?? "dynamic_agent_client", "ext_agent_host_id": host,
            "response_type": "code", "redirect_uri": redirect, "resource": Self.resource,
            "state": state, "nonce": nonce, "code_challenge_method": "S256",
            "code_challenge": Data(SHA256.hash(data: Data(verifier.utf8))).base64URL,
            "scope": "openid profile email offline_access resource.invoke chatgpt.tokens.use.direct"
        ]
        if client == nil { params["agent_name_hint"] = "VLoad" }
        guard let url = URL(string: Self.issuer + "/api/accounts/authorize?" + Self.form(params))
        else { throw PlanError.callback }
        return url
    }

    func exchange(_ target: String) throws -> [String: String] {
        guard target.hasPrefix("/auth/callback?"),
              let items = URLComponents(string: target)?.queryItems else { throw PlanError.callback }
        var fields = [String: String]()
        for item in items {
            guard fields[item.name] == nil else { throw PlanError.callback }
            fields[item.name] = item.value ?? ""
        }
        guard fields["state"] == state else { throw PlanError.callback }
        guard fields["error"] == nil else { throw PlanError.denied }
        guard let issued = fields["client_id"] ?? client, !issued.isEmpty, issued != "dynamic_agent_client",
              client == nil || client == issued, let code = fields["code"], !code.isEmpty
        else { throw PlanError.callback }
        return ["client_id": issued, "code": code, "code_verifier": verifier, "redirect_uri": redirect,
                "grant_type": "authorization_code", "resource": Self.resource]
    }

    // Security expects a PKCS#1 RSA public key, while the issuer publishes n and e.
    private func publicKey(_ jwk: [String: String]) throws -> SecKey {
        func der(_ type: UInt8, _ bytes: Data) -> Data {
            let n = bytes.count
            let length: [UInt8] = n < 128 ? [UInt8(n)] : n < 256 ? [129, UInt8(n)] :
                [130, UInt8(n >> 8), UInt8(n & 255)]
            return Data([type] + length) + bytes
        }
        func integer(_ key: String) throws -> Data {
            guard let encoded = jwk[key], let bytes = Data(url64: encoded), let first = bytes.first,
                  bytes.count <= 1024 else { throw PlanError.identity }
            return der(2, first >= 128 ? Data([0]) + bytes : bytes)
        }
        let data = try der(48, integer("n") + integer("e"))
        let attrs = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPublic] as CFDictionary
        guard let key = SecKeyCreateWithData(data as CFData, attrs, nil) else { throw PlanError.identity }
        return key
    }

    func verify(_ token: String, keys: Data, issued: String) throws -> String {
        let parts = token.split(separator: ".").map(String.init)
        guard parts.count == 3, let header = Data(url64: parts[0]), let payload = Data(url64: parts[1]),
              let signature = Data(url64: parts[2]),
              let info = try JSONSerialization.jsonObject(with: header) as? [String: Any],
              info["alg"] as? String == "RS256", let kid = info["kid"] as? String,
              let set = try JSONSerialization.jsonObject(with: keys) as? [String: Any],
              let jwks = set["keys"] as? [[String: Any]],
              let key = jwks.first(where: { $0["kid"] as? String == kid && $0["kty"] as? String == "RSA" })
        else { throw PlanError.identity }
        let rsa = try publicKey(key.compactMapValues { $0 as? String })
        let signed = Data((parts[0] + "." + parts[1]).utf8)
        guard SecKeyVerifySignature(rsa, .rsaSignatureMessagePKCS1v15SHA256, signed as CFData, signature as CFData, nil),
              let claims = try JSONSerialization.jsonObject(with: payload) as? [String: Any],
              claims["iss"] as? String == Self.issuer, claims["nonce"] as? String == nonce,
              claims["aud"] as? String == issued || claims["aud"] as? [String] == [issued],
              let expiry = claims["exp"] as? Double, expiry > Date().timeIntervalSince1970,
              let subject = claims["sub"] as? String, !subject.isEmpty else { throw PlanError.identity }
        return subject
    }
}

private extension Data {
    var base64URL: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    init?(url64: String) {
        let base = url64.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        self.init(base64Encoded: base + String(repeating: "=", count: (4 - base.count % 4) % 4))
    }
}

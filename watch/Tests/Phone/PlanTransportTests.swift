import Foundation

// Intercept every URL on this session. The test must never reach a live account or the Keychain.
private final class PlanTransport: URLProtocol {
    struct Response {
        let url: String
        let status: Int
        let body: String
        let bearer: String?
        let model: String
        let medium: Bool

        init(_ path: String, _ status: Int, _ body: String, bearer: String? = nil,
             model: String = "example", medium: Bool = false) {
            url = ["/token", "/revoke"].contains(path) ? "https://auth.openai.com/api/accounts/oauth" + path :
                "https://api.openai.com/v1" + path
            self.status = status
            self.body = body
            self.bearer = bearer
            self.model = model
            self.medium = medium
        }
    }

    private static let lock = NSLock()
    private static var queue = [Response]()
    static func expect(_ responses: [Response]) {
        lock.lock()
        defer { lock.unlock() }
        check(queue.isEmpty, "all expected requests must be issued")
        queue = responses
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        Self.lock.lock()
        check(!Self.queue.isEmpty, "unexpected request, retry or fallback")
        let expected = Self.queue.removeFirst()
        Self.lock.unlock()
        check(request.url?.absoluteString == expected.url, "direct subscription endpoint only")
        check(request.value(forHTTPHeaderField: "Authorization") == expected.bearer.map { "Bearer " + $0 },
              "refresh uses no bearer and requests use the rotated access token")
        if expected.url.hasSuffix("/responses") {
            let body = request.httpBody ?? readBody()
            let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
            check(request.httpMethod == "POST" && json?["stream"] as? Bool == true &&
                  json?["store"] as? Bool == false && json?["model"] as? String == expected.model,
                  "stream only, no storage, selected model only")
            if expected.medium {
                check((json?["reasoning"] as? [String: String]) == ["effort": "medium"], "requested effort")
            } else {
                check(json?["reasoning"] == nil, "omit unrequested reasoning effort")
            }
        }
        let mime = expected.url.hasSuffix("/responses") ? "text/event-stream" : "application/json"
        let response = HTTPURLResponse(url: request.url!, statusCode: expected.status, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": mime])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(expected.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    private func readBody() -> Data {
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while true {
            let length = stream.read(&buffer, maxLength: 1024)
            guard length > 0 else { return data }
            data.append(contentsOf: buffer.prefix(length))
        }
    }
}

@MainActor
enum PlanTransportTests {
    static func run() async throws {
        var vault = PlanVault()
        vault.active = "fixture"
        vault.tokens = PlanTokens(access_token: "old", refresh_token: "first", id_token: nil, expires_in: 60,
                                  scope: "resource.invoke chatgpt.tokens.use.direct", token_type: "Bearer")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [PlanTransport.self]
        let plan = PlanSession(configuration: configuration, readVault: { vault }, writeVault: { vault = $0 })
        let denied = await rejects("cost not verified") { try await plan.probe() }
        check(denied as? PlanError == .cost, "zero requests before fee confirmation")
        let rotation = #"{"token_type":"Bearer","access_token":"new","refresh_token":"second","expires_in":3600}"#
        let catalog = #"{"models":[{"slug":"example","display_name":"Example","visibility":"list"}]}"#
        PlanTransport.expect([.init("/token", 200, rotation), .init("/models", 200, catalog, bearer: "new")])
        _ = try await plan.refresh()
        check(vault.tokens?.refresh_token == "second" && vault.expiry > Date(), "persist refresh before use")
        plan.settings(model: "example", confirmed: true)
        let partial = "data: {\"type\":\"response.output_text.delta\",\"delta\":\"ok\"}\n\n"
        let complete = partial + "data: {\"type\":\"response.completed\"}\n\n"
        PlanTransport.expect([.init("/responses", 200, partial, bearer: "new")])
        let interrupted = await rejects("interrupted stream") { try await plan.probe() }
        check(interrupted as? PlanError == .interrupted && !plan.tested, "EOF cannot qualify as a successful probe")
        PlanTransport.expect([.init("/responses", 200, complete, bearer: "new")])
        _ = try await plan.probe()
        PlanTransport.expect([])
        check(plan.tested && !plan.ready, "user must verify usage separately")
        await rejects("no personal text before usage check") { try await plan.reply("fixture") }
        plan.settings(usageChecked: true)
        plan.settings(automatic: true)
        let allowed = vault
        check(plan.automatic && plan.ready, "explicit consent")
        try await switchModel(configuration, initial: allowed, originalCatalog: catalog, complete: complete)
        for status in [401, 403, 429] {
            vault = allowed
            plan.reload()
            PlanTransport.expect([.init("/responses", status, "{}", bearer: "new")])
            await rejects("terminal status \(status)") { try await plan.reply("fixture") }
            plan.reload()
            check(!plan.automatic && !plan.ready && !plan.tested, "persisted stop after terminal failure")
            PlanTransport.expect([])
            await rejects("no implicit retry") { try await plan.reply("fixture") }
        }
        vault = allowed
        vault.expiry = .distantPast
        plan.reload()
        PlanTransport.expect([.init("/token", 400, #"{"error":"invalid_grant"}"#)])
        let refresh = await rejects("revoked refresh") { try await plan.reply("fixture") }
        check(refresh as? PlanError == .expired && !plan.automatic, "invalid refresh cannot send training content")
        PlanTransport.expect([])
    }

    private static func switchModel(_ configuration: URLSessionConfiguration, initial: PlanVault,
                                    originalCatalog: String, complete: String) async throws {
        var saved = initial
        @MainActor func reopen() -> PlanSession {
            PlanSession(configuration: configuration, readVault: { saved }, writeVault: { saved = $0 })
        }
        let plan = reopen()
        check(plan.model == "example" && plan.automatic, "restore previously verified selection")
        let expanded = """
        {"models":[{"slug":"example","display_name":"Example","visibility":"list"},
                   {"slug":"next","display_name":"Next","visibility":"list","supported_reasoning_levels":["medium"]}]}
        """
        PlanTransport.expect([.init("/models", 200, expanded, bearer: "new")])
        _ = try await plan.refresh()
        check(plan.automatic && plan.model == "example", "catalog refresh never switches models")
        plan.settings(model: "next")
        plan.settings(medium: true)
        PlanTransport.expect([])
        check(plan.medium && !plan.tested && !plan.automatic && !plan.ready, "switch resets previous consent")
        await rejects("must probe new model") { try await plan.reply("fixture") }
        let reply = PlanTransport.Response("/responses", 200, complete, bearer: "new", model: "next", medium: true)
        PlanTransport.expect([reply])
        _ = try await plan.probe()
        let restarted = reopen()
        check(restarted.tested && !restarted.ready, "restart cannot bypass usage check")
        PlanTransport.expect([])
        await rejects("usage not checked on new model") { try await restarted.reply("fixture") }
        restarted.settings(usageChecked: true)
        check(!restarted.automatic, "checking usage does not opt in to automatic requests")
        restarted.settings(automatic: true)
        PlanTransport.expect([.init("/models", 200, expanded, bearer: "new"), reply])
        check(try await restarted.reply("fixture") == "ok", "reload capabilities before first reply")

        PlanTransport.expect([.init("/models", 200, originalCatalog, bearer: "new")])
        let removed = await rejects("selected model removed") { try await restarted.refresh() }
        check(removed as? PlanError == .model && reopen().model.isEmpty && !restarted.automatic,
              "persist removed selection without fallback")
        PlanTransport.expect([])
        await rejects("do not send to remaining model") { try await restarted.reply("fixture") }
        PlanTransport.expect([.init("/revoke", 200, "{}")])
        _ = try await restarted.logout()
        let signedOut = reopen()
        check(!signedOut.loggedIn && !signedOut.confirmed && !signedOut.ready && !signedOut.automatic,
              "logout clears tokens and consent across restart")
        PlanTransport.expect([])
        await rejects("no request after logout") { try await signedOut.reply("fixture") }
    }
}

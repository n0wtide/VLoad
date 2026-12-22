import Foundation

enum PlanTests {
    static func run() async throws {
        let redirect = "http://127.0.0.1:45678/auth/callback"
        let auth = PlanAuthorization(redirect: redirect, client: nil)
        let callback = "/auth/callback?state=\(auth.state)&code=test&client_id=issued"
        let exchange = try auth.exchange(callback)
        check(exchange["client_id"] == "issued" && exchange["redirect_uri"] == redirect, "issued client and exact callback")
        await rejects("state mismatch") { try auth.exchange("/auth/callback?state=wrong&code=test") }
        await rejects("duplicate field") { try auth.exchange(callback + "&state=second") }
        await rejects("no client") { try auth.exchange("/auth/callback?state=\(auth.state)&code=x") }
        let returning = PlanAuthorization(redirect: redirect, client: "existing")
        await rejects("wrong account") {
            try returning.exchange("/auth/callback?state=\(returning.state)&client_id=other&code=x")
        }
        func tokens(_ scope: String?) -> PlanTokens {
            PlanTokens(access_token: "fixture", refresh_token: nil, id_token: nil, expires_in: 60,
                       scope: scope, token_type: "Bearer")
        }
        let grant = "resource.invoke chatgpt.tokens.use.direct"
        await rejects("identity only") { try tokens("openid").permissions() }
        await rejects("missing scope") { try tokens(nil).permissions() }
        await rejects("scope withdrawn") { try tokens("openid").permissions(previous: grant) }
        check(try tokens(nil).permissions(previous: grant) == grant, "refresh retains grant if omitted")
        let catalog = #"{"models":[{"slug":"a","display_name":"A","visibility":"hide"},{"slug":"b","display_name":"B","visibility":"list"}]}"#
        let models = try JSONDecoder().decode(PlanModel.Catalog.self, from: Data(catalog.utf8))
        check(models.visible.map(\.id) == ["b"], "only visible account models")
        check(!models.visible[0].supportsMedium, "omit unsupported reasoning effort")
        let future = #"{"slug":"future","display_name":"Future","visibility":"list","supported_reasoning_levels":[{"effort":"medium"}]}"#
        check(try JSONDecoder().decode(PlanModel.self, from: Data(future.utf8)).supportsMedium, "catalog-driven effort")
        for status in [401, 403, 404, 429, 500] {
            await rejects("non-success status") { try PlanError.check(status) }
        }
        var stream = PlanStream()
        let delta = #"data: {"type":"response.output_text.delta","delta":"你好"}"#
        let complete = #"data: {"type":"response.completed"}"#
        check(try stream.consume(delta) == nil, "partial response must not be returned")
        check(try stream.consume(complete) == "你好", "terminal event releases text")
        let quota = await rejects("late failure") {
            try stream.consume(#"data: {"type":"response.failed","response":{"error":{"code":"subscription_sharing_usage_limit_exceeded"}}}"#)
        }
        check(quota as? PlanError == .quota, "quota error must stop")
        await rejects("incomplete") { try stream.consume(#"data: {"type":"response.incomplete"}"#) }
        await rejects("cancelled") {
            try await Task {
                withUnsafeCurrentTask { $0?.cancel() }
                var cancelled = PlanStream()
                return try cancelled.consume(delta)
            }.value
        }
    }
}

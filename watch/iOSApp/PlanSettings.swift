import SwiftUI
import SafariServices
import Network

private struct PlanBrowser: UIViewControllerRepresentable, Identifiable {
    let id = UUID()
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

// Keep Safari over the app while the one-shot listener is bound to IPv4 loopback.
@MainActor
private final class LoginCallback: ObservableObject {
    @Published var browser: PlanBrowser?
    private var listener: NWListener?
    private var attempt: PlanAuthorization?
    private var deadline: Task<Void, Never>?
    private var pending: CheckedContinuation<(PlanAuthorization, String), Error>?

    func open(host: String, client: String?) async throws -> (PlanAuthorization, String) {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let server = try NWListener(using: parameters)
        listener = server
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                pending = continuation
                deadline = Task { [weak self] in
                    try? await Task.sleep(nanoseconds: 180_000_000_000)
                    if !Task.isCancelled { self?.finish(.failure(PlanError.callback)) }
                }
                server.stateUpdateHandler = { [weak self, weak server] state in
                    Task { @MainActor in
                        guard let self, let server, server === self.listener else { return }
                        switch state {
                        case .ready:
                            guard let port = server.port else { self.finish(.failure(PlanError.callback)); return }
                            let auth = PlanAuthorization(redirect: "http://127.0.0.1:\(port.rawValue)/auth/callback", client: client)
                            self.attempt = auth
                            do { self.browser = PlanBrowser(url: try auth.url(host: host)) }
                            catch { self.finish(.failure(error)) }
                        case .failed: self.finish(.failure(PlanError.callback))
                        default: break
                        }
                    }
                }
                server.newConnectionHandler = { [weak self] connection in
                    Task { @MainActor in
                        guard let self, let auth = self.attempt else { connection.cancel(); return }
                        self.receive(connection, auth: auth)
                    }
                }
                server.start(queue: .main)
            }
        } onCancel: {
            Task { @MainActor in self.cancel() }
        }
    }

    private func receive(_ connection: NWConnection, auth: PlanAuthorization, buffer: Data = Data()) {
        if buffer.isEmpty { connection.start(queue: .main) }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, done, error in
            Task { @MainActor in
                guard let self, self.attempt?.state == auth.state, error == nil, let data,
                      data.count + buffer.count <= 16_384 else { connection.cancel(); return }
                let bytes = buffer + data
                let request = String(decoding: bytes, as: UTF8.self)
                guard request.contains("\r\n\r\n") else {
                    if done { connection.cancel() } else { self.receive(connection, auth: auth, buffer: bytes) }
                    return
                }
                let parts = request.prefix(while: { !$0.isNewline }).split(separator: " ")
                guard parts.count == 3, parts[0] == "GET", parts[1].hasPrefix("/auth/callback?"),
                      let port = URL(string: auth.redirect)?.port,
                      request.lowercased().contains("\r\nhost: 127.0.0.1:\(port)\r\n")
                else { connection.cancel(); return }
                let target = String(parts[1])
                do { _ = try auth.exchange(target) }
                catch PlanError.denied { connection.cancel(); self.finish(.failure(PlanError.denied)); return }
                catch { connection.cancel(); return }
                let reply = "HTTP/1.1 200 OK\r\nCache-Control: no-store\r\nConnection: close\r\nContent-Length: 2\r\n\r\nOK"
                connection.send(content: Data(reply.utf8), completion: .contentProcessed { _ in connection.cancel() })
                self.finish(.success((auth, target)))
            }
        }
    }

    func cancel() { finish(.failure(CancellationError())) }

    private func finish(_ result: Result<(PlanAuthorization, String), Error>) {
        listener?.cancel()
        listener = nil
        attempt = nil
        deadline?.cancel()
        deadline = nil
        browser = nil
        pending?.resume(with: result)
        pending = nil
    }
}

@MainActor
struct PlanSettings: View {
    @StateObject private var callback = LoginCallback()
    @ObservedObject private var plan = PlanSession.shared

    var body: some View {
        Form {
            Section {
                if plan.loggedIn {
                    Text("ChatGPT 账号 \(plan.accountNumber) · 已授权订阅")
                    Button("退出登录", role: .destructive) { plan.perform { try await plan.logout() } }
                } else {
                    ForEach(Array(plan.registrations.enumerated()), id: \.element) { index, client in
                        Button("继续使用账号 \(index + 1)") { login(client) }
                    }
                    Button("Continue with ChatGPT") { login(nil) }
                        .buttonStyle(.borderedProminent)
                }
            } footer: {
                Text("个人项目验证。通过 Safari 登录，凭证只存在本机钥匙串。退出后可切换账号。")
            }.disabled(plan.busy)
            if plan.loggedIn {
                Section {
                    Link("在 ChatGPT 核对用量", destination: URL(string: "https://chatgpt.com/settings/usage")!)
                    Toggle("已关闭超额使用 credits", isOn: Binding(get: { plan.confirmed }, set: { plan.settings(confirmed: $0) }))
                } footer: {
                    Text("只用个人订阅内额度。请在 ChatGPT 关闭应用超额使用 credits。建议将 VLoad 限额设为低于 100%，作为额外保护。本机无法读取该设置，变更后请重新核对。")
                }.disabled(plan.busy)
                Section {
                    Picker("模型", selection: Binding(get: { plan.model }, set: { plan.settings(model: $0) })) {
                        Text("请选择").tag("")
                        if !plan.model.isEmpty && plan.models.isEmpty { Text(plan.model).tag(plan.model) }
                        ForEach(plan.models) { Text($0.display_name).tag($0.slug) }
                    }
                    Button("刷新可用模型") { plan.perform { try await plan.refresh() } }
                    if plan.supportsMedium {
                        Toggle("中等推理强度", isOn: Binding(get: { plan.medium }, set: { plan.settings(medium: $0) }))
                    }
                    Button("发送一句测试文字") { plan.perform { try await plan.probe() } }
                        .disabled(!plan.confirmed || plan.model.isEmpty)
                } footer: {
                    Text("仅发送「请只回复『连接成功』。」切换模型后请重新测试。")
                }.disabled(plan.busy)
            }
            if plan.busy {
                HStack { ProgressView(); Spacer(); Button("取消") { plan.cancel() } }
            }
            if plan.tested {
                Section {
                    Toggle("已核对测试只使用订阅内额度", isOn: Binding(get: { plan.ready }, set: {
                        plan.settings(usageChecked: $0)
                    }))
                } footer: {
                    Text("请在 ChatGPT 用量页确认后再启用训练复盘。若用量来源不明确，请继续使用离线手记。")
                }.disabled(plan.busy)
            }
            if plan.ready {
                Section {
                    Toggle("训练后自动定制五问", isOn: Binding(get: { plan.automatic }, set: { enabled in
                        plan.settings(automatic: enabled)
                        if enabled { RecapNotifications.shared.requestPermission() }
                    }))
                } footer: {
                    Text("消耗订阅额度。发送本场和最近三场训练摘要、已确认反馈、待了解的恢复情况及分类名。清单就绪时通知。无网或拒绝通知仍可手动进入复盘。")
                }.disabled(plan.busy)
            }
            if !plan.status.isEmpty { Text(plan.status) }
        }
        .navigationTitle("复盘与订阅")
        .sheet(item: $callback.browser, onDismiss: { callback.cancel() }) { $0 }
        .onAppear {
            plan.reload()
            if plan.loggedIn && plan.models.isEmpty { plan.perform { try await plan.refresh() } }
        }
    }

    private func login(_ client: String?) {
        plan.perform { try await plan.login(client: client, browser: callback.open) }
    }
}

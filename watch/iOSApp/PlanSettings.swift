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
    @State private var choosingModel = false
    @State private var confirmAutomatic = false
    @State private var usageChecked = false
    @State private var showVerification = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if plan.loggedIn {
                    if !plan.ready || showVerification { verification }
                    else { connected }
                } else {
                    signIn
                }
                if plan.busy {
                    HStack {
                        ProgressView()
                        Spacer()
                        Button("取消") { plan.cancel() }
                    }
                } else if !plan.status.isEmpty && (!plan.loggedIn || (plan.ready && !showVerification)) {
                    Text(plan.status).font(.callout).textSelection(.enabled)
                }
                VoiceSettings().padding(.top, 14)
            }.padding(20)
        }
        .phonePage().tint(Ink.accent)
        .navigationTitle(plan.loggedIn && (!plan.ready || showVerification) ? "核对订阅用量" : "复盘与订阅")
        .navigationBarTitleDisplayMode(.large)
        .toolbar(.visible, for: .navigationBar).toolbar(.hidden, for: .tabBar)
        .toolbar {
            if plan.loggedIn {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("刷新可用模型") { refresh() }
                        if plan.ready {
                            Button(showVerification ? "返回设置" : "重新核对用量") {
                                showVerification.toggle()
                                usageChecked = false
                            }
                        }
                        Button("退出登录", role: .destructive) {
                            showVerification = false
                            plan.perform { try await plan.logout() }
                        }
                    } label: { Image(systemName: "ellipsis") }.disabled(plan.busy)
                }
            }
        }
        .sheet(item: $callback.browser, onDismiss: { callback.cancel() }) { browser in
            browser.ignoresSafeArea()
        }
        .sheet(isPresented: $choosingModel) {
            ModelSheet(plan: plan).presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $confirmAutomatic) {
            RecapConsent(automatic: true) {
                plan.settings(automatic: true)
                if plan.automatic { RecapNotifications.shared.requestPermission() }
            }
        }
        .onChange(of: plan.model) { _ in usageChecked = false }
        .onChange(of: plan.tested) { _ in usageChecked = false }
        .onAppear {
            plan.reload()
            if plan.loggedIn && plan.models.isEmpty { refresh() }
        }
    }

    private var signIn: some View {
        VStack(spacing: 14) {
            ForEach(Array(plan.registrations.enumerated()), id: \.element) { index, client in
                Button("继续使用账号 \(index + 1)") { login(client) }.buttonStyle(PhoneAction(primary: false))
            }
            Button { login(nil) } label: {
                Text("Continue with ChatGPT").font(.headline)
                    .foregroundStyle(Ink.canvas).frame(maxWidth: .infinity, minHeight: 54)
                    .background(Ink.text, in: Capsule())
            }
            Text("仅使用 ChatGPT 订阅额度").font(.footnote).foregroundStyle(Ink.muted)
        }.disabled(plan.busy)
    }

    private var modelButton: some View {
        Button { choosingModel = true } label: {
            SettingRow(title: "模型", value: plan.model.isEmpty ? "请选择" : plan.model)
        }.buttonStyle(.plain)
    }

    private var usageLink: some View {
        Link(destination: URL(string: "https://chatgpt.com/settings/usage")!) {
            HStack {
                Text("ChatGPT").font(.headline).foregroundStyle(Ink.text)
                if plan.ready { Image(systemName: "checkmark.circle.fill").font(.footnote) }
                Spacer()
                Text(plan.ready ? "查看用量" : "用量设置").font(.subheadline)
                Image(systemName: "arrow.up.right.square")
            }.frame(minHeight: 58).contentShape(Rectangle())
        }
    }

    private var connected: some View {
        Group {
            SettingGroup {
                usageLink
                Divider()
                modelButton
                if plan.supportsMedium {
                    Divider()
                    Toggle("中等推理强度", isOn: Binding(get: { plan.medium }, set: { plan.settings(medium: $0) }))
                        .frame(minHeight: 58)
                }
            }
            SettingGroup {
                Toggle("训练后自动定制五问", isOn: Binding(get: { plan.automatic }, set: { value in
                    if value { confirmAutomatic = true } else { plan.settings(automatic: false) }
                })).frame(minHeight: 58)
            }
        }.disabled(plan.busy)
    }

    private var verification: some View {
        Group {
            SettingGroup {
                usageLink
                Divider()
                check("已关闭超额使用 credits", selected: plan.confirmed) {
                    plan.settings(confirmed: !plan.confirmed)
                }
            }
            SettingGroup {
                modelButton
                Divider()
                HStack {
                    if plan.tested { Image(systemName: "checkmark.circle.fill").foregroundStyle(Ink.accent) }
                    Button(plan.tested ? "重新测试" : "发送测试文字") {
                        usageChecked = false
                        plan.perform { try await plan.probe() }
                    }.disabled(!plan.confirmed || plan.model.isEmpty)
                    Spacer()
                }.frame(minHeight: 58)
                if !plan.tested {
                    Text("仅发送「请只回复『连接成功』。」").font(.footnote)
                        .foregroundStyle(Ink.muted).padding(.bottom, 16)
                }
            }
            if !plan.busy && !plan.status.isEmpty {
                Text(plan.status).font(.callout).textSelection(.enabled)
            }
            if plan.tested {
                check("已核对测试只使用订阅内额度", selected: usageChecked) { usageChecked.toggle() }
                Button("完成") {
                    plan.settings(usageChecked: true)
                    showVerification = false
                    usageChecked = false
                }.buttonStyle(PhoneAction()).disabled(!usageChecked)
            }
        }.disabled(plan.busy)
    }

    private func check(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3).foregroundStyle(selected ? Ink.accent : Ink.muted)
                Text(title).foregroundStyle(Ink.text).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }.frame(minHeight: 58).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityValue(selected ? "已确认" : "待确认")
    }

    private func refresh() {
        plan.perform { _ = try await plan.refresh(); return "" }
    }

    private func login(_ client: String?) {
        plan.perform { _ = try await plan.login(client: client, browser: callback.open); return "" }
    }
}

@MainActor
private struct ModelSheet: View {
    @ObservedObject var plan: PlanSession
    @State private var selection = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("选择模型").font(.title2.bold())
                Spacer()
                Button {
                    plan.perform { _ = try await plan.refresh(); return "" }
                } label: { Image(systemName: "arrow.clockwise").frame(width: 44, height: 44) }
                .accessibilityLabel("刷新可用模型")
            }
            if plan.busy { ProgressView() }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(plan.models) { model in
                        Button {
                            selection = model.id
                        } label: {
                            HStack {
                                Text(model.display_name).multilineTextAlignment(.leading)
                                Spacer()
                                if selection == model.id { Image(systemName: "checkmark") }
                                else if model.id == plan.model { Text("当前").font(.footnote).foregroundStyle(Ink.muted) }
                            }.frame(minHeight: 58).contentShape(Rectangle())
                                .foregroundStyle(selection == model.id ? Ink.accent : Ink.text)
                        }.buttonStyle(.plain)
                        Divider()
                    }
                    if plan.models.isEmpty && !plan.busy {
                        Text(plan.status.isEmpty ? "暂无可用模型" : plan.status).foregroundStyle(Ink.secondary)
                    }
                }
            }
            Button(plan.model.isEmpty ? "选择" : "切换并核对用量") {
                if selection != plan.model { plan.settings(model: selection) }
                dismiss()
            }.buttonStyle(PhoneAction())
                .disabled(plan.busy || !plan.models.contains { $0.id == selection } || plan.model == selection)
        }
        .padding(22).phonePage().onAppear { selection = plan.model }
    }
}

struct RecapConsent: View {
    let automatic: Bool
    let accept: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text(automatic ? "开启自动定制五问？" : "发送给 ChatGPT？").font(.title2.bold())
                    Spacer()
                    Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                        .accessibilityLabel("取消")
                }
                Text(automatic ? "训练同步后，自动使用 ChatGPT 订阅额度生成五问。" : "使用订阅额度整理这份复盘。")
                Text(automatic ? "发送本场和最近三场的训练摘要、已确认的反馈、恢复情况和备注类别名。" :
                     "发送本次对话、本场和最近三场的摘要、选附的早期场次、已确认的反馈、恢复情况和类别名。")
                    .foregroundStyle(Ink.secondary)
                Button(automatic ? "允许并开启" : "发送") { dismiss(); accept() }
                    .buttonStyle(PhoneAction()).padding(.top)
            }.padding(22)
        }.phonePage().presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
    }
}

import SwiftUI

@MainActor
struct RecapConversation: View {
    @ObservedObject var editor: RecapEditor
    @ObservedObject var speech: RecapSpeech
    let guide: RecapMessage
    @ObservedObject private var plan = PlanSession.shared
    @AppStorage("recap.voice.rate") private var rate = 0.48
    @AppStorage("recap.voice.auto") private var automatic = false
    @State private var request: Task<Void, Never>?
    @State private var extra: String?
    @State private var status = ""
    @State private var expanded = false
    @State private var pendingConsent = false
    @State private var askAfterConsent = false
    @State private var consented = false
    @FocusState private var typing: Bool

    private var entry: Recap { editor.entry }
    private var hasText: Bool {
        !entry.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !entry.userMessages.isEmpty
    }
    private var personal: Bool {
        !entry.testOnly && editor.sessions.contains { $0.id == entry.session && !$0.test }
    }
    private var online: Bool { personal && plan.ready }
    private var canAsk: Bool { entry.rounds < 2 }
    private var earlier: [RecapSession] {
        let available = editor.sessions.filter { !$0.test }
        guard let i = available.firstIndex(where: { $0.id == entry.session }) else { return [] }
        return Array(available.dropFirst(i + 4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if entry.userMessages.isEmpty {
                if entry.session == nil {
                    Text("手记").font(.largeTitle.bold())
                } else {
                    questions
                }
            } else {
                DisclosureGroup("回看五问", isExpanded: $expanded) { questions }
                dialogue
            }
            if !status.isEmpty { Text(status).font(.callout).foregroundStyle(Ink.warning) }
            if request != nil {
                HStack {
                    ProgressView("整理中")
                    Spacer()
                    Button("取消") { request?.cancel() }
                }
            }
            composer
            if online && !earlier.isEmpty {
                Picker("附加更早场次", selection: $extra) {
                    Text("不附加").tag(nil as String?)
                    ForEach(earlier) { Text($0.label).tag(Optional($0.id)) }
                }.pickerStyle(.menu).font(.footnote)
            }
            if personal && !plan.ready {
                NavigationLink { PlanSettings() } label: {
                    SettingRow(title: "复盘与订阅", icon: "text.bubble")
                }
            }
        }
        .sheet(isPresented: $pendingConsent) {
            RecapConsent(automatic: false) {
                consented = true
                submit(ask: askAfterConsent)
            }
        }
        .onChange(of: entry.session) { _ in
            extra = nil
            consented = false
            request?.cancel()
        }
        .onChange(of: plan.ready) { _ in consented = false }
        .onDisappear { request?.cancel() }
    }

    private var questions: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("训练复盘").font(.title.bold())
                Spacer()
                Button { speech.play(guide.text, rate: rate) } label: {
                    Label("听五问", systemImage: "play.fill").font(.subheadline.bold())
                        .padding(.horizontal, 16).frame(minHeight: 44).foregroundStyle(Ink.onAccent)
                        .background(Ink.accent, in: Capsule())
                }
            }
            RecapQuestions(questions: guide.text.components(separatedBy: .newlines))
        }
    }

    private var dialogue: some View {
        ForEach(entry.messages) { message in
            switch message.kind {
            case .checklist, .inference: EmptyView()
            case .user:
                Button { editor.editingOriginals = true } label: {
                    Text(message.text).lineSpacing(5).multilineTextAlignment(.leading)
                        .padding(16).background(Ink.answer, in: RoundedRectangle(cornerRadius: 22))
                        .padding(.leading, 36).frame(maxWidth: .infinity, alignment: .trailing)
                }.buttonStyle(.plain).accessibilityHint("修改原话或添加补述")
            case .question, .summary:
                VStack(alignment: .leading, spacing: 8) {
                    if message.kind == .summary { Text("建议短记").font(.caption).foregroundStyle(Ink.secondary) }
                    Text(message.text).font(message.kind == .question ? .title2.bold() : .body).lineSpacing(4)
                    Button { speech.play(message.text, rate: rate) } label: {
                        Image(systemName: "speaker.wave.2.fill").foregroundStyle(Ink.accent).frame(width: 44, height: 44)
                    }.accessibilityLabel("朗读")
                }
            }
        }
    }

    private var composer: some View {
        VStack(spacing: 10) {
            VStack(spacing: 4) {
                TextField(entry.userMessages.isEmpty ? "写下今天的感受…" : "补充回答…",
                          text: editor.binding(\.input), axis: .vertical)
                    .lineLimit(3...10).focused($typing)
                HStack {
                    Spacer()
                    if online {
                        Button { send(ask: canAsk) } label: {
                            Image(systemName: "arrow.up").font(.headline.bold())
                                .foregroundStyle(Ink.onAccent).frame(width: 44, height: 44)
                                .background(Ink.accent, in: Circle())
                        }.accessibilityLabel(canAsk ? "发送并按需补问" : "发送并直接整理")
                            .disabled(!hasText || plan.busy || request != nil)
                            .opacity(hasText && !plan.busy && request == nil ? 1 : 0.38)
                    } else if !entry.input.isEmpty {
                        Button("保留这段原文") { editor.edit { $0.keepInput() } }
                            .font(.subheadline).frame(minHeight: 44)
                    }
                }
            }.phoneCard()
            if entry.session != nil {
                HStack {
                    Button(online ? "只存手记" : "核对手记") { reviewLocally() }
                    Spacer()
                    if online && canAsk {
                        Button(entry.rounds > 0 ? "跳过，直接整理" : "直接整理") { send(ask: false) }
                            .disabled(plan.busy)
                    }
                }.font(.subheadline.weight(.medium)).frame(minHeight: 44)
                    .disabled(!hasText || request != nil)
            } else if !entry.userMessages.isEmpty {
                Button("从原话添加补述") { editor.editingOriginals = true }
                    .font(.subheadline).frame(minHeight: 44)
            }
        }
    }

    private func reviewLocally() {
        typing = false
        if !entry.input.isEmpty { editor.edit { $0.keepInput() } }
        editor.reviewing = true
    }

    private func send(ask: Bool) {
        typing = false
        guard online else { return }
        if !consented {
            askAfterConsent = ask
            pendingConsent = true
        } else { submit(ask: ask) }
    }

    private func submit(ask: Bool) {
        guard let id = entry.session, online, !entry.testOnly, request == nil else { return }
        status = ""
        editor.edit { $0.keepInput() }
        let intended = entry.messages
        request = Task {
            defer { request = nil }
            do {
                while editor.saving { try await Task.sleep(nanoseconds: 30_000_000) }
                guard editor.error == nil, entry.messages == intended, entry.session == id,
                      !entry.testOnly, !entry.userMessages.isEmpty else { return }
                let snapshot = entry
                let material = try await editor.store.recapContext(id, extra: extra)
                try Task.checkCancellation()
                guard snapshot == entry else { throw PhoneStoreError.staleRevision }
                let model = plan.model
                let output = try await plan.reply(snapshot.reviewPrompt(material, allowQuestion: ask))
                try Task.checkCancellation()
                guard snapshot == entry else { throw PhoneStoreError.staleRevision }
                let draft = try RecapReview.apply(output, to: snapshot, context: material, model: model, allowQuestion: ask)
                editor.entry = draft
                editor.persist()
                editor.reviewing = draft.messages.last?.kind != .question
                if automatic {
                    let reply = draft.messages.dropFirst(snapshot.messages.count).map(\.text).joined(separator: "。")
                    speech.play(reply, rate: rate)
                }
            } catch is PhoneStoreError {
                status = "内容已变化，未覆盖当前草稿。"
            } catch {
                status = PlanSession.message(error)
            }
        }
    }
}

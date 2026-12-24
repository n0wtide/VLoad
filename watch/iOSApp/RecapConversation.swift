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
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if entry.userMessages.isEmpty {
                        if entry.session == nil {
                            Text("手记").pageTitle()
                        } else {
                            questions
                        }
                    } else {
                        if entry.session != nil {
                            DisclosureGroup("回看五问", isExpanded: $expanded) { questions.padding(.top, 12) }
                        }
                        dialogue
                    }
                    if personal && !plan.ready {
                        NavigationLink { PlanSettings() } label: {
                            SettingRow(title: "复盘与订阅", icon: "text.bubble")
                        }.buttonStyle(.plain)
                    }
                    if online && !earlier.isEmpty {
                        Picker("附加更早场次", selection: $extra) {
                            Text("不附加").tag(nil as String?)
                            ForEach(earlier) { Text($0.label).tag(Optional($0.id)) }
                        }.pickerStyle(.menu).font(.subheadline)
                    }
                    if !status.isEmpty { Text(status).font(.callout).foregroundStyle(Ink.warning) }
                    Color.clear.frame(height: 1).id("lastMessage")
                }.padding(.horizontal, 20).padding(.top, 16)
            }
            .onChange(of: entry.messages.last?.id) { _ in
                if !entry.userMessages.isEmpty { reader.scrollTo("lastMessage", anchor: .bottom) }
            }
            .onChange(of: status) { _ in reader.scrollTo("lastMessage", anchor: .bottom) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { composer }
        .onAppear { if entry.session == nil && entry.input.isEmpty && entry.userMessages.isEmpty { typing = true } }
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
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Text("训练复盘").font(.title.bold())
                Spacer()
                Button { speech.play(guide.text, rate: rate) } label: {
                    Label("听五问", systemImage: "play.fill").pill(active: true)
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
                    RecapAnswer(text: message.text)
                }.buttonStyle(.plain).accessibilityHint("修改原话或添加补述")
            case .question, .summary:
                VStack(alignment: .leading, spacing: 8) {
                    if message.kind == .summary { Text("建议短记").font(.caption).foregroundStyle(Ink.secondary) }
                    Text(message.text).font(message.kind == .question ? .title2.bold() : .body).lineSpacing(4)
                    Button { speech.play(entry.spokenReply(message), rate: rate) } label: {
                        Image(systemName: "speaker.wave.2.fill").foregroundStyle(Ink.accent).frame(width: 44, height: 44)
                    }.accessibilityLabel("朗读")
                }
            }
        }
    }

    private var composer: some View {
        VStack(spacing: 4) {
            if request != nil {
                HStack {
                    ProgressView("整理中")
                    Spacer()
                    Button("取消") { request?.cancel() }.frame(minHeight: 44)
                }
            }
            HStack(alignment: .bottom, spacing: 10) {
                TextField(entry.userMessages.isEmpty ? "写下今天的感受…" : "补充回答…",
                          text: editor.binding(\.input), axis: .vertical)
                    .lineLimit(1...5).focused($typing).padding(.vertical, 11).padding(.leading, 8)
                if online {
                    Button { send(ask: canAsk) } label: {
                        Image(systemName: "arrow.up").font(.headline.bold())
                            .foregroundStyle(Ink.onAccent).frame(width: 44, height: 44)
                            .background(Ink.accent, in: Circle())
                    }.accessibilityLabel(canAsk ? "发送并按需补问" : "发送并直接整理")
                        .disabled(!hasText || plan.busy || request != nil)
                        .opacity(hasText && !plan.busy && request == nil ? 1 : 0.38)
                } else if !entry.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button("保留原文") { editor.edit { $0.keepInput() } }
                        .font(.subheadline.weight(.medium)).frame(minHeight: 44).padding(.trailing, 8)
                }
            }.phoneCard(8)
            if entry.session != nil {
                if online {
                    HStack {
                        Button("只存手记") { reviewLocally() }.frame(minHeight: 44)
                        Spacer()
                        if canAsk {
                            Button(entry.rounds > 0 ? "跳过，直接整理" : "直接整理") { send(ask: false) }
                                .frame(minHeight: 44).disabled(plan.busy)
                        }
                    }.font(.subheadline.weight(.medium)).disabled(!hasText || request != nil)
                } else if hasText {
                    Button("核对手记") { reviewLocally() }.buttonStyle(PhoneAction()).padding(.top, 6)
                }
            } else if !entry.userMessages.isEmpty {
                Button("从原话添加补述") { editor.editingOriginals = true }
                    .font(.subheadline).frame(minHeight: 44)
            }
        }.padding(.horizontal, 20).padding(.vertical, 10).background(.regularMaterial)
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
                if automatic, let reply = draft.messages.dropFirst(snapshot.messages.count).first {
                    speech.play(draft.spokenReply(reply), rate: rate)
                }
            } catch is PhoneStoreError {
                status = "内容已变化，未覆盖当前草稿。"
            } catch {
                status = PlanSession.message(error)
            }
        }
    }
}

import SwiftUI

extension RecapSession {
    var label: String { date.phoneDate("yyyy/MM/dd HH:mm") + " · " + gym + (test ? " · 测试" : "") }
}

@MainActor
struct RecapLinks: View {
    let store: PhoneStore
    var session: String?
    @State private var library = RecapLibrary()
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            let entries = session.map { library.linked(to: $0) } ?? library.entries.filter { $0.session == nil }
            let own = entries.filter { $0.session == session }
            if let session, library.tests.contains(session) {
                Text("测试场次 · 仅本地复盘").font(.caption).foregroundStyle(Ink.secondary)
            }
            if own.isEmpty || session == nil {
                NavigationLink {
                    RecapScreen(store: store, entry: Recap(session: session))
                } label: {
                    Label(session == nil ? "先写手记，稍后关联训练" : "开始复盘", systemImage: "square.and.pencil")
                }
            }
            ForEach(entries) { entry in
                NavigationLink {
                    RecapScreen(store: store, entry: entry)
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        if entry.session != session {
                            Text("跨场补述 · \(entry.created.phoneDate("MM/dd"))").font(.caption)
                            ForEach(entry.observations.filter { $0.confirmed && $0.target == session }) { item in
                                Text(item.text).lineLimit(2)
                            }
                        } else {
                            Text(entry.state == .confirmed ? "查看复盘" : "继续复盘 · \(entry.state.rawValue)")
                            Text(entry.title).lineLimit(2).foregroundStyle(Ink.secondary)
                        }
                    }.font(.subheadline)
                }
            }
            if let error { Text(error).foregroundStyle(.orange) }
        }.phoneCard()
        .task {
            do { library = try await store.recaps() }
            catch { self.error = error.localizedDescription }
        }
    }
}

@MainActor
final class RecapEditor: ObservableObject {
    let store: PhoneStore
    @Published var entry: Recap
    @Published var sessions = [RecapSession]()
    @Published var error: String?
    @Published var saving = false
    private var dirty = false

    init(store: PhoneStore, entry: Recap) {
        self.store = store
        self.entry = entry
    }

    func edit(_ change: (inout Recap) -> Void) {
        change(&entry)
        entry.state = .draft
        for i in entry.observations.indices { entry.observations[i].confirmed = false }
        persist()
    }

    func persist() {
        dirty = true
        guard !saving else { return }
        saving = true
        Task {
            defer { saving = false }
            do {
                while dirty {
                    dirty = false
                    let saved = try await store.saveRecap(entry)
                    if let id = saved.session, id != clearedSession {
                        RecapNotifications.shared.clear(id)
                        clearedSession = id
                    }
                    entry.revision = saved.revision
                    entry.testOnly = saved.testOnly
                }
                error = nil
            } catch { self.error = error.localizedDescription }
        }
    }

    private var clearedSession: String?

    func observeSessions() async {
        let changes = await store.changes()
        do {
            sessions = try await store.recapSessions()
            for await change in changes {
                switch change {
                case .session, .gym, .library: sessions = try await store.recapSessions()
                case .backup, .relay: break
                }
            }
        } catch { self.error = error.localizedDescription }
    }
}

@MainActor
struct RecapScreen: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject var editor: RecapEditor
    @StateObject var speech = RecapSpeech()
    @AppStorage("recap.voice.rate") var rate = 0.48
    @AppStorage("recap.voice.auto") var automatic = false
    @State private var guide: RecapMessage?
    @State private var deleting = false
    @FocusState private var typing: Bool

    init(store: PhoneStore, entry: Recap) {
        _editor = StateObject(wrappedValue: RecapEditor(store: store, entry: entry))
    }

    var body: some View {
        Form {
            Section {
                sessionPicker("发起场次", selected: Binding(get: { editor.entry.session }, set: { id in
                    editor.edit { $0.assignSession(id) }
                }))
                if editor.entry.testOnly { Text("测试记录 · 不用于定制或类别统计").font(.caption) }
            } footer: {
                Text(editor.saving ? "正在保存…" : editor.entry.revision == 0 ? "输入后自动保存到本机" :
                        "\(editor.entry.state.rawValue) · \(editor.entry.created.phoneDate("MM/dd HH:mm"))")
            }
            if let guide { GuidePanel(message: guide, speech: speech) }
            answers
            RecapConversation(editor: editor, speech: speech)
            observations
            actions
        }
        .navigationTitle("训练复盘")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("收起") { typing = false; UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
            }
        }
        .task { await editor.observeSessions() }
        .task {
            do {
                guard guide == nil else { return }
                var message = RecapMessage(kind: .checklist, text: RecapGuide.basic.joined(separator: "\n"))
                if let id = editor.entry.session {
                    message = try await editor.store.openGuide(id)
                    RecapNotifications.shared.clear(id)
                }
                try Task.checkCancellation()
                if let frozen = editor.entry.messages.first(where: { $0.kind == .checklist }) {
                    message = frozen
                } else {
                    editor.entry.messages.insert(message, at: 0)
                    if editor.entry.revision > 0 { editor.persist() }
                }
                guide = message
                if automatic && editor.entry.state != .confirmed { speech.play(message.text, rate: rate) }
            }
            catch is CancellationError { return }
            catch { editor.error = error.localizedDescription }
        }
        .onDisappear { speech.stop() }
        .confirmationDialog("删除这份手记及所有跨场补述？", isPresented: $deleting, titleVisibility: .visible) {
            Button("删除复盘", role: .destructive) {
                Task {
                    do { try await editor.store.deleteRecap(editor.entry); dismiss() }
                    catch { editor.error = error.localizedDescription }
                }
            }
        }
    }

    private func sessionPicker(_ label: String, selected: Binding<String?>) -> some View {
        Picker(label, selection: selected) {
            Text("暂不关联").tag(nil as String?)
            ForEach(editor.sessions) { Text($0.label).tag(Optional($0.id)) }
        }
    }

    private var answers: some View {
        Section("我的原话") {
            ForEach(editor.entry.userMessages) { message in
                TextField("原话", text: Binding(get: { message.text }, set: { text in
                    editor.edit { entry in
                        if let i = entry.messages.firstIndex(where: { $0.id == message.id }) { entry.messages[i].text = text }
                    }
                }), axis: .vertical)
                Button("从这段原话添加补述") {
                    editor.edit { entry in
                        entry.observations.append(RecapObservation(text: message.text, source: message.id, target: entry.session))
                    }
                }
            }
            TextField("可以一次说完，也可以只写一句", text: Binding(get: { editor.entry.input }, set: { text in
                editor.edit { $0.input = text }
            }), axis: .vertical).lineLimit(4...12).focused($typing)
            if !editor.entry.input.isEmpty {
                Button("保留这段原文") { editor.edit { $0.keepInput() } }
            }
            TextField("短记（可选）", text: Binding(get: { editor.entry.summary }, set: { text in
                editor.edit { $0.summary = text }
            }), axis: .vertical)
        }
    }

    private func field<T>(_ item: RecapObservation, _ path: WritableKeyPath<RecapObservation, T>) -> Binding<T> {
        Binding(get: { item[keyPath: path] }, set: { value in
            editor.edit { entry in
                guard let i = entry.observations.firstIndex(where: { $0.id == item.id }) else { return }
                entry.observations[i][keyPath: path] = value
            }
        })
    }

    private var observations: some View {
        ForEach(editor.entry.observations) { item in
            Section(item.confirmed ? "已确认" : "待核对 · 未关联的补述保留为草稿") {
                Picker("类别", selection: field(item, \.topic)) {
                    ForEach(RecapObservation.topics, id: \.self) { Text($0) }
                }
                TextField("补述", text: field(item, \.text), axis: .vertical)
                if let source = editor.entry.messages.first(where: { $0.id == item.source }) {
                    Text("原话 · " + source.text).font(.footnote).foregroundStyle(.secondary)
                }
                sessionPicker("描述的场次", selected: field(item, \.target))
                if item.topic == "恢复记录" || item.topic == "身体感受" {
                    Picker("恢复", selection: field(item, \.recovery)) {
                        ForEach(RecapObservation.Recovery.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                }
                if item.topic == "备注" {
                    TextField("候选类别（可选）", text: field(item, \.candidate))
                    TextField("类别含义", text: field(item, \.meaning), axis: .vertical)
                }
                Button("移除此项", role: .destructive) {
                    editor.edit { $0.observations.removeAll { $0.id == item.id } }
                }
            }
        }
    }

    private var actions: some View {
        Section {
            if let error = editor.error {
                Text(error).foregroundStyle(.orange)
                Button("重试保存") { editor.persist() }
            }
            Button("确认复盘") {
                editor.entry.confirm()
                editor.persist()
            }.disabled(editor.entry.session == nil || (editor.entry.userMessages.isEmpty &&
                editor.entry.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
            if editor.entry.state != .confirmed {
                Button("跳过，稍后继续") {
                    editor.entry.state = .skipped
                    editor.persist()
                }
            }
            if editor.entry.revision > 0 {
                Button("删除复盘", role: .destructive) { deleting = true }.disabled(editor.saving)
            }
        }
    }
}

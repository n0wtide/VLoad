import SwiftUI

extension RecapSession {
    var label: String { date.phoneDate("yyyy/MM/dd HH:mm") + " · " + gym + (test ? " · 测试" : "") }
}

@MainActor
struct QuickRecapLink: View {
    let store: PhoneStore
    let session: String
    let entry: Recap?

    var body: some View {
        NavigationLink {
            RecapScreen(store: store, entry: entry ?? Recap(session: session))
        } label: {
            Label(entry == nil ? "开始复盘" : entry?.state == .confirmed ? "查看复盘" : "继续复盘",
                  systemImage: entry?.state == .confirmed ? "book" : "square.and.pencil")
                .font(.headline).foregroundStyle(Ink.accent).frame(minHeight: 44)
        }.buttonStyle(.plain)
    }
}

@MainActor
struct RecapEntryLink: View {
    let store: PhoneStore
    let entry: Recap
    let session: String?

    var body: some View {
        NavigationLink {
            RecapScreen(store: store, entry: entry)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    if entry.session != session {
                        Text("跨场补述 · \(entry.created.journalDate)").font(.caption).foregroundStyle(Ink.muted)
                        ForEach(entry.observations.filter { $0.confirmed && $0.target == session }) { item in
                            Text(item.text).lineLimit(2)
                        }
                    } else {
                        if session != nil {
                            Text(entry.state == .confirmed ? "查看复盘" : "继续复盘").foregroundStyle(Ink.accent).font(.headline)
                        } else {
                            Text(entry.created.journalDate + "   " + entry.created.phoneDate("HH:mm"))
                                .font(.caption).foregroundStyle(Ink.muted)
                        }
                        Text(entry.title).lineLimit(2)
                    }
                }.multilineTextAlignment(.leading)
                Spacer()
                RowChevron()
            }.padding(.vertical, 10).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

@MainActor
struct RecapLinks: View {
    let store: PhoneStore
    let session: String
    @State private var library: RecapLibrary?
    @State private var error: String?
    @ObservedObject private var notifications = RecapNotifications.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let library {
                let entries = library.linked(to: session)
                if !entries.contains(where: { $0.session == session }) {
                    QuickRecapLink(store: store, session: session, entry: nil)
                }
                if library.tests.contains(session) {
                    Text("测试场次").font(.footnote).foregroundStyle(Ink.muted)
                }
                ForEach(entries) { entry in
                    RecapEntryLink(store: store, entry: entry, session: session)
                }
            } else if error == nil { ProgressView() }
            if let error { Text(error).foregroundStyle(Ink.warning) }
        }.frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(Ink.answer, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .task(id: notifications.destination == nil) {
                guard notifications.destination == nil else { return }
                do { library = try await store.recaps(); error = nil }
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
    @Published var reviewing: Bool
    @Published var editingOriginals = false
    private var dirty = false

    init(store: PhoneStore, entry: Recap) {
        self.store = store
        self.entry = entry
        reviewing = entry.state == .confirmed || entry.messages.last?.kind == .summary || entry.messages.last?.kind == .inference
    }

    func edit(_ change: (inout Recap) -> Void) {
        change(&entry)
        entry.state = .draft
        for i in entry.observations.indices { entry.observations[i].confirmed = false }
        persist()
    }

    func binding<Value>(_ path: WritableKeyPath<Recap, Value>) -> Binding<Value> {
        Binding(get: { self.entry[keyPath: path] }, set: { value in self.edit { $0[keyPath: path] = value } })
    }

    func sessionLabel(_ id: String?) -> String {
        guard let id else { return "关联训练" }
        guard let session = sessions.first(where: { $0.id == id }) else { return "选择场次" }
        return session.date.phoneDate("MM/dd") + " · " + session.gym + (session.test ? " · 测试" : "")
    }

    private var afterSave: (() -> Void)?

    func persist(completion: (() -> Void)? = nil) {
        if let completion { afterSave = completion }
        dirty = true
        guard !saving else { return }
        saving = true
        Task {
            defer { saving = false; afterSave = nil }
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
                afterSave?()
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
    @StateObject private var editor: RecapEditor
    @StateObject private var speech = RecapSpeech()
    @AppStorage("recap.voice.rate") private var rate = 0.48
    @AppStorage("recap.voice.auto") private var automatic = false
    @State private var guide: RecapMessage?
    @State private var deleting = false
    @State private var choosingSession = false

    init(store: PhoneStore, entry: Recap) {
        _editor = StateObject(wrappedValue: RecapEditor(store: store, entry: entry))
    }

    private var entry: Recap { editor.entry }
    private var sessionTitle: String { editor.sessionLabel(entry.session) }

    var body: some View {
        VStack(spacing: 0) {
            if let error = editor.error {
                HStack {
                    Text(error).font(.footnote).foregroundStyle(Ink.warning)
                    Spacer()
                    Button("重试保存") { editor.persist() }.frame(minHeight: 44)
                }.padding(.horizontal, 20)
            }
            if editor.reviewing {
                RecapConfirmation(editor: editor, speech: speech) {
                    editor.entry.confirm()
                    editor.persist { dismiss() }
                }
            } else if let guide {
                RecapConversation(editor: editor, speech: speech, guide: guide)
            } else if editor.error == nil { ProgressView() }
        }
        .phonePage().scrollDismissesKeyboard(.interactively)
        .toolbar(.visible, for: .navigationBar).toolbar(.hidden, for: .tabBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Button { choosingSession = true } label: {
                    HStack(spacing: 4) {
                        Text(sessionTitle).font(.subheadline.weight(.medium)).lineLimit(1)
                        Image(systemName: "chevron.down").font(.caption)
                    }.foregroundStyle(Ink.text).frame(minHeight: 44)
                }.accessibilityHint("选择关联训练")
            }
            ToolbarItem(placement: .primaryAction) { options }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("收起") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
            }
        }
        .sheet(isPresented: $choosingSession) { RecapSessionSheet(editor: editor) }
        .sheet(isPresented: $editor.editingOriginals) { OriginalMessages(editor: editor) }
        .sheet(isPresented: $speech.presenting) { RecapPlayer(speech: speech, title: sessionTitle) }
        .task { await editor.observeSessions() }
        .task { await openGuide() }
        .onDisappear { if !speech.presenting { speech.stop() } }
        .confirmationDialog("删除这份手记及所有跨场补述？", isPresented: $deleting, titleVisibility: .visible) {
            Button("删除复盘", role: .destructive) {
                Task {
                    do { try await editor.store.deleteRecap(entry); dismiss() }
                    catch { editor.error = error.localizedDescription }
                }
            }
        }
    }

    private var options: some View {
        Menu {
            if !entry.userMessages.isEmpty {
                Button("查看与修改原话") { editor.editingOriginals = true }
            }
            if editor.reviewing {
                Button("继续补充") { editor.reviewing = false }
            }
            Button("关联训练") { choosingSession = true }
            if entry.state != .confirmed {
                Button("跳过，稍后继续") {
                    editor.entry.state = .skipped
                    editor.persist { dismiss() }
                }
            }
            if entry.revision > 0 {
                Button("删除复盘", role: .destructive) { deleting = true }.disabled(editor.saving)
            }
        } label: { Image(systemName: "ellipsis") }.accessibilityLabel("更多操作")
    }

    private func openGuide() async {
        do {
            guard guide == nil else { return }
            var message = RecapMessage(kind: .checklist, text: RecapGuide.basic.joined(separator: "\n"))
            if let id = entry.session {
                message = try await editor.store.openGuide(id)
                RecapNotifications.shared.clear(id)
            }
            try Task.checkCancellation()
            if let frozen = entry.messages.first(where: { $0.kind == .checklist }) {
                message = frozen
            } else {
                editor.entry.messages.insert(message, at: 0)
                if entry.revision > 0 { editor.persist() }
            }
            guide = message
            if automatic && !editor.reviewing && entry.session != nil && entry.userMessages.isEmpty && entry.input.isEmpty {
                speech.play(message.text, rate: rate)
            }
        } catch is CancellationError { return }
        catch { editor.error = error.localizedDescription }
    }
}

@MainActor
private struct RecapSessionSheet: View {
    @ObservedObject var editor: RecapEditor
    @Environment(\.dismiss) private var dismiss
    @State private var selected: String?

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Text("关联训练").font(.title2.bold())
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                    .accessibilityLabel("取消")
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    row(nil)
                    ForEach(editor.sessions) { session in Divider(); row(session) }
                }
            }
            Button(selected == nil ? "暂不关联" : "关联本场") {
                if editor.entry.session != selected { editor.edit { $0.assignSession(selected) } }
                dismiss()
            }.buttonStyle(PhoneAction())
        }.padding(22).phonePage().presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible).onAppear { selected = editor.entry.session }
    }

    private func row(_ session: RecapSession?) -> some View {
        Button { selected = session?.id } label: {
            HStack(spacing: 14) {
                if let session {
                    Text(session.date.phoneDate("MM/dd")).font(Ink.number(14)).foregroundStyle(Ink.secondary)
                    Text(session.gym + (session.test ? " · 测试" : "")).lineLimit(2)
                    Spacer()
                    Text(session.date.phoneDate("HH:mm")).font(Ink.number(13, .medium)).foregroundStyle(Ink.muted)
                } else { Text("暂不关联"); Spacer() }
                Image(systemName: selected == session?.id ? "largecircle.fill.circle" : "circle")
            }.foregroundStyle(selected == session?.id ? Ink.accent : Ink.text)
                .frame(minHeight: 60).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

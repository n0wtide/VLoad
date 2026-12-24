import SwiftUI

@MainActor
struct RecapConfirmation: View {
    @ObservedObject var editor: RecapEditor
    let speech: RecapSpeech
    let confirm: () -> Void
    @AppStorage("recap.voice.rate") private var rate = 0.48
    @State private var facts = [String]()
    @State private var editing: RecapObservation?
    @State private var showingSummary = false
    @FocusState private var focused: Bool

    private var entry: Recap { editor.entry }
    private var accepted: Bool { entry.state == .confirmed }
    private var summary: RecapMessage? { entry.messages.last { $0.kind == .summary } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    Text(accepted ? "训练复盘" : "确认复盘").font(.title.bold())
                    Spacer()
                    Button("原话") { editor.editingOriginals = true }.frame(minHeight: 44)
                }
                if facts.count > 3 {
                    DisclosureGroup {
                        ForEach(Array(facts.dropFirst(3).enumerated()), id: \.offset) { _, fact in
                            Text(fact).frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } label: {
                        Text(facts.prefix(3).joined(separator: "   ·   "))
                    }.font(.subheadline.monospacedDigit()).foregroundStyle(Ink.secondary)
                }
                if !facts.isEmpty && facts.count <= 3 {
                    Text(facts.joined(separator: "   ·   ")).font(.subheadline.monospacedDigit()).foregroundStyle(Ink.secondary)
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("短记").font(.headline)
                        Spacer()
                        if let summary {
                            Button { speech.play(entry.spokenReply(summary), rate: rate) } label: {
                                Image(systemName: "speaker.wave.2.fill").frame(width: 44, height: 44)
                            }.accessibilityLabel("朗读模型原回复")
                        }
                        Button { focused = true } label: {
                            Image(systemName: "pencil").frame(width: 44, height: 44)
                        }.accessibilityLabel("编辑短记")
                    }
                    if entry.summary.isEmpty && !focused {
                        ForEach(entry.userMessages) { message in
                            Text(message.text).lineSpacing(5).textSelection(.enabled)
                        }
                    }
                    TextField("添加短记", text: editor.binding(\.summary), axis: .vertical)
                        .lineLimit(1...12).focused($focused)
                        .lineSpacing(5)
                    if let summary, summary.text != entry.summary {
                        DisclosureGroup("模型原回复", isExpanded: $showingSummary) { Text(summary.text) }
                            .font(.subheadline).foregroundStyle(Ink.secondary)
                    }
                }.phoneCard()
                if let summary, let inference = entry.inference(after: summary) {
                    DisclosureGroup("模型推测") {
                        Text(inference.text).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
                    }.foregroundStyle(Ink.secondary)
                }
                if !entry.observations.isEmpty {
                    SettingGroup {
                        ForEach(entry.observations) { item in
                            if item.id != entry.observations.first?.id { Divider() }
                            Button { editing = item } label: { row(item) }.buttonStyle(.plain)
                        }
                    }
                }
                Button { editor.editingOriginals = true } label: {
                    Label("从原话添加补述", systemImage: "plus").font(.subheadline).frame(minHeight: 44)
                }
                if entry.session == nil { Text("请先关联训练").foregroundStyle(Ink.secondary) }
            }.padding(20)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 4) {
                if !accepted {
                    Button("确认保存", action: confirm)
                        .buttonStyle(PhoneAction())
                        .disabled(editor.saving || entry.session == nil || entry.userMessages.isEmpty || editor.error != nil)
                    Button("继续补充") { editor.reviewing = false }.frame(minHeight: 44)
                } else {
                    Button("继续补充") { editor.reviewing = false }.buttonStyle(PhoneAction(primary: false))
                }
            }.padding(.horizontal, 20).padding(.vertical, 10).background(.regularMaterial)
        }
        .sheet(item: $editing) { item in ObservationSheet(editor: editor, initial: item) }
        .task(id: entry.session) {
            facts = []
            if let id = entry.session, let material = try? await editor.store.recapContext(id), !Task.isCancelled {
                facts = material.sessions.first?.facts ?? []
            }
        }
    }

    private func row(_ item: RecapObservation) -> some View {
        let own = item.target != nil && item.target == entry.session
        let date = editor.sessions.first(where: { $0.id == item.target })?.date.phoneDate("MM/dd")
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(item.topic == "备注" && !item.candidate.isEmpty ? item.candidate : item.topic)
                    .font(.footnote).foregroundStyle(Ink.muted)
                Text(item.text).multilineTextAlignment(.leading)
            }
            Spacer()
            Text(own ? "本场" : date ?? "待定")
                .font(.subheadline.monospacedDigit()).fixedSize()
                .foregroundStyle(item.target == nil ? Ink.warning : own ? Ink.secondary : Ink.accent)
            RowChevron()
        }.padding(.vertical, 14).contentShape(Rectangle())
    }
}

@MainActor
struct OriginalMessages: View {
    @ObservedObject var editor: RecapEditor
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    ForEach(editor.entry.userMessages) { message in
                        VStack(alignment: .leading, spacing: 10) {
                            TextField("原话", text: Binding(get: {
                                editor.entry.messages.first { $0.id == message.id }?.text ?? ""
                            }, set: { value in
                                editor.edit { entry in
                                    if let index = entry.messages.firstIndex(where: { $0.id == message.id }) {
                                        entry.messages[index].text = value
                                    }
                                }
                            }), axis: .vertical)
                            Button {
                                editor.edit { entry in
                                    entry.observations.append(RecapObservation(text: message.text, source: message.id,
                                                                               target: entry.session))
                                }
                                editor.reviewing = true
                                dismiss()
                            } label: {
                                Label("添加补述", systemImage: "plus").font(.subheadline).frame(minHeight: 44)
                            }.disabled(message.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }.phoneCard()
                    }
                }.padding(20)
            }.phonePage().navigationTitle("原话").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}

@MainActor
private struct ObservationSheet: View {
    @ObservedObject var editor: RecapEditor
    @State private var item: RecapObservation
    @Environment(\.dismiss) private var dismiss

    init(editor: RecapEditor, initial: RecapObservation) {
        self.editor = editor
        _item = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let original = editor.entry.messages.first(where: { $0.id == item.source }) {
                        Text("“\(original.text)”").foregroundStyle(Ink.secondary).textSelection(.enabled)
                    }
                    TextField("补述", text: $item.text, axis: .vertical).lineLimit(2...10).phoneCard()
                    SettingGroup {
                        Picker("描述的场次", selection: $item.target) {
                            Text("暂不关联").tag(nil as String?)
                            ForEach(editor.sessions) { Text($0.label).tag(Optional($0.id)) }
                        }.frame(minHeight: 56)
                        Divider()
                        Picker("类别", selection: $item.topic) {
                            ForEach(RecapObservation.topics, id: \.self) { Text($0) }
                        }.frame(minHeight: 56)
                        if ["恢复记录", "身体感受"].contains(item.topic) {
                            Divider()
                            Picker("恢复", selection: $item.recovery) {
                                ForEach(RecapObservation.Recovery.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                            }.frame(minHeight: 56)
                        }
                        if item.topic == "备注" {
                            Divider()
                            TextField("候选类别", text: $item.candidate).frame(minHeight: 56)
                            Divider()
                            TextField("类别含义", text: $item.meaning, axis: .vertical).frame(minHeight: 56)
                        }
                    }
                    Button("移除此项", role: .destructive) {
                        editor.edit { $0.observations.removeAll { $0.id == item.id } }
                        dismiss()
                    }.frame(minHeight: 44)
                }.padding(20)
            }.phonePage().navigationTitle("编辑补述").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("保存") {
                            if editor.entry.observations.first(where: { $0.id == item.id }) != item {
                                editor.edit { entry in
                                    if let i = entry.observations.firstIndex(where: { $0.id == item.id }) {
                                        entry.observations[i] = item
                                    }
                                }
                            }
                            dismiss()
                        }.disabled(item.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
        }
    }
}

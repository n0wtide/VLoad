import SwiftUI

@MainActor
struct RecapConversation: View {
    @ObservedObject var editor: RecapEditor
    @ObservedObject var speech: RecapSpeech
    @ObservedObject private var plan = PlanSession.shared
    @AppStorage("recap.voice.rate") private var rate = 0.48
    @AppStorage("recap.voice.auto") private var automatic = false
    @State private var request: Task<Void, Never>?
    @State private var context: RecapContext?
    @State private var extra: String?
    @State private var status = ""

    private var entry: Recap { editor.entry }
    private var replies: [RecapMessage] {
        entry.messages.filter { [.question, .summary, .inference].contains($0.kind) }
    }

    var body: some View {
        if let facts = context?.sessions.first?.facts {
            Section("本场记录 · 由手机核对") {
                Text(facts.joined(separator: " · ")).font(.subheadline)
            }
        }
        if !replies.isEmpty {
            Section("模型回复 · 保存前请核对") {
                ForEach(replies) { reply in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(title(reply)).font(.caption).foregroundStyle(.secondary)
                        Text(reply.text)
                        Button("朗读") { speech.play(reply.text, rate: rate) }.buttonStyle(.borderless)
                    }
                }
            }
        }
        Section {
            if request != nil {
                ProgressView("正在整理…")
                Button("取消") { request?.cancel() }
            } else if entry.state == .confirmed {
                Text("已保存。修改原话或补述后请重新确认。")
            } else if let context, plan.ready {
                controls(context)
            } else if !entry.testOnly && entry.session != nil && context != nil {
                NavigationLink("登录并验证订阅后可补问") { PlanSettings() }
            } else {
                Text("可直接保存文字。仅已关联的个人训练可在线整理。")
            }
            if !status.isEmpty { Text(status).font(.footnote) }
        } footer: {
            if plan.ready && context != nil && entry.state != .confirmed {
                Text("点击发送会使用订阅额度，发送本次对话、本场及最近三场摘要、已确认反馈、恢复情况和相关分类。可跳过，直接确认。")
            }
        }
        .task(id: entry.session) {
            context = nil
            extra = nil
            if let id = entry.session, !entry.testOnly {
                context = try? await editor.store.recapContext(id)
            }
        }
        .onDisappear { request?.cancel() }
    }

    private func controls(_ context: RecapContext) -> some View {
        Group {
            let older = editor.sessions.filter { !$0.test && !context.ids.contains($0.id) &&
                $0.date < (editor.sessions.first { $0.id == entry.session }?.date ?? Date.distantPast) }
            if !older.isEmpty {
                Picker("另附更早的一场摘要", selection: $extra) {
                    Text("不附加").tag(nil as String?)
                    ForEach(older) { Text($0.label).tag(Optional($0.id)) }
                }
            }
            if entry.rounds < 2 {
                Button(entry.rounds == 0 ? "发送回答，按需补问" : "再检查一次遗漏") {
                    submit(ask: true)
                }
            }
            Button(entry.rounds > 0 ? "结束补问，直接整理" : "发送并直接整理") { submit(ask: false) }
        }.disabled(editor.saving || plan.busy || (entry.input.isEmpty && entry.userMessages.isEmpty))
    }

    private func title(_ reply: RecapMessage) -> String {
        let label = reply.kind == .question ? "补问" : reply.kind == .inference ? "推测 · 不作为事实" : "建议短记"
        return label + " · " + (reply.model ?? "")
    }

    private func submit(ask: Bool) {
        guard let id = entry.session, !editor.saving, !entry.testOnly, request == nil else { return }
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

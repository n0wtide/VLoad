import SwiftUI

@MainActor
struct RecapCategoriesScreen: View {
    let store: PhoneStore
    @State private var library = RecapLibrary()
    @State private var sessions = [RecapSession]()
    @State private var prior: [RecapCategory]?
    @State private var renaming: RecapCategory?
    @State private var name = ""
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        List {
            Section {
                Text("同类备注在三个不同场次确认后自动成为正式类别。可展开核对原话，或把同义名称合并。").font(.subheadline)
                if let error { Text(error).foregroundStyle(.orange) }
                if let prior {
                    Button("撤销上次操作") { change(undo: true) { $0.categories = prior } }
                }
            }
            if library.categories.isEmpty { Text("还没有候选类别").foregroundStyle(.secondary) }
            ForEach(library.categories) { category in
                Section {
                    DisclosureGroup {
                        ForEach(library.supporting(category)) { item in
                            VStack(alignment: .leading) {
                                Text(sessions.first(where: { $0.id == item.session })?.label ?? "").font(.caption)
                                Text(item.original)
                                if !item.meaning.isEmpty { Text(item.meaning).font(.footnote).foregroundStyle(.secondary) }
                            }
                        }
                    } label: {
                        VStack(alignment: .leading) {
                            Text(category.name)
                            Text("\(category.hidden ? "已撤销" : library.isEstablished(category) ? "正式类别" : "候选") · \(library.count(category)) 场")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Menu("管理类别") {
                        Button("改名") { name = category.name; renaming = category }
                        ForEach(library.categories.filter { $0.id != category.id && !$0.hidden }) { other in
                            Button("合并到「\(other.name)」") { change { try $0.merge(category.id, into: other.id) } }
                        }
                        Button(category.hidden ? "恢复类别" : "撤销类别") {
                            change { data in
                                if let i = data.categories.firstIndex(where: { $0.id == category.id }) {
                                    data.categories[i].hidden.toggle()
                                    data.categories[i].revision += 1
                                }
                            }
                        }
                    }
                }
            }
        }
        .disabled(busy)
        .navigationTitle("备注类别")
        .alert("修改类别名", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }),
               presenting: renaming) { category in
            TextField("类别名称", text: $name)
            Button("保存") { change { try $0.rename(category.id, to: name) } }
            Button("取消", role: .cancel) {}
        }
        .task {
            do {
                library = try await store.recaps()
                sessions = try await store.recapSessions()
            } catch { self.error = error.localizedDescription }
        }
    }

    private func change(undo: Bool = false, _ action: (inout RecapLibrary) throws -> Void) {
        var proposed = library
        do { try action(&proposed) }
        catch { self.error = error.localizedDescription; return }
        let current = library.categories
        busy = true
        Task {
            defer { busy = false }
            do {
                library = try await store.updateCategories(proposed.categories, replacing: current)
                prior = undo ? nil : current
                error = nil
            } catch { self.error = error.localizedDescription }
        }
    }
}

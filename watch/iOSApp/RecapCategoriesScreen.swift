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

    @State private var merging: RecapCategory?
    @State private var showingHidden = false

    private var visible: [RecapCategory] {
        library.categories.filter { !$0.hidden && library.count($0) > 0 }.sorted {
            let a = library.count($0), b = library.count($1)
            return a == b ? $0.name.localizedStandardCompare($1.name) == .orderedAscending : a > b
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let error { Text(error).foregroundStyle(Ink.warning) }
                if visible.isEmpty { CategoryEmpty() }
                else {
                    let formal = visible.filter(library.isEstablished)
                    let candidates = visible.filter { !library.isEstablished($0) }
                    if !formal.isEmpty { rows(formal) }
                    if !candidates.isEmpty {
                        BlockHeading("候选").padding(.top, formal.isEmpty ? 0 : 10)
                        if visible.count == 1, let first = candidates.first {
                            candidate(first)
                        } else { rows(candidates) }
                    }
                }
                if library.categories.contains(where: \.hidden) {
                    DisclosureGroup("已撤销", isExpanded: $showingHidden) {
                        ForEach(library.categories.filter(\.hidden)) { category in
                            HStack {
                                Text(category.name)
                                Spacer()
                                Button("恢复") { toggle(category) }
                            }.frame(minHeight: 48)
                        }
                    }.foregroundStyle(Ink.secondary)
                }
            }.padding(20)
        }
        .disabled(busy).phonePage().navigationTitle("备注类别")
        .toolbar(.visible, for: .navigationBar).toolbar(.hidden, for: .tabBar)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if let prior {
                    Button { change(undo: true) { $0.categories = prior } } label: {
                        Image(systemName: "arrow.uturn.backward")
                    }.accessibilityLabel("撤销上次操作").disabled(busy)
                }
                if !visible.isEmpty {
                    Menu("编辑") {
                        ForEach(visible) { category in
                            Menu(category.name) { actions(category) }
                        }
                    }
                }
            }
        }
        .alert("修改类别名", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }),
               presenting: renaming) { category in
            TextField("类别名称", text: $name)
            Button("保存") { change { try $0.rename(category.id, to: name) } }
            Button("取消", role: .cancel) {}
        }
        .sheet(item: $merging) { source in
            MergeCategory(source: source, choices: visible.filter { $0.id != source.id }, library: library) { target in
                change { try $0.merge(source.id, into: target) }
            }
        }
        .task {
            do {
                library = try await store.recaps()
                sessions = try await store.recapSessions()
            } catch { self.error = error.localizedDescription }
        }
    }

    @ViewBuilder
    private func actions(_ category: RecapCategory) -> some View {
        Button("改名") { name = category.name; renaming = category }
        if visible.count > 1 { Button("合并类别") { merging = category } }
        Button("撤销类别", role: .destructive) { toggle(category) }
    }

    private func toggle(_ category: RecapCategory) {
        change { updated in
            guard let i = updated.categories.firstIndex(where: { $0.id == category.id }) else { return }
            updated.categories[i].hidden.toggle()
            updated.categories[i].revision += 1
        }
    }

    private func rows(_ categories: [RecapCategory]) -> some View {
        SettingGroup {
            ForEach(categories) { category in
                if category.id != categories.first?.id { Divider() }
                NavigationLink {
                    ScrollView {
                        evidence(category).padding(20)
                    }
                    .phonePage().navigationTitle(category.name)
                    .toolbar {
                        ToolbarItem(placement: .primaryAction) {
                            Text("\(library.count(category)) 场").font(.subheadline).foregroundStyle(Ink.muted)
                        }
                    }
                } label: {
                    CategoryRow(name: category.name, count: library.count(category))
                }.buttonStyle(.plain).contextMenu { actions(category) }
            }
        }
    }

    private func candidate(_ category: RecapCategory) -> some View {
        let count = library.count(category)
        return VStack(spacing: 16) {
            HStack {
                Text(category.name).font(.title3.bold())
                Spacer()
                Text("还差 \(3 - count) 场").font(.footnote).foregroundStyle(Ink.secondary)
                Menu { actions(category) } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
                    .accessibilityLabel("编辑类别")
            }
            CategoryProgress(count: count)
            evidence(category)
        }.phoneCard()
    }

    private func evidence(_ category: RecapCategory) -> some View {
        let items = library.supporting(category)
        return LazyVStack(alignment: .leading, spacing: 16) {
            ForEach(sessions.filter { session in items.contains { $0.session == session.id } }) { session in
                let notes = items.filter { $0.session == session.id }
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(session.date.phoneDate("MM/dd")).font(Ink.number(14))
                        Text(session.gym).font(.caption).lineLimit(2)
                    }.frame(width: 66, alignment: .leading).foregroundStyle(Ink.secondary)
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(notes) { item in
                            Text(item.original).lineSpacing(4).textSelection(.enabled)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.padding(.vertical, 6)
                Divider().padding(.leading, 80)
            }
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

private struct MergeCategory: View {
    let source: RecapCategory
    let choices: [RecapCategory]
    let library: RecapLibrary
    let merge: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selection: UUID?

    var body: some View {
        let target = choices.first { $0.id == selection }
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                Text("合并类别").font(.title2.bold())
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                    .accessibilityLabel("取消")
            }
            SettingGroup {
                HStack {
                    Image(systemName: "circle").foregroundStyle(Ink.muted)
                    Text(source.name)
                    Spacer()
                    Text("\(library.count(source)) 场").foregroundStyle(Ink.secondary)
                }.frame(minHeight: 65)
                Divider()
                HStack {
                    Image(systemName: "arrow.down").foregroundStyle(Ink.accent)
                    Picker("合并到", selection: $selection) {
                        Text("选择类别").tag(nil as UUID?)
                        ForEach(choices) { Text($0.name).tag(Optional($0.id)) }
                    }.labelsHidden()
                    Spacer()
                    if let target { Text("\(library.count(target)) 场").foregroundStyle(Ink.secondary) }
                }.frame(minHeight: 65)
            }
            if let target {
                let a = Set(library.supporting(source).map(\.session))
                let b = Set(library.supporting(target).map(\.session))
                HStack {
                    Text("重合 \(a.intersection(b).count) 场").foregroundStyle(Ink.secondary)
                    Spacer()
                    Text("合并后 \(a.union(b).count) 场")
                }
            }
            Spacer(minLength: 0)
            Button(target.map { "合并到「\($0.name)」" } ?? "合并") {
                if let target { dismiss(); merge(target.id) }
            }.buttonStyle(PhoneAction()).disabled(target == nil)
        }.padding(20).phonePage().presentationDetents([.large]).presentationDragIndicator(.visible)
    }
}

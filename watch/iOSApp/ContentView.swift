import SwiftUI

@MainActor
struct ContentView: View {
    @ObservedObject var sync: iOSSyncCoordinator
    @ObservedObject var location: iOSLocationHelper
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var notifications = RecapNotifications.shared

    var body: some View {
        TabView {
            NavigationStack {
                TrainingList(sync: sync, library: sync.environment.library)
            }.tabItem { Label("训练", systemImage: "book.closed") }
            NavigationStack {
                RelayScreen(sync: sync, model: sync.environment.relay)
            }.tabItem { Label("待续", systemImage: "flag") }
            NavigationStack {
                DataScreen(sync: sync, location: location, backup: sync.environment.backup)
            }.tabItem { Label("我的", systemImage: "person") }
        }
        .tint(Ink.accent)
        .sheet(item: $notifications.destination) { destination in
            NavigationStack {
                RecapScreen(store: sync.environment.store, entry: destination.entry)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("关闭") { notifications.destination = nil }
                        }
                    }
            }
        }
        .onAppear { sync.setForeground(scenePhase == .active) }
        .onChange(of: scenePhase) { sync.setForeground($0 == .active) }
        .onChange(of: sync.gyms) { location.updateGyms($0) }
    }
}

@MainActor
private struct TrainingList: View {
    @ObservedObject var sync: iOSSyncCoordinator
    @ObservedObject var library: LibraryViewModel

    private var filtered: Bool {
        library.query.gymID != nil || library.query.missingNotesOnly || library.query.missingSRPEOnly
    }

    @State private var editing: SessionDocument?
    @State private var editError: String?
    @State private var recaps: RecapLibrary?
    @State private var recapError: String?
    @ObservedObject private var notifications = RecapNotifications.shared
    private var store: PhoneStore { sync.environment.store }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                header.padding(.bottom, 18)
                if filtered { activeFilters.padding(.bottom, 14) }
                if let error = library.error ?? sync.error {
                    Text(error).font(.footnote).foregroundStyle(Ink.warning).padding(.bottom, 12)
                }
                if !sync.migrationIssues.isEmpty {
                    DisclosureGroup("旧数据迁移有 \(sync.migrationIssues.count) 项待核对") {
                        ForEach(sync.migrationIssues, id: \.self) { Text($0).font(.footnote) }
                    }.phoneCard().padding(.bottom, 12)
                }
                if let item = library.items.first, !filtered {
                    featured(item)
                }
                if !filtered, let recaps {
                    let drafts = recaps.entries.filter { $0.session == nil }.sorted { $0.created > $1.created }
                    if !drafts.isEmpty {
                        DisclosureGroup {
                            ForEach(drafts) { entry in
                                RecapEntryLink(store: store, entry: entry, session: nil)
                            }
                        } label: {
                            Label("未关联手记  \(drafts.count)", systemImage: "note.text")
                                .font(.subheadline.weight(.medium)).frame(minHeight: 44)
                        }.padding(.top, 12)
                    }
                }
                if let recapError {
                    Text(recapError).font(.footnote).foregroundStyle(Ink.warning)
                    Button("重新读取手记") { Task { await loadRecaps() } }.frame(minHeight: 44)
                }
                if library.items.isEmpty {
                    if sync.stats == nil && sync.error == nil && library.error == nil {
                        ProgressView("正在读取训练").frame(maxWidth: .infinity)
                    } else {
                        EmptyPanel(symbol: filtered ? "line.3.horizontal.decrease.circle" : "figure.climbing",
                                   title: filtered ? "没有匹配的训练" : "还没有训练记录",
                                   message: filtered ? "试试其他岩馆或清除筛选。" : "在手表上关闭训练摘要后，记录会同步到这里。")
                    }
                }
                history
                if library.nextCursor != nil {
                    Button("更多场次") { Task { await library.loadMore() } }
                        .buttonStyle(PhoneAction(primary: false)).padding(.top, 16)
                }
            }.padding(20)
        }
        .phonePage()
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $editing) { document in
            PostClimbSheet(document: document, environment: sync.environment)
        }
        .alert("无法打开训练", isPresented: Binding(get: { editError != nil }, set: { if !$0 { editError = nil } })) {
            Button("好", role: .cancel) {}
        } message: { Text(editError ?? "") }
        .refreshable { await library.refresh(); await loadRecaps() }
        .task(id: library.query) { await library.refresh() }
        .task(id: notifications.destination == nil) {
            if notifications.destination == nil { await loadRecaps() }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("训练").pageTitle()
            Spacer(minLength: 0)
            Menu {
                Picker("岩馆", selection: $library.query.gymID) {
                    Text("全部岩馆").tag(nil as String?)
                    ForEach(sync.allGyms.filter(\.isWorkoutGym)) { gym in Text(gym.displayTitle).tag(Optional(gym.id)) }
                }
                let missing = sync.stats?.missingRatings ?? 0
                Toggle(missing > 0 ? "待评分（\(missing) 场）" : "待评分", isOn: $library.query.missingSRPEOnly)
                Toggle("无备注", isOn: $library.query.missingNotesOnly)
                if filtered { Button("清除筛选") { library.query = SessionQuery() } }
            } label: {
                Image(systemName: filtered ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    .font(.title2).foregroundStyle(filtered ? Ink.accent : Ink.text).frame(width: 44, height: 44)
            }.accessibilityLabel(filtered ? "已筛选" : "筛选训练")
            NavigationLink {
                RecapScreen(store: store, entry: Recap())
            } label: {
                Label("写手记", systemImage: "square.and.pencil").font(.subheadline.weight(.semibold))
                    .foregroundStyle(Ink.accent).frame(minHeight: 44)
            }
        }
    }

    private var activeFilters: some View {
        let gym = sync.allGyms.first { $0.id == library.query.gymID }?.displayTitle
        let names = [gym, library.query.missingSRPEOnly ? "待评分" : nil, library.query.missingNotesOnly ? "无备注" : nil]
        return Button { library.query = SessionQuery() } label: {
            HStack {
                Text(names.compactMap { $0 }.joined(separator: " · ")).multilineTextAlignment(.leading)
                Image(systemName: "xmark.circle.fill")
            }.pill(active: true)
        }.accessibilityHint("清除筛选")
    }

    private func featured(_ item: SessionListItem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            NavigationLink {
                SessionDetailScreen(sync: sync, id: item.id)
            } label: {
                SessionHeader(gym: item.gymSnapshot.displayTitle, start: item.startedAt, overview: item.overview)
            }.buttonStyle(.plain)
            Divider()
            HStack {
                if let recaps {
                    let entry = recaps.linked(to: item.id).first { $0.session == item.id }
                    QuickRecapLink(store: store, session: item.id, entry: entry)
                } else if recapError == nil { ProgressView() }
                Spacer(minLength: 2)
                SessionStatus(item: item)
                Button {
                    Task {
                        do { editing = try await store.session(id: item.id) }
                        catch { editError = error.localizedDescription }
                    }
                } label: {
                    Text(item.overview.srpe.map { "sRPE \($0)" } ?? "补评分")
                        .font(.subheadline.weight(.medium)).foregroundStyle(Ink.secondary).frame(minHeight: 44)
                }.accessibilityHint("编辑主观强度与备注")
            }
        }.padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 6)
            .background(Ink.answer, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var history: some View {
        let records = library.items.dropFirst(filtered ? 0 : 1)
        return ForEach(Array(records.enumerated()), id: \.element.id) { index, item in
            if index == 0 || !Calendar.current.isDate(item.startedAt, equalTo: records[records.startIndex + index - 1].startedAt,
                                                       toGranularity: .month) {
                Text(item.startedAt.phoneDate("yyyy年M月")).font(.headline)
                    .accessibilityAddTraits(.isHeader).padding(.top, index == 0 && filtered ? 4 : 30).padding(.bottom, 4)
            } else { Divider().padding(.leading, 44) }
            NavigationLink {
                SessionDetailScreen(sync: sync, id: item.id)
            } label: {
                JournalRow(item: item)
            }.buttonStyle(.plain)
        }
    }

    private func loadRecaps() async {
        do {
            let updated = try await store.recaps()
            guard !Task.isCancelled else { return }
            recaps = updated
            recapError = nil
        } catch { recapError = error.localizedDescription }
    }
}

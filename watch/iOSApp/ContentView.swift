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
            }.tabItem { Label("训练", systemImage: "chart.bar.fill") }
            NavigationStack {
                RelayScreen(sync: sync, model: sync.environment.relay)
            }.tabItem { Label("待续", systemImage: "flag.fill") }
            NavigationStack {
                DataScreen(sync: sync, location: location, backup: sync.environment.backup)
            }.tabItem { Label("我的", systemImage: "person.fill") }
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

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("训练").font(.largeTitle.bold())
                    Spacer()
                    filters
                }
                RecapLinks(store: sync.environment.store)
                if let missing = sync.stats?.missingRatings, missing > 0 || filtered {
                    HStack {
                        if missing > 0 {
                            Button { library.query.missingSRPEOnly.toggle() } label: {
                                Label("待补录  \(missing) 场", systemImage: "pencil")
                                    .pill(active: true)
                            }
                        }
                        if filtered { Button("清除筛选") { library.query = SessionQuery() }.font(.subheadline) }
                    }
                    if let selected = sync.allGyms.first(where: { $0.id == library.query.gymID }) {
                        Text(selected.displayTitle).font(.footnote).foregroundStyle(Ink.secondary)
                    }
                    if library.query.missingNotesOnly { Text("仅看无备注场次").font(.footnote).foregroundStyle(Ink.secondary) }
                }
                if let error = library.error ?? sync.error { Text(error).font(.footnote).foregroundStyle(Ink.warning) }
                if !sync.migrationIssues.isEmpty {
                    DisclosureGroup("旧数据迁移有 \(sync.migrationIssues.count) 项待核对") {
                        ForEach(sync.migrationIssues, id: \.self) { Text($0).font(.footnote) }
                    }.phoneCard()
                }
                if library.items.isEmpty {
                    if sync.stats == nil && sync.error == nil {
                        ProgressView("正在读取训练").frame(maxWidth: .infinity)
                    } else {
                        EmptyPanel(symbol: "figure.climbing", title: filtered ? "没有匹配的训练" : "还没有训练记录",
                                   message: filtered ? "调整岩馆或补录条件后再试。" : "在手表上完成训练并关闭摘要，场次会自动同步到这里。")
                    }
                }
                ForEach(library.items) { item in
                    Text(item.startedAt.dayHeading).font(.subheadline.weight(.medium).monospacedDigit())
                        .foregroundStyle(Ink.secondary).padding(.leading, 4).padding(.top, 8)
                    NavigationLink {
                        SessionDetailScreen(sync: sync, id: item.id)
                    } label: { SessionCard(item: item) }.buttonStyle(.plain)
                }
                if library.nextCursor != nil {
                    Button("更多场次") { Task { await library.loadMore() } }.buttonStyle(PhoneAction(primary: false))
                }
            }.padding(16)
        }
        .phonePage()
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await library.refresh() }
        .task(id: library.query) { await library.refresh() }
    }

    private var filters: some View {
        Menu {
            Picker("岩馆", selection: $library.query.gymID) {
                Text("全部岩馆").tag(nil as String?)
                ForEach(sync.allGyms.filter(\.isWorkoutGym)) { gym in Text(gym.displayTitle).tag(Optional(gym.id)) }
            }
            Toggle("待填 sRPE", isOn: $library.query.missingSRPEOnly)
            Toggle("无备注", isOn: $library.query.missingNotesOnly)
            Button("清除筛选") { library.query = SessionQuery() }
        } label: {
            Text(filtered ? "已筛选" : "筛选").pill(active: filtered)
        }
    }
}

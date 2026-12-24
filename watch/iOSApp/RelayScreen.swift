import SwiftUI

@MainActor
struct RelayScreen: View {
    @ObservedObject var sync: iOSSyncCoordinator
    @ObservedObject var model: RelayViewModel
    @State private var showingArchives = false
    @State private var recentOpen = true
    @State private var staleOpen = false
    @State private var selectedSession: String?
    @State private var selection: RelayLine?
    @State private var issue: String?

    private var gyms: [GymRecord] {
        let ids = Set(model.lines.compactMap(\.problem.gymId) + model.archived.compactMap(\.gymID))
        return sync.allGyms.filter { ids.contains($0.id) || $0.id == model.gymID }
    }

    private var archives: [ProblemArchive] {
        model.archived.filter { model.gymID == nil || $0.gymID == model.gymID }
    }

    var body: some View {
        List {
            header.listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
            if showingArchives {
                archiveRows
            } else {
                let lines = model.filteredLines
                let today = lines.filter { Calendar.current.isDateInToday($0.lastAttempt) }
                let older = lines.filter { !Calendar.current.isDateInToday($0.lastAttempt) }
                if lines.isEmpty {
                    EmptyPanel(symbol: "flag", title: "暂无待续线路", message: model.gymID == nil ? "未完攀的线路会留在这里。" : "试试切换岩馆。")
                        .listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
                if !today.isEmpty {
                    BlockHeading("今天", "\(today.count) 条线路").listRowBackground(Color.clear).listRowSeparator(.hidden)
                    rows(today)
                }
                group("近 30 天", lines: older.filter { !model.isStale($0) }, open: $recentOpen)
                group("更早", lines: older.filter { model.isStale($0) }, open: $staleOpen)
            }
        }
        .listStyle(.plain).scrollContentBackground(.hidden).phonePage()
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await perform { try await model.refresh() } }
        .navigationDestination(isPresented: Binding(get: { selectedSession != nil },
                                                     set: { if !$0 { selectedSession = nil } })) {
            if let id = selectedSession { SessionDetailScreen(sync: sync, id: id) }
        }
        .confirmationDialog("从手表待续列表移除，历史统计保持不变。",
                            isPresented: Binding(get: { selection != nil }, set: { if !$0 { selection = nil } }),
                            titleVisibility: .visible, presenting: selection) { line in
            Button("归档线路") { Task { await perform { try await model.archive(line) } } }
        }
        .alert("待续线路", isPresented: Binding(get: { issue != nil }, set: { if !$0 { issue = nil } })) {
            Button("知道了", role: .cancel) {}
        } message: { Text(issue ?? "") }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Text("待续").pageTitle().fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 4)
                Menu {
                    Picker("岩馆", selection: $model.gymID) {
                        Text("全部岩馆").tag(nil as String?)
                        ForEach(gyms) { Text($0.displayTitle).tag(Optional($0.id)) }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(gyms.first { $0.id == model.gymID }?.displayTitle ?? "全部岩馆")
                            .lineLimit(2).multilineTextAlignment(.trailing)
                        Image(systemName: "chevron.down").font(.caption)
                    }.font(.subheadline.weight(.medium)).foregroundStyle(Ink.accent).frame(minHeight: 44)
                }
            }
            Picker("线路状态", selection: $showingArchives) {
                Text("待续 \(model.filteredLines.count)").tag(false)
                Text("已归档 \(archives.count)").tag(true)
            }.pickerStyle(.segmented)
            if !sync.watchInstalled || !sync.watchPaired {
                Label("等待手表连接", systemImage: "applewatch").font(.footnote).foregroundStyle(Ink.muted)
            } else if sync.watchStatus.contains("传输") || sync.watchStatus.contains("失败") {
                Text(sync.watchStatus).font(.footnote).foregroundStyle(Ink.secondary)
            }
        }
    }

    @ViewBuilder private func group(_ title: String, lines: [RelayLine], open: Binding<Bool>) -> some View {
        if !lines.isEmpty {
            Button { withAnimation { open.wrappedValue.toggle() } } label: {
                HStack {
                    BlockHeading(title, "\(lines.count) 条线路")
                    Image(systemName: open.wrappedValue ? "chevron.down" : "chevron.right")
                        .font(.caption).foregroundStyle(Ink.muted)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).listRowBackground(Color.clear).listRowSeparator(.hidden)
            if open.wrappedValue { rows(lines) }
        }
    }

    private func rows(_ lines: [RelayLine]) -> some View {
        ForEach(lines) { line in
            let gym = sync.allGyms.first { $0.id == line.problem.gymId }
            let band = gym?.gradeBands.first { $0.code == line.problem.gradeCode }
            Button { openSession(line) } label: {
                VStack(alignment: .leading, spacing: 6) {
                    RelayRow(band: band, grade: band?.shortTitle ?? line.problem.gradeLabel,
                             angle: line.problem.wallAngle.chineseLabel, gym: gym?.displayTitle ?? "旧场次岩馆",
                             tries: model.tries(line), last: line.lastAttempt)
                    if !sync.gyms.contains(where: { $0.id == gym?.id }) {
                        Text("岩馆已停用或缺少目录，暂不回推").font(.caption).foregroundStyle(Ink.warning)
                    }
                    if model.partial.contains(line.id.lowercased()) {
                        Text("旧记录不完整，仅显示已知把数").font(.caption).foregroundStyle(Ink.muted)
                    }
                }.contentShape(Rectangle())
            }
            .buttonStyle(.plain).listRowBackground(Color.clear).listRowSeparatorTint(Ink.edge)
            .listRowInsets(EdgeInsets(top: 14, leading: 20, bottom: 14, trailing: 20))
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button("归档") { selection = line }.tint(Ink.accent)
            }
            .contextMenu { Button("归档线路") { selection = line } }
        }
    }

    @ViewBuilder private var archiveRows: some View {
        if archives.isEmpty {
            EmptyPanel(symbol: "archivebox", title: "尚无归档", message: "在待续线路上左滑即可归档。")
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
        }
        ForEach(archives) { item in
            let line = model.archiveDetails[item.id.lowercased()]
            let gym = sync.allGyms.first { $0.id == item.gymID }
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(line?.problem.gradeLabel ?? "线路 \(String(item.id.suffix(6)))").font(.headline)
                    Text(gym?.displayTitle ?? "旧场次岩馆").font(.subheadline).foregroundStyle(Ink.secondary)
                    Text(item.archivedAt.phoneDate("yyyy/MM/dd HH:mm")).font(.caption).foregroundStyle(Ink.muted)
                }
                Spacer()
                Button { Task { await perform { try await model.restore(item.id) } } } label: {
                    Text("恢复").pill(active: true)
                }.buttonStyle(.plain)
            }.padding(.vertical, 6).listRowBackground(Color.clear).listRowSeparatorTint(Ink.edge)
        }
    }

    private func openSession(_ line: RelayLine) {
        Task {
            await perform {
                guard let id = try await sync.environment.store.lastSessionID(problemID: line.id) else {
                    throw PhoneStoreError.missing("旧快照未保留对应场次，可左滑归档。")
                }
                selectedSession = id
            }
        }
    }

    private func perform(_ action: () async throws -> Void) async {
        do { try await action() } catch { issue = error.localizedDescription }
    }
}

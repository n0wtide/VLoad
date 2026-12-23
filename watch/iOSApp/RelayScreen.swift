import SwiftUI

@MainActor
struct RelayScreen: View {
    @ObservedObject var sync: iOSSyncCoordinator
    @ObservedObject var model: RelayViewModel
    @State private var showingArchives = false
    @State private var recentOpen = false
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
            header.listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 12, trailing: 16))
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
            if showingArchives {
                archiveRows
            } else {
                let lines = model.filteredLines
                let today = lines.filter { Calendar.current.isDateInToday($0.lastAttempt) }
                let older = lines.filter { !Calendar.current.isDateInToday($0.lastAttempt) }
                if lines.isEmpty {
                    EmptyPanel(symbol: "flag", title: "暂无待续线路", message: "未完攀的线路会按最近尝试时间出现在这里。")
                        .listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
                if !today.isEmpty {
                    BlockHeading("今天", "\(today.count) 条线路").listRowBackground(Color.clear).listRowSeparator(.hidden)
                    rows(today)
                }
                group("近 30 天内", lines: older.filter { !model.isStale($0) }, open: $recentOpen)
                group("超过 30 天未尝试", lines: older.filter { model.isStale($0) }, open: $staleOpen)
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
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(showingArchives ? "已归档" : "待续线路").font(.largeTitle.bold())
                Text("\(showingArchives ? archives.count : model.filteredLines.count)").font(Ink.number(22))
                    .foregroundStyle(Ink.accent)
                Spacer()
                Button { showingArchives.toggle() } label: { Text(showingArchives ? "返回待续" : "已归档").pill() }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 3) {
                    filter("全部岩馆", nil)
                    ForEach(gyms) { gym in filter(gym.branchName ?? gym.name, gym.id) }
                }
            }.padding(3).background(Ink.panel, in: Capsule())
            if !sync.watchInstalled || !sync.watchPaired {
                Text("已保存到手机，等待手表连接").font(.footnote).foregroundStyle(Ink.muted)
            } else if sync.watchStatus.contains("传输") || sync.watchStatus.contains("失败") {
                Text(sync.watchStatus).font(.footnote).foregroundStyle(Ink.secondary)
            }
        }.buttonStyle(.plain)
    }

    private func filter(_ title: String, _ id: String?) -> some View {
        Button { model.gymID = id } label: {
            Text(title).font(.subheadline.weight(.medium)).padding(.horizontal, 16).frame(height: 42)
                .foregroundStyle(model.gymID == id ? Ink.onAccent : Ink.secondary)
                .background(model.gymID == id ? Ink.accent : Color.clear, in: Capsule())
        }
    }

    @ViewBuilder private func group(_ title: String, lines: [RelayLine], open: Binding<Bool>) -> some View {
        if !lines.isEmpty {
            Button { withAnimation { open.wrappedValue.toggle() } } label: {
                HStack {
                    Image(systemName: "clock.arrow.circlepath").foregroundStyle(Ink.muted)
                    Text(title).font(.headline)
                    Spacer()
                    Text("\(lines.count)").font(Ink.number(16))
                    Image(systemName: open.wrappedValue ? "chevron.down" : "chevron.right").font(.caption)
                }.phoneCard()
            }.buttonStyle(.plain).listRowBackground(Color.clear).listRowSeparator(.hidden)
            if open.wrappedValue { rows(lines) }
        }
    }

    private func rows(_ lines: [RelayLine]) -> some View {
        ForEach(lines) { line in
            Button { openSession(line) } label: { card(line) }
                .buttonStyle(.plain).listRowBackground(Color.clear).listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button("归档") { selection = line }.tint(.indigo)
                }
                .contextMenu { Button("归档线路") { selection = line } }
        }
    }

    private func card(_ line: RelayLine) -> some View {
        let gym = sync.allGyms.first { $0.id == line.problem.gymId }
        let band = gym?.gradeBands.first { $0.code == line.problem.gradeCode }
        return VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 12) {
                BandDot(band: band, size: 21)
                Text(band?.shortTitle ?? line.problem.gradeLabel).font(.headline)
                Text(line.problem.wallAngle.chineseLabel).font(.footnote).padding(.horizontal, 10)
                    .padding(.vertical, 5).background(Ink.control, in: RoundedRectangle(cornerRadius: 6))
                Spacer()
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Ink.muted)
            }
            Text(gym?.displayTitle ?? "旧场次岩馆").font(.subheadline).foregroundStyle(Ink.secondary)
            if !sync.gyms.contains(where: { $0.id == gym?.id }) {
                Text("岩馆已停用或缺少目录，暂不回推").font(.caption).foregroundStyle(Ink.muted)
            }
            Divider()
            HStack {
                Text("累计").font(.footnote)
                Text(model.tries(line)).font(Ink.number(18))
                HStack(spacing: 3) {
                    ForEach(0..<min(10, line.priorAttempts), id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 1).fill(band?.swatch ?? Ink.muted).frame(width: 4, height: 14)
                    }
                }.accessibilityHidden(true)
                Spacer()
                let today = Calendar.current.isDateInToday(line.lastAttempt)
                Text(line.lastAttempt.phoneDate(today ? "最近  HH:mm" : "MM/dd HH:mm"))
                    .font(Ink.number(12, .medium)).foregroundStyle(Ink.secondary)
            }.lineLimit(1).minimumScaleFactor(0.65)
            if model.partial.contains(line.id.lowercased()) {
                Text("旧记录不完整，仅显示已知把数").font(.caption).foregroundStyle(Ink.muted)
            }
        }.phoneCard()
    }

    @ViewBuilder private var archiveRows: some View {
        if archives.isEmpty {
            EmptyPanel(symbol: "archivebox", title: "尚无归档", message: "在待续卡片上左滑即可归档。")
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
        }
        ForEach(archives) { item in
            let line = model.archiveDetails[item.id.lowercased()]
            let gym = sync.allGyms.first { $0.id == item.gymID }
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(line?.problem.gradeLabel ?? "线路 \(String(item.id.suffix(6)))").font(.headline)
                    Text(gym?.displayTitle ?? "旧场次岩馆").font(.subheadline)
                    Text(item.archivedAt.phoneDate("yyyy/MM/dd HH:mm")).font(.caption).foregroundStyle(Ink.muted)
                }
                Spacer()
                Button { Task { await perform { try await model.restore(item.id) } } } label: {
                    Text("恢复").pill(active: true)
                }
            }.phoneCard().listRowBackground(Color.clear).listRowSeparator(.hidden)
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

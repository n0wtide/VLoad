import SwiftUI

@MainActor
struct SessionDetailScreen: View {
    @ObservedObject var sync: iOSSyncCoordinator
    let id: String
    @StateObject private var detail: SessionDetailViewModel
    @State private var editing: SessionDocument?
    @State private var correction: TimelineEvent?
    @State private var showUndone = false
    private enum Section: String, CaseIterable { case performance = "表现", timeline = "时间轴", effort = "体能" }
    @State private var section = Section.performance
    @State private var focusEvent: String?
    @State private var grade: String?
    @State private var archive: RelayLine?
    @State private var error: String?

    init(sync: iOSSyncCoordinator, id: String) {
        self.sync = sync
        self.id = id
        _detail = StateObject(wrappedValue: SessionDetailViewModel(store: sync.environment.store, provider: sync.environment.heartRate))
    }

    var body: some View {
        Group {
            switch detail.state {
            case .loading: ProgressView()
            case .failed(let message): Text(message)
            case .loaded(let document, let analysis):
                review(document, analysis)
                    .toolbar {
                        ToolbarItem(placement: .primaryAction) {
                            Button(analysis.overview.srpe == nil ? "补评分" : "编辑") { editing = document }
                        }
                    }
                    .sheet(item: $correction) { event in
                        CorrectionSheet(document: document, event: event, store: sync.environment.store)
                    }
                    .sheet(item: $editing) { document in
                        PostClimbSheet(document: document, environment: sync.environment)
                    }
            }
        }
        .phonePage()
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: id) {
            let stream = await sync.environment.store.changes()
            await detail.refresh(id: id)
            for await change in stream {
                switch change {
                case .session, .library, .relay: await detail.refresh(id: id)
                case .gym, .backup: break
                }
            }
        }
        .confirmationDialog("归档后将从手表待续列表移除，保留训练记录。",
                            isPresented: Binding(get: { archive != nil }, set: { if !$0 { archive = nil } }),
                            titleVisibility: .visible, presenting: archive) { line in
            Button("归档线路") {
                Task {
                    do { try await sync.environment.relay.archive(line) }
                    catch { self.error = error.localizedDescription }
                }
            }
        }
    }

    private func review(_ document: SessionDocument, _ analysis: SessionAnalysis) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    ReviewSummary(document: document, overview: analysis.overview)
                    RecapLinks(store: sync.environment.store, session: id)
                    Picker("训练详情", selection: $section) {
                        ForEach(Section.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented).id("sections")
                    switch section {
                    case .performance:
                        performance(analysis)
                    case .timeline:
                        timeline(analysis).onAppear {
                            let target = focusEvent
                            focusEvent = nil
                            if let target { reader.scrollTo(target, anchor: .center) }
                            else if grade != nil { reader.scrollTo("sections", anchor: .top) }
                        }
                    case .effort:
                        BlockHeading("心率")
                        HeartPanel(document: document, analysis: analysis, state: detail.heartRate) {
                            Task { await detail.loadHeartRate() }
                        }
                        BlockHeading("时间与消耗")
                        TrainingTimes(overview: analysis.overview)
                    }
                    if let error { Text(error).foregroundStyle(Ink.warning) }
                }.padding(20)
            }
        }
    }

    @ViewBuilder
    private func performance(_ analysis: SessionAnalysis) -> some View {
        if analysis.highlights.contains(where: { $0.kind != .sessionSummary }) {
            highlights(analysis)
        }
        BlockHeading("难度分布", "\(analysis.overview.distinctProblemCount) 条线路")
        GradePanel(rows: analysis.gradeBands, selected: Binding(get: { grade }, set: { value in
            grade = value
            section = .timeline
        }))
        if analysis.issues.contains(.unknownGrade) {
            Text("未知色标不参与最高色带排名。").font(.caption).foregroundStyle(Ink.muted)
        }
        pending(analysis)
        BlockHeading("地形与技术", "按线路去重")
        ProfilePanel(profile: analysis.profile)
        if analysis.issues.contains(.legacyDefaultAngle) {
            Text("旧场次的直壁可能是默认值。").font(.caption).foregroundStyle(Ink.muted)
        }
    }

    private func highlights(_ analysis: SessionAnalysis) -> some View {
        VStack(spacing: 0) {
            ForEach(analysis.highlights) { entry in
                let event = analysis.timeline.last { row in
                    guard !row.isUndone else { return false }
                    if let problem = entry.problemID { return row.problemID == problem }
                    return entry.kind == .flashSummary ? row.badges.contains(.flash) : true
                }
                if entry.id != analysis.highlights.first?.id { Divider() }
                Button {
                    guard let event else { return }
                    grade = nil
                    focusEvent = event.id
                    section = .timeline
                } label: {
                    HStack(spacing: 10) {
                        if entry.gradeCode != nil { BandDot(band: event?.band, size: 11) }
                        else { Image(systemName: "bolt").font(.footnote).foregroundStyle(Ink.accent) }
                        Text(entry.summary).font(.subheadline).multilineTextAlignment(.leading)
                        Spacer()
                        if event != nil { RowChevron() }
                    }.frame(minHeight: 48).contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(event == nil)
            }
        }.padding(.horizontal, 16).padding(.vertical, 4).phoneCard(0)
    }

    private func timeline(_ analysis: SessionAnalysis) -> some View {
        let matching = analysis.timeline.filter { grade == nil || ($0.band?.code ?? "unknown") == grade }
        let active = matching.filter { !$0.isUndone }
        let undone = matching.filter(\.isUndone)
        return VStack(alignment: .leading, spacing: 10) {
            BlockHeading("时间轴", "\(active.count) 条有效")
            if let grade {
                let label = analysis.gradeBands.first { $0.band.code == grade }?.band.shortTitle ?? "未知色标"
                Button { self.grade = nil } label: { Label(label, systemImage: "xmark").pill(active: true) }
            }
            if active.isEmpty { Text("暂无有效记录").font(.footnote).foregroundStyle(Ink.muted) }
            VStack(spacing: 0) {
                ForEach(Array(active.enumerated()), id: \.element.id) { index, event in
                    let gap = grade == nil && index + 1 < active.count ? active[index + 1].gapSincePreviousSec : nil
                    Button { correction = event } label: {
                        TimelineRow(event: event, gap: gap)
                    }.buttonStyle(.plain).id(event.id)
                }
            }
            if !undone.isEmpty {
                Divider()
                DisclosureGroup("查看 \(undone.count) 条已撤回记录", isExpanded: $showUndone) {
                    ForEach(undone) { event in
                        Button { correction = event } label: { TimelineRow(event: event, gap: nil) }.buttonStyle(.plain)
                    }
                }.font(.subheadline).foregroundStyle(Ink.secondary)
            }
        }.padding(.top, 12)
    }

    @ViewBuilder
    private func pending(_ analysis: SessionAnalysis) -> some View {
        let ids = Set(analysis.pendingProblemIDs.map { $0.lowercased() })
        let allIDs = Set(analysis.timeline.filter { !$0.isUndone }.map { $0.problemID.lowercased() })
        let matches = sync.environment.relay.lines.filter { ids.contains($0.id.lowercased()) }
        let archived = sync.environment.relay.archived.filter { allIDs.contains($0.id.lowercased()) }
        if !matches.isEmpty || !archived.isEmpty {
            BlockHeading("本场待续", "\(matches.count) 条线路").padding(.top, 12)
            VStack(spacing: 12) {
                ForEach(matches) { line in
                    HStack {
                        BandDot(band: analysis.gradeBands.first { $0.band.code == line.problem.gradeCode }?.band)
                        Text(line.problem.gradeLabel)
                        Text(line.problem.wallAngle.chineseLabel).foregroundStyle(Ink.secondary)
                        Spacer()
                        Text(sync.environment.relay.tries(line)).monospacedDigit()
                        Button { archive = line } label: { Text("归档").pill() }
                    }.font(.subheadline).lineLimit(1).minimumScaleFactor(0.75)
                }
                ForEach(archived) { row in
                    if let event = analysis.timeline.last(where: { $0.problemID.lowercased() == row.id.lowercased() }) {
                        HStack {
                            BandDot(band: event.band)
                            Text(event.band?.shortTitle ?? "未知色标")
                            Spacer()
                            Text("已归档").foregroundStyle(Ink.muted)
                        }.font(.subheadline)
                    }
                }
            }.phoneCard()
        }
    }
}

struct HeartPanel: View {
    let document: SessionDocument
    let analysis: SessionAnalysis
    let state: HeartRateSeriesState
    let load: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                value(analysis.overview.avgHr, "平均 BPM")
                Divider().frame(height: 26)
                value(analysis.overview.maxHr, "最高 BPM")
            }
            Divider()
            if let start = VLoadDateCodec.date(document.payload.session.startedAt),
               let end = document.payload.session.endedAt.flatMap(VLoadDateCodec.date), end > start {
                switch state {
                case .notRequested:
                    Button("读取本场心率样本", action: load).buttonStyle(PhoneAction(primary: false))
                case .loading: ProgressView("正在读取心率")
                case .available(let points): plot(points, start: start, end: end)
                case .noSamples: fallback("本场暂无可读取的逐点心率")
                case .failed(let message): fallback(message)
                case .unavailable: fallback("此设备不支持读取心率")
                }
            } else { fallback("缺少完整训练时间", retry: false) }
        }.phoneCard()
    }

    private func value(_ number: Double?, _ title: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(number.map { String(format: "%.0f", $0) } ?? "—").font(Ink.number(23))
            Text(title).font(.caption).foregroundStyle(Ink.secondary)
        }.lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
    }

    private func fallback(_ message: String, retry: Bool = true) -> some View {
        HStack {
            Image(systemName: "heart").font(.title2).foregroundStyle(Ink.muted)
            Text(message).font(.subheadline)
            Spacer()
            if retry { Button("重试", action: load).font(.subheadline).frame(minHeight: 44) }
        }
    }

    private func plot(_ points: [HeartRatePoint], start: Date, end: Date) -> some View {
        let span = end.timeIntervalSince(start)
        let low = floor((points.map(\.bpm).min() ?? 0) / 10) * 10
        let high = max(low + 10, ceil((points.map(\.bpm).max() ?? 0) / 10) * 10)
        return VStack(spacing: 6) {
            HStack(spacing: 7) {
                VStack {
                    Text(String(format: "%.0f", high))
                    Spacer()
                    Text(String(format: "%.0f", low))
                }.padding(.bottom, 22)
                Canvas { context, size in
                    let height = size.height - 24
                    for y in [CGFloat.zero, height / 2, height] {
                        context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(Ink.edge))
                    }
                    var previous: (Date, CGPoint)?
                    var trace = Path()
                    for point in points {
                        let x = size.width * CGFloat(point.timestamp.timeIntervalSince(start) / span)
                        let y = height * CGFloat((high - point.bpm) / (high - low))
                        let p = CGPoint(x: x, y: y)
                        if let (date, last) = previous, point.timestamp.timeIntervalSince(date) <= 90 {
                            trace.move(to: last)
                            trace.addLine(to: p)
                        }
                        context.fill(Path(ellipseIn: CGRect(x: x - 1, y: y - 1, width: 2, height: 2)), with: .color(Ink.accent))
                        previous = (point.timestamp, p)
                    }
                    context.stroke(trace, with: .color(Ink.accent), lineWidth: 1.8)
                    for event in analysis.timeline where !event.isUndone && event.timestamp >= start && event.timestamp <= end {
                        let x = size.width * CGFloat(event.timestamp.timeIntervalSince(start) / span)
                        let dot = CGRect(x: x - 4, y: height + 11, width: 8, height: 8)
                        context.fill(Path(ellipseIn: dot), with: .color(event.band?.swatch ?? Ink.muted))
                    }
                }.accessibilityLabel("本场 \(points.count) 个心率样本与攀爬时间")
            }.frame(height: 130)
            HStack {
                Text(start.phoneDate("HH:mm"))
                Spacer()
                Text(start.addingTimeInterval(span / 2).phoneDate("HH:mm"))
                Spacer()
                Text(end.phoneDate("HH:mm"))
            }.padding(.leading, 26)
        }.font(Ink.number(11, .medium)).foregroundStyle(Ink.muted)
    }
}

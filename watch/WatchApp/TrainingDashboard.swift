import SwiftUI

struct RelaySnapshot {
    let lines: [RelayLine]
    let index: Int
    let current: Bool
    let saved: Int

    init(lines: [RelayLine], index: Int, attempts: [SyncAttemptInput], counters: [String: ProjectCounter]?) {
        self.lines = lines
        self.index = lines.indices.contains(index) ? index : 0
        let id = lines.indices.contains(index) ? lines[index].id : lines.first?.id
        current = attempts.contains { $0.problemId == id && $0.undoneAt == nil }
        saved = id.flatMap { counters?[$0]?.count } ?? 0
    }
}

private struct RouteTouchArea: Shape {
    let maximumHeight: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: min(rect.height, maximumHeight)))
    }
}

struct TrainingDashboard: View {
    let draft: ActiveClimbDraft
    let layout: WatchLayout
    let heartRate: Double?
    let calories: Double?
    let dim: Bool
    let still: Bool
    let active: Bool
    let phase: WorkoutPhase
    let totals: [String: Int]
    let lines: [RelayLine]
    let index: Int
    let canRestore: Bool
    let frozen: RelaySnapshot?
    var progress: CGFloat = 0
    var activity: ActivityReadout?
    var activityHint = "暂无数据"
    let resume: () -> Void
    let newRoute: () -> Void
    let selectLine: (RelayLine, Bool) -> Void
    let projectAction: () -> Void
    let undo: () -> Void
    let restore: () -> Void
    private var ready: Bool { phase == .running && draft.canRecord }
    private var paused: Bool { draft.pausedAt != nil }
    private var selected: RelayLine? { lines.indices.contains(index) ? lines[index] : lines.first }
    private var hasStrip: Bool { !ready || draft.counter != nil || !lines.isEmpty }
    private var outgoing: DashboardTransition {
        DashboardTransition(progress: progress, incoming: false, still: still, layout: layout)
    }

    var body: some View {
        let l = layout
        VStack(spacing: 0) {
            Button(action: newRoute) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: l.x(4)) {
                        Text(draft.gym.compactName)
                            .accessibilityLabel(Text(draft.gym.name))
                            .font(l.font(13, .bold))
                            .lineLimit(1).minimumScaleFactor(0.62).truncationMode(.middle)
                        Spacer(minLength: 0)
                        if !dim {
                            if paused {
                                Image(systemName: "pause.fill").foregroundStyle(Color.ember)
                            } else {
                                Circle().fill(ready ? Color.go : .ember).frame(width: l.x(6), height: l.x(6))
                            }
                        }
                    }
                    .frame(width: l.x(91), height: l.y(32))
                    .padding(.leading, l.x(2))
                    .padding(.bottom, hasStrip ? 0 : l.y(11) * (1 - progress))
                    // Leave the upper trailing corner to the actual watchOS time.
                    TrainingTime(draft: draft, layout: l, active: active && ready, dim: dim)
                        .frame(height: l.y(40))
                        .offset(y: -l.y(4) * progress)
                        .padding(.bottom, hasStrip ? 0 : l.y(12))
                    HStack(spacing: l.x(4)) {
                        metric(calories, size: 26.5, minDigits: 2)
                        Text("动态\n千卡").font(l.font(10.5, .semibold)).foregroundStyle(Color.mist)
                            .fixedSize()
                        Spacer(minLength: 0)
                        if !dim && (draft.rest != nil || draft.segments?.last != nil) {
                            TrainingNotice(layout: l, rest: draft.rest, segment: draft.segments?.last,
                                           active: active, still: still)
                                .allowsHitTesting(false)
                        }
                    }
                    .frame(height: l.y(30))
                    .modifier(outgoing)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(RouteTouchArea(maximumHeight: progress > 0 ? l.y(71) : .infinity))
            }
            .watchDoubleTap(ready && draft.counter == nil && progress == 0)
            .disabled(!ready || draft.counter != nil || dim)
            .allowsHitTesting(!dim && ready && draft.counter == nil)
            .accessibilityHint("轻点记录新线路")
            .padding(.bottom, hasStrip ? 0 : l.y(13))

            HStack(spacing: l.x(3)) {
                HStack(spacing: l.x(4)) {
                    metric(heartRate, size: 25)
                    HeartPulse(rate: heartRate, still: still || !active || paused || progress > 0, layout: l)
                }
                .frame(width: l.x(67), alignment: .leading)
                Spacer(minLength: 0)
                if let counter = draft.counter {
                    VStack(alignment: .trailing, spacing: l.y(1)) {
                        HStack(spacing: l.x(3)) {
                            GradeDot(band: band(counter.line), size: l.x(7))
                            Text("\(counter.line.problem.wallAngle.chineseLabel) #\(number(counter.line))")
                            marker(counter.line)
                        }
                        .font(l.font(10)).foregroundStyle(Color.mist)
                        Text("累计 \(counter.totalCount) 把").font(l.font(12, .bold)).foregroundStyle(Color.ember)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .animation(still ? nil : .easeOut(duration: 0.14), value: counter.totalCount)
                    }
                    .lineLimit(1).minimumScaleFactor(0.7)
                } else if canRestore {
                    Button(action: restore) {
                        Label("恢复", systemImage: "arrow.uturn.left")
                            .font(l.font(11, .semibold)).foregroundStyle(Color.frost)
                            .frame(maxWidth: .infinity).frame(height: l.y(30))
                            .background(Color.frost.opacity(0.16), in: Capsule())
                    }.disabled(!ready)
                } else {
                    sends
                        .watchChoice(longLabel: "撤销上一条", duration: 600, outlineScale: l.scale, hold: undo)
                        .disabled(!ready || draft.lastActive == nil)
                }
            }
            .frame(height: l.y(34))
            .modifier(outgoing)

            Spacer(minLength: 0)
        }
        .frame(height: l.y(182), alignment: .top)
        .overlay(alignment: .bottom) {
            if hasStrip {
                actionStrip
                    .modifier(outgoing)
                    .lineLimit(1).minimumScaleFactor(0.72)
                    .frame(height: l.y(46))
                    .animation(still ? nil : .easeOut(duration: 0.15), value: paused)
                    .animation(still ? nil : .easeOut(duration: 0.15), value: draft.counter?.line.id)
                    .transition(.offset(y: l.y(44)).combined(with: .opacity))
            }
        }
        .overlay(alignment: .bottomLeading) {
            // Keep the incoming view mounted during settlement in both directions.
            ActivityPage(layout: l, data: activity, progress: progress, still: still, activityHint: activityHint)
                .frame(height: l.y(111))
                .accessibilityHidden(progress < 1)
        }
        .animation(still ? nil : .smooth(duration: hasStrip ? 0.32 : 0.26), value: hasStrip)
        .padding(.horizontal, l.x(10))
        .overlay(alignment: .topTrailing) {
            VStack(spacing: l.y(4)) {
                Circle().fill(.white.opacity(1 - 0.68 * Double(progress)))
                Circle().fill(.white.opacity(0.32 + 0.68 * Double(progress)))
            }
            .frame(width: l.x(4), height: l.y(12))
            .padding(.top, l.y(35)).padding(.trailing, l.x(3))
            .allowsHitTesting(false).accessibilityHidden(true)
        }
        .clipped()
        .frame(maxHeight: .infinity, alignment: .top)
        .opacity(dim ? 0.52 : 1)
    }

    @ViewBuilder private var actionStrip: some View {
        let l = layout
        if phase != .running || draft.endedAt != nil {
            HStack(spacing: l.x(6)) {
                if phase == .starting || phase == .finishing { ProgressView().controlSize(.small) }
                Text(phase == .starting ? "正在开始" : phase == .finishing ? "正在保存" : "右滑保存训练")
            }
            .font(l.font(12, .semibold)).foregroundStyle(Color.mist)
            .frame(maxWidth: .infinity).frame(height: l.y(38))
        } else if paused {
            Button(action: resume) {
                Label("继续训练", systemImage: "play.fill")
                    .font(l.font(13, .bold)).foregroundStyle(Color.black)
                    .frame(maxWidth: .infinity).frame(height: l.y(38))
                    .background(Color.go, in: Capsule())
            }
        } else if let counter = draft.counter {
            let tries = max(1, counter.count)
            let finish = counter.priorCount > 0 ? "嗑过了 · 共 \(counter.priorCount + tries) 把" : "嗑过了 · 记 \(tries) 把"
            let exit = counter.count > 0 ? "暂存 \(counter.count) 把 · 退出" : "退出计数"
            let fg: Color = index == 0 ? .black : index == 1 ? .go : .mist
            let bg: Color = index == 0 ? .chalk : index == 1 ? Color(vloadHex: "#103A26") : .graphite
            HStack(spacing: l.x(4)) {
                Button(action: projectAction) {
                    Text(index == 0 ? "+1 尝试" : index == 1 ? finish : exit)
                        .font(l.font(13, .bold)).foregroundStyle(fg)
                        .frame(maxWidth: .infinity).frame(height: l.y(38))
                        .background(bg, in: Capsule())
                        .overlay { Capsule().strokeBorder(fg.opacity(index == 1 ? 0.8 : 0.15)) }
                }
                .watchDoubleTap(index == 0 && progress == 0)
                .accessibilityHint("转动表冠切换加一次、完攀或退出")
                position(3)
            }
            .animation(still ? nil : .easeOut(duration: 0.12), value: index)
        } else if let line = selected {
            HStack(spacing: l.x(4)) {
                relay(line)
                if lines.count > 1 { position(lines.count) }
            }
            .animation(still ? nil : .easeOut(duration: 0.12), value: line.id)
            .disabled(frozen != nil)
            .allowsHitTesting(frozen == nil)
            .accessibilityHidden(frozen != nil)
        }
    }

    private func position(_ count: Int) -> some View {
        let active = index == 0 ? 0 : (index >= count - 1 ? min(2, count - 1) : 1)
        return VStack(spacing: layout.y(2)) {
            ForEach(0..<min(count, 3), id: \.self) { step in
                Capsule().fill(Color.white.opacity(active == step ? 0.92 : 0.28))
                    .frame(width: layout.x(2.5), height: layout.y(active == step ? 7 : 3))
            }
        }
        .accessibilityHidden(true)
    }

    private func relay(_ line: RelayLine) -> some View {
        let l = layout
        let saved = frozen?.saved ?? draft.savedCounters?[line.id]?.count ?? 0
        let current = frozen?.current ?? draft.isCurrent(line.id)
        let route = line.problem
        let when = current ? "本场" : line.lastAttempt.formatted(.dateTime.month(.twoDigits).day(.twoDigits))
        let count = line.priorAttempts > 0 ? " · \(line.priorAttempts) 把" : ""
        let detail = saved > 0 ? "已暂存 \(saved) 把" : "\(when)\(count)"
        let shape = RoundedRectangle(cornerRadius: l.x(15), style: .continuous)
        return HStack(spacing: l.x(5)) {
            GradeDot(band: band(line), size: l.x(11))
            VStack(alignment: .leading, spacing: 0) {
                Text("\(band(line)?.colorName ?? route.gradeLabel) · \(route.wallAngle.chineseLabel)")
                    .font(l.font(12, .semibold))
                Text(detail).font(l.font(9.5))
                    .foregroundStyle(saved > 0 ? Color.ember : .mist)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: l.y(1)) {
                HStack(spacing: l.x(3)) {
                    Text("续磕")
                    marker(line)
                }
                .foregroundStyle(saved > 0 ? Color.ember : .frost)
                if lines.count > 1 {
                    Text("\(index + 1)/\(lines.count)").monospacedDigit().foregroundStyle(Color.mist)
                        .contentTransition(.numericText())
                } else {
                    Text("长按计数").font(l.font(9)).foregroundStyle(Color.mist)
                }
            }
            .font(l.font(10, .semibold))
        }
        .padding(.horizontal, l.x(9))
        .frame(height: l.y(39))
        .background(Color.graphite, in: shape)
        .overlay { shape.strokeBorder(saved > 0 ? Color.ember.opacity(0.5) : Color.mist.opacity(0.16)) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(route.gradeLabel) \(route.wallAngle.chineseLabel) 第\(index + 1)条 \(detail)")
        .watchChoice(longLabel: "进入嗑线模式", tap: { selectLine(line, false) }, hold: { selectLine(line, true) })
        .accessibilityHint("轻点录入新增把数，长按进入计数")
        .id(line.id)
    }

    private func metric(_ number: Double?, size: CGFloat, minDigits: Int = 1) -> some View {
        let text = number.map { value -> String in
            let rounded = max(0, Int(value.rounded()))
            return minDigits > 1 ? String(format: "%0\(minDigits)d", rounded) : "\(rounded)"
        } ?? "—"
        return Text(text)
            .font(layout.font(size, .semibold, rounded: true)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.75)
    }

    private func number(_ line: RelayLine) -> Int {
        (lines.firstIndex { $0.id == line.id } ?? 0) + 1
    }

    private func marker(_ line: RelayLine) -> some View {
        Circle()
            .fill((frozen?.current ?? draft.isCurrent(line.id)) ? Color.chalk : .clear)
            .overlay { Circle().strokeBorder(Color.chalk, lineWidth: 1.2) }
            .frame(width: layout.x(5.5), height: layout.x(5.5))
    }

    private func band(_ line: RelayLine) -> GradeBand? {
        draft.gym.gradeBands.first { $0.code == line.problem.gradeCode }
    }

    private var sends: some View {
        let groups = draft.gym.sortedGradeBands.reversed().filter { totals[$0.code] != nil }
        let count = totals.values.reduce(0, +)
        let l = layout
        return VStack(alignment: .trailing, spacing: 1) {
            HStack(spacing: l.x(3)) {
                if draft.lastActive != nil { Image(systemName: "arrow.uturn.backward").font(l.font(9)) }
                Text("已过 \(count) 条").font(l.font(10.5)).monospacedDigit()
            }
            .foregroundStyle(Color.mist)
            if count > 0 {
                HStack(spacing: l.x(count >= 10 ? 4 : 6)) {
                    ForEach(groups.prefix(groups.count > 3 ? 2 : 3)) { band in
                        HStack(spacing: l.x(2)) {
                            GradeDot(band: band, size: l.x(7))
                            Text("\(totals[band.code, default: 0])")
                        }
                    }
                    if groups.count > 3 {
                        Text("+\(groups.dropFirst(2).reduce(0) { $0 + totals[$1.code, default: 0] })")
                    }
                }
                .font(l.font(11.5, .semibold, rounded: true)).monospacedDigit()
            }
        }
        .lineLimit(1).minimumScaleFactor(0.68)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("已过 \(count) 条，" + groups.map { "\($0.label) \(totals[$0.code, default: 0])条" }.joined(separator: "，"))
    }
}

private struct TrainingNotice: View {
    let layout: WatchLayout
    let rest: RestInterval?
    let segment: SegmentBoundary?
    let active: Bool
    let still: Bool
    @State private var expired: Date?
    #if os(macOS)
    @Environment(\.previewDate) private var now
    #else
    private var now: Date { .now }
    #endif

    var body: some View {
        Group {
            if let segment, expired != segment.date, now.timeIntervalSince(segment.date) < 2.5 {
                VStack(alignment: .trailing, spacing: 0) {
                    Text("第 \(segment.number) 段").font(layout.font(10, .semibold))
                    Text(TrainingClock.interval(Int(segment.duration))).font(layout.font(13, .bold, rounded: true))
                }
                .foregroundStyle(Color.frost)
                .transition(.opacity)
            } else if let rest {
                #if os(macOS)
                countdown(rest, at: now)
                #else
                if active && rest.frozen == nil {
                    TimelineView(.periodic(from: .now, by: 1)) { tick in countdown(rest, at: tick.date) }
                } else { countdown(rest, at: now) }
                #endif
            }
        }
        .frame(width: layout.x(51), alignment: .trailing)
        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        .task(id: segment?.date) {
            guard let segment else { return }
            let remaining = 2.5 - now.timeIntervalSince(segment.date)
            guard remaining > 0 else { return }
            do { try await Task.sleep(for: .seconds(remaining)) } catch { return }
            withAnimation(still ? nil : .easeOut(duration: 0.2)) { expired = segment.date }
        }
    }

    private func countdown(_ rest: RestInterval, at date: Date) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text("休息").font(layout.font(10, .semibold))
            Text(TrainingClock.interval(Int(ceil(rest.remaining(at: date))))).font(layout.font(14, .bold, rounded: true))
        }
        .foregroundStyle(Color.go)
    }
}

private struct TrainingTime: View {
    let draft: ActiveClimbDraft
    let layout: WatchLayout
    let active: Bool
    let dim: Bool
    #if os(macOS)
    @Environment(\.previewDate) private var previewDate
    #endif

    var body: some View {
        #if os(macOS)
        time(at: previewDate)
        #else
        if !active || draft.pausedAt != nil || draft.endedAt != nil {
            time(at: .now)
        } else {
            // Align second and minute ticks to effective training time, including resumed sessions.
            let origin = draft.startedAt.addingTimeInterval(draft.pausedDuration ?? 0)
            TimelineView(.periodic(from: origin, by: dim ? 60 : 1)) { tick in
                if !dim && draft.elapsed(at: tick.date) < 3600 {
                    TimelineView(.animation(minimumInterval: 1 / 30)) { frame in
                        time(at: frame.date)
                    }
                } else {
                    time(at: tick.date)
                }
            }
        }
        #endif
    }

    private func time(at date: Date) -> some View {
        Text(verbatim: TrainingClock.text(draft.elapsed(at: date), dim: dim))
            .font(layout.font(31, .bold, rounded: true)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.74).tracking(-0.4 * layout.scale)
            .foregroundStyle(Color(vloadHex: "#FFE43D"))
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct HeartPulse: View {
    let rate: Double?
    let still: Bool
    let layout: WatchLayout

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: still || rate == nil)) { tick in
            let phase = (tick.date.timeIntervalSinceReferenceDate * (rate ?? 0) / 60).truncatingRemainder(dividingBy: 1)
            Image(systemName: "heart.fill")
                .font(layout.font(13, .semibold))
                .foregroundStyle(Color(vloadHex: "#FF4649"))
                .scaleEffect(still ? 1 : 1 + 0.10 * max(0, 1 - phase * 4))
                .accessibilityLabel("心率")
        }
    }
}

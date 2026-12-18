import SwiftUI

struct TrainingDashboard: View {
    let draft: ActiveClimbDraft
    let layout: WatchLayout
    let heartRate: Double?
    let calories: Double?
    let dim: Bool
    let still: Bool
    let phase: WorkoutPhase
    let totals: [String: Int]
    let lines: [RelayLine]
    let index: Int
    let canRestore: Bool
    let resume: () -> Void
    let newRoute: () -> Void
    let selectLine: (RelayLine, Bool) -> Void
    let projectAction: () -> Void
    let undo: () -> Void
    let restore: () -> Void
    var deferRelay = false
    private var ready: Bool { phase == .running && draft.canRecord }
    private var paused: Bool { draft.pausedAt != nil }
    private var selected: RelayLine? { lines.indices.contains(index) ? lines[index] : lines.first }
    private var showsStrip: Bool {
        !ready || draft.counter != nil || (!deferRelay && selected != nil)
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
                    .frame(width: l.x(91), height: l.y(30))
                    .padding(.leading, l.x(2))
                    DashboardClock(draft: draft, layout: l, dim: dim)
                        .frame(height: l.y(showsStrip ? 35 : 36))
                        .padding(.top, showsStrip ? 0 : l.y(8))
                    metrics
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .watchDoubleTap(ready && draft.counter == nil)
            .disabled(!ready || draft.counter != nil || dim)
            .allowsHitTesting(!dim && ready && draft.counter == nil)
            .accessibilityHint("轻点记录新线路")

            summary
                .frame(height: l.y(showsStrip ? 43 : 44))

            if showsStrip {
                actionStrip
                    .lineLimit(1).minimumScaleFactor(0.72)
                    .frame(height: l.y(44))
                    .animation(still ? nil : .easeOut(duration: 0.15), value: paused)
                    .animation(still ? nil : .easeOut(duration: 0.15), value: draft.counter?.line.id)
                    .transition(still ? .identity : .offset(y: l.y(44)).combined(with: .opacity))
            }
            Spacer(minLength: 0)
        }
        .animation(still ? nil : .spring(response: 0.34, dampingFraction: 0.84), value: showsStrip)
        .padding(.horizontal, l.x(10))
        .opacity(dim ? 0.52 : 1)
    }

    // Keep the same two readouts alive while they make room for the relay.
    private var metrics: some View {
        let l = layout
        let arrangement = showsStrip
            ? AnyLayout(HStackLayout(spacing: l.x(8)))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: l.y(3)))
        return arrangement {
            HStack(spacing: l.x(showsStrip ? 3 : 5)) {
                metric(calories, minDigits: 2)
                Text(showsStrip ? "动态\n千卡" : "动态千卡")
                    .font(l.font(showsStrip ? 11.5 : 13, .semibold))
                    .fixedSize().foregroundStyle(Color.mist)
                    .contentTransition(.opacity)
                    .accessibilityLabel("动态千卡")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: l.x(3)) {
                metric(heartRate)
                HeartPulse(rate: heartRate, still: still || paused, layout: l)
            }
            // Keep a three-digit pulse clear of the unit even at 1,000 kcal.
            .frame(width: showsStrip ? l.x(56) : nil, alignment: .trailing)
        }
        .frame(height: l.y(showsStrip ? 30 : 64))
    }

    @ViewBuilder private var summary: some View {
        let l = layout
        if let counter = draft.counter {
            HStack(spacing: l.x(4)) {
                GradeDot(band: band(counter.line), size: l.x(9))
                Text("\(counter.line.problem.wallAngle.chineseLabel) #\(number(counter.line))")
                marker(counter.line)
                Spacer(minLength: 0)
                Text("累计 \(counter.totalCount) 把").font(l.font(14, .bold)).foregroundStyle(Color.ember)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(still ? nil : .easeOut(duration: 0.14), value: counter.totalCount)
            }
            .font(l.font(12, .semibold)).foregroundStyle(Color.mist)
            .lineLimit(1).minimumScaleFactor(0.7)
        } else if canRestore {
            Button(action: restore) {
                Label("恢复", systemImage: "arrow.uturn.left")
                    .font(l.font(14, .semibold)).foregroundStyle(Color.frost)
                    .frame(maxWidth: .infinity).frame(height: l.y(34))
                    .background(Color.frost.opacity(0.16), in: Capsule())
            }.disabled(!ready)
        } else {
            sends
                .watchChoice(longLabel: "撤销上一条", duration: 650, outline: true, hold: undo)
                .disabled(!ready || draft.lastActive == nil)
        }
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
                .watchDoubleTap(index == 0)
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
        let saved = draft.savedCounters?[line.id]?.count ?? 0
        let current = draft.isCurrent(line.id)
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
                    Text(saved > 0 ? "继续" : "续磕")
                    marker(line)
                }
                .foregroundStyle(saved > 0 ? Color.ember : .frost)
                if lines.count > 1 {
                    Text("\(index + 1)/\(lines.count)").monospacedDigit().foregroundStyle(Color.mist)
                        .contentTransition(.numericText())
                } else if saved == 0 {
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
        .accessibilityHint(saved > 0 ? "轻点继续计数" : "轻点续磕，长按计数")
        .id(line.id)
    }

    private func metric(_ number: Double?, minDigits: Int = 1) -> some View {
        let text = number.map { value -> String in
            let rounded = max(0, Int(value.rounded()))
            return minDigits > 1 ? String(format: "%0\(minDigits)d", rounded) : "\(rounded)"
        } ?? "—"
        return Text(text)
            .font(layout.font(showsStrip ? 21 : 24, .semibold, rounded: true).monospacedDigit())
            .lineLimit(1).minimumScaleFactor(0.72)
    }

    private func number(_ line: RelayLine) -> Int {
        (lines.firstIndex { $0.id == line.id } ?? 0) + 1
    }

    private func marker(_ line: RelayLine) -> some View {
        Circle()
            .fill(draft.isCurrent(line.id) ? Color.chalk : .clear)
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
        let total = Text("\(count)").font(l.font(24, .bold, rounded: true).monospacedDigit())
            .foregroundColor(.chalk)
        return HStack(spacing: l.x(3)) {
            Text("已过 \(total) 条")
                .font(l.font(16, .semibold)).foregroundStyle(Color.mist)
                .minimumScaleFactor(0.64)
            if draft.lastActive != nil {
                Image(systemName: "arrow.uturn.backward")
                    .font(l.font(12, .semibold)).foregroundStyle(Color.mist)
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(groups.prefix(3)) { band in
                    HStack(spacing: l.x(3)) {
                        GradeDot(band: band, size: l.x(8))
                        Text("\(totals[band.code, default: 0])")
                    }
                    .frame(height: l.y(13.5))
                }
            }
            .font(l.font(12, .semibold, rounded: true)).monospacedDigit()
            .fixedSize()
            if groups.count > 3 {
                let extra = groups.dropFirst(3).reduce(0) { $0 + totals[$1.code, default: 0] }
                Text("+\(extra)").font(l.font(11, .semibold, rounded: true))
                    .foregroundStyle(Color.mist).fixedSize()
            }
        }
        .lineLimit(1).minimumScaleFactor(0.75)
        .padding(.trailing, l.x(2))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("已过 \(count) 条，" + groups.map { "\($0.label) \(totals[$0.code, default: 0])条" }.joined(separator: "，"))
    }
}

private struct DashboardSchedule: TimelineSchedule {
    let origin: Date
    let dim: Bool

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> some Sequence<Date> {
        let slow = dim || mode == .lowFrequency
        return sequence(first: startDate) { previous in
            let next = DashboardTime.nextTick(after: previous.timeIntervalSince(origin), lowFrequency: slow)
            return origin.addingTimeInterval(next)
        }
    }
}

private struct DashboardClock: View {
    let draft: ActiveClimbDraft
    let layout: WatchLayout
    let dim: Bool

    var body: some View {
        if let frozen = draft.pausedAt ?? draft.endedAt {
            readout(draft.elapsed(at: frozen))
        } else {
            let origin = draft.startedAt.addingTimeInterval(draft.pausedDuration ?? 0)
            TimelineView(DashboardSchedule(origin: origin, dim: dim)) { tick in
                readout(tick.date.timeIntervalSince(origin))
            }
        }
    }

    private func readout(_ elapsed: TimeInterval) -> some View {
        let time = DashboardTime.readout(elapsed: elapsed, dim: dim)
        // Fixed slots keep both formats aligned without measuring a new string
        // on every tick. Only unusually long workouts need to scale down.
        let digit: CGFloat = 19
        let separator: CGFloat = 8.5
        let separators: CGFloat = dim ? 1 : 2
        let width = digit * (CGFloat(time.count) - separators) + separator * separators
        let scale = min(1, 142 / width)
        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            ForEach(Array(time.enumerated()), id: \.offset) { _, glyph in
                Text(verbatim: String(glyph))
                    .fixedSize()
                    .frame(width: layout.x((glyph.isNumber ? digit : separator) * scale))
            }
        }
        .font(layout.font(29 * scale, .bold, rounded: true))
        .foregroundStyle(Color(vloadHex: "#FFE43D"))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("训练时长 " + time)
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
                .font(layout.font(12.5, .semibold))
                .foregroundStyle(Color(vloadHex: "#FF4649"))
                .scaleEffect(still ? 1 : 1 + 0.10 * max(0, 1 - phase * 4))
                .accessibilityLabel("心率")
        }
    }
}

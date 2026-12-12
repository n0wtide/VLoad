import SwiftUI

struct TrainingDashboard: View {
    let draft: ActiveClimbDraft
    let layout: WatchLayout
    let heartRate: Double?
    let calories: Double?
    let dim: Bool
    let still: Bool
    let ready: Bool
    let lines: [RelayLine]
    let index: Int
    let canRestore: Bool
    let newRoute: () -> Void
    let selectLine: (RelayLine, Bool) -> Void
    let projectAction: () -> Void
    let undo: () -> Void
    let restore: () -> Void
    private var paused: Bool { draft.pausedAt != nil }
    private var selected: RelayLine? { lines.indices.contains(index) ? lines[index] : lines.first }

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
                    // Leave the upper trailing corner to the actual watchOS time.
                    TimelineView(.periodic(from: .now, by: dim || paused ? 60 : 1)) { tick in
                        let seconds = Int(draft.elapsed(at: tick.date))
                        let hours = seconds / 3600
                        let minutes = (seconds / 60) % 60
                        Text(dim ? String(format: "%02d:%02d", hours, minutes)
                             : String(format: "%02d:%02d:%02d", hours, minutes, seconds % 60))
                            .font(l.font(34, .bold, rounded: true)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.74).tracking(-0.6)
                            .foregroundStyle(Color(vloadHex: "#FFE43D"))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: l.y(45))
                    HStack(spacing: l.x(4)) {
                        metric(calories, minDigits: 2)
                        Text("动态\n千卡").font(l.font(11)).foregroundStyle(Color.mist)
                    }
                    .frame(height: l.y(33))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .watchDoubleTap(draft.counter == nil)
            .disabled(!ready || draft.counter != nil || dim)
            .allowsHitTesting(!dim && ready && draft.counter == nil)
            .accessibilityHint("轻点记录新线路")

            HStack(spacing: l.x(3)) {
                HStack(spacing: l.x(4)) {
                    metric(heartRate)
                    HeartPulse(rate: heartRate, still: still || paused, layout: l)
                }.layoutPriority(1)
                Spacer(minLength: 0)
                if let counter = draft.counter {
                    VStack(alignment: .trailing, spacing: l.y(1)) {
                        HStack(spacing: l.x(3)) {
                            GradeDot(band: band(counter.line), size: l.x(7))
                            Text("\(counter.line.problem.wallAngle.chineseLabel) #\(number(counter.line))")
                            marker(counter.line)
                        }
                        .font(l.font(10)).foregroundStyle(Color.mist)
                        Text("已嗑 \(counter.totalCount) 次").font(l.font(12, .bold)).foregroundStyle(Color.ember)
                    }
                    .lineLimit(1).minimumScaleFactor(0.7)
                } else if canRestore {
                    Button("恢复", action: restore).font(l.font(12, .semibold)).foregroundStyle(Color.frost)
                        .frame(height: l.y(32)).disabled(!ready)
                } else {
                    sends
                        .contentShape(Rectangle())
                        .onLongPressGesture(minimumDuration: 0.65, perform: undo)
                        .accessibilityAction(named: Text("撤销上一条"), undo)
                        .allowsHitTesting(ready)
                }
            }
            .frame(height: l.y(34))

            HStack(spacing: l.x(4)) {
                if let counter = draft.counter {
                    let fg: Color = index == 0 ? .black : (index == 1 ? .go : .mist)
                    let bg: Color = index == 0 ? .chalk : (index == 1 ? Color(vloadHex: "#103A26") : .graphite)
                    let tries = max(1, counter.count)
                    let total = counter.priorCount + tries
                    let finishLabel = counter.priorCount > 0 ? "嗑过了 · 共 \(total) 把" : "嗑过了 · 记 \(tries) 把"
                    Button(action: projectAction) {
                        Text(index == 0 ? "+1 尝试" : index == 1 ? finishLabel : "没嗑过 · 退出")
                            .font(l.font(12.5, .bold)).foregroundStyle(fg)
                            .frame(maxWidth: .infinity).frame(height: l.y(30))
                            .background(bg, in: Capsule())
                            .overlay { Capsule().strokeBorder(fg.opacity(index == 1 ? 0.8 : 0.15)) }
                    }
                    .watchDoubleTap(index == 0)
                } else if let line = selected {
                    HStack(spacing: l.x(5)) {
                        GradeDot(band: band(line), size: l.x(10))
                        Text(line.problem.wallAngle.chineseLabel).font(l.font(12, .semibold))
                        Spacer(minLength: 1)
                        Text("#\(number(line))").font(l.font(11, .semibold)).foregroundStyle(Color.mist)
                        marker(line)
                    }
                    .padding(.horizontal, l.x(11))
                    .frame(height: l.y(30)).background(Color.graphite, in: Capsule())
                    .overlay { Capsule().strokeBorder(Color.mist.opacity(0.19)) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(line.problem.gradeLabel) \(line.problem.wallAngle.chineseLabel) 第\(number(line))条 \(draft.isCurrent(line.id) ? "本场" : "历史")")
                    .watchChoice(longLabel: "进入嗑线模式", tap: { selectLine(line, false) }, hold: { selectLine(line, true) })
                } else {
                    Button(action: newRoute) {
                        Text("暂无待续 · 点此记新线")
                            .font(l.font(10)).foregroundStyle(Color.mist)
                            .frame(maxWidth: .infinity).frame(height: l.y(30))
                            .background(Color.graphite.opacity(0.64), in: Capsule())
                    }
                }
                let count = draft.counter == nil ? lines.count : 3
                if count > 1 {
                    VStack(spacing: l.y(2)) {
                        ForEach(0..<min(count, 3), id: \.self) { step in
                            let active = index == 0 ? 0 : (index >= count - 1 ? min(2, count - 1) : 1)
                            Capsule().fill(Color.white.opacity(active == step ? 0.92 : 0.28))
                                .frame(width: l.x(2.5), height: l.y(active == step ? 5.5 : 3))
                        }
                    }
                }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(height: l.y(40))
            .disabled(!ready).allowsHitTesting(ready)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, l.x(10))
        .opacity(dim ? 0.52 : 1)
    }

    private func metric(_ number: Double?, minDigits: Int = 1) -> some View {
        let text = number.map { value -> String in
            let rounded = max(0, Int(value.rounded()))
            return minDigits > 1 ? String(format: "%0\(minDigits)d", rounded) : "\(rounded)"
        } ?? "—"
        return Text(text)
            .font(layout.font(28, .semibold, rounded: true)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.75)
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
        let totals = draft.sends
        let groups = draft.gym.sortedGradeBands.reversed().filter { totals[$0.code] != nil }
        let count = totals.values.reduce(0, +)
        let l = layout
        return VStack(alignment: .trailing, spacing: 1) {
            Text("已过 \(count) 条").font(l.font(10.5)).foregroundStyle(Color.mist)
            if count > 0 {
                HStack(spacing: l.x(6)) {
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
                .font(l.font(11.5, .semibold, rounded: true))
            }
        }
        .lineLimit(1).minimumScaleFactor(0.68)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("已过 \(count) 条，" + groups.map { "\($0.label) \(totals[$0.code, default: 0])条" }.joined(separator: "，"))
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
                .font(layout.font(14, .semibold))
                .foregroundStyle(Color(vloadHex: "#FF4649"))
                .scaleEffect(still ? 1 : 1 + 0.10 * max(0, 1 - phase * 4))
                .accessibilityLabel("心率")
        }
    }
}

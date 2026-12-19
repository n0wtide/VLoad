import SwiftUI

struct EntrySelection: Equatable {
    var angle: WallAngle?
    var bucket: AttemptBucket?
    var result: AttemptResult = .sent
    var route: SyncProblemInput?
    var attemptID: String?
    var extended = false
    var unfinishedMode = false
    var unfinishedExtended = false
    var exactCount: Int?
    var staged = 0

    var continuing: Bool { route != nil }
    var summary: String {
        if continuing && bucket == nil {
            return staged > 0 ? "暂存\(staged) · 新增" : "\(angle?.chineseLabel ?? "") · 新增"
        }
        let right: String
        if let bucket {
            if result == .unfinished {
                let tries = exactCount ?? bucket.defaultCount
                right = tries.map { "未完\($0)把" } ?? "未完攀"
            } else if let exactCount {
                if !continuing && exactCount == 1 && bucket == .flash {
                    right = "Flash"
                } else {
                    right = "\(exactCount)把"
                }
            } else {
                right = bucket.title(continuing: continuing)
            }
        } else if unfinishedMode {
            right = continuing ? "仍未完攀" : "未完攀"
        } else {
            right = "_"
        }
        if staged > 0 { return "暂存\(staged) + \(right)" }
        return "\(angle?.chineseLabel ?? "_") · \(right)"
    }
}

struct RecordingGrid: View {
    let layout: WatchLayout
    let band: GradeBand
    let entry: EntrySelection
    let count: Int
    let details: SyncProblemInput?
    let pulse: Bool
    let still: Bool
    let back: () -> Void
    let advance: () -> Void
    let chooseAngle: (WallAngle) -> Void
    let chooseBucket: (AttemptBucket) -> Void
    let more: () -> Void
    let startUnfinished: () -> Void
    let chooseUnfinishedCount: (Int) -> Void
    let moreUnfinished: () -> Void
    let style: (ClimbStyle) -> Void
    let technique: (ClimbTechnique) -> Void

    private var l: WatchLayout { layout }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let details {
                HStack(spacing: l.x(6)) {
                    label("风格", details.styles.count, .frost)
                    label("技术", details.techniques.count, .ember)
                }
                .frame(height: l.y(13))
                HStack(spacing: l.x(6)) {
                    VStack(spacing: 0) {
                        ForEach(ClimbStyle.allCases) { item in
                            tag(item.title, selected: details.styles.contains(item),
                                full: details.styles.count >= 2, color: .frost) { style(item) }
                        }
                    }
                    VStack(spacing: 0) {
                        ForEach(ClimbTechnique.allCases) { item in
                            tag(item == .shoulderBack ? "肩背" : item.rawValue, selected: details.techniques.contains(item),
                                full: details.techniques.count >= 2, color: .ember) { technique(item) }
                        }
                    }
                }
            } else {
                HStack(spacing: l.x(6)) {
                    VStack(spacing: 0) {
                        ForEach(WallAngle.allCases) { item in
                            Button { chooseAngle(item) } label: {
                                cell(item.chineseLabel, selected: entry.angle == item, locked: entry.continuing)
                            }
                            .disabled(entry.continuing)
                            .accessibilityAddTraits(entry.angle == item ? .isSelected : [])
                        }
                    }
                    VStack(spacing: 0) {
                        if entry.unfinishedMode {
                            if entry.unfinishedExtended {
                                ForEach([6, 7, 8, 9, 10], id: \.self) { unfinishedCount($0) }
                            } else {
                                ForEach([1, 2, 3, 4, 5], id: \.self) { unfinishedCount($0) }
                            }
                        } else if entry.extended {
                            ForEach([AttemptBucket.five, .six, .seven, .gt7]) { item in bucket(item) }
                            Button(action: more) { cell("‹ 返回", selected: false, muted: true) }
                        } else {
                            ForEach([AttemptBucket.flash, .two, .three, .four, .project]) { item in bucket(item) }
                        }
                    }
                    .animation(still ? nil : .easeOut(duration: 0.15), value: entry.extended)
                    .animation(still ? nil : .easeOut(duration: 0.15), value: entry.unfinishedMode)
                    .animation(still ? nil : .easeOut(duration: 0.15), value: entry.unfinishedExtended)
                }
            }
            if details != nil || entry.attemptID != nil && !pulse {
                Button(action: advance) {
                    HStack(spacing: l.x(4)) {
                        if details != nil { Image(systemName: "checkmark") }
                        Text(details == nil ? "继续补标签" : "完成")
                        if details == nil { Image(systemName: "chevron.right") }
                    }
                    .font(l.font(11.5, .semibold))
                    .foregroundStyle(details == nil ? Color.frost : Color.go)
                    .frame(width: l.x(100), height: l.y(21))
                    .background((details == nil ? Color.frost : Color.go).opacity(0.15), in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .watchDoubleTap(details != nil)
                .accessibilityLabel(details == nil ? "继续补标签" : "完成，返回主屏")
            } else {
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, l.x(7))
        .background {
            GradeAmbientBackground(band: band, still: still)
                .animation(still ? nil : .easeOut(duration: 0.14), value: band.id)
        }
    }

    private var header: some View {
        Button(action: back) {
            HStack(spacing: l.x(3)) {
                Image(systemName: "chevron.left").font(l.font(10, .bold)).foregroundStyle(Color.mist)
                GradeDot(band: band, size: l.x(9))
                Text(band.shortLabel).font(l.font(12, .bold))
                    .contentTransition(.numericText())
                Spacer(minLength: 0)
                if pulse {
                    Image(systemName: "checkmark.circle.fill")
                    Text("已记录")
                } else if entry.angle == nil && entry.bucket == nil && !entry.unfinishedMode {
                    Text("已过 \(count)").monospacedDigit()
                        .contentTransition(.numericText())
                        .accessibilityLabel("本场该难度已过 \(count) 条")
                } else {
                    if entry.continuing && details == nil {
                        Image(systemName: "lock.fill").font(l.font(9))
                            .accessibilityLabel("续磕，难度与仰角已锁定")
                    }
                    Text(entry.summary)
                        .contentTransition(.opacity)
                }
            }
            .font(l.font(11, .semibold))
            .foregroundStyle(pulse ? Color.go : (entry.unfinishedMode || entry.continuing ? .ember : .chalk))
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, l.x(5))
            .frame(height: l.y(26)).contentShape(Rectangle())
        }
        .padding(.top, l.y(details == nil ? 8 : 5))
        .animation(still ? nil : .easeOut(duration: 0.13), value: entry.summary)
        .animation(still ? nil : .easeOut(duration: 0.12), value: band.id)
        .accessibilityHint(details == nil ? "返回上一步或训练主屏" : "修改这一条")
    }

    private func label(_ name: String, _ count: Int, _ color: Color) -> some View {
        Text("\(name)  \(count)/2")
            .monospacedDigit()
            .font(l.font(9.5)).lineLimit(1).minimumScaleFactor(0.85)
            .foregroundStyle(color).frame(maxWidth: .infinity)
    }

    private func tag(_ title: String, selected: Bool, full: Bool, color: Color,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            cell(title, selected: selected, muted: full && !selected, accent: color)
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(full && !selected ? "已选满两项，先取消一项" : "")
    }

    @ViewBuilder
    private func bucket(_ item: AttemptBucket) -> some View {
        let name = item.title(continuing: entry.continuing)
        let title = item == .flash || item == .project ? name : name.replacingOccurrences(of: "把", with: "")
        let selected = entry.result == .sent && entry.bucket == item
        if item == .four {
            cell(title, selected: selected, expandable: true)
                .watchChoice(longLabel: "选择五到八把", tap: { chooseBucket(item) }, hold: more)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityHint("长按选择五到八把")
        } else if item == .project {
            Button(action: startUnfinished) {
                cell(title, selected: false, project: true)
            }
            .accessibilityHint("选择本次未完攀的尝试把数")
        } else {
            Button { chooseBucket(item) } label: {
                cell(title, selected: selected)
            }
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }

    @ViewBuilder
    private func unfinishedCount(_ tries: Int) -> some View {
        let selected = entry.result == .unfinished && entry.exactCount == tries
        if tries == 5 {
            cell("5", selected: selected, project: true, expandable: true)
                .watchChoice(longLabel: "选择六到十把", tap: { chooseUnfinishedCount(5) }, hold: moreUnfinished)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityHint("长按选择六到十把")
        } else {
            Button { chooseUnfinishedCount(tries) } label: {
                cell("\(tries)", selected: selected, project: true)
            }
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }

    private func cell(_ title: String, selected: Bool, locked: Bool = false, muted: Bool = false,
                      accent: Color? = nil, project: Bool = false, expandable: Bool = false) -> some View {
        let dim = muted || (locked && !selected)
        let fill = Color(vloadHex: "#DCE4FA")
        let tint = accent ?? Color.ember
        let solid = selected && !locked
        let bg = solid ? (accent ?? .chalk) : (project || selected ? tint.opacity(0.16) : fill.opacity(dim ? 0.06 : 0.135))
        let border = project || selected ? tint.opacity(selected ? 0.88 : 0.48) : fill.opacity(dim ? 0.05 : 0.10)
        let text: Color = solid ? .black : (project || selected ? tint : (dim ? Color.mist.opacity(0.67) : .chalk))
        // Keep the bottom action's full 26 pt target and the header's 26 pt return target.
        let height = l.y(details != nil ? 25.4 : (entry.attemptID != nil && !pulse ? 27.5 : 29))
        let shape = RoundedRectangle(cornerRadius: l.x(9), style: .continuous)
        return Text(title)
            .font(l.font(details == nil ? 14 : 14.5, selected || project ? .semibold : .medium))
            .lineLimit(1).minimumScaleFactor(0.74)
            .foregroundStyle(text)
            .frame(maxWidth: .infinity).frame(height: height - l.y(details == nil ? 3 : 2))
            .background(bg, in: shape)
            .overlay { shape.strokeBorder(solid ? Color.clear : border, lineWidth: selected ? 1 : 0.65) }
            .overlay(alignment: .topTrailing) {
                if expandable {
                    Image(systemName: "ellipsis")
                        .font(l.font(9, .bold))
                        .foregroundStyle(text.opacity(0.72))
                        .padding(.trailing, l.x(6)).padding(.top, l.y(6))
                }
            }
            .scaleEffect(!still && pulse && selected ? 1.035 : 1)
            .animation(still ? nil : .spring(response: 0.21, dampingFraction: 0.82), value: selected)
            .animation(still ? nil : .easeOut(duration: 0.10), value: pulse)
            .frame(height: height)
            .contentShape(Rectangle())
    }
}

private extension ClimbStyle {
    var title: String {
        switch self {
        case .coordination: return "协调"
        case .balance: return "平衡"
        case .power: return "力量"
        case .technique: return "技巧"
        case .endurance: return "耐力"
        }
    }
}

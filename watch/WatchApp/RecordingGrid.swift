import SwiftUI

struct EntrySelection: Equatable {
    var angle: WallAngle?
    var bucket: AttemptBucket?
    var route: SyncProblemInput?
    var attemptID: String?
    var extended = false
    var exactCount: Int?

    var continuing: Bool { route != nil }
    var summary: String {
        let right = exactCount.map { "\($0)把" } ?? bucket?.title(continuing: continuing) ?? "_"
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
    let chooseAngle: (WallAngle) -> Void
    let chooseBucket: (AttemptBucket) -> Void
    let more: () -> Void
    let style: (ClimbStyle) -> Void
    let technique: (ClimbTechnique) -> Void

    private var l: WatchLayout { layout }

    var body: some View {
        VStack(spacing: 0) {
            // The system owns the clock. These two labels share one baseline on both pages.
            Button(action: back) {
                HStack(spacing: l.x(3.5)) {
                    GradeDot(band: band, size: l.x(8))
                    Text(band.shortLabel).font(l.font(11.5, .bold)).layoutPriority(1)
                    Spacer(minLength: 0)
                    if entry.angle == nil && entry.bucket == nil {
                        GradeDot(band: band, size: l.x(8))
                        Text("\(count)").font(l.font(12, .bold, rounded: true))
                            .contentTransition(.numericText())
                            .accessibilityLabel("本场已过 \(count) 条")
                    } else {
                        if entry.continuing && details == nil {
                            Text("续磕").font(l.font(9.5, .bold)).foregroundStyle(Color.ember)
                        }
                        Text(entry.summary).font(l.font(10.5, .semibold))
                            .foregroundStyle(entry.continuing && details == nil ? Color.ember : .chalk)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.60)
                .frame(height: l.y(20)).contentShape(Rectangle())
            }
            .padding(.horizontal, l.x(5))
            .padding(.top, l.y(22))
            .animation(still ? nil : .easeInOut(duration: 0.18), value: entry.summary)
            .animation(still ? nil : .easeInOut(duration: 0.18), value: band.id)
            .accessibilityHint(details == nil ? "返回训练主屏" : "修改这一条")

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
                        if entry.extended {
                            ForEach([AttemptBucket.five, .six, .seven, .gt7]) { item in bucket(item) }
                            Button(action: more) { cell("‹ 返回", selected: false, muted: true) }
                        } else {
                            ForEach([AttemptBucket.flash, .two, .three, .four, .project]) { item in bucket(item) }
                        }
                    }
                    .animation(still ? nil : .easeOut(duration: 0.15), value: entry.extended)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, l.x(7))
        .background(GradeAmbientBackground(band: band, still: still))
    }

    private func label(_ name: String, _ count: Int, _ color: Color) -> some View {
        Text("\(name) \(count)/2\(count == 2 ? " (满)" : "")")
            .font(l.font(9.5)).lineLimit(1).minimumScaleFactor(0.85)
            .foregroundStyle(color).frame(maxWidth: .infinity)
    }

    private func tag(_ title: String, selected: Bool, full: Bool, color: Color,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            cell(title, selected: selected, muted: full && !selected, accent: color)
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private func bucket(_ item: AttemptBucket) -> some View {
        let name = item.title(continuing: entry.continuing)
        let title = item == .flash || item == .project ? name : name.replacingOccurrences(of: "把", with: "")
        let selected = entry.bucket == item
        if item == .four {
            cell(title, selected: selected, expandable: true)
                .watchChoice(longLabel: "选择五到八把", tap: { chooseBucket(item) }, hold: more)
                .accessibilityHint("长按选择五到八把")
        } else {
            Button { chooseBucket(item) } label: {
                cell(title, selected: selected, project: item == .project)
            }
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }

    private func cell(_ title: String, selected: Bool, locked: Bool = false, muted: Bool = false,
                      accent: Color? = nil, project: Bool = false, expandable: Bool = false) -> some View {
        let dim = muted || (locked && !selected)
        let fill = Color(vloadHex: "#DCE4FA")
        let tint = accent ?? Color.ember
        let white = selected && accent == nil && !locked
        let highlighted = selected || project
        let bg = white ? Color.chalk : (highlighted ? tint.opacity(selected ? 0.23 : 0.15) : fill.opacity(dim ? 0.055 : 0.13))
        let border = highlighted ? tint.opacity(selected ? 0.88 : 0.5) : fill.opacity(dim ? 0.05 : 0.12)
        let text: Color = white ? .black : (highlighted ? tint : (dim ? Color.mist.opacity(0.65) : .chalk))
        let height = l.y(details == nil ? 28 : 25.5)
        let shape = RoundedRectangle(cornerRadius: l.x(9), style: .continuous)
        return Text(title)
            .font(l.font(12, selected || project ? .semibold : .regular))
            .lineLimit(1).minimumScaleFactor(0.78)
            .foregroundStyle(text)
            .frame(maxWidth: .infinity).frame(height: height - l.y(3.5))
            .background(bg, in: shape)
            .overlay { shape.strokeBorder(white ? Color.clear : border, lineWidth: selected ? 1 : 0.65) }
            .overlay(alignment: .topTrailing) {
                if expandable {
                    HStack(spacing: 2) {
                        Circle().frame(width: 2, height: 2)
                        Circle().frame(width: 2, height: 2)
                    }
                    .foregroundStyle(text.opacity(0.64))
                    .padding(.trailing, l.x(6)).padding(.top, l.y(5))
                }
            }
            .scaleEffect(!still && pulse && selected ? 1.04 : 1)
            .animation(still ? nil : .spring(response: 0.23, dampingFraction: 0.58), value: selected)
            .animation(still ? nil : .easeOut(duration: 0.16).repeatCount(2, autoreverses: true), value: pulse)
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

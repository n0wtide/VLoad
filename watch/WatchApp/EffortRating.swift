import SwiftUI

// AppKit-backed scrolling is invisible to ImageRenderer. Render the same
// SwiftUI content clipped to the first viewport for the macOS fixtures.
struct ReviewScroll<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        #if os(macOS)
        GeometryReader { proxy in
            content().frame(width: proxy.size.width).fixedSize(horizontal: false, vertical: true)
        }
        .clipped()
        #else
        ScrollView { content() }
        #endif
    }
}

extension Effort {
    var tint: Color {
        guard let score else { return .mist }
        return Color(vloadHex: [
            "#22E88B", "#17D8DD", "#198DFF", "#2364FF", "#354BFF",
            "#6341FF", "#8537FF", "#B62DFE", "#ED20B5", "#FF205F"
        ][min(10, max(1, score)) - 1])
    }

    func badge(_ l: WatchLayout, size: CGFloat) -> some View {
        Group {
            if let score {
                Text("\(score)").font(l.font(size * 0.57, .bold, rounded: true))
                    .frame(width: l.x(size), height: l.x(size))
                    .background(Color.white.opacity(0.22), in: Circle())
            } else {
                Image(systemName: "forward.end.fill").font(l.font(size * 0.75))
            }
        }
        .accessibilityHidden(true)
    }
}

struct ReviewButton: View {
    let layout: WatchLayout
    let icon: String
    let label: String
    var primary = false
    var enabled = true
    var expanded = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(layout.font(14, .semibold))
                .foregroundStyle(primary ? Color.black : Color.white)
                .frame(width: layout.x(28), height: layout.x(28))
                .background(Color.white.opacity(primary ? 0.95 : 0.16), in: Circle())
                .frame(width: layout.x(expanded ? 48 : 38), height: layout.y(expanded ? 44 : 37))
                .contentShape(Rectangle())
        }
        .opacity(enabled ? 1 : 0.4)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

struct EffortRating: View {
    let layout: WatchLayout
    let confirm: (Effort) -> Void
    let cancel: (() -> Void)?
    @State var choice: Effort?
    @State var listing = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @FocusState private var focused: Bool
    @State private var crown = 0.0

    private var l: WatchLayout { layout }

    var body: some View {
        ZStack {
            Color.black
            if let choice, choice.score != nil {
                LinearGradient(colors: [choice.tint.opacity(0.96), choice.tint.opacity(0.42), .black],
                               startPoint: UnitPoint(x: 0.2, y: 0), endPoint: .bottomTrailing)
                    .animation(reduced ? nil : .linear(duration: 0.13), value: choice)
            }
            if listing {
                explanations.transition(.move(edge: .bottom))
            } else {
                VStack(spacing: l.y(6)) {
                    scale
                    Button { showList(true) } label: {
                        HStack(spacing: l.x(7)) {
                            if let choice {
                                choice.badge(l, size: 21)
                                Text(choice.label)
                                Spacer(minLength: 0)
                            } else {
                                Text("为耗能评级")
                            }
                        }
                        .font(l.font(14, .semibold))
                        .padding(.horizontal, l.x(10))
                        .frame(maxWidth: .infinity).frame(height: l.y(43))
                        .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: l.x(10)))
                    }
                    .accessibilityHint("按说明选分或跳过")
                }
                .padding(.horizontal, l.x(13))
                .offset(y: l.y(6))
                .frame(maxHeight: .infinity)
                .overlay(alignment: .top) { ratingHeader }
            }
        }
        .watchStatusBarHidden(true)
        .overlay(alignment: .top) {
            if listing {
                HStack(alignment: .top) {
                    ReviewButton(layout: l, icon: "xmark", label: "返回评级", expanded: true) { showList(false) }
                        .padding(.leading, l.x(2))
                    Spacer()
                    clock.padding(.top, l.y(9)).padding(.trailing, l.x(12))
                }
                .transition(.opacity)
            }
        }
        .onAppear { crown = Double(choice?.score ?? 0) }
        .onChange(of: listing, initial: true) { _, visible in focused = !visible }
        .accessibilityAction(.escape) {
            if listing { showList(false) } else { cancel?() }
        }
    }

    private var clock: some View {
        #if os(macOS)
        Text("12:05").font(l.font(13, .semibold))
        #else
        TimelineView(.everyMinute) { tick in
            Text(tick.date, format: .dateTime.hour().minute()).font(l.font(13, .semibold))
        }
        #endif
    }

    private var ratingHeader: some View {
        HStack(alignment: .top, spacing: 0) {
            if let cancel {
                ReviewButton(layout: l, icon: "chevron.left", label: "取消修改", action: cancel)
            } else {
                clock.padding(.top, l.y(9)).padding(.leading, l.x(7))
            }
            Spacer()
            ReviewButton(layout: l, icon: "checkmark", label: "确认耗能", primary: true, enabled: choice != nil) {
                if let choice { confirm(choice) }
            }
        }
        .padding(.horizontal, l.x(6)).padding(.top, l.y(4))
    }

    private var scale: some View {
        EffortScale(layout: l, score: choice?.score)
            .frame(height: l.y(61))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                let score = Int(floor(value.location.x / l.x(13.6))) + 1
                select(.rated(min(10, max(1, score))))
            })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("耗能")
            .accessibilityValue(choice.map { "\($0.score.map(String.init) ?? "") \($0.label)" } ?? "未选")
            .accessibilityAdjustableAction { direction in
                let value = (choice?.score ?? 0) + (direction == .increment ? 1 : -1)
                select(.rated(min(10, max(1, value))))
            }
            #if os(watchOS)
            .focusable().focused($focused)
            .digitalCrownRotation($crown, from: 0, through: 10, by: 1, sensitivity: .low,
                                  isContinuous: false, isHapticFeedbackEnabled: false)
            .onChange(of: crown) { _, value in
                guard value >= 0.5 || choice?.score != nil else { return }
                select(.rated(min(10, max(1, Int(value.rounded())))), fromCrown: true)
            }
            #endif
    }

    private func select(_ value: Effort, fromCrown: Bool = false) {
        guard choice != value else { return }
        choice = value
        if !fromCrown { crown = Double(value.score ?? 0) }
        #if os(watchOS)
        feedback()
        #endif
    }

    private func showList(_ visible: Bool) {
        withAnimation(reduced ? nil : .easeOut(duration: 0.2)) { listing = visible }
    }

    private var explanations: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: l.y(44)).allowsHitTesting(false)
            ReviewScroll {
                VStack(alignment: .leading, spacing: l.y(11)) {
                    Text("按整场训练的感受打分，包括尝试和休息。")
                        .font(l.font(11)).foregroundStyle(Color.mist)
                    group(1...3, "动作轻松，还能持续很久。")
                    group(4...6, "有些费力，仍能稳定完成动作。")
                    group(7...8, "需要专注发力，组间要充分休息。")
                    group(9...10, "接近极限，几乎无法继续。")
                    Divider()
                    option(.skipped)
                        .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: l.x(10)))
                }
                .padding(.bottom, l.y(20))
            }
            .contentShape(Rectangle())
            .clipped()
            .padding(.horizontal, l.x(9))
        }
    }

    private func group(_ range: ClosedRange<Int>, _ description: String) -> some View {
        VStack(alignment: .leading, spacing: l.y(4)) {
            Text(Effort.rated(range.lowerBound).label).font(l.font(12, .semibold))
            Text(description).font(l.font(10.5)).foregroundStyle(.white.opacity(0.78))
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                ForEach(range, id: \.self) { value in
                    if value > range.lowerBound { Divider() }
                    option(.rated(value))
                }
            }
            .background(Color.white.opacity(0.105), in: RoundedRectangle(cornerRadius: l.x(10)))
        }
    }

    private func option(_ value: Effort) -> some View {
        Button { select(value) } label: {
            HStack(spacing: l.x(6)) {
                value.badge(l, size: 18)
                Text(value == .skipped ? "跳过" : value.label)
                Spacer(minLength: 0)
                if choice == value { Image(systemName: "checkmark") }
            }
            .font(l.font(13, .semibold)).lineLimit(1).minimumScaleFactor(0.75)
            .padding(.horizontal, l.x(8)).frame(height: l.y(37))
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(value.score.map(String.init) ?? "") \(value.label)")
        .accessibilityAddTraits(choice == value ? .isSelected : [])
    }
}

private struct EffortScale: View {
    let layout: WatchLayout
    let score: Int?

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width / 10
            let h = proxy.size.height
            ZStack(alignment: .bottomLeading) {
                ForEach([0, 3, 6, 8], id: \.self) { index in
                    let span: CGFloat = index < 6 ? 3 : 2
                    let left = width * CGFloat(index) + layout.x(1)
                    let right = width * (CGFloat(index) + span) - layout.x(1)
                    Path { path in
                        let a = CGPoint(x: left, y: (1 - left / proxy.size.width) * h * 0.83)
                        let b = CGPoint(x: right, y: (1 - right / proxy.size.width) * h * 0.83)
                        let c = CGPoint(x: right, y: h)
                        let d = CGPoint(x: left, y: h)
                        path.move(to: CGPoint(x: left, y: (a.y + h) / 2))
                        for pair in [(a,b), (b,c), (c,d), (d,a)] {
                            path.addArc(tangent1End: pair.0, tangent2End: pair.1, radius: layout.x(5))
                        }
                        path.closeSubpath()
                    }
                    .fill(Color.white.opacity(0.13))
                }
                ForEach(1...10, id: \.self) { i in
                    let selected = i == score
                    let x = width * (CGFloat(i) - 0.5)
                    let height = selected ? h * (0.17 + x / proxy.size.width * 0.83) : layout.x(2.2)
                    Capsule().fill(Color.white.opacity(selected ? 1 : 0.67))
                        .frame(width: selected ? width - layout.x(1.5) : layout.x(2.2), height: height)
                        .position(x: x, y: h - height / 2 - (selected ? 0 : layout.y(4)))
                }
            }
        }
    }
}

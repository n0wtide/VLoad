import SwiftUI
#if os(watchOS)
import WatchKit
#endif

/// All dimensions below are in the 162 × 197 pt design space. Keep the full hit
/// areas on the actual Watch instead of rendering into a scaled-down bitmap.
struct WatchLayout {
    let size: CGSize
    var scale: CGFloat { min(size.width / 162, size.height / 197) }
    func x(_ pt: CGFloat) -> CGFloat { pt * size.width / 162 }
    func y(_ pt: CGFloat) -> CGFloat { pt * size.height / 197 }
    func font(_ size: CGFloat, _ weight: Font.Weight = .medium, rounded: Bool = false) -> Font {
        .system(size: size * scale, weight: weight, design: rounded ? .rounded : .default)
    }
}

extension Color {
    static let chalk = Color(vloadHex: "#F4F6FA")
    static let mist = Color(vloadHex: "#BBC5D4")
    static let go = Color(vloadHex: "#45E68A")
    static let ember = Color(vloadHex: "#FFCE72")
    static let frost = Color(vloadHex: "#72D7FF")
    static let graphite = Color(vloadHex: "#20242C")
}

extension GradeBand {
    var tint: Color { Color(vloadHex: colorHex) }
    var isBlack: Bool { code == "black" }
    var shortLabel: String {
        guard let gymGradeLabel, !gymGradeLabel.isEmpty else { return colorName }
        let grade = gymGradeLabel == "V7-V7+" ? "V7+" : gymGradeLabel.replacingOccurrences(of: "-V", with: "-")
        return "\(colorName) \(grade)"
    }
}

extension GymRecord {
    // Retain the actual branch on narrow displays, e.g. UPPER 宝安壹方城.
    // Don't try to infer a branch from an arbitrary user-created name.
    var compactName: String {
        guard let open = name.firstIndex(of: "（"), name.last == "）", !id.hasPrefix("custom-") else { return name }
        let brand = String(name[..<open]).replacingOccurrences(of: "攀岩", with: "")
            .trimmingCharacters(in: .whitespaces)
        var branch = String(name[name.index(after: open)..<name.index(before: name.endIndex)])
        if branch.hasSuffix("店") { branch.removeLast() }
        guard !brand.isEmpty, !branch.isEmpty else { return name }
        return "\(brand) \(branch)"
    }
}

struct GradeDot: View {
    let band: GradeBand?
    let size: CGFloat
    var body: some View {
        Circle().fill(band?.tint ?? .gray)
            .overlay {
                if band?.isBlack == true {
                    Circle().strokeBorder(Color.chalk.opacity(0.9), lineWidth: max(1, size / 7))
                }
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct GradeAmbientBackground: View {
    let band: GradeBand
    let still: Bool
    @State private var breathing = false

    private var strength: Double {
        switch band.code {
        case "white": return 0.12
        case "yellow": return 0.16
        case "red": return 0.20
        default: return 0.27
        }
    }

    var body: some View {
        let tint = band.isBlack ? Color(vloadHex: "#7C8596") : band.tint
        GeometryReader { proxy in
            let w = proxy.size.width
            ZStack {
                Color.black
                RadialGradient(colors: [tint.opacity(strength), .clear],
                               center: UnitPoint(x: 0.13, y: 0.08), startRadius: 0, endRadius: w * 0.74)
                RadialGradient(colors: [tint.opacity(strength * 0.54), .clear],
                               center: UnitPoint(x: 0.92, y: 0.88), startRadius: 0, endRadius: w * 0.62)
                    .opacity(breathing ? 1 : 0.64)
                    .animation(still ? nil : .easeInOut(duration: 4).repeatForever(autoreverses: true), value: breathing)
            }
        }
        .onChange(of: still, initial: true) { _, stopped in breathing = !stopped }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct PressFeedback: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.72 : 1)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.10), value: configuration.isPressed)
    }
}

private struct WatchChoiceStyle: ButtonStyle {
    let onRelease: () -> Void

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.72 : 1)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.10), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if !pressed { onRelease() }
            }
    }
}

private struct WatchChoiceView<Label: View>: View {
    let longLabel: String
    let tap: () -> Void
    let hold: () -> Void
    let label: Label
    @State private var held = false
    @State private var suppressTapUntil = Date.distantPast

    var body: some View {
        Button {
            if held || Date() < suppressTapUntil {
                held = false
                return
            }
            tap()
        } label: {
            label
        }
        .buttonStyle(WatchChoiceStyle {
            if held {
                suppressTapUntil = Date().addingTimeInterval(0.15)
                held = false
            }
        })
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45, maximumDistance: 12)
                .onEnded { _ in
                    held = true
                    hold()
                }
        )
        .onDisappear {
            held = false
            suppressTapUntil = .distantPast
        }
        .accessibilityAction(named: Text(longLabel)) { hold() }
    }
}

extension View {
    @ViewBuilder
    func watchDoubleTap(_ enabled: Bool = true) -> some View {
        #if os(watchOS)
        if #available(watchOS 11.0, *) {
            self.handGestureShortcut(.primaryAction, isEnabled: enabled)
        } else {
            self
        }
        #else
        self
        #endif
    }

    @ViewBuilder
    func watchStatusBarHidden(_ hidden: Bool) -> some View {
        #if os(watchOS)
        self._statusBarHidden(hidden)
        #else
        self
        #endif
    }

    // Use a real Button for reliable watchOS taps while suppressing tap release after a long press.
    func watchChoice(longLabel: String, tap: @escaping () -> Void, hold: @escaping () -> Void) -> some View {
        WatchChoiceView(longLabel: longLabel, tap: tap, hold: hold, label: self.contentShape(Rectangle()))
    }
}

#if os(watchOS)
func feedback(_ type: WKHapticType = .click) {
    WKInterfaceDevice.current().play(type)
}
#endif

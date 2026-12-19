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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.76 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.965 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: configuration.isPressed ? 0.055 : 0.12),
                       value: configuration.isPressed)
    }
}

#if os(macOS)
extension EnvironmentValues {
    @Entry var previewDate = Date()
    @Entry var previewUndoProgress: CGFloat? = nil
}
#endif

// Start on the exposed edge beside the heart. Follow the perimeter clockwise.
private struct UndoPerimeter: Shape {
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        let left = rect.minX, right = rect.maxX, top = rect.minY, bottom = rect.maxY
        var path = Path()
        path.move(to: CGPoint(x: left, y: rect.midY))
        let corners = [CGPoint(x: left, y: top), CGPoint(x: right, y: top),
                       CGPoint(x: right, y: bottom), CGPoint(x: left, y: bottom)]
        for (index, point) in corners.enumerated() {
            path.addArc(tangent1End: point, tangent2End: corners[(index + 1) % 4], radius: radius)
        }
        path.closeSubpath()
        return path
    }
}

private struct UndoOutline: View {
    let progress: CGFloat
    let scale: CGFloat

    var body: some View {
        let outline = UndoPerimeter(radius: 10 * scale)
        outline.stroke(Color.frost.opacity(0.22), lineWidth: scale)
            .overlay {
                outline.trim(from: 0, to: progress)
                    .stroke(Color.frost, style: StrokeStyle(lineWidth: 2 * scale, lineCap: .round))
            }
            .padding(.horizontal, -4 * scale)
            .padding(.vertical, -1 * scale)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct WatchChoiceView<Label: View>: View {
    let longLabel: String
    let duration: Int
    let outlineScale: CGFloat?
    let tap: (() -> Void)?
    let hold: () -> Void
    let label: Label
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var touching = false
    @StateObject private var press = RecordingHold()
    #if os(macOS)
    @Environment(\.previewUndoProgress) private var previewProgress
    #endif

    @ViewBuilder private func outline(_ scale: CGFloat) -> some View {
        #if os(macOS)
        if let previewProgress { UndoOutline(progress: previewProgress, scale: scale) }
        #else
        if press.phase == .waiting || press.phase == .fired {
            TimelineView(.animation(minimumInterval: 1 / 60, paused: press.phase == .fired)) { _ in
                UndoOutline(progress: press.progress(closingAt: .milliseconds(500)), scale: scale)
            }
            .transition(.asymmetric(insertion: .identity, removal: .opacity.animation(.easeOut(duration: 0.08))))
        }
        #endif
    }

    var body: some View {
        let down = press.phase == .waiting
        label
            .opacity(down && outlineScale == nil ? 0.82 : 1)
            .overlay(alignment: .bottom) {
                if let outlineScale {
                    outline(outlineScale)
                } else {
                    Capsule().fill(Color.frost)
                        .frame(width: 36, height: 2)
                        .scaleEffect(x: down ? 1 : 0, y: 1)
                        .animation(down && !reduceMotion ? .linear(duration: Double(duration) / 1000) : nil, value: down)
                        .padding(.bottom, 3)
                        .allowsHitTesting(false)
                }
            }
            .scaleEffect(down && outlineScale == nil && !reduceMotion ? 0.965 : 1)
            .animation(reduceMotion || outlineScale != nil ? nil : .easeOut(duration: 0.08), value: down)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .updating($touching) { _, active, _ in active = true }
                .onChanged { value in
                    guard enabled else { return }
                    press.track(value.translation, delay: .milliseconds(duration), perform: hold)
                }
                .onEnded { value in
                    if press.release(value.translation), enabled { tap?() }
                })
            // GestureState also resets when the OS interrupts without onEnded.
            .onChange(of: touching) { _, active in if !active { press.reset() } }
            .onChange(of: enabled) { _, active in if !active && touching { press.cancel() } }
            .onDisappear { press.reset() }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { (tap ?? hold)() }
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

    func watchChoice(longLabel: String, duration: Int = 450, outlineScale: CGFloat? = nil, tap: (() -> Void)? = nil,
                     hold: @escaping () -> Void) -> some View {
        WatchChoiceView(longLabel: longLabel, duration: duration, outlineScale: outlineScale,
                        tap: tap, hold: hold, label: self)
    }
}

#if os(watchOS)
func feedback(_ type: WKHapticType = .click) {
    WKInterfaceDevice.current().play(type)
}
#endif

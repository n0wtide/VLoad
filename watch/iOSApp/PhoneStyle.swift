import SwiftUI

#if os(iOS)
import UIKit
#else
import AppKit
#endif

enum PhoneAppearance: String, CaseIterable {
    case system = "跟随系统", light = "浅色", dark = "深色"
    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum Ink {
    // Resolve at display time so system changes apply to open sheets and tab bars too.
    static func pair(_ light: UInt32, _ dark: UInt32) -> Color {
        #if os(iOS)
        return Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
        #else
        return Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
        #endif
    }

    static let canvas = pair(0xFCFCFA, 0x101314)
    static let panel = pair(0xF2F4F2, 0x1C2122)
    static let control = pair(0xE7EBE9, 0x2D3435)
    static let edge = pair(0xDCE1DF, 0x384142)
    static let text = pair(0x192322, 0xF3F5F3)
    static let secondary = pair(0x4A5858, 0xC2CBC9)
    static let muted = pair(0x5F6B69, 0xA2AEAC)
    static let accent = pair(0x11605D, 0x91D4CB)
    static let onAccent = pair(0xFFFFFF, 0x0D2B29)
    static let answer = pair(0xE6F1EE, 0x1C3231)
    static let track = pair(0xCBDCD8, 0x395351)
    static let warning = pair(0x905019, 0xF0BA84)
    static let danger = pair(0xAB3240, 0xFF969D)
    static let swatchEdge = pair(0x16281F, 0xFFFFFF)

    static func number(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }
}

extension View {
    func phoneCard(_ inset: CGFloat = 16) -> some View {
        padding(inset).frame(maxWidth: .infinity, alignment: .leading)
            .background(Ink.panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    func phonePage() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(Ink.text)
            .background(Ink.canvas.ignoresSafeArea())
            .tint(Ink.accent)
    }

    func pill(active: Bool = false) -> some View {
        font(.subheadline.weight(.medium)).foregroundStyle(active ? Ink.accent : Ink.text)
            .padding(.horizontal, 13).padding(.vertical, 7)
            .background(active ? Ink.answer : Ink.control, in: Capsule())
            .frame(minHeight: 44).contentShape(Rectangle())
    }

    func pageTitle() -> some View {
        font(.largeTitle.bold()).foregroundStyle(Ink.text)
            .accessibilityAddTraits(.isHeader)
    }
}

struct PhoneAction: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var primary = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).padding(.horizontal, 12).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(primary ? Ink.onAccent : Ink.text)
            .background(primary ? Ink.accent : Ink.control, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .opacity(enabled ? (configuration.isPressed ? 0.68 : 1) : 0.45)
    }
}

struct RowChevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.caption.weight(.semibold))
            .foregroundStyle(Ink.muted).accessibilityHidden(true)
    }
}

struct BlockHeading: View {
    let title: String
    let hint: String

    init(_ title: String, _ hint: String = "") {
        self.title = title
        self.hint = hint
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            if !hint.isEmpty { Text(hint).font(.footnote.monospacedDigit()).foregroundStyle(Ink.muted) }
        }
    }
}

struct EmptyPanel: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 36, weight: .light))
                .foregroundStyle(Ink.accent).padding(.bottom, 6).accessibilityHidden(true)
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundStyle(Ink.secondary)
                .multilineTextAlignment(.center).lineSpacing(3).frame(maxWidth: 244)
        }.padding(.vertical, 44).frame(maxWidth: .infinity)
    }
}

extension GymRecord {
    var displayTitle: String {
        guard let branchName, !branchName.isEmpty, !name.contains(branchName) else { return name }
        return "\(name) · \(branchName)"
    }
}

extension GradeBand {
    var swatch: Color { Color(vloadHex: colorHex) }
    var shortTitle: String {
        guard let level = gymGradeLabel, !level.isEmpty else { return label }
        return "\(colorName) \(level.replacingOccurrences(of: "-", with: "–"))"
    }
}

struct BandDot: View {
    let band: GradeBand?
    var size: CGFloat = 12

    var body: some View {
        Circle().fill(band?.swatch ?? Ink.muted).frame(width: size, height: size)
            .overlay(Circle().strokeBorder(Ink.swatchEdge.opacity(band?.code == "black" ? 0.45 : 0.22)))
            .accessibilityLabel(band?.shortTitle ?? "未知色标")
    }
}

extension Date {
    func phoneDate(_ format: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = format
        return formatter.string(from: self)
    }

    var journalDate: String {
        if Calendar.current.isDateInToday(self) { return "今天" }
        if Calendar.current.isDateInYesterday(self) { return "昨天" }
        return phoneDate(Calendar.current.isDate(self, equalTo: Date(), toGranularity: .year)
                         ? "M月d日 EEE" : "yyyy年M月d日")
    }
}

extension TryTotal {
    var display: String {
        if unknownRecords > 0 && knownCount == 0 { return "—" }
        return isExact ? String(knownCount) : "≥\(knownCount)"
    }
    var description: String { display == "—" ? "把数未知" : "\(display) 把" }
}

extension SessionOverview {
    func range(start: Date) -> String {
        let begin = start.phoneDate("HH:mm")
        guard let elapsedSec else { return begin }
        return begin + "–" + start.addingTimeInterval(Double(elapsedSec)).phoneDate("HH:mm")
    }

    static func duration(_ seconds: Int?) -> String {
        guard let seconds else { return "—" }
        return seconds < 60 ? "\(seconds) 秒" : "\(seconds / 60) 分钟"
    }
}

struct MetricStrip: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let entries: [(String, String)]
    var size: CGFloat = 26
    var firstUnit: String = ""

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 6))
        layout {
            ForEach(entries.indices, id: \.self) { index in
                let entry = entries[index]
                if stacked {
                    LabeledContent(entry.1, value: entry.0 + (index == 0 ? firstUnit : ""))
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(entry.0).font(Ink.number(size))
                            if index == 0 && !firstUnit.isEmpty { Text(firstUnit).font(.caption) }
                        }.lineLimit(1).minimumScaleFactor(0.62)
                        Text(entry.1).font(.footnote).foregroundStyle(Ink.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// Each segment is one distinct problem. Dense sessions use a continuous arc.
struct SendRing: View {
    let overview: SessionOverview

    var body: some View {
        let total = overview.distinctProblemCount
        ZStack {
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = size.width * 0.45
                let stroke = StrokeStyle(lineWidth: size.width * 0.092, lineCap: .butt)
                func arc(_ start: Double, _ end: Double, _ color: Color) {
                    var path = Path()
                    path.addArc(center: center, radius: radius, startAngle: .degrees(start - 90),
                                endAngle: .degrees(end - 90), clockwise: false)
                    context.stroke(path, with: .color(color), style: stroke)
                }
                if (2...32).contains(total) {
                    let step = 360.0 / Double(total)
                    let inset = min(1.6, step * 0.12)
                    for i in 0..<total {
                        arc(Double(i) * step + inset, Double(i + 1) * step - inset,
                            i < overview.sentCount ? Ink.accent : Ink.track)
                    }
                } else {
                    arc(0, 360, Ink.track)
                    if let rate = overview.sendRate, rate > 0 { arc(0, 360 * rate, Ink.accent) }
                }
            }
            VStack(spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(total == 0 ? "—" : "\(overview.sentCount)").font(Ink.number(28))
                    if total > 0 { Text("/\(total)").font(Ink.number(16, .medium)).foregroundStyle(Ink.secondary) }
                }.lineLimit(1).minimumScaleFactor(0.54)
                Text("完攀").font(.system(size: 12, weight: .medium)).foregroundStyle(Ink.secondary)
            }.padding(.horizontal, 13)
        }.frame(width: 96, height: 96)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(total == 0 ? "暂无线路" : "\(total) 条线路，完攀 \(overview.sentCount) 条")
    }
}

struct SessionHeader: View {
    let gym: GymRecord
    let start: Date
    let overview: SessionOverview
    var detail = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .firstTextBaseline) {
                Text(start.journalDate + "   " + overview.range(start: start))
                    .font(.subheadline.monospacedDigit()).foregroundStyle(Ink.secondary)
                Spacer(minLength: 0)
                if !detail { RowChevron() }
            }
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
                : AnyLayout(HStackLayout(spacing: 12))
            layout {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(gym.name).font(.title2.weight(.semibold))
                        if let branch = gym.branchName, !branch.isEmpty, !gym.name.contains(branch) {
                            Text(branch).font(.subheadline).foregroundStyle(Ink.secondary)
                        }
                    }.fixedSize(horizontal: false, vertical: true)
                    if let band = overview.highestSentBand {
                        HStack(spacing: 6) {
                            BandDot(band: band, size: 10)
                            Text("最高 \(band.shortTitle)").font(.subheadline).foregroundStyle(Ink.secondary)
                        }.accessibilityElement(children: .ignore).accessibilityLabel("最高完攀 \(band.shortTitle)")
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                SendRing(overview: overview)
            }
            let seconds = overview.activeSec
            let duration = seconds.map { String($0 < 60 ? $0 : $0 / 60) } ?? "—"
            MetricStrip(entries: [(duration, "有效时长"), (overview.totalTries.display, "把数"),
                                  ("\(overview.flashCount)", "Flash")],
                        size: 22, firstUnit: seconds.map { $0 < 60 ? "秒" : "分钟" } ?? "")
        }.multilineTextAlignment(.leading).contentShape(Rectangle())
    }
}

struct SessionStatus: View {
    let item: SessionListItem

    var body: some View {
        HStack(spacing: 6) {
            if item.hasNotes { Image(systemName: "note.text").accessibilityLabel("有备注") }
            switch item.backup {
            case .disabled: EmptyView()
            case .confirmed: Image(systemName: "checkmark.icloud").accessibilityLabel("已备份至 Windows")
            case .pending: Text("待备份")
            case .uploading: Text("备份中")
            case .failed: Text("备份失败").foregroundStyle(Ink.warning)
            case .conflict: Text("备份待核对").foregroundStyle(Ink.warning)
            case .unsupported: Text("不支持备份").foregroundStyle(Ink.warning)
            }
        }.font(.caption).foregroundStyle(Ink.secondary)
    }
}

struct JournalRow: View {
    let item: SessionListItem
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let stats = item.overview
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            VStack(spacing: 2) {
                Text(item.startedAt.phoneDate("dd")).font(Ink.number(22, .medium))
                Text(item.startedAt.phoneDate("EEE")).font(.caption).foregroundStyle(Ink.muted)
            }.frame(minWidth: 32)
            VStack(alignment: .leading, spacing: 5) {
                Text(item.gymSnapshot.displayTitle).font(.body.weight(.medium)).lineLimit(2)
                Text([item.startedAt.phoneDate("HH:mm"), stats.activeSec.map { SessionOverview.duration($0) },
                      stats.totalTries.description].compactMap { $0 }.joined(separator: " · "))
                    .font(.footnote.monospacedDigit()).foregroundStyle(Ink.secondary)
                if item.hasNotes || item.backup != .disabled { SessionStatus(item: item) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 5) {
                Text(stats.distinctProblemCount > 0 ? "\(stats.sentCount)/\(stats.distinctProblemCount)" : "—").font(Ink.number(18))
                    .accessibilityLabel("完攀 \(stats.sentCount) 条，共 \(stats.distinctProblemCount) 条")
                Text(stats.srpe.map { "sRPE \($0)" } ?? "待评分")
                    .font(.caption).foregroundStyle(stats.srpe == nil ? Ink.accent : Ink.muted)
            }
            if !typeSize.isAccessibilitySize { RowChevron() }
        }.padding(.vertical, 16).multilineTextAlignment(.leading).contentShape(Rectangle())
    }
}

struct RelayRow: View {
    let band: GradeBand?
    let grade: String
    let angle: String
    let gym: String
    let tries: String
    let last: Date
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            BandDot(band: band, size: 16)
            VStack(alignment: .leading, spacing: 6) {
                Text(grade + " · " + angle).font(.body.weight(.medium))
                Text(gym).font(.subheadline).foregroundStyle(Ink.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 6) {
                Text(tries).font(.headline.monospacedDigit()).accessibilityLabel("累计 \(tries)")
                Text(last.phoneDate(Calendar.current.isDateInToday(last) ? "HH:mm" : "MM/dd"))
                    .font(.footnote.monospacedDigit()).foregroundStyle(Ink.muted)
                    .accessibilityLabel("最近尝试 \(last.journalDate) \(last.phoneDate("HH:mm"))")
            }
            if !typeSize.isAccessibilitySize { RowChevron() }
        }.multilineTextAlignment(.leading)
    }
}

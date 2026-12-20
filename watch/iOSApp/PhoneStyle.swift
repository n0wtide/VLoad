import SwiftUI

enum Ink {
    static let canvas = Color(vloadHex: "#0B0C0E")
    static let panel = Color(vloadHex: "#14161A")
    static let edge = Color(vloadHex: "#292C34")
    static let control = Color(vloadHex: "#272A30")
    static let white = Color(vloadHex: "#F4F5F7")
    static let secondary = Color(vloadHex: "#B8BFCA")
    static let muted = Color(vloadHex: "#999FAD")
    static let accent = Color(vloadHex: "#CAF56B")

    static func number(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

extension View {
    func phoneCard(_ inset: CGFloat = 16) -> some View {
        let border = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return padding(inset).frame(maxWidth: .infinity, alignment: .leading)
            .background(Ink.panel, in: border)
            .overlay(border.strokeBorder(Ink.edge, lineWidth: 1))
    }

    func phonePage() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(Ink.white)
            .background(Ink.canvas.ignoresSafeArea())
    }

    func pill(active: Bool = false) -> some View {
        font(.subheadline.weight(.medium)).foregroundStyle(active ? Ink.accent : Ink.white)
            .padding(.horizontal, 16).frame(minHeight: 35)
            .background(active ? Ink.accent.opacity(0.12) : Ink.control, in: Capsule())
            .overlay(Capsule().strokeBorder(active ? Ink.accent.opacity(0.5) : Ink.white.opacity(0.08)))
    }
}

struct PhoneAction: ButtonStyle {
    var primary = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(primary ? Ink.canvas : Ink.white)
            .background(primary ? Ink.accent : Ink.control, in: Capsule())
            .opacity(configuration.isPressed ? 0.65 : 1)
    }
}

struct BlockHeading: View {
    let title: String
    var hint = ""

    init(_ title: String, _ hint: String = "") {
        self.title = title
        self.hint = hint
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title3.bold())
            Spacer()
            if !hint.isEmpty { Text(hint).font(.footnote.monospacedDigit()).foregroundStyle(Ink.muted) }
        }.padding(.horizontal, 4)
    }
}

struct EmptyPanel: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol).font(.largeTitle).foregroundStyle(Ink.accent)
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundStyle(Ink.secondary).multilineTextAlignment(.center)
        }.padding(.vertical, 22).frame(maxWidth: .infinity).phoneCard()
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
            .overlay(Circle().strokeBorder(Ink.white.opacity(band?.code == "black" ? 0.5 : 0.08)))
            .accessibilityLabel(band?.shortTitle ?? "未知色标")
    }
}

struct BandBadge: View {
    let band: GradeBand

    var body: some View {
        Text(band.shortTitle).font(.system(size: 13, weight: .bold)).lineLimit(1).minimumScaleFactor(0.75)
            .foregroundStyle(Color(vloadHex: band.textColorHex))
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(band.swatch, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Ink.white.opacity(0.12)))
    }
}

extension Date {
    func phoneDate(_ format: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = format
        return formatter.string(from: self)
    }

    var dayHeading: String {
        let day = Calendar.current.isDateInToday(self) ? "今天" : phoneDate("EEE")
        return phoneDate("MM/dd") + "   " + day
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
        return seconds < 60 ? "\(seconds) 秒" : "\(seconds / 60) min"
    }
}

struct MetricStrip: View {
    let entries: [(String, String)]
    var size: CGFloat = 28

    var body: some View {
        HStack(spacing: 0) {
            ForEach(entries.indices, id: \.self) { index in
                if index > 0 { Divider().frame(height: 46) }
                VStack(spacing: 6) {
                    Text(entries[index].0).font(Ink.number(size)).lineLimit(1).minimumScaleFactor(0.55)
                    Text(entries[index].1).font(.caption).foregroundStyle(Ink.secondary)
                }.frame(maxWidth: .infinity).accessibilityElement(children: .combine)
            }
        }
    }
}

struct SessionCard: View {
    let item: SessionListItem

    private var backup: String {
        switch item.backup {
        case .disabled: return "已保存在本机"
        case .pending: return "待备份"
        case .uploading: return "正在备份"
        case .confirmed: return "已备份至 Windows"
        case .failed: return "备份失败"
        case .conflict: return "备份待核对"
        case .unsupported: return "服务器暂不支持"
        }
    }

    var body: some View {
        let stats = item.overview
        VStack(alignment: .leading, spacing: 15) {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(item.gymSnapshot.displayTitle).font(.headline).multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Ink.muted)
                }
                Text("\(stats.range(start: item.startedAt))  ·  \(SessionOverview.duration(stats.activeSec))")
                    .font(Ink.number(14, .medium)).foregroundStyle(Ink.secondary)
            }
            MetricStrip(entries: [("\(stats.sentCount)/\(stats.distinctProblemCount)", "完攀线路"),
                                  (stats.totalTries.display, "把数"), ("\(stats.flashCount)", "Flash")], size: 29)
            HStack(spacing: 4) {
                ForEach(item.gymSnapshot.sortedGradeBands) { band in BandDot(band: band, size: 10) }
                Spacer(minLength: 4)
                if let highest = stats.highestSentBand {
                    Text("最高").foregroundStyle(Ink.secondary).font(.caption)
                    BandBadge(band: highest)
                }
            }
            Divider()
            HStack {
                if let rating = stats.srpe { Text("sRPE \(rating)") }
                else { Text("待填 sRPE  ›").foregroundStyle(Ink.accent) }
                if item.hasNotes { Image(systemName: "note.text").accessibilityLabel("有备注") }
                Spacer()
                Label(backup, systemImage: "checkmark.circle.fill").foregroundStyle(Ink.muted)
            }.font(.footnote.monospacedDigit())
        }.phoneCard()
    }
}

import SwiftUI

struct RecapQuestionRow: View {
    let number: Int
    let question: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(String(format: "%02d", number)).font(Ink.number(15, .medium)).frame(width: 30, alignment: .leading).foregroundStyle(Ink.accent)
            Text(question).font(.body.weight(.medium)).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct ReviewSummary: View {
    let document: SessionDocument
    let overview: SessionOverview
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(document.gymSnapshot.displayTitle).font(.title2.bold())
            if let start = VLoadDateCodec.date(document.payload.session.startedAt) {
                Text("\(start.phoneDate("M月d日 EEE"))  ·  \(overview.range(start: start))")
                    .font(Ink.number(14, .medium)).foregroundStyle(Ink.secondary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(overview.sentCount)").font(Ink.number(66, .bold))
                Text("/ \(overview.distinctProblemCount)").font(Ink.number(36)).foregroundStyle(Ink.secondary)
                Text("线路完攀").font(.footnote).foregroundStyle(Ink.secondary)
                Spacer(minLength: 0)
                Text(overview.sendRate.map { String(format: "%.1f%%", $0 * 100) } ?? "—")
                    .font(Ink.number(23)).foregroundStyle(Ink.accent)
            }.lineLimit(1).minimumScaleFactor(0.55)
            if overview.distinctProblemCount > 0 {
                Segments(counts: [overview.sentCount, overview.unfinishedCount],
                         colors: [Ink.accent, Ink.control], maximum: overview.distinctProblemCount, separated: true)
            }
            HStack {
                summaryValue("\(overview.flashCount)", "Flash")
                Divider()
                summaryValue("\(overview.continuationSentCount)", "续磕通关")
                Divider()
                summaryValue(overview.totalTries.display, "把")
            }.fixedSize(horizontal: false, vertical: true)
            if let band = overview.highestSentBand {
                HStack {
                    Text("最高完攀").font(.subheadline).foregroundStyle(Ink.secondary)
                    BandBadge(band: band)
                }
            }
            if !overview.totalTries.isExact {
                Text("含未精确计数的旧记录，已知 \(overview.totalTries.knownCount) 把，另有 \(overview.totalTries.unknownRecords) 条把数未知。")
                    .font(.footnote).foregroundStyle(Ink.secondary)
            }
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    measure("有效训练", SessionOverview.duration(overview.activeSec))
                    measure("自然经过", SessionOverview.duration(overview.elapsedSec))
                    measure("主观强度", overview.srpe.map(String.init) ?? "待补录", "sRPE", accent: overview.srpe == nil)
                }
                HStack {
                    measure("平均心率", number(overview.avgHr), "BPM")
                    measure("最高心率", number(overview.maxHr), "BPM")
                    measure("活动热量", number(overview.activeKcal), "kcal")
                }
                Divider()
                DisclosureGroup(isExpanded: $expanded) {
                    HStack {
                        measure("暂停", SessionOverview.duration(overview.pauseSec))
                        measure("主训练", SessionOverview.duration(overview.mainTrainingSec))
                    }.padding(.top, 8)
                } label: {
                    Text("热身时长  ·  " + (overview.warmupSec == nil ? "未记录" : SessionOverview.duration(overview.warmupSec)))
                        .font(.footnote).foregroundStyle(Ink.secondary)
                }
                if let notes = document.payload.session.notes, !notes.isEmpty {
                    Divider()
                    Text(notes).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
            }.phoneCard()
        }
    }

    private func number(_ value: Double?) -> String {
        value.map { String(format: "%.0f", $0) } ?? "—"
    }

    private func summaryValue(_ value: String, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(value).font(Ink.number(21))
            Text(label).font(.subheadline).foregroundStyle(Ink.secondary)
        }.lineLimit(1).minimumScaleFactor(0.65).frame(maxWidth: .infinity)
    }

    private func measure(_ title: String, _ value: String, _ unit: String = "", accent: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.footnote).foregroundStyle(Ink.muted)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(Ink.number(accent ? 16 : 20)).foregroundStyle(accent ? Ink.accent : Ink.text)
                if !unit.isEmpty { Text(unit).font(.caption).foregroundStyle(Ink.secondary) }
            }.lineLimit(1).minimumScaleFactor(0.65)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct Segments: View {
    let counts: [Int]
    let colors: [Color]
    let maximum: Int
    var separated = false

    var body: some View {
        Canvas { context, size in
            guard maximum > 0 else { return }
            let width = size.width / CGFloat(maximum)
            var offset = 0
            for (index, count) in counts.enumerated() where count > 0 {
                let units = separated && width >= 6 ? count : 1
                let span = CGFloat(count) * width / CGFloat(units)
                for unit in 0..<units {
                    let rect = CGRect(x: CGFloat(offset) * width + CGFloat(unit) * span, y: 0,
                                      width: max(1, span - min(span * 0.12, separated ? 4 : 1)), height: size.height)
                    context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(colors[index]))
                }
                offset += count
            }
        }.frame(height: 7).background(Ink.control, in: RoundedRectangle(cornerRadius: 2))
    }
}

struct GradePanel: View {
    let rows: [GradeBandStats]
    @Binding var selected: String?
    private let colors = [Ink.accent, Ink.repeatSend, Ink.unfinished]

    private func counts(_ row: GradeBandStats) -> [Int] {
        [row.flashCount, row.otherSentCount, row.unfinishedCount]
    }

    var body: some View {
        let maximum = rows.map { counts($0).reduce(0, +) }.max() ?? 0
        VStack(spacing: 9) {
            HStack(spacing: 3) {
                Text("色带").frame(maxWidth: .infinity, alignment: .leading)
                values(["Flash", "多次", "未完攀", "均把"])
            }.font(.caption).foregroundStyle(Ink.secondary)
            Divider()
            ForEach(rows) { row in
                Button {
                    selected = selected == row.band.code ? nil : row.band.code
                } label: {
                    HStack(spacing: 3) {
                        BandDot(band: row.band)
                        Text(row.band.shortTitle).frame(width: 73, alignment: .leading)
                            .lineLimit(1).minimumScaleFactor(0.68)
                        Segments(counts: counts(row), colors: colors, maximum: maximum)
                        values(counts(row).map { String($0) } + [row.averageTriesPerProblem.map { String(format: "%.1f", $0) } ?? "—"])
                    }.font(Ink.number(12, .medium)).frame(minHeight: 23)
                        .padding(.vertical, 1).contentShape(Rectangle())
                        .background(selected == row.band.code ? Ink.accent.opacity(0.13) : Color.clear)
                }.buttonStyle(.plain)
            }
            HStack {
                ForEach(0..<3, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 2).fill(colors[index]).frame(width: 12, height: 8)
                    Text(["Flash", "多次完攀", "未完攀"][index])
                    if index != 2 { Spacer() }
                }
            }.font(.caption).foregroundStyle(Ink.secondary).padding(.top, 4)
        }.phoneCard(14)
    }

    private func values(_ cells: [String]) -> some View {
        ForEach(cells.indices, id: \.self) { index in
            Text(cells[index]).lineLimit(1).minimumScaleFactor(0.65)
                .frame(width: index == 2 ? 39 : 32, alignment: .trailing)
        }
    }
}

struct ProfilePanel: View {
    let profile: SessionProfile

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("地形").frame(width: 56, alignment: .leading)
                Text("尝试").frame(width: 36)
                Text("完攀").frame(width: 36)
                Spacer()
                Text("完攀率")
            }.font(.caption).foregroundStyle(Ink.muted)
            Divider()
            ForEach(profile.angles) { row in
                HStack {
                    Text(row.label).frame(width: 56, alignment: .leading)
                    Text("\(row.attemptedProblems)").frame(width: 36)
                    Text("\(row.sentProblems)").frame(width: 36)
                    Segments(counts: [row.sentProblems], colors: [Ink.accent], maximum: row.attemptedProblems)
                    Text(row.sendRate.map { String(format: "%.0f%%", $0 * 100) } ?? "—")
                        .frame(width: 50, alignment: .trailing)
                }.font(.subheadline.monospacedDigit())
            }
            Divider()
            HStack(alignment: .top, spacing: 20) {
                tags("风格", profile.styles)
                tags("技术", profile.techniques)
            }
        }.phoneCard()
    }

    private func tags(_ title: String, _ rows: [ProfileBucket]) -> some View {
        let maximum = rows.dropLast().map(\.attemptedProblems).max() ?? 0
        return VStack(spacing: 8) {
            HStack {
                Text(title).font(.subheadline.bold())
                Spacer()
                Text("未标注 \(rows.last?.attemptedProblems ?? 0)").foregroundStyle(Ink.muted)
            }
            ForEach(rows.filter { $0.id != "untagged" && $0.attemptedProblems > 0 }) { row in
                HStack {
                    Text(row.label).frame(width: 47, alignment: .leading)
                    Segments(counts: [row.attemptedProblems], colors: [Ink.secondary], maximum: maximum)
                    Text("\(row.attemptedProblems)").monospacedDigit()
                }
            }
        }.font(.caption).frame(maxWidth: .infinity)
    }
}

struct TimelineRow: View {
    let event: TimelineEvent
    let gap: Int?

    private var result: String {
        if event.isUndone { return "已撤回" }
        if event.badges.contains(.flash) { return "Flash" }
        let count = event.attempts.description
        if event.result == .sent {
            return count + (event.badges.contains(.continuation) ? "续磕通关" : "完攀")
        }
        return (event.badges.contains(.continuation) ? "再试 " : "") + count + "未完攀"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                Text(event.timestamp.phoneDate("HH:mm")).font(Ink.number(14, .medium))
                    .foregroundStyle(Ink.secondary).frame(width: 51, alignment: .leading)
                BandDot(band: event.band)
                Text(event.band?.colorName ?? "未知")
                Text(event.angle.chineseLabel).foregroundStyle(Ink.secondary)
                Spacer(minLength: 1)
                Text(result).foregroundStyle(event.badges.contains(.flash) ? Ink.accent : Ink.text)
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(Ink.muted)
            }.lineLimit(1).minimumScaleFactor(0.68).font(.subheadline).frame(minHeight: 26)
            HStack(spacing: 8) {
                Rectangle().fill(gap == nil ? Color.clear : Ink.edge).frame(width: 2, height: 20)
                if let gap {
                    Text(gap < 60 ? "\(gap) 秒" : "\(gap / 60) 分钟" + (gap >= TimelineEngine.longGapSeconds ? " · 长间隔" : ""))
                        .foregroundStyle(gap >= TimelineEngine.longGapSeconds ? Ink.accent : Ink.muted)
                }
                Spacer()
                if event.badges.contains(.previousSessionSend) { Text("老线通关") }
                if event.badges.contains(.highestSend) { Text("本场最高").foregroundStyle(Ink.accent) }
                if event.badges.contains(.endBatch) { Text("结束时结算") }
            }.font(.caption2).foregroundStyle(Ink.secondary).padding(.leading, 65)
        }.contentShape(Rectangle()).opacity(event.isUndone ? 0.65 : 1)
    }
}

import SwiftUI

struct ReviewSummary: View {
    let document: SessionDocument
    let overview: SessionOverview

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let start = VLoadDateCodec.date(document.payload.session.startedAt) {
                SessionHeader(gym: document.gymSnapshot, start: start, overview: overview, detail: true)
            }
            Divider()
            let rate = overview.sendRate.map { String(format: "%.1f%%", $0 * 100) } ?? "—"
            MetricStrip(entries: [(rate, "完攀率"), ("\(overview.continuationSentCount)", "续磕完攀"),
                                  (overview.srpe.map(String.init) ?? "待评分", "sRPE")], size: 19)
            if !overview.totalTries.isExact {
                Text("旧记录仅知 \(overview.totalTries.knownCount) 把，另有 \(overview.totalTries.unknownRecords) 条把数未知。")
                    .font(.footnote).foregroundStyle(Ink.secondary)
            }
            if let notes = document.payload.session.notes, !notes.isEmpty {
                Text(notes).lineSpacing(4).textSelection(.enabled)
            }
        }
    }
}

struct TrainingTimes: View {
    let overview: SessionOverview

    var body: some View {
        VStack(spacing: 14) {
            row("总时长", SessionOverview.duration(overview.elapsedSec))
            row("暂停", SessionOverview.duration(overview.pauseSec))
            row("热身", SessionOverview.duration(overview.warmupSec))
            row("主训练", SessionOverview.duration(overview.mainTrainingSec))
            row("活动热量", overview.activeKcal.map { String(format: "%.0f kcal", $0) } ?? "—")
        }.monospacedDigit().phoneCard()
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(Ink.secondary)
            Spacer()
            Text(value)
        }
    }
}

struct GradePanel: View {
    let rows: [GradeBandStats]
    @Binding var selected: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            if !typeSize.isAccessibilitySize {
                HStack(spacing: 0) {
                    Text("色带").frame(maxWidth: .infinity, alignment: .leading)
                    cells(["Flash", "多次", "未过", "均把"])
                    Color.clear.frame(width: 16, height: 1)
                }.font(.caption).foregroundStyle(Ink.secondary).padding(.bottom, 10)
            }
            ForEach(rows) { row in
                let values = [String(row.flashCount), String(row.otherSentCount), String(row.unfinishedCount),
                              row.averageTriesPerProblem.map { String(format: "%.1f", $0) } ?? "—"]
                Divider()
                Button { selected = row.band.code } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 0) {
                            BandDot(band: row.band, size: 11).padding(.trailing, 8)
                            Text(row.band.shortTitle).frame(maxWidth: .infinity, alignment: .leading)
                                .multilineTextAlignment(.leading)
                            if !typeSize.isAccessibilitySize { cells(values) }
                            RowChevron().frame(width: 16, alignment: .trailing)
                        }.font(.subheadline.monospacedDigit())
                        if typeSize.isAccessibilitySize { Text(description(values)).font(.footnote) }
                    }.padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                        .background(selected == row.band.code ? Ink.answer : Color.clear)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel(row.band.shortTitle + "，" + description(values))
                    .accessibilityHint("筛选时间轴")
                    .accessibilityAddTraits(selected == row.band.code ? .isSelected : [])
            }
        }
    }

    private func description(_ values: [String]) -> String {
        "首把完攀 \(values[0])，多次完攀 \(values[1])，未完攀 \(values[2])，平均把数 \(values[3])"
    }

    private func cells(_ values: [String]) -> some View {
        ForEach(values.indices, id: \.self) { index in
            Text(values[index]).lineLimit(1).minimumScaleFactor(0.8)
                .frame(width: index == 3 ? 41 : 39, alignment: .trailing)
        }
    }
}

struct ProfilePanel: View {
    let profile: SessionProfile

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(profile.angles) { row in
                VStack(spacing: 8) {
                    HStack {
                        Text(row.label)
                        Spacer(minLength: 6)
                        Text("完攀 \(row.sentProblems)/\(row.attemptedProblems)").foregroundStyle(Ink.secondary)
                        Text(row.sendRate.map { String(format: "%.0f%%", $0 * 100) } ?? "—")
                            .frame(minWidth: 54, alignment: .trailing)
                    }
                    if let rate = row.sendRate {
                        GeometryReader { proxy in
                            Capsule().fill(Ink.edge)
                                .overlay(alignment: .leading) {
                                    Capsule().fill(Ink.accent).frame(width: proxy.size.width * CGFloat(rate))
                                }
                        }.frame(height: 5).accessibilityHidden(true)
                    }
                }.accessibilityElement(children: .combine)
            }
            Divider()
            tags("风格", profile.styles)
            tags("技术", profile.techniques)
        }.font(.subheadline.monospacedDigit()).phoneCard()
    }

    private func tags(_ title: String, _ rows: [ProfileBucket]) -> some View {
        let used = rows.filter { $0.attemptedProblems > 0 }
        return VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            Text(used.isEmpty ? "—" : used.map { "\($0.label) \($0.attemptedProblems)" }.joined(separator: "   "))
                .lineSpacing(5).foregroundStyle(Ink.secondary)
        }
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
            HStack(spacing: 10) {
                Text(event.timestamp.phoneDate("HH:mm")).font(Ink.number(14, .medium))
                    .foregroundStyle(Ink.secondary).frame(width: 46, alignment: .leading)
                BandDot(band: event.band, size: 11)
                VStack(alignment: .leading, spacing: 4) {
                    Text([event.band?.colorName ?? "未知", event.angle.chineseLabel].joined(separator: " · "))
                        .font(.body.weight(.medium))
                    Text(result).font(.subheadline).foregroundStyle(event.badges.contains(.flash) ? Ink.accent : Ink.secondary)
                    let badges = [event.badges.contains(.previousSessionSend) ? "老线通关" : nil,
                                  event.badges.contains(.highestSend) ? "本场最高" : nil,
                                  event.badges.contains(.endBatch) ? "结束时结算" : nil].compactMap { $0 }
                    if !badges.isEmpty {
                        Text(badges.joined(separator: " · ")).font(.caption).foregroundStyle(Ink.accent)
                    }
                }.multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                RowChevron()
            }.padding(.vertical, 9)
            if let gap {
                HStack(spacing: 14) {
                    Rectangle().fill(Ink.edge).frame(width: 1, height: 23)
                    Text(gap < 60 ? "\(gap) 秒" : "\(gap / 60) 分钟" + (gap >= TimelineEngine.longGapSeconds ? " · 长间隔" : ""))
                        .font(.caption).foregroundStyle(gap >= TimelineEngine.longGapSeconds ? Ink.accent : Ink.muted)
                }.padding(.leading, 61)
            }
        }.contentShape(Rectangle()).opacity(event.isUndone ? 0.65 : 1)
    }
}

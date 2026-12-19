import SwiftUI

struct TrainingReview: View {
    let layout: WatchLayout
    let summary: WorkoutSummary
    let effort: Effort?
    let frozen: Bool
    let healthHint: String?
    let confirm: (Effort) -> Bool
    let close: () -> Void
    @State private var editing = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        ZStack {
            if let effort {
                WorkoutRecap(layout: layout, summary: summary, effort: effort, healthHint: healthHint,
                             frozen: frozen, close: close, edit: { edit(true) })
                    .disabled(editing).allowsHitTesting(!editing).accessibilityHidden(editing)
            }
            if effort == nil || editing {
                EffortRating(layout: layout, confirm: { value in
                    if confirm(value) { edit(false) }
                }, cancel: editing ? { edit(false) } : nil, choice: effort)
                .transition(reduced ? .opacity : .move(edge: .trailing))
            }
        }
        .clipped()
    }

    private func edit(_ value: Bool) {
        withAnimation(reduced ? nil : .easeInOut(duration: 0.21)) { editing = value }
    }
}

struct WorkoutRecap: View {
    let layout: WatchLayout
    let summary: WorkoutSummary
    let effort: Effort
    let healthHint: String?
    let frozen: Bool
    let close: () -> Void
    let edit: () -> Void
    var l: WatchLayout { layout }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom) {
                ReviewButton(layout: l, icon: "xmark", label: "关闭摘要并保存", action: close)
                Spacer()
                Text("摘要").font(l.font(13, .bold)).foregroundStyle(Color(vloadHex: "#B3FF04"))
                    .padding(.bottom, l.y(3)).padding(.trailing, l.x(7))
            }
            .padding(.horizontal, l.x(6)).padding(.top, l.y(4))
            ReviewScroll {
                content
                    .padding(.bottom, l.y(17))
            }
        }
    }

    private func number(_ amount: Double?) -> String {
        amount.map { "\(Int($0.rounded()))" } ?? "—"
    }

    private var time: String {
        let seconds = summary.durationSec
        return String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }

    private var heartRange: String {
        guard let min = summary.minHr, let max = summary.maxHr else { return "—" }
        return "\(number(min))–\(number(max)) 次/分"
    }

    var content: some View {
        let pink = Color(vloadHex: "#FF2559")
        let red = Color(vloadHex: "#FF472E")
        return VStack(alignment: .leading, spacing: l.y(6)) {
            Label("攀岩", systemImage: "figure.climbing").font(l.font(13, .semibold))
            Divider()
            metric("总用时", time, "", Color(vloadHex: "#FFE43D"))
            Divider()
            metric("动态千卡", number(summary.activeKcal), "千卡", pink, icon: "flame.fill")
            Divider()
            metric("总千卡数", number(summary.totalKcal), "千卡", pink)
            Divider()
            metric("平均心率", number(summary.avgHr), "次/分", red, icon: "heart.fill")
            VStack(alignment: .leading, spacing: l.y(1)) {
                Text("范围")
                Text(heartRange).font(l.font(13, .semibold)).foregroundStyle(red)
            }
            recapTail
        }
        .font(l.font(11.5, .medium))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, l.x(12))
    }

    private var recapTail: some View {
        VStack(alignment: .leading, spacing: l.y(7)) {
            Button(action: edit) {
                VStack(alignment: .leading, spacing: l.y(1)) {
                    HStack {
                        Text("耗能")
                        Spacer()
                        if !frozen { Image(systemName: "plusminus") }
                    }
                    HStack(spacing: l.x(5)) {
                        effort.badge(l, size: 19)
                        Text(effort.label).font(l.font(22, .bold))
                    }
                    .lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(effort.tint)
                }
                .padding(.horizontal, l.x(8)).padding(.vertical, l.y(6))
                .background(Color.graphite, in: RoundedRectangle(cornerRadius: l.x(13)))
            }
            .disabled(frozen)
            .accessibilityLabel("耗能 \(effort.score.map(String.init) ?? "") \(effort.label)")
            .accessibilityHint(frozen ? "" : "轻点修改")
            VStack(alignment: .leading, spacing: l.y(2)) {
                Text(summary.startedAt, format: .dateTime.year().month().day())
                if !Calendar.current.isDate(summary.startedAt, inSameDayAs: summary.endedAt) {
                    Text("至 \(summary.endedAt, format: .dateTime.year().month().day())")
                }
                Text("\(summary.startedAt, format: .dateTime.hour().minute()) – \(summary.endedAt, format: .dateTime.hour().minute())")
                    .monospacedDigit().foregroundStyle(Color.mist).lineLimit(1).minimumScaleFactor(0.7)
            }
            if let temperature = summary.temperatureC {
                Divider()
                Label("气温", systemImage: "thermometer.medium")
                Text("\(number(temperature))°").font(l.font(23, .semibold))
            }
            if let humidity = summary.humidity { Text("湿度 \(number(humidity))%") }
            if let healthHint {
                Text(healthHint).font(l.font(10.5)).foregroundStyle(Color.ember)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func metric(_ title: String, _ value: String, _ unit: String, _ tint: Color, icon: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: l.y(1)) {
            Text(title)
            HStack(spacing: l.x(3)) {
                (Text(value).font(l.font(24, .semibold, rounded: true)) +
                 Text(value == "—" ? "" : unit).font(l.font(15, .bold)))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.66)
                Spacer(minLength: 0)
                if let icon {
                    Image(systemName: icon).font(l.font(12, .bold))
                        .frame(width: l.x(23), height: l.x(23))
                        .background(tint.opacity(0.22), in: Circle())
                }
            }
            .foregroundStyle(tint)
        }
    }
}

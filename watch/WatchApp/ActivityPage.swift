import SwiftUI
#if os(watchOS)
import HealthKit
import WatchKit
#endif

/// The timer and gym stay outside this transition. Progress follows the finger,
/// so reversing direction does not start a second, competing page animation.
struct DashboardTransition: ViewModifier {
    let progress: CGFloat
    let incoming: Bool
    let still: Bool
    let layout: WatchLayout

    func body(content: Content) -> some View {
        let distance = incoming ? progress - 1 : progress
        let hidden = abs(distance)
        content
            .offset(y: still ? 0 : layout.y(16) * distance)
            .blur(radius: still ? 0 : hidden * 5 * layout.scale)
            .opacity(max(0, 1 - Double(hidden) * 1.45))
            .allowsHitTesting(hidden == 0)
            .accessibilityHidden(hidden > 0)
    }
}

struct ActivityReadout {
    struct Metric {
        let value: Int
        let goal: Int?
    }
    let move: Metric
    let exercise: Metric
    let stand: Metric
    var moveUnit = "千卡"
    #if os(watchOS)
    let summary: HKActivitySummary

    init(_ data: HKActivitySummary) {
        summary = data
        func metric(_ value: HKQuantity, _ goal: HKQuantity?, _ unit: HKUnit) -> Metric {
            Metric(value: Int(value.doubleValue(for: unit)), goal: goal.map { Int($0.doubleValue(for: unit)) })
        }
        if data.activityMoveMode == .appleMoveTime {
            moveUnit = "分钟"
            move = metric(data.appleMoveTime, data.appleMoveTimeGoal, .minute())
        } else {
            move = metric(data.activeEnergyBurned, data.activeEnergyBurnedGoal, .kilocalorie())
        }
        exercise = metric(data.appleExerciseTime, data.exerciseTimeGoal, .minute())
        stand = metric(data.appleStandHours, data.standHoursGoal, .count())
    }

    static func today(in store: HKHealthStore, at date: Date) async throws -> ActivityReadout? {
        let components = TrainingClock.activityDay(date)
        let predicate = HKQuery.predicateForActivitySummary(with: components)
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKActivitySummaryQuery(predicate: predicate) { _, summaries, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: summaries?.first.map(ActivityReadout.init)) }
            }
            store.execute(query)
        }
    }
    #endif
}

struct ActivityPage: View {
    let layout: WatchLayout
    let data: ActivityReadout?
    let progress: CGFloat
    let still: Bool

    var activityHint = "暂无数据"
    private let colors = [Color(vloadHex: "#FF325B"), Color(vloadHex: "#A8FF04"), Color(vloadHex: "#09E4FA")]

    var body: some View {
        HStack(spacing: layout.x(4)) {
            VStack(alignment: .leading, spacing: layout.y(4)) {
                metric("活动", data?.move, data?.moveUnit ?? "千卡", colors[0])
                metric("锻炼", data?.exercise, "分钟", colors[1])
                metric("站立", data?.stand, "小时", colors[2])
            }
            .frame(width: layout.x(68), alignment: .leading)
            .modifier(DashboardTransition(progress: progress, incoming: true, still: still, layout: layout))
            if progress > 0.48 {
                if let data {
                    rings(data)
                        .frame(width: layout.x(65), height: layout.x(65))
                        .offset(y: still ? 0 : layout.y(15) * (progress - 1))
                        .accessibilityHidden(true)
                } else {
                    Text(activityHint).font(layout.font(10.5)).foregroundStyle(Color.mist)
                        .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.8)
                        .frame(width: layout.x(65))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .allowsHitTesting(false)
    }

    private func metric(_ name: String, _ metric: ActivityReadout.Metric?, _ unit: String, _ tint: Color) -> some View {
        let value = metric.map { String($0.value) } ?? "—"
        let goal = metric?.goal.map { String($0) } ?? "—"
        return VStack(alignment: .leading, spacing: 0) {
            Text(name).font(layout.font(10, .semibold))
            Text("\(value)/\(goal)").monospacedDigit().font(layout.font(17, .bold, rounded: true))
                .lineLimit(1).minimumScaleFactor(0.54)
        }
        .foregroundStyle(tint)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(value) \(unit)，目标 \(goal)")
    }

    @ViewBuilder private func rings(_ data: ActivityReadout) -> some View {
        #if os(watchOS)
        NativeRings(summary: data.summary)
        #else
        // macOS layout fixture only. The Watch always renders Apple's component.
        ZStack {
            ForEach(0..<3) { i in
                let metric = [data.move, data.exercise, data.stand][i]
                let ratio = CGFloat(metric.value) / CGFloat(max(1, metric.goal ?? 1))
                Circle().stroke(colors[i].opacity(0.23), lineWidth: layout.x(7))
                    .overlay {
                        Circle().trim(from: 0, to: min(1, ratio))
                            .stroke(colors[i], style: StrokeStyle(lineWidth: layout.x(7), lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .padding(layout.x(CGFloat(i) * 8 + 4))
            }
        }
        #endif
    }
}

#if os(watchOS)
private struct NativeRings: WKInterfaceObjectRepresentable {
    let summary: HKActivitySummary

    func makeWKInterfaceObject(context: Context) -> WKInterfaceActivityRing {
        WKInterfaceActivityRing()
    }

    func updateWKInterfaceObject(_ view: WKInterfaceActivityRing, context: Context) {
        view.setActivitySummary(summary, animated: false)
    }
}
#endif

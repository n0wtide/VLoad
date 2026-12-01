import SwiftUI

struct ContentView: View {
    @ObservedObject var manager: HealthProbeManager

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(manager.statusMessage)
                    .font(.caption2)
                    .foregroundStyle(manager.isWorkoutRunning ? .green : .secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                // Card 1: 30s HKWorkoutSession foreground & AOD probe
                VStack(alignment: .leading, spacing: 6) {
                    Text("2. 霸屏训练探针")
                        .font(.caption.weight(.semibold))

                    if manager.isWorkoutRunning, let startDate = manager.workoutStartDate {
                        HStack {
                            Text(startDate, style: .timer)
                                .font(.title3.monospacedDigit().weight(.bold))
                            Spacer()
                            Text("剩 \(manager.remainingSeconds)s")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.orange)
                        }
                        Text("实时心率：\(manager.liveHeartRateText)")
                            .font(.caption)
                            .foregroundStyle(.red)

                        Button("提前结束测试") {
                            manager.stopClimbProbeWorkout()
                        }
                        .tint(.red)
                    } else {
                        Button("开始 30s 攀岩测试") {
                            manager.startClimbProbeWorkout()
                        }
                        .tint(.green)
                    }
                }
                .padding(8)
                .background(Color.gray.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))

                // Card 2: Read latest heart rate sample
                VStack(alignment: .leading, spacing: 6) {
                    Text("1. 心率读取探针")
                        .font(.caption.weight(.semibold))
                    Text(manager.latestHeartRateText)
                        .font(.title3.weight(.bold))
                    Text(manager.latestHeartRateTimeText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Button("读最近心率") {
                        manager.fetchLatestHeartRate()
                    }
                }
                .padding(8)
                .background(Color.gray.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))

                Button("请求 HealthKit 授权") {
                    manager.requestAuthorization()
                }
                .font(.caption)
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle("ClimbProbe")
    }
}

import HealthKit
import SwiftUI

struct ContentView: View {
    @State private var statusText = "未请求授权"
    private let healthStore = HKHealthStore()

    var body: some View {
        NavigationStack {
            List {
                Section("Phase 0 探针宿主") {
                    LabeledContent("Bundle ID", value: Bundle.main.bundleIdentifier ?? "unknown")
                    LabeledContent("HealthKit 可用", value: HKHealthStore.isHealthDataAvailable() ? "是" : "否")
                    Text("核心测试请在配对的 Apple Watch SE 上打开 ClimbProbe 执行。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("iOS 端 HealthKit 验证") {
                    Text(statusText)
                        .font(.footnote)
                    Button("请求 iOS HealthKit 授权") {
                        requestHealthAccess()
                    }
                }
            }
            .navigationTitle("ClimbProbe")
        }
    }

    private func requestHealthAccess() {
        guard HKHealthStore.isHealthDataAvailable() else {
            statusText = "当前设备不支持 HealthKit"
            return
        }

        let shareTypes: Set<HKSampleType> = [
            HKObjectType.workoutType(),
            HKQuantityType(.heartRate),
            HKQuantityType(.activeEnergyBurned)
        ]
        let readTypes: Set<HKObjectType> = [
            HKObjectType.workoutType(),
            HKQuantityType(.heartRate),
            HKQuantityType(.activeEnergyBurned)
        ]

        healthStore.requestAuthorization(toShare: shareTypes, read: readTypes) { success, error in
            DispatchQueue.main.async {
                if let error {
                    statusText = "授权失败：\(error.localizedDescription)"
                } else {
                    statusText = success ? "iOS 授权弹窗流程完成" : "未获得授权"
                }
            }
        }
    }
}

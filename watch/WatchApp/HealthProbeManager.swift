import Foundation
import HealthKit

@MainActor
final class HealthProbeManager: NSObject, ObservableObject {
    @Published var statusMessage: String = "就绪：请先请求 HealthKit 授权"
    @Published var latestHeartRateText: String = "-- BPM"
    @Published var latestHeartRateTimeText: String = "尚未读取"
    @Published var liveHeartRateText: String = "-- BPM"
    @Published var isWorkoutRunning: Bool = false
    @Published var workoutStartDate: Date?
    @Published var remainingSeconds: Int = 0

    private let healthStore = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var countdownTask: Task<Void, Never>?

    private let probeDurationSeconds = 30
    private let bpmUnit = HKUnit.count().unitDivided(by: .minute())

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm:ss"
        return formatter
    }()

    func requestAuthorization() {
        guard HKHealthStore.isHealthDataAvailable() else {
            statusMessage = "不可用：当前设备不支持 HealthKit"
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

        statusMessage = "正在请求 HealthKit 授权..."
        healthStore.requestAuthorization(toShare: shareTypes, read: readTypes) { [weak self] success, error in
            Task { @MainActor in
                guard let self else { return }
                if let error {
                    self.statusMessage = "授权出错：\(error.localizedDescription)"
                } else {
                    self.statusMessage = success
                        ? "授权流程完成，可测试读心率与 30s 训练"
                        : "授权返回 false，请检查健康权限设置"
                }
            }
        }
    }

    func fetchLatestHeartRate() {
        guard HKHealthStore.isHealthDataAvailable() else {
            statusMessage = "当前设备不支持 HealthKit"
            return
        }

        let heartRateType = HKQuantityType(.heartRate)
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
        statusMessage = "正在读取最近一条心率..."

        let query = HKSampleQuery(
            sampleType: heartRateType,
            predicate: nil,
            limit: 1,
            sortDescriptors: [sort]
        ) { [weak self] _, samples, error in
            Task { @MainActor in
                guard let self else { return }
                if let error {
                    self.statusMessage = "读取心率失败：\(error.localizedDescription)"
                    return
                }
                guard let sample = samples?.first as? HKQuantitySample else {
                    self.latestHeartRateText = "无记录"
                    self.latestHeartRateTimeText = "健康库暂无心率样本"
                    self.statusMessage = "查询成功，但暂无心率样本（或读取被拒）"
                    return
                }
                let bpm = sample.quantity.doubleValue(for: self.bpmUnit)
                self.latestHeartRateText = "\(Int(bpm.rounded())) BPM"
                self.latestHeartRateTimeText = Self.timeFormatter.string(from: sample.endDate)
                self.statusMessage = "读取心率成功"
            }
        }
        healthStore.execute(query)
    }

    func startClimbProbeWorkout() {
        guard !isWorkoutRunning else { return }
        guard HKHealthStore.isHealthDataAvailable() else {
            statusMessage = "当前设备不支持 HealthKit"
            return
        }

        let config = HKWorkoutConfiguration()
        config.activityType = .climbing
        config.locationType = .indoor

        do {
            let newSession = try HKWorkoutSession(healthStore: healthStore, configuration: config)
            let newBuilder = newSession.associatedWorkoutBuilder()
            newBuilder.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: config)

            newSession.delegate = self
            newBuilder.delegate = self

            let startDate = Date()
            self.session = newSession
            self.builder = newBuilder
            self.workoutStartDate = startDate
            self.liveHeartRateText = "-- BPM"
            self.remainingSeconds = probeDurationSeconds
            self.isWorkoutRunning = true
            self.statusMessage = "攀岩训练运行中（请放下再抬腕测试霸屏）"

            newSession.startActivity(with: startDate)
            newBuilder.beginCollection(withStart: startDate) { [weak self] success, error in
                Task { @MainActor in
                    guard let self else { return }
                    if let error {
                        self.statusMessage = "开始采集失败：\(error.localizedDescription)"
                    } else if !success {
                        self.statusMessage = "开始采集返回 false"
                    }
                }
            }

            startCountdown()
        } catch {
            self.isWorkoutRunning = false
            self.statusMessage = "启动 HKWorkoutSession 失败：\(error.localizedDescription)"
        }
    }

    func stopClimbProbeWorkout() {
        countdownTask?.cancel()
        countdownTask = nil

        guard let activeSession = session else {
            isWorkoutRunning = false
            return
        }
        statusMessage = "正在结束并写入苹果健康..."
        activeSession.end()
    }

    private func startCountdown() {
        countdownTask?.cancel()
        countdownTask = Task { [weak self] in
            guard let self else { return }
            while self.remainingSeconds > 0 {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                self.remainingSeconds -= 1
            }
            if !Task.isCancelled && self.isWorkoutRunning {
                self.stopClimbProbeWorkout()
            }
        }
    }

    private func finishWorkoutBuilder(endDate: Date) {
        guard let activeBuilder = builder else {
            cleanupWorkoutState()
            return
        }

        activeBuilder.endCollection(withEnd: endDate) { [weak self] _, endError in
            Task { @MainActor in
                guard let self else { return }
                if let endError {
                    self.statusMessage = "结束采集失败：\(endError.localizedDescription)"
                    self.cleanupWorkoutState()
                    return
                }

                activeBuilder.finishWorkout { [weak self] workout, finishError in
                    Task { @MainActor in
                        guard let self else { return }
                        if let finishError {
                            self.statusMessage = "保存训练失败：\(finishError.localizedDescription)"
                        } else if let workout {
                            let secs = Int(workout.duration.rounded())
                            self.statusMessage = "已写入健康：攀岩 \(secs)s（请到 iPhone 健身/健康核对）"
                        } else {
                            self.statusMessage = "训练已结束（未返回 workout 对象）"
                        }
                        self.cleanupWorkoutState()
                    }
                }
            }
        }
    }

    private func cleanupWorkoutState() {
        countdownTask?.cancel()
        countdownTask = nil
        isWorkoutRunning = false
        remainingSeconds = 0
        session = nil
        builder = nil
    }
}

extension HealthProbeManager: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession,
        didChangeTo toState: HKWorkoutSessionState,
        from fromState: HKWorkoutSessionState,
        date: Date
    ) {
        Task { @MainActor in
            if toState == .ended {
                self.finishWorkoutBuilder(endDate: date)
            }
        }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in
            self.statusMessage = "训练会话异常：\(error.localizedDescription)"
            self.cleanupWorkoutState()
        }
    }
}

extension HealthProbeManager: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    nonisolated func workoutBuilder(
        _ workoutBuilder: HKLiveWorkoutBuilder,
        didCollectDataOf collectedTypes: Set<HKSampleType>
    ) {
        let heartRateType = HKQuantityType(.heartRate)
        guard collectedTypes.contains(heartRateType),
              let stats = workoutBuilder.statistics(for: heartRateType),
              let quantity = stats.mostRecentQuantity() else {
            return
        }

        Task { @MainActor in
            let bpm = quantity.doubleValue(for: self.bpmUnit)
            self.liveHeartRateText = "\(Int(bpm.rounded())) BPM"
        }
    }
}

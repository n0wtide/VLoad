import HealthKit
import SwiftUI

@MainActor
final class ClimbWorkoutManager: NSObject, ObservableObject {
    @Published private(set) var phase: WorkoutPhase = .idle
    @Published private(set) var workoutStartDate: Date?
    @Published private(set) var liveHeartRate: Double?
    @Published private(set) var status = ""

    var canWriteWorkout: Bool {
        HKHealthStore.isHealthDataAvailable() &&
            healthStore.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized
    }

    var pauseChanged: ((Bool, Date) -> Void)?
    var hasHealthSession: Bool { session != nil }
    var supportsEffort: Bool {
        if #available(watchOS 11, *) { return HKHealthStore.isHealthDataAvailable() }
        return false
    }

    var canWriteEffort: Bool {
        guard #available(watchOS 11, *), supportsEffort else { return false }
        return healthStore.authorizationStatus(for: HKQuantityType(.workoutEffortScore)) == .sharingAuthorized
    }

    func todayActivity() async throws -> ActivityReadout? {
        guard HKHealthStore.isHealthDataAvailable() else { throw SyncInputError("健康不可用") }
        return try await ActivityReadout.today(in: healthStore, at: .now)
    }

    // Ask HealthKit for one bucket anchored to this workout. A simple sample sum
    // could include the entire resting-energy sample spanning either boundary.
    func restingEnergy(for summary: WorkoutSummary) async throws -> Double? {
        let start = summary.startedAt
        let seconds = Int(summary.endedAt.timeIntervalSince(start))
        guard seconds > 0, summary.workoutID != nil else { return nil }
        let range = HKQuery.predicateForSamples(withStart: start, end: summary.endedAt, options: [])
        let interval = DateComponents(second: seconds)
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKStatisticsCollectionQuery(quantityType: HKQuantityType(.basalEnergyBurned),
                                                    quantitySamplePredicate: range, options: .cumulativeSum,
                                                    anchorDate: start, intervalComponents: interval)
            query.initialResultsHandler = { _, results, error in
                if let error { continuation.resume(throwing: error); return }
                let middle = start.addingTimeInterval(Double(seconds) / 2)
                let stats = results?.statistics(for: middle)
                continuation.resume(returning: stats?.sumQuantity()?.doubleValue(for: .kilocalorie()))
            }
            healthStore.execute(query)
        }
    }

    func setPaused(_ paused: Bool) {
        guard phase == .running, let session else { return }
        if paused { session.pause() } else { session.resume() }
    }

    let healthStore = HKHealthStore()
    private let heartRateType = HKQuantityType(.heartRate)
    private let energyType = HKQuantityType(.activeEnergyBurned)
    private let bpm = HKUnit.count().unitDivided(by: .minute())
    private var hrSamples: [Double] = []
    private var lastHeartRateInterval: DateInterval?
    private var averageHeartRate: Double?
    private var maximumHeartRate: Double?
    private var minimumHeartRate: Double?
    @Published private(set) var capturedActiveKcal: Double?

    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var startTimeout: Task<Void, Never>?
    private var stopTimeout: Task<Void, Never>?
    private var builderTimeout: Task<Void, Never>?
    private var recoveryID: UUID?
    private var endDate: Date?
    private var finalizingBuilder = false
    private var healthWarning: String?
    private var saveSummary: ((WorkoutSummary) -> Void)?

    @Published private(set) var needsHealthUpdate = false
    private var access: (write: Set<HKSampleType>, read: Set<HKObjectType>) {
        let workout = HKObjectType.workoutType()
        var write: Set<HKSampleType> = [workout]
        var read: Set<HKObjectType> = [workout, heartRateType, energyType, HKObjectType.activitySummaryType(),
                                      HKQuantityType(.basalEnergyBurned)]
        if #available(watchOS 11, *) {
            let effort = HKQuantityType(.workoutEffortScore)
            write.insert(effort)
            read.insert(effort)
        }
        return (write, read)
    }

    func checkAccess() {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let types = access
        healthStore.getRequestStatusForAuthorization(toShare: types.write, read: types.read) { result, _ in
            Task { @MainActor in
                self.needsHealthUpdate = result == .shouldRequest
            }
        }
    }

    var accessDescription: String {
        if needsHealthUpdate { return "有新的健康权限待确认" }
        if !canWriteWorkout { return "请在健康中允许训练写入" }
        if !supportsEffort { return "训练可写，健康耗能需 watchOS 11" }
        return canWriteEffort ? "训练与耗能可写" : "请在健康中允许耗能写入"
    }

    func requestAuthorization(onComplete: @escaping () -> Void) {
        guard HKHealthStore.isHealthDataAvailable() else {
            status = "当前设备不支持 HealthKit"
            return
        }
        let (write, read) = access
        status = "正在请求健康授权"
        healthStore.requestAuthorization(toShare: write, read: read) { success, error in
            Task { @MainActor in
                if let error {
                    self.status = "HealthKit 授权失败：\(error.localizedDescription)"
                } else if success {
                    self.checkAccess()
                    self.status = ""
                    onComplete()
                } else {
                    self.status = "HealthKit 授权流程未完成"
                }
            }
        }
    }

    func startWorkout(at date: Date, sessionID: String) {
        guard phase == .idle else { return }
        phase = .starting
        workoutStartDate = date

        guard HKHealthStore.isHealthDataAvailable() else {
            useLocalRecording("当前设备不支持 HealthKit")
            return
        }

        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .climbing
        configuration.locationType = .indoor
        do {
            let session = try HKWorkoutSession(healthStore: healthStore, configuration: configuration)
            let builder = attach(to: session, configuration: configuration)
            status = "正在开始采集"
            session.startActivity(with: date)
            builder.beginCollection(withStart: date) { success, error in
                Task { @MainActor in
                    guard self.builder === builder, self.phase == .starting else { return }
                    self.startTimeout?.cancel()
                    if success, error == nil {
                        builder.addMetadata([HKMetadataKeyExternalUUID: sessionID]) { _, error in
                            guard let error else { return }
                            Task { @MainActor in
                                if self.builder === builder { self.healthWarning = error.localizedDescription }
                            }
                        }
                        self.phase = .running
                        self.status = "正在采集 HealthKit 数据"
                    } else {
                        self.useLocalRecording(error?.localizedDescription ?? "HealthKit 采集启动失败")
                    }
                }
            }
            startTimeout = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(4)) } catch { return }
                self?.useLocalRecording("HealthKit 采集启动超时")
            }
        } catch {
            useLocalRecording(error.localizedDescription)
        }
    }

    func recoverActiveWorkout(startedAt: Date?, endedAt: Date?, save: @escaping (WorkoutSummary) -> Void) {
        guard phase == .idle else { return }
        phase = .starting
        workoutStartDate = startedAt
        endDate = endedAt
        saveSummary = save
        status = "正在恢复训练"
        let id = UUID()
        recoveryID = id

        startTimeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(4)) } catch { return }
            self?.restoreWorkout(nil, id: id, warning: "HealthKit 训练恢复超时")
        }
        healthStore.recoverActiveWorkoutSession { [weak self] recovered, error in
            Task { @MainActor in self?.restoreWorkout(recovered, id: id, warning: error?.localizedDescription) }
        }
    }

    private func restoreWorkout(_ recovered: HKWorkoutSession?, id: UUID, warning: String?) {
        guard recoveryID == id else {
            if session == nil, let recovered, recovered.state != .ended { recovered.end() }
            return
        }
        recoveryID = nil
        startTimeout?.cancel()

        guard let startedAt = workoutStartDate else {
            if let recovered, recovered.state != .ended { recovered.end() }
            status = ""
            reset()
            return
        }
        if let recovered, recovered.state != .ended {
            let builder = attach(to: recovered, configuration: recovered.workoutConfiguration)
            workoutStartDate = recovered.startDate ?? startedAt
            readStatistics(from: builder)
            phase = .running
            status = "已恢复 HealthKit 训练"
            if recovered.state == .running || recovered.state == .paused {
                pauseChanged?(recovered.state == .paused, Date())
            }
        } else {
            useLocalRecording(warning ?? "未找到可恢复的 HealthKit 训练")
        }
        if let endDate, let saveSummary {
            finishWorkout(startedAt: startedAt, endedAt: endDate, save: saveSummary)
        }
    }

    private func attach(to session: HKWorkoutSession, configuration: HKWorkoutConfiguration) -> HKLiveWorkoutBuilder {
        let builder = session.associatedWorkoutBuilder()
        builder.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: configuration)
        self.session = session
        self.builder = builder
        session.delegate = self
        builder.delegate = self
        return builder
    }

    func finishWorkout(startedAt: Date, endedAt: Date, save: @escaping (WorkoutSummary) -> Void) {
        guard phase == .running || phase == .idle else { return }
        phase = .finishing
        let start = workoutStartDate ?? startedAt
        let date = max(start, endedAt)
        workoutStartDate = start
        endDate = date
        saveSummary = save

        guard let session else {
            finishWithSummary(warning: healthWarning ?? "训练仅保存在本地")
            return
        }
        status = "正在保存 HealthKit 训练"
        if session.state == .stopped {
            finishBuilder(at: session.endDate ?? date)
            return
        }
        session.stopActivity(with: date)
        stopTimeout = Task { [weak self, weak session] in
            do { try await Task.sleep(for: .seconds(4)) } catch { return }
            guard let self, let session, self.session === session, self.phase == .finishing else { return }
            if session.state == .stopped {
                self.finishBuilder(at: session.endDate ?? date)
            } else {
                self.finishWithSummary(warning: "HealthKit 停止超时", allowBuilderRead: false)
            }
        }
    }

    private func finishBuilder(at date: Date) {
        guard phase == .finishing, !finalizingBuilder, session?.state == .stopped,
              let workoutStartDate, let builder else { return }
        finalizingBuilder = true
        stopTimeout?.cancel()
        let stoppedAt = max(workoutStartDate, date)
        endDate = stoppedAt
        builderTimeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(10)) } catch { return }
            self?.finishWithSummary(warning: "HealthKit 保存超时", allowBuilderRead: false)
        }

        builder.endCollection(withEnd: stoppedAt) { success, error in
            Task { @MainActor in
                guard self.builder === builder, self.phase == .finishing else { return }
                guard success, error == nil else {
                    self.finishWithSummary(warning: error?.localizedDescription ?? "HealthKit 结束采集失败")
                    return
                }
                builder.finishWorkout { workout, error in
                    Task { @MainActor in
                        guard self.builder === builder, self.phase == .finishing else { return }
                        self.finishWithSummary(warning: error?.localizedDescription ?? (workout == nil ? "HealthKit 未返回训练" : nil),
                                               workout: workout)
                    }
                }
            }
        }
    }

    private func finishWithSummary(warning: String?, allowBuilderRead: Bool = true, workout: HKWorkout? = nil) {
        guard let workoutStartDate, let endDate, let saveSummary else { return }
        if allowBuilderRead, session?.state == .stopped, let builder {
            readStatistics(from: builder)
        }
        // Prefer cached HealthKit aggregates, which include samples coalesced into one callback.
        let average = averageHeartRate ?? (hrSamples.isEmpty ? nil : hrSamples.reduce(0, +) / Double(hrSamples.count))
        let heart = workout?.statistics(for: heartRateType)
        let kcal = workout?.statistics(for: energyType)?.sumQuantity()?.doubleValue(for: .kilocalorie())
        var summary = WorkoutSummary(
            startedAt: workoutStartDate, endedAt: endDate,
            avgHr: heart?.averageQuantity()?.doubleValue(for: bpm) ?? average,
            maxHr: heart?.maximumQuantity()?.doubleValue(for: bpm) ?? maximumHeartRate ?? hrSamples.max(),
            activeKcal: kcal ?? capturedActiveKcal
        )
        summary.minHr = heart?.minimumQuantity()?.doubleValue(for: bpm) ?? minimumHeartRate
        let basalType = HKQuantityType(.basalEnergyBurned)
        let resting = workout?.statistics(for: basalType) ?? (allowBuilderRead ? builder?.statistics(for: basalType) : nil)
        summary.includeRestingEnergy(resting?.sumQuantity()?.doubleValue(for: .kilocalorie()))
        let metadata = workout?.metadata
        if let temperature = metadata?[HKMetadataKeyWeatherTemperature] as? HKQuantity, temperature.is(compatibleWith: .degreeCelsius()) {
            summary.temperatureC = temperature.doubleValue(for: .degreeCelsius())
        }
        if let humidity = metadata?[HKMetadataKeyWeatherHumidity] as? HKQuantity, humidity.is(compatibleWith: .percent()) {
            summary.humidity = humidity.doubleValue(for: .percent()) * 100
        }
        summary.workoutID = workout?.uuid
        let warning = warning ?? healthWarning
        summary.warning = warning
        if let session, session.state != .ended { session.end() }
        status = warning.map { "HealthKit：\($0)（攀爬记录仍可同步）" } ?? "已写入苹果健康"
        reset()
        saveSummary(summary)
    }

    private func useLocalRecording(_ reason: String) {
        startTimeout?.cancel()
        if let session, session.state != .ended { session.end() }
        session = nil
        builder = nil
        phase = .running
        healthWarning = reason
        status = "HealthKit：\(reason)（继续本地记录）"
    }

    private func reset() {
        startTimeout?.cancel()
        stopTimeout?.cancel()
        builderTimeout?.cancel()
        recoveryID = nil
        session = nil
        builder = nil
        saveSummary = nil
        endDate = nil
        workoutStartDate = nil
        finalizingBuilder = false
        healthWarning = nil
        liveHeartRate = nil
        hrSamples.removeAll()
        lastHeartRateInterval = nil
        averageHeartRate = nil
        maximumHeartRate = nil
        minimumHeartRate = nil
        capturedActiveKcal = nil
        phase = .idle
    }

    private func readStatistics(from builder: HKLiveWorkoutBuilder, collectedTypes: Set<HKSampleType>? = nil) {
        if collectedTypes?.contains(heartRateType) ?? true, let heartRate = builder.statistics(for: heartRateType) {
            if let latest = heartRate.mostRecentQuantity()?.doubleValue(for: bpm) {
                liveHeartRate = latest
                if let interval = heartRate.mostRecentQuantityDateInterval() {
                    if interval != lastHeartRateInterval {
                        hrSamples.append(latest)
                        lastHeartRateInterval = interval
                    }
                } else if collectedTypes != nil || hrSamples.isEmpty {
                    hrSamples.append(latest)
                }
            }
            averageHeartRate = heartRate.averageQuantity()?.doubleValue(for: bpm) ?? averageHeartRate
            maximumHeartRate = heartRate.maximumQuantity()?.doubleValue(for: bpm) ?? maximumHeartRate
            minimumHeartRate = heartRate.minimumQuantity()?.doubleValue(for: bpm) ?? minimumHeartRate
        }
        if collectedTypes?.contains(energyType) ?? true,
           let energy = builder.statistics(for: energyType)?.sumQuantity() {
            capturedActiveKcal = energy.doubleValue(for: .kilocalorie())
        }
    }
}

extension ClimbWorkoutManager: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession,
        didChangeTo toState: HKWorkoutSessionState,
        from fromState: HKWorkoutSessionState,
        date: Date
    ) {
        Task { @MainActor in
            guard workoutSession === session else { return }
            if phase == .running && (toState == .paused || toState == .running) {
                pauseChanged?(toState == .paused, date)
            } else if toState == .stopped {
                finishBuilder(at: date)
            } else if toState == .ended, phase != .finishing {
                useLocalRecording("训练会话已结束")
            }
        }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in
            guard workoutSession === session else { return }
            if phase == .finishing {
                if finalizingBuilder {
                    healthWarning = error.localizedDescription
                } else {
                    finishWithSummary(warning: error.localizedDescription, allowBuilderRead: false)
                }
            } else {
                useLocalRecording(error.localizedDescription)
            }
        }
    }
}

extension ClimbWorkoutManager: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        Task { @MainActor in
            guard workoutBuilder === builder else { return }
            readStatistics(from: workoutBuilder, collectedTypes: collectedTypes)
        }
    }
}

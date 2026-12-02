import CoreLocation
import SwiftUI

@MainActor
struct ContentView: View {
    @ObservedObject var workout: ClimbWorkoutManager
    @ObservedObject var store: WatchSessionStore
    @ObservedObject var location: WatchLocationMatcher
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedBand: GradeBand?
    @State private var sheet: GymSheet?
    @State private var waitingForStartLocation = false

    private enum GymSheet: String, Identifiable {
        case picker, add
        var id: Self { self }
    }

    private var match: (gym: GymRecord, distance: Double?)? {
        if let gym = store.manualGym { return (gym, nil) }
        if let match = location.currentMatch {
            return (match.gym, match.distance)
        }
        return nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if let draft = store.draft {
                    activeWorkout(draft)
                } else {
                    prepare
                }
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle("ClimbProbe")
        .onAppear {
            locateIfPreparing()
            store.retryPendingUploads()
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                store.retryPendingUploads()
                locateIfPreparing()
            }
        }
        .onChange(of: store.draft?.id) { id in
            if id == nil { locateIfPreparing() }
        }
        .onChange(of: location.authorization) { _ in locateIfPreparing() }
        .onChange(of: location.state) { state in
            if waitingForStartLocation {
                guard state != .locating else { return }
                waitingForStartLocation = false
                if let match { start(at: match.gym) }
            } else if state == .idle, scenePhase == .active {
                // Expiration returns a match to idle. Request failures have their own terminal states.
                locateIfPreparing()
            }
        }
        .onChange(of: store.gyms) { location.updateGyms($0) }
        .sheet(item: $sheet) { item in
            switch item {
            case .picker:
                WatchGymPicker(gyms: store.workoutGyms) { store.selectGymForNextWorkout($0) }
            case .add:
                WatchAddGymSheet(location: location) { name, template, coordinate in
                    let gym = try store.addNewGym(
                        name: name, template: template, latitude: coordinate?.latitude, longitude: coordinate?.longitude
                    )
                    store.selectGymForNextWorkout(gym)
                }
            }
        }
    }

    private var prepare: some View {
        Group {
            if let match {
                Text(match.gym.name).font(.headline)
                if let distance = match.distance {
                    Text("\(Int(distance.rounded())) m")
                        .font(.caption2.monospacedDigit())
                        .padding(4)
                        .background(Color.gray.opacity(0.25), in: Capsule())
                }
                WatchBandStrip(bands: match.gym.sortedGradeBands)
                Button("换馆") { sheet = .picker }
                startButton
            } else if location.state == .locating || (location.state == .idle && location.isAuthorized) {
                if location.state == .locating { ProgressView("正在定位岩馆") }
                startButton
            } else {
                Text("未匹配到附近岩馆").font(.headline)
                Button("1. 手动选馆") { sheet = .picker }
                Button("2. 添加新馆") {
                    if location.lastCoordinate == nil { locateIfPreparing() }
                    sheet = .add
                }
            }

            if let accuracy = location.accuracyText {
                Text(accuracy).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
            }
            Divider()
            if location.authorization == .notDetermined {
                Button("允许定位") { location.requestPermission() }
            } else if !location.isAuthorized {
                Text("定位权限不可用").font(.caption2)
            } else if case let .error(message) = location.state {
                Text("定位失败：\(message)").font(.caption2)
            }
            if location.isAuthorized {
                Button("重新定位") {
                    waitingForStartLocation = false
                    store.selectGymForNextWorkout(nil)
                    locateIfPreparing()
                }
                .font(.caption2)
                .disabled(location.state == .locating)
            }
            Text("待同步 \(store.pendingCount) 项").font(.caption)
            Button("重传待同步") { store.retryPendingUploads() }
                .disabled(store.pendingCount == 0)
            Button("请求 HealthKit 授权") { workout.requestAuthorization() }
            statusLine
        }
    }

    private var startButton: some View {
        Button("开始攀岩") { startClimbing() }
            .tint(.green)
            .disabled(waitingForStartLocation || workout.phase != .idle)
    }

    private func activeWorkout(_ draft: ActiveClimbDraft) -> some View {
        let bands = draft.gym.sortedGradeBands
        let band = selectedBand ?? bands.first
        let recording = draft.endedAt == nil && workout.isWorkoutRunning
        return Group {
            Text(draft.gym.name).font(.headline)
            if let summary = draft.summary {
                Text("\(summary.durationSec) 秒").font(.title3.monospacedDigit())
            } else if let endedAt = draft.endedAt {
                Text("\(Int(endedAt.timeIntervalSince(draft.startedAt).rounded())) 秒")
                    .font(.title3.monospacedDigit())
            } else {
                Text(workout.workoutStartDate ?? draft.startedAt, style: .timer).font(.title3.monospacedDigit())
            }
            Text("实时心率 \(workout.liveHeartRate.map { "\(Int($0.rounded())) BPM" } ?? "—")")
                .font(.caption)
            WatchBandStrip(bands: bands, selected: band) { selectedBand = $0 }
            if let band {
                Button("记一条完攀 Flash") { store.recordQuickAttempt(band: band, result: .sent) }
                    .disabled(!recording)
                Button("记一条未完攀") { store.recordQuickAttempt(band: band, result: .unfinished) }
                    .disabled(!recording)
            }
            Text("已记录 \(draft.attemptCount) 条").font(.caption)
            Button("撤销上一条") { store.undoLastAttempt() }
                .disabled(!recording || draft.attemptCount == 0)
            Button("结束并同步") { finish(draft) }
                .tint(.red)
                .disabled(workout.phase == .starting || workout.phase == .finishing)
            statusLine
        }
    }

    private var statusLine: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(workout.status)
            Text(store.status)
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }

    private func start(at gym: GymRecord) {
        guard workout.phase == .idle else { return }
        let date = Date()
        guard store.startDraft(gym: gym, at: date) else { return }
        selectedBand = nil
        workout.startWorkout(at: date)
    }

    private func startClimbing() {
        guard store.draft == nil, workout.phase == .idle, !waitingForStartLocation else { return }
        if let gym = store.manualGym {
            start(at: gym)
        } else if location.isCurrentFixUsable, let match = location.currentMatch {
            start(at: match.gym)
        } else if location.isAuthorized {
            waitingForStartLocation = true
            location.locateOnce(gyms: store.workoutGyms, timeoutSeconds: 3)
        }
    }

    private func finish(_ draft: ActiveClimbDraft) {
        guard workout.phase == .running || workout.phase == .idle else { return }
        if let summary = draft.summary {
            store.complete(summary)
            return
        }
        guard let endedAt = store.markEnded(at: Date()) else { return }
        workout.finishWorkout(startedAt: draft.startedAt, endedAt: endedAt, save: store.complete)
    }

    private func locateIfPreparing() {
        guard store.draft == nil, workout.phase == .idle,
              !store.hasManualGymSelectionForNextWorkout, location.isAuthorized else { return }
        location.locateOnce(gyms: store.workoutGyms, timeoutSeconds: 3)
    }
}

import CoreLocation
import SwiftUI

@MainActor
struct ContentView: View {
    @ObservedObject var workout: ClimbWorkoutManager
    @ObservedObject var store: WatchSessionStore
    @ObservedObject var location: WatchLocationMatcher
    @Environment(\.scenePhase) private var scenePhase
    @State private var energyHint: String?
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
        GeometryReader { proxy in
            let layout = WatchLayout(size: proxy.size)
            Group {
                if let draft = store.draft, let summary = draft.summary {
                    TrainingReview(layout: layout, summary: summary, effort: draft.effort,
                                   frozen: draft.finalized == true, healthHint: healthHint(for: draft),
                                   confirm: store.confirmEffort, close: store.closeSummary)
                        .id(draft.id)
                        .task(id: draft.id) {
                            energyHint = nil
                            guard summary.workoutID != nil, summary.totalKcal == nil, summary.activeKcal != nil else { return }
                            do {
                                for attempt in 0...1 {
                                    if attempt > 0 { try await Task.sleep(for: .seconds(3)) }
                                    let basal = try await workout.restingEnergy(for: summary)
                                    guard !Task.isCancelled else { return }
                                    if let basal, basal > 0 {
                                        store.includeRestingEnergy(basal, for: draft.id)
                                        return
                                    }
                                }
                                energyHint = "未取得静息能量，请检查健康读取权限"
                            } catch {
                                if !Task.isCancelled { energyHint = "静息能量读取失败（\((error as NSError).code)）" }
                            }
                        }
                } else if let draft = store.draft {
                    ClimbRecordingView(draft: draft, workout: workout, store: store, layout: layout) {
                        finish(draft)
                    }
                    .id(draft.id)
                } else {
                    prepare(layout)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .background(Color.black)
            .foregroundStyle(Color.chalk)
            .buttonStyle(PressFeedback())
        }
        .ignoresSafeArea()
        .alert("未能保存", isPresented: Binding(
            get: { store.recordingError != nil },
            set: { if !$0 { store.recordingError = nil } }
        )) {
            Button("知道了") { store.recordingError = nil }
        } message: {
            Text(store.recordingError ?? "")
        }
        .onAppear {
            locateIfPreparing()
            workout.checkAccess()
            store.retryPendingUploads()
            store.retryEfforts(using: workout)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                workout.checkAccess()
                store.reconcileRest()
                store.retryPendingUploads()
                store.retryEfforts(using: workout)
                locateIfPreparing()
            }
        }
        .onChange(of: store.draft?.id) { _, id in
            if id == nil {
                feedback(.success)
                store.retryEfforts(using: workout)
                locateIfPreparing()
            }
        }
        .onChange(of: location.authorization) { locateIfPreparing() }
        .onChange(of: location.state) { _, state in
            if waitingForStartLocation {
                guard state != .locating else { return }
                waitingForStartLocation = false
                if let match { start(at: match.gym) }
            } else if state == .idle, scenePhase == .active {
                // Expiration returns a match to idle. Request failures have their own terminal states.
                locateIfPreparing()
            }
        }
        .onChange(of: store.gyms) { _, gyms in location.updateGyms(gyms) }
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

    private func healthHint(for draft: ActiveClimbDraft) -> String? {
        if let warning = draft.summary?.warning, draft.summary?.workoutID == nil {
            return "训练已存手表。健康提示：\(warning)"
        }
        if draft.summary?.workoutID == nil {
            return draft.expectsWorkout == true ? "训练已存手表，健康训练待核对" : "训练仅保存在本地，仍可同步"
        }
        guard draft.effort?.score != nil else { return energyHint }
        if !workout.supportsEffort { return "健康耗能需 watchOS 11 或更高版本" }
        return workout.canWriteEffort ? energyHint : "耗能已存手表，关联训练需健康授权"
    }

    private func authorize() {
        workout.requestAuthorization { store.retryEfforts(using: workout) }
    }

    private func prepare(_ l: WatchLayout) -> some View {
        let locating = location.state == .locating || (location.state == .idle && location.isAuthorized)
        let accuracy = location.accuracyText?.replacingOccurrences(of: " ", with: "")
        let authorized = workout.canWriteWorkout
        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                WatchPreparation(
                    l: l, match: match, locating: locating, accuracy: accuracy, locationHint: locationHint,
                    needsPermission: location.authorization == .notDetermined, canRelocate: location.isAuthorized,
                    authorized: authorized, needsHealthUpdate: workout.needsHealthUpdate,
                    waitingForStartLocation: waitingForStartLocation, busy: workout.phase != .idle,
                    sessionCount: store.pendingSessions.count, pendingCount: store.pendingCount,
                    start: startClimbing, allowLocation: location.requestPermission, authorize: authorize,
                    pick: {
                        waitingForStartLocation = false
                        sheet = .picker
                    }, add: {
                        waitingForStartLocation = false
                        if location.lastCoordinate == nil { locateIfPreparing() }
                        sheet = .add
                    }, relocate: relocate, retry: {
                        store.retryPendingUploads()
                        store.retryEfforts(using: workout)
                        feedback()
                    }
                )
                VStack(alignment: .leading, spacing: 8) {
                    if match != nil && location.isAuthorized {
                        Button("重新定位") { relocate() }.foregroundStyle(Color.frost)
                    }
                    if location.authorization == .notDetermined {
                        Button("允许定位") { location.requestPermission() }.foregroundStyle(Color.frost)
                    }
                    if authorized && !workout.needsHealthUpdate {
                        Button("检查健康授权", action: authorize).foregroundStyle(Color.frost)
                    }
                    Text(workout.accessDescription)
                    if !workout.status.isEmpty { Text(workout.status) }
                    if let status = store.effortStatus {
                        Text(status)
                        if store.hasPendingEffort {
                            Button("重试耗能关联") { store.retryEfforts(using: workout) }
                                .foregroundStyle(Color.frost).disabled(store.processingEffort)
                        }
                    }
                    Text(store.status)
                }
                .foregroundStyle(Color.mist).padding(.top, l.y(14)).padding(.bottom, 16)
                .padding(.horizontal, l.x(10))
            }
            .font(l.font(10.5)).foregroundStyle(Color.mist)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var locationHint: String {
        if !location.isAuthorized { return "可手动选择或添加岩馆" }
        switch location.state {
        case .locating, .idle: return "可手动选择岩馆"
        case .error(let message): return "定位失败：\(message)"
        default: return "附近未命中预置围栏"
        }
    }

    private func relocate() {
        waitingForStartLocation = false
        store.selectGymForNextWorkout(nil)
        locateIfPreparing()
    }

    private func start(at gym: GymRecord) {
        guard workout.phase == .idle else { return }
        let date = Date()
        guard store.startDraft(gym: gym, at: date), let id = store.draft?.id else { return }
        feedback()
        workout.startWorkout(at: date, sessionID: id)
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
        guard let endedAt = store.markEnded(at: Date(), expectsWorkout: workout.hasHealthSession && workout.supportsEffort) else { return }
        if draft.endedAt == nil { feedback(.stop) }
        workout.finishWorkout(startedAt: draft.startedAt, endedAt: endedAt, save: store.complete)
    }

    private func locateIfPreparing() {
        guard store.draft == nil, workout.phase == .idle,
              !store.hasManualGymSelectionForNextWorkout, location.isAuthorized else { return }
        location.locateOnce(gyms: store.workoutGyms, timeoutSeconds: 3)
    }
}

import CoreLocation
import SwiftUI

@MainActor
struct ContentView: View {
    @ObservedObject var workout: ClimbWorkoutManager
    @ObservedObject var store: WatchSessionStore
    @ObservedObject var location: WatchLocationMatcher
    @Environment(\.scenePhase) private var scenePhase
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
                if let draft = store.draft {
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
            store.retryPendingUploads()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.retryPendingUploads()
                locateIfPreparing()
            }
        }
        .onChange(of: store.draft?.id) { _, id in
            if id == nil { locateIfPreparing() }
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

    private func prepare(_ l: WatchLayout) -> some View {
        let locating = location.state == .locating || (location.state == .idle && location.isAuthorized)
        let accuracy = location.accuracyText?.replacingOccurrences(of: " ", with: "")
        let authorized = workout.canWriteWorkout
        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: l.x(4)) {
                    Circle().frame(width: l.x(6), height: l.x(6))
                    if let match {
                        Text(match.distance.map { "\(Int($0.rounded()))m" } ?? "手动")
                    } else {
                        Text(locating ? "定位中" : accuracy ?? "定位")
                    }
                }
                .font(l.font(11, .semibold, rounded: true))
                .foregroundStyle(match == nil ? Color.ember : .go)
                .frame(maxWidth: l.x(86), alignment: .leading)
                .frame(height: l.y(32))
                .padding(.leading, l.x(3))

                if let match {
                    Text(match.gym.name)
                        .font(l.font(23, .bold)).foregroundStyle(Color.chalk).lineLimit(1).minimumScaleFactor(0.5)
                        .frame(height: l.y(30))
                    WatchBandStrip(bands: match.gym.sortedGradeBands)
                        .frame(height: l.y(19))
                    HStack(spacing: 3) {
                        Text(accuracy.map { "GPS \($0) ·" } ?? "")
                        if authorized {
                            Text("HealthKit 就绪")
                        } else {
                            Button("开启 HealthKit") { workout.requestAuthorization() }
                                .foregroundStyle(Color.ember)
                        }
                    }
                    .frame(height: l.y(18))
                    pendingRow(l)
                } else {
                    Text(locating ? "正在定位岩馆" : "未匹配岩馆")
                        .font(l.font(16, .bold)).foregroundStyle(Color.ember)
                    Text(locationHint)
                        .foregroundStyle(Color.mist).lineLimit(1).minimumScaleFactor(0.72)
                        .frame(height: l.y(17))
                    pendingRow(l)
                    Divider()
                    HStack {
                        Text(authorized ? "HealthKit 就绪" : "HealthKit 未授权")
                        Spacer()
                        if !authorized { Button("开启") { workout.requestAuthorization() }.foregroundStyle(Color.ember) }
                    }
                    .foregroundStyle(authorized ? Color.mist : Color(vloadHex: "#FFABA5"))
                    .frame(height: l.y(24))
                }

                Button {
                    if match != nil || locating { startClimbing() }
                    else if location.authorization == .notDetermined { location.requestPermission() }
                    else { sheet = .picker }
                } label: {
                    Text(match != nil || locating ? (waitingForStartLocation ? "正在定位…" : "开始训练") :
                            (location.authorization == .notDetermined ? "允许定位" : "选择岩馆"))
                        .font(l.font(13, .bold)).frame(maxWidth: .infinity).frame(height: l.y(38))
                        .foregroundStyle(Color.black)
                        .background(match == nil ? Color.chalk : Color.go, in: Capsule())
                }
                .disabled(waitingForStartLocation || workout.phase != .idle)
                .padding(.top, l.y(6))

                HStack(spacing: l.x(7)) {
                    if match != nil || location.authorization == .notDetermined || locating {
                        Button("切馆") { sheet = .picker }
                    } else {
                        Button("重新定位") { relocate() }.disabled(!location.isAuthorized)
                    }
                    Text("·")
                    Button("+ 新馆") {
                        if location.lastCoordinate == nil { locateIfPreparing() }
                        sheet = .add
                    }
                }
                .frame(maxWidth: .infinity).frame(height: l.y(28))
                .font(l.font(11)).foregroundStyle(Color.mist)

                VStack(alignment: .leading, spacing: 8) {
                    if match != nil && location.isAuthorized {
                        Button("重新定位") { relocate() }.foregroundStyle(Color.frost)
                    }
                    if location.authorization == .notDetermined {
                        Button("允许定位") { location.requestPermission() }.foregroundStyle(Color.frost)
                    }
                    Text(workout.status)
                    Text(store.status)
                }
                .foregroundStyle(Color.mist).padding(.top, l.y(18)).padding(.bottom, 16)
            }
            .font(l.font(10.5)).foregroundStyle(Color.mist)
            .padding(.horizontal, l.x(10))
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

    private func pendingRow(_ l: WatchLayout) -> some View {
        HStack {
            Text("待同步 \(store.pendingSessions.count) 场")
            Spacer()
            if store.pendingCount > 0 {
                Button("重传") { store.retryPendingUploads() }.foregroundStyle(Color.frost)
            }
        }
        .frame(height: l.y(21))
    }

    private func relocate() {
        waitingForStartLocation = false
        store.selectGymForNextWorkout(nil)
        locateIfPreparing()
    }

    private func start(at gym: GymRecord) {
        guard workout.phase == .idle else { return }
        let date = Date()
        guard store.startDraft(gym: gym, at: date) else { return }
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

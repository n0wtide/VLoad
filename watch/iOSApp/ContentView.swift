import CoreLocation
import HealthKit
import SwiftUI

@MainActor
struct ContentView: View {
    @ObservedObject var sync: iOSSyncCoordinator
    @ObservedObject var location: iOSLocationHelper
    @Environment(\.scenePhase) private var scenePhase
    @State private var manualGymID: String?
    @State private var sheet: GymSheet?
    @State private var healthMessage: String?
    private let healthStore = HKHealthStore()

    private enum GymSheet: String, Identifiable {
        case picker, add
        var id: Self { self }
    }

    private var match: (gym: GymRecord, distance: Double?)? {
        if let manualGymID, let gym = sync.gyms.first(where: { $0.id == manualGymID && $0.isWorkoutGym }) {
            return (gym, nil)
        }
        if let match = location.currentMatch {
            return (match.gym, match.distance)
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            List {
                gymSection
                serverSection
                queueSection
                permissionsSection
            }
            .navigationTitle("ClimbProbe")
        }
        .onAppear {
            sync.setForeground(scenePhase == .active)
            locateIfAuthorized()
        }
        .onChange(of: scenePhase) { phase in
            sync.setForeground(phase == .active)
            if phase == .active, manualGymID == nil { locateIfAuthorized() }
        }
        .onChange(of: location.authorization) { _ in locateIfAuthorized() }
        .onChange(of: sync.gyms) { location.updateGyms($0) }
        .sheet(item: $sheet) { item in
            switch item {
            case .picker:
                NavigationStack {
                    List(sync.gyms.filter(\.isWorkoutGym)) { gym in
                        Button(gym.name) {
                            manualGymID = gym.id
                            sheet = nil
                        }
                    }
                    .navigationTitle("手动选馆")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("取消") { sheet = nil }
                        }
                    }
                }
            case .add:
                AddGymSheet(location: location) { name, template, coordinate in
                    let gym = try sync.addNewGym(
                        name: name, template: template, latitude: coordinate?.latitude, longitude: coordinate?.longitude
                    )
                    manualGymID = gym.id
                }
            }
        }
    }

    private var gymSection: some View {
        Section("当前岩馆识别") {
            if let match {
                VStack(alignment: .leading, spacing: 6) {
                    Text(match.gym.name).font(.headline)
                    if let distance = match.distance {
                        Text("距岩馆约 \(Int(distance.rounded())) m").font(.footnote.monospacedDigit())
                    }
                    GymBandPreview(bands: match.gym.sortedGradeBands)
                }
                Button("换馆") { sheet = .picker }
                Button("重新定位") {
                    manualGymID = nil
                    locateIfAuthorized()
                }
                .disabled(!location.isAuthorized)
            } else if location.state == .locating {
                ProgressView("正在定位岩馆")
            } else {
                Text("未匹配到附近岩馆")
                Button("1. 手动选馆") { sheet = .picker }
                Button("2. 添加新馆") {
                    if location.lastCoordinate == nil { locateIfAuthorized() }
                    sheet = .add
                }
            }
            if let accuracy = location.accuracyText {
                Text(accuracy).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
            }
            NavigationLink("全部岩馆（\(sync.gyms.filter(\.isWorkoutGym).count)家）") {
                GymDirectoryView(sync: sync, location: location)
            }
        }
    }

    private var serverSection: some View {
        Section("Windows 本机服务") {
            TextField("http://192.168.x.x:8787", text: $sync.serverAddress)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("测试连接") { Task { await sync.testConnection() } }
                .disabled(sync.isSyncing)
            Button("拉取岩馆并推给手表") { Task { await sync.pullGymsFromServer() } }
                .disabled(sync.isSyncing)
            Text(sync.serverStatus)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var queueSection: some View {
        Section("离线同步队列") {
            Button("立即同步待传") { Task { await sync.syncAllPending() } }
                .disabled(sync.isSyncing)
            if sync.sessions.isEmpty { Text("暂无场次").foregroundStyle(.secondary) }
            ForEach(sync.sessions) { entry in sessionRow(entry) }
        }
    }

    private func sessionRow(_ entry: PhoneSessionEntry) -> some View {
        let session = entry.payload.session
        let gymName = sync.gyms.first(where: { $0.id == session.gymId })?.name ?? session.gymId
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(gymName).font(.headline)
                Spacer()
                Text(entry.status.label)
                    .font(.caption.bold())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(badgeColor(entry.status).opacity(0.17), in: Capsule())
                    .foregroundStyle(badgeColor(entry.status))
            }
            Text("时长 \(metric(session.durationSec)) 秒 · \(entry.attemptCount) 条记录")
            Text("心率（均值 / 最高） \(metric(session.avgHr)) / \(metric(session.maxHr)) BPM")
            if let error = entry.error { Text(error).foregroundStyle(.red) }
            Button(entry.status == .synced ? "重推幂等验证" : "重试") {
                Task { await sync.resyncSession(id: entry.id) }
            }
            .buttonStyle(.borderless)
            .disabled(sync.isSyncing)
        }
        .font(.footnote)
        .padding(.vertical, 3)
    }

    private var permissionsSection: some View {
        Section("手表与权限状态") {
            LabeledContent("手表配对", value: sync.watchPaired ? "已配对" : "未配对")
            LabeledContent("手表 App", value: sync.watchInstalled ? "已安装" : "未安装")
            LabeledContent("实时连接", value: sync.watchReachable ? "可达" : "不可达")
            Text(sync.watchStatus).font(.footnote).foregroundStyle(.secondary)
            LabeledContent("HealthKit 训练写入", value: healthMessage ?? healthAuthorization)
            Button("请求 HealthKit 授权") { requestHealthAccess() }
            LabeledContent("定位权限", value: locationAuthorization)
            if case let .error(message) = location.state {
                Text("定位失败：\(message)").font(.footnote).foregroundStyle(.secondary)
            }
            if location.authorization == .notDetermined {
                Button("允许定位") { location.requestPermission() }
            }
        }
    }

    private func badgeColor(_ status: PhoneSessionEntry.Status) -> Color {
        switch status {
        case .queued: return .orange
        case .synced: return .green
        case .failed: return .red
        }
    }

    private func metric(_ value: Int?) -> String { value.map { String($0) } ?? "—" }
    private func metric(_ value: Double?) -> String { value.map { String(Int($0.rounded())) } ?? "—" }

    private var locationAuthorization: String {
        switch location.authorization {
        case .authorizedAlways, .authorizedWhenInUse: return "已授权"
        case .notDetermined: return "尚未请求"
        case .restricted: return "受限"
        case .denied: return "已拒绝"
        @unknown default: return "未知"
        }
    }

    private var healthAuthorization: String {
        guard HKHealthStore.isHealthDataAvailable() else { return "不支持" }
        switch healthStore.authorizationStatus(for: HKObjectType.workoutType()) {
        case .sharingAuthorized: return "已授权"
        case .sharingDenied: return "已拒绝"
        case .notDetermined: return "尚未请求"
        @unknown default: return "未知"
        }
    }

    private func locateIfAuthorized() {
        if location.isAuthorized { location.locateOnce(gyms: sync.gyms) }
    }

    private func requestHealthAccess() {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let workout = HKObjectType.workoutType()
        healthStore.requestAuthorization(
            toShare: [workout], read: [workout, HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned)]
        ) { _, error in
            Task { @MainActor in
                healthMessage = error?.localizedDescription ?? healthAuthorization
            }
        }
    }
}

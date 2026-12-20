import CoreLocation
import HealthKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct ContentView: View {
    @ObservedObject var sync: iOSSyncCoordinator
    @ObservedObject var location: iOSLocationHelper
    @Environment(\.scenePhase) private var scenePhase
    @State private var manualGymID: String?
    @State private var sheet: GymSheet?
    @State private var healthMessage: String?
    @State private var exportedFile: LibraryFileDocument?
    @State private var exporting = false
    @State private var importing = false
    @State private var importPreview: ImportPreview?
    @State private var importData: Data?
    @State private var confirmImport = false
    @State private var fileStatus: String?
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
                fileSection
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
        .fileExporter(isPresented: $exporting, document: exportedFile, contentType: .json, defaultFilename: "VLoad-Backup") { result in
            Task {
                do {
                    let url = try result.get()
                    try await sync.environment.backup.transfer.verifyExport(LibraryFileDocument.read(from: url))
                    fileStatus = "已重新读取并验证导出文件"
                } catch { fileStatus = error.localizedDescription }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            Task {
                do {
                    let data = try LibraryFileDocument.read(from: result.get())
                    importPreview = try await sync.environment.backup.transfer.inspectImport(data)
                    importData = data
                    confirmImport = true
                } catch { fileStatus = error.localizedDescription }
            }
        }
        .confirmationDialog("恢复训练库", isPresented: $confirmImport, titleVisibility: .visible) {
            Button("合并") { restore(.merge) }
            Button("完整替换", role: .destructive) { restore(.replace) }
            Button("取消", role: .cancel) { importData = nil; importPreview = nil }
        } message: {
            if let preview = importPreview {
                Text("文件 \(preview.counts.sessions) 场训练、\(preview.counts.gyms) 家馆。合并新增 \(preview.addedSessions) 场、更新 \(preview.updatedSessions) 场、待核对 \(preview.conflictIDs.count) 项。完整替换影响当前 \(preview.currentCounts.sessions) 场训练。")
            }
        }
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
                    let gym = try await sync.addNewGym(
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
        let backup = sync.environment.backup
        return Section("Windows 副本备份") {
            Picker("备份模式", selection: Binding(get: { backup.mode }, set: { backup.mode = $0 })) {
                Text("关闭").tag(WindowsBackupMode.disabled)
                Text("手动").tag(WindowsBackupMode.manual)
                Text("自动").tag(WindowsBackupMode.automatic)
            }
            if backup.mode != .disabled {
                TextField("http://192.168.x.x:8787", text: Binding(get: { backup.address }, set: { backup.address = $0 }))
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("测试连接") { Task { await backup.checkConnection() } }
                Button("处理备份队列") { Task { await backup.runBackup() } }.disabled(backup.busy)
                Text(backup.status).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private var queueSection: some View {
        let library = sync.environment.library
        return Section("本机训练") {
            Picker("岩馆", selection: Binding(get: { library.query.gymID }, set: { id in
                library.query.gymID = id
                Task { await library.refresh() }
            })) {
                Text("全部").tag(nil as String?)
                ForEach(sync.gyms.filter(\.isWorkoutGym)) { gym in Text(gym.name).tag(Optional(gym.id)) }
            }
            Toggle("待填 sRPE", isOn: Binding(get: { library.query.missingSRPEOnly }, set: { value in
                library.query.missingSRPEOnly = value
                Task { await library.refresh() }
            }))
            Toggle("无备注", isOn: Binding(get: { library.query.missingNotesOnly }, set: { value in
                library.query.missingNotesOnly = value
                Task { await library.refresh() }
            }))
            if let error = sync.error { Text(error).foregroundStyle(.red) }
            if !sync.migrationIssues.isEmpty {
                DisclosureGroup("旧数据迁移有 \(sync.migrationIssues.count) 项待核对") {
                    ForEach(sync.migrationIssues, id: \.self) { Text($0).font(.footnote) }
                }
            }
            if library.items.isEmpty { Text("暂无场次").foregroundStyle(.secondary) }
            ForEach(library.items) { entry in
                NavigationLink {
                    PhoneSessionCheckView(environment: sync.environment, id: entry.id)
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(entry.gymName).font(.headline)
                        Text(entry.startedAt.formatted(date: .abbreviated, time: .shortened))
                        Text("\(entry.overview.sentCount)/\(entry.overview.distinctProblemCount) 完攀 · \(entry.overview.flashCount) Flash · \(tryLabel(entry.overview.totalTries))")
                        Text(backupLabel(entry.backup)).foregroundStyle(.secondary)
                    }.font(.footnote)
                }
            }
            if library.nextCursor != nil { Button("更多场次") { Task { await library.loadMore() } } }
            NavigationLink("待续线路") { PhoneRelayCheckView(model: sync.environment.relay) }
        }
    }

    private var fileSection: some View {
        Section("整库备份与恢复") {
            Button("导出 JSON") {
                Task {
                    do {
                        let archive = try await sync.environment.backup.transfer.exportLibrary()
                        exportedFile = try LibraryFileDocument(archive: archive)
                        exporting = true
                    } catch { fileStatus = error.localizedDescription }
                }
            }
            Button("从 JSON 恢复") { importing = true }
            Text("备份包含训练和健康摘要，请保存在可信的外部位置。").font(.footnote)
            if let fileStatus { Text(fileStatus).font(.footnote) }
        }
    }

    private func restore(_ mode: ImportMode) {
        guard let data = importData, let preview = importPreview else { return }
        importData = nil
        importPreview = nil
        Task {
            do {
                let report = try await sync.environment.backup.transfer.restore(data, mode: mode, expectedStoreRevision: preview.storeRevision)
                fileStatus = "恢复完成，现有 \(report.counts.sessions) 场训练，\(report.conflictIDs.count) 项待核对"
            } catch { fileStatus = error.localizedDescription }
        }
    }

    private func backupLabel(_ state: BackupState) -> String {
        switch state {
        case .disabled: return "已保存在本机"
        case .pending: return "待备份"
        case .uploading: return "正在备份"
        case .confirmed: return "已备份至 Windows"
        case .failed(let message), .conflict(let message): return message
        case .unsupported: return "服务器暂不支持备份"
        }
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

private func tryLabel(_ tries: TryTotal) -> String {
    if tries.unknownRecords > 0 { return "已知 \(tries.knownCount) 把 · \(tries.unknownRecords) 条未计数" }
    return tries.lowerBoundRecords > 0 ? "≥\(tries.knownCount) 把" : "\(tries.knownCount) 把"
}

@MainActor
private struct PhoneSessionCheckView: View {
    let environment: AppEnvironment
    let id: String
    @StateObject private var detail: SessionDetailViewModel
    @State private var showUndone = false
    @State private var editError: String?

    init(environment: AppEnvironment, id: String) {
        self.environment = environment
        self.id = id
        _detail = StateObject(wrappedValue: SessionDetailViewModel(store: environment.store, provider: environment.heartRate))
    }

    var body: some View {
        List {
            switch detail.state {
            case .loading:
                ProgressView()
            case .failed(let message):
                Text(message)
            case .loaded(let document, let analysis):
                Section(document.gymSnapshot.name) {
                    Text("\(analysis.overview.sentCount)/\(analysis.overview.distinctProblemCount) 完攀 · \(tryLabel(analysis.overview.totalTries))")
                    Text("sRPE \(analysis.overview.srpe.map(String.init) ?? "未填")")
                    Text("平均 / 最高心率 \(analysis.overview.avgHr.map { $0.formatted() } ?? "—") / \(analysis.overview.maxHr.map { $0.formatted() } ?? "—")")
                    Text("热身 \(analysis.overview.warmupSec.map { "\($0) 秒" } ?? "未记录")")
                    Button("读取本场心率样本") { Task { await detail.loadHeartRate() } }
                    Text(heartSummary).font(.footnote)
                    NavigationLink("编辑场次") {
                        PostClimbCheckForm(document: document, environment: environment)
                    }
                }
                Section("记录") {
                    Toggle("显示已撤回", isOn: $showUndone)
                    if let editError { Text(editError).foregroundStyle(.red) }
                    ForEach(analysis.timeline.filter { showUndone || !$0.isUndone }) { event in
                        NavigationLink {
                            AttemptCheckForm(document: document, event: event, editor: environment.store)
                        } label: {
                            Text("\(event.timestamp.formatted(date: .omitted, time: .shortened)) · \(event.band?.label ?? "未知色标") · \(tryLabel(event.attempts))")
                        }
                        .swipeActions {
                            Button(event.isUndone ? "恢复" : "撤回") {
                                Task {
                                    do {
                                        _ = try await environment.store.setUndone(sessionID: id, attemptID: event.id,
                                                                                  undone: !event.isUndone, expectedRevision: document.localRevision)
                                        editError = nil
                                    } catch { editError = error.localizedDescription }
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("场次复盘")
        .task {
            let changes = await environment.store.changes()
            await detail.refresh(id: id)
            for await change in changes {
                switch change {
                case .session, .library, .relay: await detail.refresh(id: id)
                case .gym, .backup: break
                }
            }
        }
    }

    private var heartSummary: String {
        switch detail.heartRate {
        case .notRequested: return ""
        case .loading: return "正在读取心率"
        case .available(let samples): return "已读取 \(samples.count) 个心率样本"
        case .noSamples: return "本场暂无可读取的逐点心率"
        case .unavailable: return "此设备不支持心率样本读取"
        case .failed(let message): return message
        }
    }
}

@MainActor
private struct PostClimbCheckForm: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: PostClimbViewModel
    let gyms: [GymRecord]
    @State private var target: String?
    @State private var mapping: [String: String] = [:]
    @State private var error: String?

    init(document: SessionDocument, environment: AppEnvironment) {
        _model = StateObject(wrappedValue: PostClimbViewModel(document: document, editor: environment.store))
        gyms = environment.gyms.gyms.filter(\.isWorkoutGym)
    }

    var body: some View {
        Form {
            Picker("sRPE", selection: $model.srpe) {
                Text("未填").tag(nil as Int?)
                ForEach(1...10, id: \.self) { Text(String($0)).tag(Optional($0)) }
            }
            TextField("备注", text: $model.notes)
            Picker("改馆", selection: $target) {
                Text(model.document.gymSnapshot.name).tag(nil as String?)
                ForEach(gyms.filter { $0.id != model.document.gymSnapshot.id }) { Text($0.name).tag(Optional($0.id)) }
            }
            if let gym = gyms.first(where: { $0.id == target }) {
                let codes = Set(model.document.payload.problems.map(\.gradeCode)).sorted()
                ForEach(codes, id: \.self) { code in
                    Picker(code, selection: Binding(get: { mapping[code] }, set: { mapping[code] = $0 })) {
                        Text("按原色标匹配").tag(nil as String?)
                        ForEach(gym.sortedGradeBands) { Text($0.label).tag(Optional($0.code)) }
                    }
                }
            }
            if let error { Text(error).foregroundStyle(.red) }
            Button("保存") {
                Task {
                    do {
                        model.gym = target.map { GymReassignment(targetGymID: $0, gradeMapping: mapping) }
                        try await model.save()
                        dismiss()
                    } catch { self.error = error.localizedDescription }
                }
            }
        }
        .onChange(of: target) { _ in mapping = [:] }
        .navigationTitle("编辑场次")
    }
}

@MainActor
private struct AttemptCheckForm: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: AttemptEditorViewModel
    @State private var count = ""
    @State private var sent: Bool
    @State private var grade: String?
    @State private var angle: WallAngle
    @State private var error: String?
    let event: TimelineEvent

    init(document: SessionDocument, event: TimelineEvent, editor: any SessionEditing) {
        _model = StateObject(wrappedValue: AttemptEditorViewModel(document: document, attemptID: event.id, editor: editor))
        _sent = State(initialValue: event.result == .sent)
        _grade = State(initialValue: event.band?.code)
        _angle = State(initialValue: event.angle)
        self.event = event
    }

    var body: some View {
        Form {
            Text("当前 \(tryLabel(event.attempts))")
            TextField("更正本次把数", text: $count).keyboardType(.numberPad)
            Toggle("完攀", isOn: $sent)
            Picker("色带", selection: $grade) {
                Text("未知色标").tag(nil as String?)
                ForEach(model.document.gymSnapshot.sortedGradeBands) { Text($0.label).tag(Optional($0.code)) }
            }
            Picker("仰角", selection: $angle) {
                ForEach(WallAngle.allCases) { Text($0.chineseLabel).tag($0) }
            }
            Text("色带和仰角会更新本场同一条线路的记录。").font(.footnote)
            if let error { Text(error).foregroundStyle(.red) }
            Button("保存") {
                guard count.isEmpty || Int(count) != nil else { error = "请输入整数把数"; return }
                Task {
                    do {
                        let result: AttemptResult = sent ? .sent : .unfinished
                        model.patch = AttemptPatch(gradeCode: grade == event.band?.code ? nil : grade,
                                                   wallAngle: angle == event.angle ? nil : angle,
                                                   attemptCount: Int(count), result: result == event.result ? nil : result)
                        try await model.save()
                        dismiss()
                    } catch { self.error = error.localizedDescription }
                }
            }
        }
        .navigationTitle("纠错")
    }
}

@MainActor
private struct PhoneRelayCheckView: View {
    @ObservedObject var model: RelayViewModel
    @State private var error: String?

    var body: some View {
        List {
            if let error { Text(error).foregroundStyle(.red) }
            Section("待续") {
                ForEach(model.filteredLines) { line in
                    HStack {
                        Text("\(line.problem.gradeLabel) · \(line.priorAttempts) 把")
                        Spacer()
                        Button("归档") { Task { await perform { try await model.archive(line) } } }
                    }
                }
            }
            Section("已归档") {
                ForEach(model.archived) { item in
                    HStack {
                        Text(item.gymID ?? "旧线路")
                        Spacer()
                        Button("恢复") { Task { await perform { try await model.restore(item.id) } } }
                    }
                }
            }
        }
        .navigationTitle("待续线路")
        .task { await perform { try await model.refresh() } }
    }

    private func perform(_ action: () async throws -> Void) async {
        do { try await action(); error = nil }
        catch { self.error = error.localizedDescription }
    }
}

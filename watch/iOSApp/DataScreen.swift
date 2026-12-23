import CoreLocation
import HealthKit
import SwiftUI
import UniformTypeIdentifiers

private struct RestoreFile: Identifiable {
    let id = UUID()
    let name: String
    let data: Data
    let preview: ImportPreview
}

@MainActor
struct DataScreen: View {
    @AppStorage("phone.appearance") private var appearance = PhoneAppearance.system
    @ObservedObject private var plan = PlanSession.shared
    @ObservedObject var sync: iOSSyncCoordinator
    @ObservedObject var location: iOSLocationHelper
    @ObservedObject var backup: BackupSettingsViewModel
    @State private var exported: LibraryFileDocument?
    @State private var exporting = false
    @State private var importing = false
    @State private var restoreFile: RestoreFile?
    @State private var status: String?
    @State private var working = false
    @State private var address = ""
    @State private var healthMessage: String?
    private let healthStore = HKHealthStore()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    Text("我的").font(.largeTitle.bold())
                    Spacer()
                    Menu {
                        Picker("外观", selection: $appearance) {
                            ForEach(PhoneAppearance.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                    } label: {
                        Image(systemName: "circle.lefthalf.filled").font(.title2)
                            .foregroundStyle(Ink.text).frame(width: 44, height: 44)
                    }.accessibilityLabel("外观").accessibilityValue(appearance.rawValue)
                }
                inventory
                SettingGroup {
                    NavigationLink { PlanSettings() } label: {
                        SettingRow(title: "复盘与订阅", icon: "text.bubble.fill",
                                   value: plan.model.isEmpty ? nil : plan.model, emphasized: true)
                    }
                    Divider().padding(.leading, 37)
                    NavigationLink { RecapCategoriesScreen(store: sync.environment.store) } label: {
                        SettingRow(title: "备注类别", icon: "tag.fill", emphasized: true)
                    }
                }
                SettingGroup {
                    NavigationLink { GymDirectoryView(sync: sync, location: location) } label: {
                        SettingRow(title: "岩馆管理", icon: "mappin.and.ellipse")
                    }
                    Divider().padding(.leading, 37)
                    NavigationLink {
                        backupPage
                    } label: {
                        SettingRow(title: "整库备份与恢复", icon: "folder", value: sync.stats?.verifiedAt?.phoneDate("MM/dd"))
                    }
                }
                SettingGroup {
                    NavigationLink { toolPage("Apple Watch") { watch.phoneCard() } } label: {
                        SettingRow(title: "Apple Watch", icon: "applewatch", value: sync.watchPaired ? "已配对" : "未配对")
                    }
                    Divider().padding(.leading, 37)
                    NavigationLink {
                        toolPage("Windows 备份") {
                            VStack(spacing: 16) { windows }.phoneCard()
                            if let status { Text(status).font(.footnote) }
                        }.onAppear { address = backup.address; status = nil }
                    } label: {
                        SettingRow(title: "Windows 备份", icon: "desktopcomputer", value: backup.mode == .disabled ? "已关闭" : "已开启")
                    }
                    Divider().padding(.leading, 37)
                    NavigationLink { toolPage("健康与定位") { permissions } } label: {
                        SettingRow(title: "健康与定位", icon: "heart")
                    }
                }
            }.buttonStyle(.plain).padding(20)
        }
        .phonePage().toolbar(.hidden, for: .navigationBar)
    }

    private func toolPage<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        ScrollView { VStack(spacing: 14) { content() }.padding(16) }
            .phonePage().navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar).toolbar(.hidden, for: .tabBar)
    }

    private var backupPage: some View {
        toolPage("整库备份与恢复") { files }
        .fileExporter(isPresented: $exporting, document: exported, contentType: .json,
                      defaultFilename: "VLoad-Backup-" + Date().phoneDate("yyyyMMdd-HHmmss")) { result in
            guard let expected = exported?.data else { return }
            exported = nil
            perform {
                let url = try result.get()
                let bytes = try await read(url)
                guard bytes == expected else { throw PhoneStoreError.invalid("文件回读与本次导出不一致，请重新导出") }
                try await backup.transfer.verifyExport(bytes)
                try await sync.refreshStats()
                status = "已回读并验证 \(url.lastPathComponent)"
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            perform {
                let url = try result.get()
                let data = try await read(url)
                let preview = try await backup.transfer.inspectImport(data)
                restoreFile = RestoreFile(name: url.lastPathComponent, data: data, preview: preview)
            }
        }
        .sheet(item: $restoreFile) { file in
            RestoreScreen(file: file, service: backup.transfer) { report in
                status = "恢复完成，现有 \(report.counts.sessions) 场训练，\(report.conflictIDs.count) 项待核对。"
                if report.recoveryCopy != nil { status = (status ?? "") + "已在本机保留替换前副本。" }
            }
        }
    }

    private var inventory: some View {
        VStack(spacing: 16) {
            if let stats = sync.stats {
                MetricStrip(entries: [("\(stats.sessions)", "场训练"), ("\(stats.records)", "条有效记录"), ("\(stats.gyms)", "家岩馆")])
                if stats.possibleRelayOverlaps > 0 {
                    Text("有 \(stats.possibleRelayOverlaps) 条线路的旧累计可能与补传明细重复。已保留原数，请导出整库核对。")
                        .font(.footnote).foregroundStyle(Ink.warning)
                }
                if stats.conflicts > 0 {
                    Text("\(stats.conflicts) 项记录待核对，冲突证据随整库文件导出。").font(.footnote).foregroundStyle(Ink.warning)
                }
            } else { ProgressView() }
        }.padding(.vertical, 10)
    }

    private var files: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let date = sync.stats?.verifiedAt {
                HStack {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Ink.accent)
                    Text("上次已验证导出")
                    Spacer()
                    Text(date.phoneDate("M月d日 HH:mm")).monospacedDigit().foregroundStyle(Ink.secondary)
                }.font(.subheadline)
                Text("此后新增 \(sync.stats?.addedSinceExport ?? 0) 场训练").font(.footnote).foregroundStyle(Ink.secondary)
            } else {
                Text("尚无已验证的导出文件").font(.subheadline)
                Text("换机或卸载前，请将备份存到应用外。").font(.footnote).foregroundStyle(Ink.secondary)
            }
            Button("导出全部数据") {
                perform {
                    let archive = try await backup.transfer.exportLibrary()
                    exported = try await Task.detached { try LibraryFileDocument(archive: archive) }.value
                    exporting = true
                }
            }.buttonStyle(PhoneAction())
            Button("从 JSON 文件恢复") { importing = true }.buttonStyle(PhoneAction(primary: false))
            Text("备份含训练和健康摘要，请妥善保管。").font(.caption).foregroundStyle(Ink.muted).frame(maxWidth: .infinity)
            if working { ProgressView() }
            if let status { Text(status).font(.footnote).foregroundStyle(Ink.secondary) }
        }.disabled(working).phoneCard()
    }

    private var watch: some View {
        HStack(spacing: 14) {
            Image(systemName: "applewatch").font(.title2).foregroundStyle(Ink.secondary)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Apple Watch").font(.headline)
                    Spacer()
                    Text(sync.watchPaired ? (sync.watchInstalled ? "已配对 · 已安装" : "未安装") : "未配对")
                        .foregroundStyle(sync.watchInstalled ? Ink.accent : Ink.muted).font(.footnote)
                }
                if let date = sync.stats?.receivedAt {
                    Text("最近一次接收  " + date.phoneDate("MM/dd HH:mm")).font(.footnote.monospacedDigit())
                }
                Text(sync.watchStatus).font(.caption).foregroundStyle(Ink.muted)
            }
        }
    }

    @ViewBuilder private var windows: some View {
        Toggle(isOn: Binding(get: { backup.mode != .disabled }, set: { backup.mode = $0 ? .manual : .disabled })) {
            HStack(spacing: 14) {
                Image(systemName: "desktopcomputer").font(.title3).foregroundStyle(Ink.secondary)
                VStack(alignment: .leading, spacing: 5) {
                    Text("Windows 备份").font(.headline)
                    Text("可选，将训练副本保存到电脑").font(.caption).foregroundStyle(Ink.muted)
                }
            }
        }
        if backup.mode != .disabled {
            TextField("http://192.168.x.x:8787", text: $address).keyboardType(.URL)
                .textInputAutocapitalization(.never).autocorrectionDisabled().textFieldStyle(.roundedBorder)
            Button("保存地址并测试连接") {
                perform {
                    let selected = address.trimmingCharacters(in: .whitespacesAndNewlines)
                    _ = try ServerSyncClient(address: selected)
                    address = selected
                    backup.address = selected
                    await backup.checkConnection()
                }
            }.foregroundStyle(Ink.accent)
            Toggle("前台自动备份", isOn: Binding(get: { backup.mode == .automatic },
                                               set: { backup.mode = $0 ? .automatic : .manual }))
                .disabled(backup.address.isEmpty || address != backup.address)
            Button("立即备份并重试失败项") { Task { await backup.runBackup() } }
                .buttonStyle(PhoneAction(primary: false))
                .disabled(backup.busy || address != backup.address || address.isEmpty)
            Text(backup.status).font(.footnote).foregroundStyle(Ink.secondary)
        }
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button("请求健康授权") {
                guard HKHealthStore.isHealthDataAvailable() else { healthMessage = "设备不支持健康数据"; return }
                let workout = HKObjectType.workoutType()
                healthStore.requestAuthorization(toShare: [workout], read: [workout, HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned)]) { _, error in
                    Task { @MainActor in
                        healthMessage = error?.localizedDescription ?? "已完成授权请求，可在复盘中读取本场心率。"
                    }
                }
            }.foregroundStyle(Ink.accent)
            if let healthMessage { Text(healthMessage).font(.footnote).foregroundStyle(Ink.secondary) }
            Divider()
            if location.authorization == .notDetermined {
                Button("允许定位以识别岩馆") { location.requestPermission() }.foregroundStyle(Ink.accent)
            } else if location.isAuthorized {
                Button("识别附近岩馆") { location.locateOnce(gyms: sync.gyms) }.foregroundStyle(Ink.accent)
                if let match = location.currentMatch { Text(match.gym.displayTitle) }
                if case .notMatched = location.state { Text("未匹配到附近岩馆").font(.footnote) }
                if case .error(let message) = location.state { Text(message).font(.footnote) }
                if location.state == .locating { ProgressView() }
            } else {
                Text("定位不可用，可在系统设置中检查权限。").font(.footnote)
            }
        }.phoneCard()
    }

    private func read(_ url: URL) async throws -> Data {
        try await Task.detached { try LibraryFileDocument.read(from: url) }.value
    }

    private func perform(_ action: @escaping @MainActor () async throws -> Void) {
        status = nil
        working = true
        Task {
            defer { working = false }
            do { try await action() }
            catch { status = error.localizedDescription }
        }
    }
}

private struct RestoreScreen: View {
    @Environment(\.dismiss) private var dismiss
    let file: RestoreFile
    let service: LibraryTransferService
    let finished: (ImportReport) -> Void
    @State private var replace = false
    @State private var confirming = false
    @State private var busy = false
    @State private var issue: String?

    var body: some View {
        let preview = file.preview
        let counts = preview.counts
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 14) {
                        Label(file.name, systemImage: "doc.text.fill").font(Ink.number(14))
                        HStack {
                            Label("文件校验通过", systemImage: "checkmark.circle.fill").foregroundStyle(Ink.accent)
                            Spacer()
                            Text("格式版本 \(counts.recaps == nil ? 1 : LibraryExport.supportedVersion)").foregroundStyle(Ink.muted)
                        }.font(.footnote)
                    }.phoneCard()
                    BlockHeading("备份内容")
                    VStack(spacing: 12) {
                        MetricStrip(entries: [("\(counts.sessions)", "训练场次"), ("\(counts.gyms)", "岩馆"),
                                              ("\(preview.relayCount)", "待续线路"), ("\(counts.archives)", "归档线路")], size: 24)
                        Text("复盘 \(counts.recaps ?? 0) 份 · 消息 \(counts.messages ?? 0) 条 · 观察 \(counts.observations ?? 0) 项 · 类别 \(counts.categories ?? 0) 个")
                            .font(.footnote)
                        if counts.recaps == nil { Text("旧版备份中的训练将标为测试场次。").font(.footnote) }
                    }.phoneCard()
                    BlockHeading("合并预览")
                    VStack(spacing: 13) {
                        LabeledContent("新增训练", value: "\(preview.addedSessions)")
                        Divider()
                        LabeledContent("内容相同", value: "\(preview.identicalSessions)")
                        if preview.updatedSessions > 0 { LabeledContent("同源更新", value: "\(preview.updatedSessions)") }
                        Divider()
                        LabeledContent("需要核对", value: "\(preview.conflictIDs.count)")
                        if !preview.conflictIDs.isEmpty {
                            Text("合并时保留本地版本，并另存冲突内容。").font(.footnote).foregroundStyle(Ink.secondary)
                        }
                    }.monospacedDigit().phoneCard()
                    BlockHeading("恢复方式")
                    option(false, "合并到当前训练库", "保留本机数据")
                    option(true, "完整替换当前训练库", "覆盖本机数据")
                    if let issue { Text(issue).foregroundStyle(Ink.warning) }
                    Button(busy ? "正在恢复…" : "确认恢复") {
                        if replace { confirming = true } else { restore() }
                    }.buttonStyle(PhoneAction())
                }.padding(16)
            }.phonePage().navigationTitle("恢复训练库").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("返回") { dismiss() } } }
        }
        .disabled(busy).interactiveDismissDisabled(busy).tint(Ink.accent)
        .confirmationDialog("将替换本机 \(preview.currentCounts.sessions) 场训练、\(preview.currentCounts.recaps ?? 0) 份复盘和 \(preview.currentCounts.gyms) 家岩馆。建议先导出整库。", isPresented: $confirming, titleVisibility: .visible) {
            Button("完整替换", role: .destructive) { restore() }
        }
    }

    private func option(_ replacement: Bool, _ title: String, _ hint: String) -> some View {
        let selected = replace == replacement
        return Button { replace = replacement } label: {
            HStack {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle").foregroundStyle(selected ? Ink.accent : Ink.muted)
                Text(title).font(.subheadline.bold())
                Spacer()
                Text(hint).font(.caption).foregroundStyle(selected ? Ink.accent : Ink.muted)
            }.padding(14).background(selected ? Ink.accent.opacity(0.1) : Ink.panel, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(selected ? Ink.accent.opacity(0.65) : Ink.edge))
        }.buttonStyle(.plain)
    }

    private func restore() {
        busy = true
        Task {
            defer { busy = false }
            do {
                let report = try await service.restore(file.data, mode: replace ? .replace : .merge,
                                                       expectedStoreRevision: file.preview.storeRevision)
                finished(report)
                dismiss()
            } catch { issue = error.localizedDescription }
        }
    }
}

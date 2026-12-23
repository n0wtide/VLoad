import CoreLocation
import SwiftUI

@MainActor
struct AddGymSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var location: iOSLocationHelper
    let save: (String, GymColorTemplate, CLLocationCoordinate2D?) async throws -> Void

    @State private var name = ""
    @State private var template: GymColorTemplate = .genericV
    @State private var error: String?
    @State private var saving = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("岩馆名称", text: $name)
                Picker("色标模板", selection: $template) {
                    ForEach(GymColorTemplate.allCases) { choice in
                        Text(choice.displayName).tag(choice)
                    }
                }
                GymBandPreview(bands: template.gradeBands)
                if let coordinate = location.lastCoordinate {
                    Text(String(format: "WGS-84: %.6f, %.6f", coordinate.latitude, coordinate.longitude))
                        .font(.footnote.monospacedDigit())
                } else {
                    Text(location.state == .locating ? "正在获取当前位置…" : "暂无足够新鲜且准确的坐标")
                        .font(.footnote)
                }
                if let accuracy = location.accuracyText { Text(accuracy).font(.footnote.monospacedDigit()) }
                if let error { Text(error).foregroundStyle(Ink.danger) }
            }
            .navigationTitle("添加新馆")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        saving = true
                        Task {
                            defer { saving = false }
                            do {
                                try await save(name, template, location.lastCoordinate)
                                dismiss()
                            } catch {
                                self.error = error.localizedDescription
                            }
                        }
                    }
                    .disabled(saving || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || location.state == .locating)
                }
            }
        }
    }
}

struct GymBandPreview: View {
    let bands: [GradeBand]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(bands) { band in
                    Text(band.label)
                        .font(.caption2.bold())
                        .foregroundStyle(Color(vloadHex: band.textColorHex))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .background(Color(vloadHex: band.colorHex), in: RoundedRectangle(cornerRadius: 4))
                }
            }
        }
    }
}

@MainActor
struct GymDirectoryView: View {
    @ObservedObject var sync: iOSSyncCoordinator
    @ObservedObject var location: iOSLocationHelper
    @State private var status: String?
    @State private var calibratingID: String?
    @State private var adding = false
    @State private var pendingArchive: GymRecord?

    var body: some View {
        List {
            if let status { Text(status).font(.footnote) }
            if location.authorization == .notDetermined {
                Button("允许定位") { location.requestPermission() }
            }
            if let match = location.currentMatch {
                Label(match.gym.displayTitle, systemImage: "location.fill").foregroundStyle(Ink.accent)
            }
            ForEach(sync.gyms.filter(\.isWorkoutGym)) { gym in
                VStack(alignment: .leading, spacing: 8) {
                    Text(gym.displayTitle).font(.headline)
                    Text(gym.coordinateText).font(.footnote.monospacedDigit())
                    GymBandPreview(bands: gym.sortedGradeBands)
                    Button("用当前定位校准坐标") {
                        calibratingID = gym.id
                        location.locateOnce(gyms: sync.gyms)
                    }
                    .disabled(!location.isAuthorized || calibratingID != nil)
                }
                .padding(.vertical, 4)
                .swipeActions(allowsFullSwipe: false) {
                    Button("停用") { pendingArchive = gym }.tint(.orange)
                }
            }
            let active = Set(sync.gyms.map(\.id))
            let disabled = sync.allGyms.filter { $0.isWorkoutGym && !active.contains($0.id) }
            if !disabled.isEmpty {
                Section("已停用") {
                    ForEach(disabled) { gym in
                        HStack {
                            Text(gym.displayTitle)
                            Spacer()
                            Button("启用") { setArchived(gym, false) }
                        }
                    }
                }
            }
        }
        .navigationTitle("岩馆管理").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    if location.isAuthorized { location.locateOnce(gyms: sync.gyms) }
                    adding = true
                } label: { Label("添加岩馆", systemImage: "plus") }
            }
        }
        .sheet(isPresented: $adding) {
            AddGymSheet(location: location) { name, template, coordinate in
                _ = try await sync.addNewGym(name: name, template: template,
                                             latitude: coordinate?.latitude, longitude: coordinate?.longitude)
            }
        }
        .confirmationDialog("停用后保留历史，手表将不再显示该馆。",
                            isPresented: Binding(get: { pendingArchive != nil }, set: { if !$0 { pendingArchive = nil } }),
                            titleVisibility: .visible, presenting: pendingArchive) { gym in
            Button("停用岩馆", role: .destructive) { setArchived(gym, true) }
        }
        .onChange(of: location.state) { state in
            guard let gymID = calibratingID, state != .locating else { return }
            calibratingID = nil
            guard let coordinate = location.lastCoordinate else {
                let accuracy = location.accuracyText.map { "（\($0)）" } ?? ""
                status = "未获得有效坐标\(accuracy)，请重试"
                return
            }
            Task {
                do {
                    try await sync.calibrateGymLocation(
                        gymID: gymID, latitude: coordinate.latitude, longitude: coordinate.longitude
                    )
                    let accuracy = location.accuracyText.map { "（\($0)）" } ?? ""
                    status = "已在本机保存校准坐标\(accuracy)"
                } catch {
                    status = error.localizedDescription
                }
            }
        }
    }

    private func setArchived(_ gym: GymRecord, _ archived: Bool) {
        Task {
            do { try await sync.environment.gyms.setArchived(gym.id, archived: archived) }
            catch { status = error.localizedDescription }
        }
    }
}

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
                if let error { Text(error).foregroundStyle(.red) }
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

    var body: some View {
        List {
            if let status { Text(status).font(.footnote) }
            ForEach(sync.gyms.filter(\.isWorkoutGym)) { gym in
                VStack(alignment: .leading, spacing: 8) {
                    Text(gym.name).font(.headline)
                    Text(gym.coordinateText).font(.footnote.monospacedDigit())
                    GymBandPreview(bands: gym.sortedGradeBands)
                    Button("用当前定位校准坐标") {
                        calibratingID = gym.id
                        location.locateOnce(gyms: sync.gyms)
                    }
                    .disabled(!location.isAuthorized || calibratingID != nil)
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle("全部岩馆")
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
}

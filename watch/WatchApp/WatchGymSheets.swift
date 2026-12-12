import CoreLocation
import SwiftUI

struct WatchGymPicker: View {
    @Environment(\.dismiss) private var dismiss
    let gyms: [GymRecord]
    let select: (GymRecord) -> Void

    var body: some View {
        NavigationStack {
            List(gyms) { gym in
                Button(gym.name) {
                    select(gym)
                    dismiss()
                }
            }
            .navigationTitle("手动选馆")
        }
    }
}

struct WatchAddGymSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var location: WatchLocationMatcher
    let save: (String, GymColorTemplate, CLLocationCoordinate2D?) throws -> Void
    @State private var name = ""
    @State private var template: GymColorTemplate = .genericV
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField("岩馆名称", text: $name)
                Picker("色标模板", selection: $template) {
                    ForEach(GymColorTemplate.allCases) { choice in
                        Text(choice.displayName).tag(choice)
                    }
                }
                if let coordinate = location.lastCoordinate {
                    Text(String(format: "WGS-84: %.6f, %.6f", coordinate.latitude, coordinate.longitude))
                        .font(.caption2)
                } else {
                    Text(location.state == .locating ? "正在获取当前位置…" : "暂无足够新鲜且准确的坐标")
                        .font(.caption2)
                }
                if let accuracy = location.accuracyText { Text(accuracy).font(.caption2.monospacedDigit()) }
                Button("保存岩馆") {
                    do {
                        try save(name, template, location.lastCoordinate)
                        dismiss()
                    } catch {
                        self.error = error.localizedDescription
                    }
                }
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || location.state == .locating)
                if let error { Text(error).font(.caption2).foregroundStyle(.red) }
            }
            .navigationTitle("添加新馆")
        }
    }
}

struct WatchBandStrip: View {
    let bands: [GradeBand]

    var body: some View {
        HStack(spacing: 2.5) {
            ForEach(bands) { band in
                RoundedRectangle(cornerRadius: 2)
                    .fill(band.tint)
                    .overlay {
                        if band.isBlack {
                            RoundedRectangle(cornerRadius: 2).strokeBorder(Color.mist, lineWidth: 0.7)
                        }
                    }
                    .frame(height: 7)
                    .accessibilityLabel(Text(band.label))
            }
        }
    }
}

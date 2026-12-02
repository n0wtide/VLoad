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
    var selected: GradeBand? = nil
    var select: ((GradeBand) -> Void)? = nil

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(bands) { band in
                    if let select {
                        Button { select(band) } label: { swatch(band) }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(band == selected ? .isSelected : [])
                    } else {
                        swatch(band)
                    }
                }
            }
        }
    }

    private func swatch(_ band: GradeBand) -> some View {
        Text(band.colorName)
            .font(.caption2.bold())
            .foregroundStyle(Color(vloadHex: band.textColorHex))
            .frame(minWidth: 24, minHeight: 32)
            .padding(.horizontal, 2)
            .background(Color(vloadHex: band.colorHex), in: RoundedRectangle(cornerRadius: 5))
            .overlay {
                RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(.white, lineWidth: band == selected ? 2 : 0)
            }
            .accessibilityLabel(Text(band.label))
    }
}

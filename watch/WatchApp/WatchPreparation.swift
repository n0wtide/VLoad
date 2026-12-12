import SwiftUI

struct WatchPreparation: View {
    let l: WatchLayout
    let match: (gym: GymRecord, distance: Double?)?
    let locating: Bool
    let accuracy: String?
    let locationHint: String
    let needsPermission: Bool
    let canRelocate: Bool
    let authorized: Bool
    let waitingForStartLocation: Bool
    let busy: Bool
    let sessionCount: Int
    let pendingCount: Int
    let start: () -> Void
    let allowLocation: () -> Void
    let authorize: () -> Void
    let pick: () -> Void
    let add: () -> Void
    let relocate: () -> Void
    let retry: () -> Void

    var body: some View {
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
                Text(match.gym.compactName)
                    .accessibilityLabel(Text(match.gym.name))
                    .font(l.font(23, .bold)).foregroundStyle(Color.chalk).lineLimit(1).minimumScaleFactor(0.48)
                    .frame(height: l.y(30))
                WatchBandStrip(bands: match.gym.sortedGradeBands)
                    .frame(height: l.y(19))
                HStack(spacing: 3) {
                    Text(accuracy.map { "GPS \($0) ·" } ?? "")
                    if authorized {
                        Text("HealthKit 就绪")
                    } else {
                        Button("开启 HealthKit") { authorize() }
                            .foregroundStyle(Color.ember)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.8).frame(height: l.y(18))
                pendingRow
            } else {
                Text(locating ? "正在定位岩馆" : "未匹配岩馆")
                    .font(l.font(16, .bold)).foregroundStyle(Color.ember)
                Text(locationHint)
                    .foregroundStyle(Color.mist).lineLimit(1).minimumScaleFactor(0.72)
                    .frame(height: l.y(17))
                pendingRow
                Divider()
                HStack {
                    Text(authorized ? "HealthKit 就绪" : "HealthKit 未授权")
                    Spacer()
                    if !authorized { Button("开启") { authorize() }.foregroundStyle(Color.ember) }
                }
                .foregroundStyle(authorized ? Color.mist : Color(vloadHex: "#FFABA5"))
                .frame(height: l.y(24))
            }

            Button {
                if match != nil || locating { start() }
                else if needsPermission { allowLocation() }
                else { pick() }
            } label: {
                Text(match != nil || locating ? (waitingForStartLocation ? "正在定位…" : "开始训练") :
                        (needsPermission ? "允许定位" : "选择岩馆"))
                    .font(l.font(13, .bold)).frame(maxWidth: .infinity).frame(height: l.y(38))
                    .foregroundStyle(Color.black)
                    .background(match == nil ? Color.chalk : Color.go, in: Capsule())
            }
            .disabled(waitingForStartLocation || busy)
            .padding(.top, l.y(6))

            HStack(spacing: l.x(7)) {
                if match != nil || needsPermission || locating {
                    Button(action: pick) { Text("切馆").frame(minWidth: l.x(38), minHeight: l.y(26)).contentShape(Rectangle()) }
                } else {
                    Button(action: relocate) { Text("重新定位").frame(minHeight: l.y(26)).contentShape(Rectangle()) }
                        .disabled(!canRelocate)
                }
                Text("·")
                Button(action: add) { Text("+ 新馆").frame(minWidth: l.x(40), minHeight: l.y(26)).contentShape(Rectangle()) }
            }
            .frame(maxWidth: .infinity).frame(height: l.y(28))
            .font(l.font(11)).foregroundStyle(Color.mist)
        }
        .font(l.font(10.5)).foregroundStyle(Color.mist)
        .padding(.horizontal, l.x(10))
        .frame(height: l.y(192), alignment: .top)
    }

    private var pendingRow: some View {
        HStack {
            Text(pendingCount == sessionCount ? "待同步 \(sessionCount) 场" : "待同步 \(pendingCount) 项")
            Spacer()
            if pendingCount > 0 {
                Button("重传") { retry() }.foregroundStyle(Color.frost)
            }
        }
        .frame(height: l.y(21))
    }
}

private struct WatchBandStrip: View {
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

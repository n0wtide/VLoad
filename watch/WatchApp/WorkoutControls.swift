import SwiftUI
import WatchKit

struct WorkoutControls: View {
    let draft: ActiveClimbDraft
    let layout: WatchLayout
    let phase: WorkoutPhase
    let pause: () -> Void
    let end: () -> Void
    private var paused: Bool { draft.pausedAt != nil }

    var body: some View {
        let l = layout
        VStack(spacing: 0) {
            HStack {
                Text("已录 \(draft.attemptCount) 条").foregroundStyle(Color.mist)
                Spacer()
                Text("攀岩").foregroundStyle(Color(vloadHex: "#A3EA57"))
            }
            .font(l.font(11)).frame(height: l.y(20)).padding(.horizontal, l.x(3))
            .padding(.top, l.y(21))
            HStack(spacing: l.x(6)) {
                control("结束", symbol: "xmark", tint: "#FF595B", fill: "#4B181D", action: end)
                    .disabled(phase == .starting || phase == .finishing)
                control(paused ? "继续" : "暂停", symbol: paused ? "play.fill" : "pause.fill",
                        tint: paused ? "#45E68A" : "#FFD529", fill: paused ? "#0C3925" : "#45330B", action: pause)
                    .disabled(phase != .running || draft.endedAt != nil)
            }
            .padding(.top, l.y(4))
            HStack(spacing: l.x(6)) {
                control("防水锁", symbol: "drop.fill", tint: "#50CAFF", fill: "#103D54") {
                    WKInterfaceDevice.current().enableWaterLock()
                }
                VStack(spacing: l.y(4)) {
                    VStack(spacing: 1) {
                        Text(status).foregroundStyle(paused ? Color.ember : .go)
                        Text("\(draft.attemptCount) 条").monospacedDigit()
                    }
                    .font(l.font(10, .semibold))
                    .frame(maxWidth: .infinity).frame(height: l.y(40))
                    .background(Color.graphite, in: Capsule())
                    .overlay { Capsule().strokeBorder(Color.mist.opacity(0.20)) }
                    Text("训练态").font(l.font(11)).foregroundStyle(Color.mist)
                }
            }
            .padding(.top, l.y(8))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, l.x(10))
    }

    private var status: String {
        switch phase {
        case .idle: return "待保存"
        case .starting: return "启动中"
        case .finishing: return "保存中"
        case .running: return paused ? "已暂停" : "进行中"
        }
    }

    private func control(_ title: String, symbol: String, tint: String, fill: String,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: layout.y(4)) {
                Image(systemName: symbol).font(layout.font(18, .semibold))
                    .foregroundStyle(Color(vloadHex: tint))
                    .frame(maxWidth: .infinity).frame(height: layout.y(40))
                    .background(Color(vloadHex: fill), in: Capsule())
                    .overlay { Capsule().strokeBorder(Color(vloadHex: tint).opacity(0.19)) }
                Text(title).font(layout.font(11))
            }
            .contentShape(Rectangle())
        }
    }
}

struct EndTrainingConfirmation: View {
    let draft: ActiveClimbDraft
    let layout: WatchLayout
    let confirm: () -> Void
    let cancel: () -> Void

    var body: some View {
        let l = layout
        VStack(spacing: l.y(7)) {
            Text("结束本次训练？").font(l.font(14, .bold))
            Text("\(draft.gym.name) · \(Int(draft.elapsed(at: Date())) / 60)m · 已录 \(draft.attemptCount) 条")
                .font(l.font(10)).foregroundStyle(Color.mist).lineLimit(1).minimumScaleFactor(0.68)
            Button(action: confirm) {
                Text("结束并保存").font(l.font(13, .bold))
                    .frame(maxWidth: .infinity).frame(height: l.y(36))
                    .background(Color(vloadHex: "#D93339"), in: Capsule())
            }
            Button(action: cancel) {
                Text("继续训练").font(l.font(12, .medium))
                    .frame(maxWidth: .infinity).frame(height: l.y(36))
                    .background(Color(vloadHex: "#333942"), in: Capsule())
            }
            if draft.pausedAt != nil {
                Label("已暂停", systemImage: "pause.fill").font(l.font(10)).foregroundStyle(Color.ember)
            }
        }
        .padding(l.x(9))
        .background(Color(vloadHex: "#191D23"), in: RoundedRectangle(cornerRadius: l.x(24)))
        .overlay { RoundedRectangle(cornerRadius: l.x(24)).strokeBorder(Color.mist.opacity(0.2)) }
        .padding(.horizontal, l.x(7)).padding(.top, l.y(14))
        .accessibilityAction(.escape, cancel)
    }
}

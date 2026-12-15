import SwiftUI

struct WorkoutControls: View {
    let draft: ActiveClimbDraft
    let layout: WatchLayout
    let phase: WorkoutPhase
    let pause: () -> Void
    let end: () -> Void
    let lock: () -> Void
    private var paused: Bool { draft.pausedAt != nil }

    var body: some View {
        let l = layout
        VStack(spacing: 0) {
            HStack {
                Text("已录 \(draft.attemptCount) 条").foregroundStyle(Color.mist)
                Spacer()
                Text(status).foregroundStyle(paused || phase != .running ? Color.ember : .go)
            }
            .font(l.font(12, .semibold)).frame(height: l.y(22)).padding(.horizontal, l.x(4))
            .padding(.top, l.y(21))
            HStack(spacing: l.x(6)) {
                control("结束", symbol: "xmark", tint: "#FF595B", fill: "#4B181D", action: end)
                    .disabled(phase == .starting || phase == .finishing)
                control(paused ? "继续" : "暂停", symbol: paused ? "play.fill" : "pause.fill",
                        tint: paused ? "#45E68A" : "#FFD529", fill: paused ? "#0C3925" : "#45330B", action: pause)
                    .disabled(phase != .running || draft.endedAt != nil)
            }
            .padding(.top, l.y(4))
            Button(action: lock) {
                Label("防水锁", systemImage: "drop.fill")
                    .font(l.font(12, .semibold)).foregroundStyle(Color.frost)
                    .frame(maxWidth: .infinity).frame(height: l.y(37))
                    .background(Color.frost.opacity(0.14), in: Capsule())
            }
            .disabled(phase != .running)
            .padding(.top, l.y(11))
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
                    .frame(maxWidth: .infinity).frame(height: layout.y(46))
                    .background(Color(vloadHex: fill), in: Capsule())
                    .overlay { Capsule().strokeBorder(Color(vloadHex: tint).opacity(0.19)) }
                Text(title).font(layout.font(12, .semibold))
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
        let seconds = Int(draft.elapsed(at: Date()))
        let duration = seconds < 60 ? "\(seconds) 秒" : "\(seconds / 60) 分"
        VStack(spacing: l.y(6)) {
            Text("结束本次训练？").font(l.font(14, .bold))
            Text("\(draft.gym.compactName) · \(duration) · 已录 \(draft.attemptCount) 条")
                .font(l.font(10)).foregroundStyle(Color.mist).lineLimit(1).minimumScaleFactor(0.68)
            if draft.pendingTries > 0 {
                Text("另存 \(draft.pendingTries) 把未完攀")
                    .font(l.font(11, .medium)).foregroundStyle(Color.ember)
            }
            Button(action: confirm) {
                Text("结束并保存").font(l.font(13, .bold))
                    .frame(maxWidth: .infinity).frame(height: l.y(36))
                    .background(Color(vloadHex: "#D93339"), in: Capsule())
            }
            Button(action: cancel) {
                Text(draft.pausedAt == nil ? "继续训练" : "返回，保持暂停").font(l.font(12, .medium))
                    .frame(maxWidth: .infinity).frame(height: l.y(36))
                    .background(Color(vloadHex: "#333942"), in: Capsule())
            }
        }
        .padding(l.x(9))
        .background(Color(vloadHex: "#191D23"), in: RoundedRectangle(cornerRadius: l.x(24)))
        .overlay { RoundedRectangle(cornerRadius: l.x(24)).strokeBorder(Color.mist.opacity(0.2)) }
        .padding(.horizontal, l.x(7)).padding(.top, l.y(23))
        .accessibilityAction(.escape, cancel)
    }
}

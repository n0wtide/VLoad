import SwiftUI

struct WorkoutControls: View {
    let draft: ActiveClimbDraft
    let layout: WatchLayout
    let phase: WorkoutPhase
    var lastRestSeconds = 0
    let pause: () -> Void
    let end: () -> Void
    let rest: (Bool) -> Void
    let segment: () -> Void
    private var paused: Bool { draft.pausedAt != nil }
    private var available: Bool { phase == .running && draft.canRecord }

    var body: some View {
        let l = layout
        VStack(spacing: l.y(10)) {
            HStack(spacing: l.x(7)) {
                Button(action: end) {
                    capsule("结束", "xmark", "#FF595B")
                }.disabled(phase == .starting || phase == .finishing)
                Button(action: pause) {
                    capsule(paused ? "继续" : "暂停", paused ? "play.fill" : "pause.fill", "#FFD529")
                }.disabled(phase != .running || draft.endedAt != nil)
            }
            HStack(spacing: l.x(7)) {
                if paused && draft.rest != nil {
                    Button { rest(false) } label: {
                        capsule("结束休息", "timer", "#54F485")
                    }
                } else {
                    capsule(draft.rest == nil ? TrainingClock.restTitle(lastRestSeconds) : "结束休息", "timer", "#54F485")
                        .watchChoice(longLabel: "重选休息时长", tap: { rest(false) }, hold: { rest(true) })
                        .accessibilityHint("长按重选时长")
                        .disabled(!available)
                        .opacity(available ? 1 : 0.36)
                }
                Button(action: segment) {
                    capsule("分段", "flag.fill", "#47ADFF")
                }.disabled(!available).opacity(available ? 1 : 0.36)
            }
        }
        .padding(.horizontal, l.x(8))
        .padding(.top, l.y(12))
    }

    private func capsule(_ title: String, _ symbol: String, _ hex: String) -> some View {
        let color = Color(vloadHex: hex)
        return VStack(spacing: layout.y(3)) {
            Image(systemName: symbol).font(layout.font(20, .bold))
                .foregroundStyle(color)
                .frame(maxWidth: .infinity).frame(height: layout.y(48))
                .background(color.opacity(0.22), in: Capsule())
            Text(title).font(layout.font(12, .medium)).lineLimit(1).minimumScaleFactor(0.78)
        }
        .contentShape(Rectangle())
    }
}

struct RestPicker: View {
    let layout: WatchLayout
    let confirm: (Int) -> Void
    let cancel: () -> Void
    @State var steps: Double
    @State var custom = false
    @FocusState private var focused: Bool

    var body: some View {
        let l = layout
        VStack(spacing: l.y(5)) {
            HStack(spacing: l.x(6)) {
                Button(action: cancel) {
                    Image(systemName: "xmark").frame(width: l.x(30), height: l.y(30))
                        .background(Color.graphite, in: Circle())
                }
                Text("休息时长").font(l.font(13, .semibold))
                Spacer()
            }
            .font(l.font(13, .bold))
            if custom {
                Text(TrainingClock.interval(Int(steps.rounded()) * 15))
                    .monospacedDigit().font(l.font(34, .bold, rounded: true)).foregroundStyle(Color.go)
                    .frame(height: l.y(65))
                    #if os(watchOS)
                    .focusable().focused($focused)
                    .digitalCrownRotation($steps, from: 1, through: 120, by: 1, sensitivity: .low,
                                          isContinuous: false, isHapticFeedbackEnabled: true)
                    .onAppear { focused = true }
                    #endif
                Button { confirm(Int(steps.rounded()) * 15) } label: {
                    Text("开始休息").foregroundStyle(.black).frame(maxWidth: .infinity).frame(height: l.y(39))
                        .background(Color.go, in: Capsule())
                }
            } else {
                ForEach([[1, 2], [3, 5]], id: \.self) { row in
                    HStack(spacing: l.x(5)) {
                        ForEach(row, id: \.self) { minutes in
                            Button { confirm(minutes * 60) } label: {
                                Text("\(minutes) 分钟").frame(maxWidth: .infinity).frame(height: l.y(37))
                                    .background(Color.go.opacity(0.19), in: Capsule()).foregroundStyle(Color.go)
                            }
                        }
                    }
                }
                Button { custom = true } label: {
                    Text("自定").frame(maxWidth: .infinity).frame(height: l.y(35))
                        .background(Color.graphite, in: Capsule())
                }
            }
        }
        .font(l.font(14, .semibold))
        .padding(.horizontal, l.x(10))
        .padding(.top, l.y(10))
        .accessibilityAction(.escape, cancel)
    }
}

struct EndTrainingConfirmation: View {
    let draft: ActiveClimbDraft
    let layout: WatchLayout
    var saving = false
    let confirm: () -> Void
    let cancel: () -> Void

    var body: some View {
        let l = layout
        let seconds = Int(draft.elapsed(at: Date()))
        let duration = seconds < 60 ? "\(seconds) 秒" : "\(seconds / 60) 分"
        VStack(spacing: l.y(6)) {
            Text(saving ? "训练已结束" : draft.pausedAt == nil ? "结束本次训练？" : "训练已暂停").font(l.font(14, .bold))
            Text("\(draft.gym.compactName) · \(duration) · 已录 \(draft.attemptCount) 条")
                .font(l.font(10)).foregroundStyle(Color.mist).lineLimit(1).minimumScaleFactor(0.68)
            if draft.pendingTries > 0 {
                Text("另存 \(draft.pendingTries) 把未完攀")
                    .font(l.font(11, .medium)).foregroundStyle(Color.ember)
            }
            Button(action: confirm) {
                HStack(spacing: l.x(5)) {
                    if saving {
                        #if os(watchOS)
                        ProgressView().controlSize(.small)
                        #endif
                        Text("正在保存…")
                    } else {
                        Text("结束并保存")
                    }
                }
                .font(l.font(14, .bold)).foregroundStyle(Color(vloadHex: "#FF565C"))
                .frame(maxWidth: .infinity).frame(height: l.y(40))
                .background(Color(vloadHex: "#4B181D"), in: Capsule())
            }.disabled(saving)
        }
        .padding(.horizontal, l.x(10)).padding(.top, l.y(18))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        .overlay(alignment: .topLeading) {
            if !saving {
                ReviewButton(layout: l, icon: "xmark", label: "取消结束", action: cancel)
                    .padding(.leading, l.x(6)).padding(.top, l.y(4))
            }
        }
        .accessibilityAction(.escape) { if !saving { cancel() } }
    }
}

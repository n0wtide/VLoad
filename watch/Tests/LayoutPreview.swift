import AppKit
import SwiftUI

// Layout fixtures for design review on the Mac builder. No HealthKit or device data.
@main
@MainActor
struct LayoutPreview {
    static func main() throws {
        _ = NSApplication.shared
        let small = WatchLayout(size: CGSize(width: 162, height: 197))
        let large = WatchLayout(size: CGSize(width: 198, height: 242))
        let bands = GymColorTemplate.yanlang.gradeBands
        let gym = GymRecord(id: "preview", name: "岩浪", gradeBands: bands)
        let now = Date()
        var draft = ActiveClimbDraft(id: "preview", gym: gym, startedAt: now.addingTimeInterval(-2743.281))
        for i in [1, 2, 2, 4, 4, 4, 5, 5] {
            _ = draft.record(band: bands[i], angle: .slab, bucket: .flash)
        }
        let before = draft
        _ = draft.record(band: bands[5], angle: .slightOverhang, bucket: .three, result: .unfinished, attemptCount: 3)
        let line = draft.relay(from: [])[0]
        var busy = draft
        busy.counter = ProjectCounter(line: line, count: 2, priorCount: 3)
        var detail = line.problem
        detail.styles = [.power]
        detail.techniques = [.crimp, .tension]
        let partial = EntrySelection(angle: .vertical)
        let complete = EntrySelection(angle: .vertical, bucket: .two)
        let continuing = EntrySelection(angle: .slightOverhang, route: line.problem)
        let unfinished = EntrySelection(angle: .vertical, result: .unfinished, unfinishedMode: true)
        let unfinishedMore = EntrySelection(angle: .vertical, bucket: .gt7, result: .unfinished, unfinishedMode: true, unfinishedExtended: true, exactCount: 8)

        var saved = busy
        precondition(saved.exitCounter())
        var paused = draft
        paused.setPaused(true, at: now)
        let longGym = GymRecord(id: "upper", name: "UPPER 攀岩（宝安壹方城店）", gradeBands: GymColorTemplate.upper.gradeBands)
        let empty = ActiveClimbDraft(id: "empty", gym: longGym, startedAt: now.addingTimeInterval(-138.281))
        let sheet = VStack(spacing: 12) {
            HStack(spacing: 12) {
                face(small, 0) {
                    WorkoutControls(draft: draft, layout: small, phase: .running, pause: {}, end: {}, rest: { _ in }, segment: {})
                }
                dashboard(draft, small)
                grid(small, bands[5], EntrySelection())
                grid(small, bands[5], complete, detail)
            }
            HStack(spacing: 12) {
                grid(small, bands[5], partial)
                grid(small, bands[5], EntrySelection(angle: .vertical, extended: true))
                grid(small, bands[5], continuing)
                dashboard(busy, small)
            }
            HStack(spacing: 12) {
                dashboard(busy, small, index: 1)
                dashboard(draft, small, dim: true)
                grid(small, GymColorTemplate.upper.gradeBands[0], EntrySelection())
                face(small, nil) {
                    EndTrainingConfirmation(draft: draft, layout: small, confirm: {}, cancel: {})
                }
            }
            HStack(spacing: 12) {
                ready(small, gym: longGym)
                ready(small, gym: nil)
                dashboard(empty, small)
                face(small, nil) {
                    EndTrainingConfirmation(draft: paused, layout: small, confirm: {}, cancel: {})
                }
            }
            HStack(spacing: 12) {
                dashboard(saved, small)
                dashboard(paused, small)
                grid(small, bands[7], EntrySelection(angle: .steepOverhang, bucket: .gt7,
                     result: .unfinished, attemptID: "edit", unfinishedMode: true, unfinishedExtended: true, exactCount: 10))
                face(small, nil) {
                    EndTrainingConfirmation(draft: saved, layout: small, confirm: {}, cancel: {})
                }
            }
            HStack(spacing: 12) {
                dashboard(draft, large)
                grid(large, bands[7], unfinished)
                grid(large, bands[2], unfinishedMore)
                grid(large, bands[2], complete, detail)
            }
            variations(small, before: before, after: draft, now: now)
            inSession(small, draft, now)
            inSession(large, draft, now)
            review(small, now)
            review(large, now)
        }
        .padding(16)
        .background(Color(vloadHex: "#171A1F"))
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Locale(identifier: "zh_CN"))
        .environment(\.previewDate, now)
        let renderer = ImageRenderer(content: sheet)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            fatalError("SwiftUI failed to render layout preview")
        }
        try data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
    }

    static func face<Content: View>(_ l: WatchLayout, _ page: Int?, @ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(width: l.size.width, height: l.size.height)
            .buttonStyle(PressFeedback())
            .foregroundStyle(Color.chalk)
            .background(Color.black)
            .overlay(alignment: .topTrailing) {
                if page != 2 && page != 3 && page != -1 {
                    Text("12:05").font(l.font(13, .semibold)).foregroundStyle(.white)
                        .padding(.trailing, l.x(12)).padding(.top, l.y(9))
                }
            }
            .overlay(alignment: .bottom) {
                if let page, page != 3 && page >= 0 {
                    HStack(spacing: l.x(3)) {
                        ForEach(0..<4) { i in
                            Circle().fill(Color.white.opacity(i == page ? 1 : 0.3)).frame(width: l.x(4), height: l.x(4))
                        }
                    }
                    .frame(height: l.y(15))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: l.x(28), style: .continuous))
    }

    // Preserve the original six rows for direct comparison with 6b07737.
    static func variations(_ l: WatchLayout, before: ActiveClimbDraft, after: ActiveClimbDraft, now: Date) -> some View {
        let bands = before.gym.gradeBands
        let entry = EntrySelection(angle: .vertical, bucket: .two)
        let none = after.relay(from: [])[0].problem
        var partial = none
        partial.styles = [.balance]
        partial.techniques = [.pinch]
        var full = partial
        full.styles.append(.endurance)
        full.techniques.append(.shoulderBack)
        var single = ActiveClimbDraft(id: "single", gym: before.gym, startedAt: now.addingTimeInterval(-3723))
        _ = single.record(band: bands[3], angle: .slab, bucket: .flash)
        var first = single
        _ = first.record(band: bands[5], angle: .slightOverhang, bucket: .three, result: .unfinished, attemptCount: 3)
        let two = [bands[5].code: 4, bands[3].code: 12]
        let three = [bands[7].code: 12, bands[5].code: 32, bands[3].code: 57]
        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                dashboard(before, l)
                dashboard(after, l)
                dashboard(single, l, rate: 94, kcal: 327)
                dashboard(first, l, rate: 94, kcal: 327)
            }
            HStack(spacing: 12) {
                dashboard(before, l, rate: 99, kcal: 99, totals: two)
                    .environment(\.previewDate, before.startedAt.addingTimeInterval(3599.999))
                dashboard(before, l, rate: 100, kcal: 100, totals: two)
                    .environment(\.previewDate, before.startedAt.addingTimeInterval(3600))
                dashboard(first, l, rate: 188, kcal: 1024, totals: three)
                dashboard(first, l, rate: nil, kcal: nil)
            }
            HStack(spacing: 12) {
                ForEach([0.12, 0.4, 0.75, 1.0], id: \.self) { progress in
                    dashboard(after, l).environment(\.previewUndoProgress, CGFloat(progress))
                }
            }
            HStack(spacing: 12) {
                grid(l, bands[5], entry, none)
                grid(l, bands[5], entry, partial)
                grid(l, bands[5], entry, full)
                dashboard(single, l, dim: true, rate: 98, kcal: 367)
            }
        }
    }

    static func review(_ l: WatchLayout, _ now: Date) -> some View {
        let empty = WorkoutSummary(startedAt: now.addingTimeInterval(-66), endedAt: now)
        var full = WorkoutSummary(startedAt: now.addingTimeInterval(-38920), endedAt: now,
                                  avgHr: 164, maxHr: 201, activeKcal: 1024)
        full.totalKcal = 1293
        full.minHr = 74
        full.temperatureC = 16
        full.humidity = 94
        func recap(_ data: WorkoutSummary, _ choice: Effort) -> WorkoutRecap {
            WorkoutRecap(layout: l, summary: data, effort: choice, healthHint: nil, frozen: false, close: {}, edit: {})
        }
        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                ForEach([0, 1, 5, 10], id: \.self) { i in
                    face(l, -1) {
                        EffortRating(layout: l, confirm: { _ in }, cancel: nil, choice: i == 0 ? nil : .rated(i))
                    }
                }
            }
            HStack(spacing: 12) {
                face(l, -1) { EffortRating(layout: l, confirm: { _ in }, cancel: nil, choice: .skipped) }
                face(l, -1) { EffortRating(layout: l, confirm: { _ in }, cancel: {}, choice: .rated(8)) }
                face(l, -1) { EffortRating(layout: l, confirm: { _ in }, cancel: nil, choice: .rated(1), listing: true) }
                face(l, nil) { recap(full, .rated(10)) }
            }
            HStack(alignment: .top, spacing: 12) {
                recap(full, .rated(10)).content.frame(width: l.size.width).background(.black)
                recap(empty, .skipped).content.frame(width: l.size.width).background(.black)
            }
            .buttonStyle(PressFeedback()).foregroundStyle(Color.chalk)
        }
    }

    static func inSession(_ l: WatchLayout, _ draft: ActiveClimbDraft, _ now: Date) -> some View {
        var rest = draft
        precondition(rest.startRest(seconds: 120, at: now))
        var overlap = rest
        precondition(overlap.markSegment(at: now.addingTimeInterval(-6)))
        precondition(overlap.markSegment(at: now))
        var paused = rest
        paused.setPaused(true, at: now)
        let rings = ActivityReadout(move: .init(value: 712, goal: 500), exercise: .init(value: 27, goal: 30),
                                    stand: .init(value: 9, goal: 12))
        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                dashboard(draft, l, progress: 1, activity: rings)
                dashboard(draft, l, progress: 1)
                dashboard(rest, l, kcal: 1024)
                dashboard(overlap, l, kcal: 1024)
            }
            HStack(spacing: 12) {
                face(l, 0) {
                    WorkoutControls(draft: paused, layout: l, phase: .running, pause: {}, end: {}, rest: { _ in }, segment: {})
                }
                face(l, nil) { RestPicker(layout: l, confirm: { _ in }, cancel: {}, steps: 4) }
                face(l, nil) { RestPicker(layout: l, confirm: { _ in }, cancel: {}, steps: 120, custom: true) }
                dashboard(paused, l)
            }
            HStack(spacing: 12) {
                face(l, 0) {
                    WorkoutControls(draft: draft, layout: l, phase: .running, lastRestSeconds: 120,
                                    pause: {}, end: {}, rest: { _ in }, segment: {})
                }
                face(l, 0) {
                    WorkoutControls(draft: draft, layout: l, phase: .running, lastRestSeconds: 1785,
                                    pause: {}, end: {}, rest: { _ in }, segment: {})
                }
                face(l, nil) { EndTrainingConfirmation(draft: draft, layout: l, saving: true, confirm: {}, cancel: {}) }
                dashboard(draft, l, progress: 1, activityHint: "暂无数据\n检查活动授权")
            }
            HStack(spacing: 12) {
                ForEach([0.18, 0.38, 0.56, 0.78], id: \.self) { step in
                    dashboard(draft, l, progress: CGFloat(step), activity: rings)
                }
            }
        }
    }

    static func dashboard(_ draft: ActiveClimbDraft, _ l: WatchLayout, index: Int = 0, dim: Bool = false,
                          progress: CGFloat = 0, activity: ActivityReadout? = nil,
                          activityHint: String = "暂无数据", rate: Double? = 112, kcal: Double? = 3, totals: [String: Int]? = nil) -> some View {
        face(l, 1) {
            TrainingDashboard(
                draft: draft, layout: l, heartRate: rate, calories: kcal, dim: dim, still: progress == 0 || progress == 1,
                active: false, phase: .running, totals: totals ?? draft.sends,
                lines: draft.relay(from: []), index: index, canRestore: false, frozen: nil,
                progress: progress, activity: activity, activityHint: activityHint,
                resume: {}, newRoute: {}, selectLine: { _, _ in }, projectAction: {}, undo: {}, restore: {}
            )
        }
    }

    static func ready(_ l: WatchLayout, gym: GymRecord?) -> some View {
        face(l, nil) {
            WatchPreparation(
                l: l, match: gym.map { ($0, 18.0) }, locating: false, accuracy: gym == nil ? "±42m" : "±6m",
                locationHint: "附近未命中预置围栏", needsPermission: false, canRelocate: true,
                authorized: gym != nil, waitingForStartLocation: false, busy: false,
                sessionCount: gym == nil ? 2 : 0, pendingCount: gym == nil ? 2 : 0,
                start: {}, allowLocation: {}, authorize: {}, pick: {}, add: {}, relocate: {}, retry: {}
            )
        }
    }

    static func grid(_ l: WatchLayout, _ band: GradeBand, _ entry: EntrySelection,
                     _ details: SyncProblemInput? = nil) -> some View {
        face(l, details == nil && entry.attemptID == nil ? 2 : 3) {
            RecordingGrid(layout: l, band: band, entry: entry, count: 2, details: details, pulse: false,
                          still: true, back: {}, advance: {}, chooseAngle: { _ in }, chooseBucket: { _ in },
                          more: {}, startUnfinished: {}, chooseUnfinishedCount: { _ in }, moreUnfinished: {},
                          style: { _ in }, technique: { _ in })
        }
    }
}

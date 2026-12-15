import SwiftUI
import WatchKit

@MainActor
struct ClimbRecordingView: View {
    enum Page: Int, CaseIterable { case controls, home, core, details }

    let draft: ActiveClimbDraft
    @ObservedObject var workout: ClimbWorkoutManager
    @ObservedObject var store: WatchSessionStore
    let layout: WatchLayout
    let finish: () -> Void

    @Environment(\.isLuminanceReduced) private var dim
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @FocusState private var focused: Bool
    @State private var page: Page = .home
    @State private var forward = true
    @State private var grade = 0
    @State private var relayIndex = 0
    @State private var actionIndex = 0
    @State private var entry = EntrySelection()
    @State private var pulse = false
    @State private var confirming = false
    @State private var confirmUndo = false
    @State private var canRestore = false
    @GestureState private var touching = false
    @State private var dragging = false
    @State private var holdConsumed = false
    @State private var dragOffset: CGFloat = 0
    @State private var lastSwipe = Date.distantPast
    @State private var wokeAt = Date.distantPast
    @State private var sleptAt: Date?
    @State private var crownOffset = 0.0

    private var bands: [GradeBand] { draft.gym.sortedGradeBands }
    private var band: GradeBand? {
        if let route = entry.route {
            return bands.first { $0.code == route.gradeCode } ?? GradeBand(
                code: route.gradeCode, colorName: route.gradeLabel, gymGradeLabel: nil, label: route.gradeLabel,
                colorHex: "#888888", textColorHex: "#FFFFFF", nominalVMin: nil, nominalVMax: nil, sortOrder: -1
            )
        }
        return bands.indices.contains(grade) ? bands[grade] : bands.first
    }

    private var ready: Bool { draft.canRecord && workout.phase == .running }
    private var resting: Bool { dim || phase != .active }
    private var still: Bool { resting || reduceMotion }
    private var acceptsTouch: Bool {
        !resting && !dragging && !holdConsumed && !pulse && !confirming && !confirmUndo
            && Date().timeIntervalSince(lastSwipe) > 0.14
            && Date().timeIntervalSince(wokeAt) > (page == .home ? 0.65 : 0.25)
    }
    private var canTapHome: Bool { page == .home && ready && acceptsTouch }
    private var lines: [RelayLine] { draft.relay(from: store.relay) }
    private var crownCount: Int {
        guard ready && !pulse && !confirming && !confirmUndo else { return 0 }
        switch page {
        case .home: return draft.counter == nil ? lines.count : 3
        case .core: return entry.continuing ? 0 : bands.count
        default: return 0
        }
    }

    private var crown: Binding<Double> {
        Binding(get: {
            Double(page == .core ? grade : (draft.counter == nil ? relayIndex : actionIndex)) + crownOffset
        }, set: { value in
            guard crownCount > 1, !resting, !touching else { return }
            let index = min(max(0, Int(value.rounded())), crownCount - 1)
            // Keep fractional input until the next detent, including slow turns.
            crownOffset = value - Double(index)
            if page == .core {
                guard grade != index else { return }
                let old = grade
                grade = index
                if entry.attemptID != nil && !writePair() { grade = old }
            } else if draft.counter != nil {
                actionIndex = index
            } else {
                relayIndex = index
            }
        })
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black
            if confirming {
                EndTrainingConfirmation(draft: draft, layout: layout, confirm: {
                    confirming = false
                    finish()
                }, cancel: { confirming = false })
                .frame(maxHeight: .infinity)
                .transition(.opacity)
            } else {
                ZStack(alignment: .bottom) {
                    content
                        .id(page)
                        .transition(still ? .opacity : .push(from: forward ? .trailing : .leading))
                        .frame(width: layout.size.width, height: layout.size.height)
                        .offset(x: dragOffset)
                    indicators
                }
                .contentShape(Rectangle())
                .disabled(resting)
                .simultaneousGesture(swipe)
                .onChange(of: touching) { _, active in
                    if !active { finishContact() }
                }
            }
        }
        .clipped()
        .watchStatusBarHidden(page == .core || page == .details)
        .focusable(crownCount > 1)
        .focused($focused)
        .digitalCrownRotation(crown, from: 0, through: Double(max(1, crownCount - 1)), by: 1,
                              sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
        .onChange(of: crownCount, initial: true) { _, count in focused = count > 1 }
        .onChange(of: page) { _, _ in
            crownOffset = 0
            focused = crownCount > 1
        }
        .onChange(of: draft.counter?.line.id) { crownOffset = 0 }
        .onChange(of: lines.map(\.id)) { _, ids in relayIndex = min(relayIndex, max(0, ids.count - 1)) }
        .onChange(of: ready) { _, active in
            if !active && (page == .core || page == .details) { home() }
        }
        .onChange(of: resting) { _, asleep in
            if asleep {
                finishContact()
                sleptAt = Date()
                confirming = false
                confirmUndo = false
                if page == .core { home() }
            } else {
                wokeAt = Date()
                // The watch may have suspended the timeout task while the screen was off.
                if page == .details, let sleptAt, Date().timeIntervalSince(sleptAt) >= 3 { home() }
                sleptAt = nil
            }
        }
        .task(id: resting) {
            guard resting, page == .core || page == .details else { return }
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            if resting { home() }
        }
        .task(id: pulse) {
            guard pulse else { return }
            do { try await Task.sleep(for: .milliseconds(reduceMotion ? 75 : 170)) } catch { return }
            pulse = false
            if page == .core { go(.details) }
        }
        .task(id: canRestore) {
            guard canRestore else { return }
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            canRestore = false
        }
        .alert("撤销上一条？", isPresented: $confirmUndo) {
            Button("撤销", role: .destructive) {
                guard ready, store.update({ $0.undo() }) else { return }
                canRestore = true
                feedback()
            }
            Button("取消", role: .cancel) {}
        }
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .controls:
            WorkoutControls(draft: draft, layout: layout, phase: workout.phase, pause: togglePause, end: {
                guard acceptsTouch, page == .controls else { return }
                confirming = true
            }, lock: {
                if acceptsTouch && page == .controls { WKInterfaceDevice.current().enableWaterLock() }
            })
        case .home:
            TrainingDashboard(
                draft: draft, layout: layout, heartRate: workout.liveHeartRate,
                calories: workout.capturedActiveKcal, dim: dim, still: still, ready: ready,
                lines: lines, index: draft.counter == nil ? relayIndex : actionIndex, canRestore: canRestore,
                newRoute: {
                    guard canTapHome else { return }
                    begin(nil)
                },
                selectLine: { line, hold in
                    guard canTapHome else { return }
                    selectLine(line, hold: hold)
                },
                projectAction: {
                    guard canTapHome else { return }
                    projectAction()
                },
                undo: {
                    if canTapHome && draft.lastActive != nil {
                        holdConsumed = touching
                        feedback()
                        confirmUndo = true
                    }
                },
                restore: {
                    if canTapHome && store.update({ $0.restore() }) { canRestore = false; feedback() }
                }
            )
        case .core, .details:
            if let band {
                RecordingGrid(
                    layout: layout, band: band, entry: entry, count: draft.sends[band.code, default: 0],
                    details: page == .details ? entry.attemptID.flatMap { draft.problem(for: $0) } : nil,
                    pulse: pulse, still: still, back: {
                        guard acceptsTouch else { return }
                        if page == .details {
                            go(.core)
                        } else if entry.unfinishedExtended {
                            entry.unfinishedExtended = false
                            feedback()
                        } else if entry.unfinishedMode {
                            entry.unfinishedMode = false
                            if entry.attemptID == nil {
                                entry.bucket = nil
                                entry.exactCount = nil
                                entry.result = .sent
                            }
                            feedback()
                        } else if entry.extended {
                            entry.extended = false
                            feedback()
                        } else {
                            home()
                        }
                    }, chooseAngle: { angle in
                        select { $0.angle = $0.attemptID == nil && $0.angle == angle ? nil : angle }
                    }, chooseBucket: { bucket in
                        select {
                            let same = $0.attemptID == nil && $0.result == .sent && $0.bucket == bucket
                            $0.unfinishedMode = false
                            $0.unfinishedExtended = false
                            $0.result = .sent
                            $0.bucket = same ? nil : bucket
                            $0.exactCount = same ? nil : bucket.defaultCount
                        }
                    }, more: {
                        guard acceptsTouch, ready, page == .core else { return }
                        if !entry.extended { holdConsumed = touching }
                        entry.extended.toggle()
                        feedback()
                    }, startUnfinished: {
                        guard acceptsTouch, ready, page == .core else { return }
                        entry.unfinishedMode = true
                        entry.unfinishedExtended = false
                        entry.extended = false
                        if entry.attemptID == nil {
                            entry.bucket = nil
                            entry.exactCount = nil
                            entry.result = .unfinished
                        }
                        feedback()
                    }, chooseUnfinishedCount: { tries in
                        select {
                            let same = $0.attemptID == nil && $0.result == .unfinished && $0.exactCount == tries
                            $0.unfinishedMode = true
                            $0.result = .unfinished
                            $0.bucket = same ? nil : .completed(in: tries)
                            $0.exactCount = same ? nil : tries
                        }
                    }, moreUnfinished: {
                        guard acceptsTouch, ready, page == .core else { return }
                        holdConsumed = touching
                        entry.unfinishedExtended = true
                        feedback()
                    }, style: { toggle($0, in: \.styles) }, technique: { toggle($0, in: \.techniques) }
                )
                .allowsHitTesting(ready && !pulse)
            }
        }
    }

    @ViewBuilder private var indicators: some View {
        let dots = HStack(spacing: layout.x(3)) {
            ForEach(Page.allCases, id: \.rawValue) { item in
                Circle().fill(Color.white.opacity(page == item ? 0.98 : 0.3))
                    .frame(width: layout.x(4), height: layout.x(4))
            }
        }
        .frame(width: layout.x(50), height: layout.y(15))
        .contentShape(Rectangle())
        if page == .details {
            Button { if acceptsTouch { home() } } label: { dots }.accessibilityLabel("完成，返回主屏").watchDoubleTap()
        } else {
            dots.allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    // Observe the same contact as the controls. A high-priority drag defers
    // a stationary child's long press until the parent fails on finger-up.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($touching) { _, active, _ in active = true }
            .onChanged { value in
                let delta = value.translation
                guard RecordingSwipe.moved(delta), !holdConsumed else { return }
                if !dragging { dragging = true }
                guard !still, !pulse, RecordingSwipe.horizontal(delta) else { return }
                let limit = layout.x(22)
                dragOffset = max(-limit, min(limit, delta.width * 0.52))
            }
            .onEnded { value in
                defer { finishContact() }
                guard !pulse, !resting, !holdConsumed, !confirmUndo,
                      Date().timeIntervalSince(wokeAt) > 0.25,
                      RecordingSwipe.commits(value.translation, predicted: value.predictedEndTranslation,
                                             width: layout.size.width) else { return }
                lastSwipe = Date()
                switch (page, value.translation.width < 0) {
                case (.controls, true): home()
                case (.home, false): go(.controls)
                case (.home, true): begin(nil)
                case (.core, false): home()
                case (.core, true) where entry.attemptID != nil: go(.details)
                case (.details, false): go(.core)
                case (.details, true): home(forward: true)
                default: break
                }
            }
    }

    private func finishContact() {
        if dragging {
            lastSwipe = Date()
            dragging = false
        }
        if holdConsumed { holdConsumed = false }
        if dragOffset != 0 {
            withAnimation(still ? nil : .easeOut(duration: 0.14)) { dragOffset = 0 }
        }
    }

    private func go(_ next: Page, forward override: Bool? = nil) {
        forward = override ?? (next.rawValue > page.rawValue)
        withAnimation(still ? nil : .easeOut(duration: 0.18)) { page = next }
    }

    private func home(forward: Bool? = nil) {
        pulse = false
        go(.home, forward: forward)
        entry = EntrySelection()
    }

    private func begin(_ route: SyncProblemInput?) {
        guard ready, draft.counter == nil, !bands.isEmpty else { return }
        canRestore = false
        entry = EntrySelection(angle: route?.wallAngle, route: route)
        go(.core)
    }

    private func selectLine(_ line: RelayLine, hold: Bool) {
        guard ready, draft.counter == nil else { return }
        if hold {
            holdConsumed = touching
            if store.update({ $0.startCounter(for: line) }) {
                actionIndex = 0
                canRestore = false
                feedback()
            }
        } else {
            begin(line.problem)
        }
    }

    private func projectAction() {
        guard ready, let counter = draft.counter else { return }
        switch actionIndex {
        case 0:
            if store.update({ $0.incrementCounter() }) { feedback() }
        case 1:
            let route = counter.line.problem
            let tries = max(1, counter.count)
            entry = EntrySelection(
                angle: route.wallAngle,
                bucket: .completed(in: tries),
                result: .sent,
                route: route,
                exactCount: tries
            )
            if writePair() {
                actionIndex = 0
                feedback(.success)
                go(.details)
            } else {
                entry = EntrySelection()
                feedback(.failure)
            }
        default:
            if store.update({ $0.exitCounter() }) { actionIndex = 0; feedback() }
        }
    }

    private func select(_ change: (inout EntrySelection) -> Void) {
        guard acceptsTouch, ready, page == .core else { return }
        let old = entry
        change(&entry)
        guard entry.angle != nil && entry.bucket != nil else { feedback(); return }
        guard writePair() else { entry = old; feedback(.failure); return }
        if old.attemptID == nil {
            pulse = true
            feedback(.success)
        } else {
            feedback()
        }
    }

    private func writePair() -> Bool {
        guard let band, let angle = entry.angle, let bucket = entry.bucket else { return false }
        let count = entry.exactCount ?? bucket.defaultCount
        if let id = entry.attemptID {
            return store.update {
                $0.correct(id, band: band, angle: angle, bucket: bucket, result: entry.result, attemptCount: count)
            }
        }
        let saved = store.update {
            $0.record(band: band, angle: angle, bucket: bucket, result: entry.result, attemptCount: count, continuing: entry.route)
        }
        if saved { entry.attemptID = store.draft?.lastActive?.id }
        return saved
    }

    private func toggle<T: Equatable>(_ value: T, in field: WritableKeyPath<SyncProblemInput, [T]>) {
        guard acceptsTouch, page == .details, let id = entry.attemptID, ready else { return }
        feedback(store.update { $0.toggle(value, in: field, for: id) } ? .click : .failure)
    }

    private func togglePause() {
        guard acceptsTouch, workout.phase == .running else { return }
        let paused = draft.pausedAt == nil
        if store.update({ $0.setPaused(paused, at: Date()); return true }) {
            workout.setPaused(paused)
            feedback()
        }
    }
}

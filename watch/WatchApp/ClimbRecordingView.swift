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
    @State private var returningFromPause = false
    @State private var pickingRest = false
    @AppStorage("lastRestSeconds") private var lastRestSeconds = 0
    @State private var confirmUndo = false
    @State private var canRestore = false
    @GestureState private var touching = false
    @State private var dragging = false
    @State private var direction: RecordingSwipe.Direction?
    @State private var onRings = false
    @State private var verticalProgress: CGFloat = 0
    @State private var activity: ActivityReadout?
    @State private var activityDay: Date?
    @State private var activityHint = "读取中…"
    @State private var holdConsumed = false
    @State private var dragOffset: CGFloat = 0
    @State private var neighbor: Page?
    @State private var neighborSide: CGFloat = 1
    @State private var lines: [RelayLine] = []
    // The home surface is removed between pages. Preserve its old footprint until the
    // return transition finishes, without delaying data, crown selection or new entries.
    @State private var relayBeforeReturn: RelaySnapshot?
    @State private var sends: [String: Int] = [:]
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
        !resting && !returningFromPause && !dragging && !holdConsumed && !pulse && !confirming && !confirmUndo && !pickingRest
            && Date().timeIntervalSince(lastSwipe) > 0.14
            && Date().timeIntervalSince(wokeAt) > (page == .home ? 0.65 : 0.25)
    }
    private var canTapHome: Bool { page == .home && ready && acceptsTouch }
    private var crownCount: Int {
        guard ready && !pulse && !confirming && !confirmUndo && !pickingRest else { return 0 }
        switch page {
        case .home: return onRings ? 0 : (draft.counter == nil ? lines.count : 3)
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

    private var canvas: some View {
        ZStack(alignment: .bottom) {
            Color.black
            if pickingRest {
                RestPicker(layout: layout, confirm: startRest, cancel: { pickingRest = false },
                           steps: lastRestSeconds > 0 ? Double(lastRestSeconds) / 15 : 4)
                    .frame(maxHeight: .infinity)
            } else if confirming || workout.phase == .finishing {
                EndTrainingConfirmation(draft: draft, layout: layout, saving: workout.phase == .finishing,
                                        confirm: finish, cancel: {
                    withAnimation(still ? nil : .easeOut(duration: 0.15)) { confirming = false }
                })
                .frame(maxHeight: .infinity)
                .transition(.opacity)
            } else {
                ZStack(alignment: .bottom) {
                    pages
                    indicators
                }
                .contentShape(Rectangle())
                .disabled(resting || returningFromPause)
                .simultaneousGesture(swipe)
                .onChange(of: touching) { _, active in
                    if !active { finishContact() }
                }
            }
        }
        .clipped()
        .watchStatusBarHidden(page == .core || page == .details)
    }

    private var crownSurface: some View {
        canvas
            .focusable(crownCount > 1)
            .focused($focused)
            .digitalCrownRotation(crown, from: 0, through: Double(max(1, crownCount - 1)), by: 1,
                                  sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
            .onChange(of: crownCount, initial: true) { _, count in focused = count > 1 }
            .onChange(of: page) { _, _ in
                if page == .home && neighbor == nil { entry = EntrySelection() }
                crownOffset = 0
                focused = crownCount > 1
            }
            .onChange(of: neighbor) { _, adjacent in
                if adjacent == nil && page == .home { entry = EntrySelection() }
            }
            .onChange(of: draft.counter?.line.id) { crownOffset = 0 }
    }

    // Heartbeats, fractional crown turns and drag frames do not change the queue.
    private struct LineInputs: Equatable {
        let relay: [RelayLine]
        let attempts: [SyncAttemptInput]
        let problems: [SyncProblemInput]
        let counters: [String: ProjectCounter]?
    }

    private var training: some View {
        let inputs = LineInputs(relay: store.relay, attempts: draft.attempts, problems: draft.problems, counters: draft.savedCounters)
        return crownSurface
            .onChange(of: inputs, initial: true) { old, new in
                refreshLines(previous: old, keepSelection: old.relay != new.relay)
            }
            .onChange(of: ready) { _, active in
                if !active && (page == .core || page == .details) { home() }
            }
            .onChange(of: resting) { _, asleep in
                if asleep {
                    relayBeforeReturn = nil
                    finishContact()
                    sleptAt = Date()
                    confirming = false
                    confirmUndo = false
                    pickingRest = false
                    if page == .core { home() }
                } else {
                    wokeAt = Date()
                    // The watch may have suspended the timeout task while the screen was off.
                    if page == .details, let sleptAt, Date().timeIntervalSince(sleptAt) >= 3 { home() }
                    sleptAt = nil
                }
            }
            .onChange(of: reduceMotion) { _, reduced in
                if reduced { relayBeforeReturn = nil }
            }
            .task(id: resting) {
                guard resting, page == .core || page == .details else { return }
                do { try await Task.sleep(for: .seconds(3)) } catch { return }
                if resting { home() }
            }
    }

    var body: some View {
        training
            .task(id: page == .home && !resting && (onRings || verticalProgress > 0)) {
                guard page == .home, !resting, onRings || verticalProgress > 0 else { return }
                while !Task.isCancelled {
                    let today = Calendar.current.startOfDay(for: .now)
                    if today != activityDay { activity = nil }
                    if activity == nil { activityHint = "读取中…" }
                    let result: ActivityReadout?
                    do {
                        result = try await workout.todayActivity()
                        guard !Task.isCancelled else { return }
                        activityHint = workout.needsHealthUpdate ? "请在准备页\n更新授权" : "暂无数据\n检查活动授权"
                    } catch {
                        guard !Task.isCancelled else { return }
                        activityHint = "读取失败\n代码 \((error as NSError).code)"
                        result = nil
                    }
                    guard !Task.isCancelled else { return }
                    guard Calendar.current.isDateInToday(today) else { continue }
                    activity = result
                    activityDay = today
                    let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: today)
                    let interval = min(60, max(1, tomorrow?.timeIntervalSinceNow ?? 60))
                    do { try await Task.sleep(for: .seconds(interval)) } catch { return }
                }
            }
            .task(id: returningFromPause) {
                guard returningFromPause else { return }
                if !still {
                    do { try await Task.sleep(for: .milliseconds(140)) } catch { return }
                }
                returningFromPause = false
                returnToMetrics()
            }
            .task(id: pulse) {
                guard pulse else { return }
                let delay: Int = reduceMotion ? 75 : 170
                do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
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
            } message: { Text(undoDescription) }
    }

    private var undoDescription: String {
        guard let last = draft.lastActive, let problem = draft.problem(for: last.id) else { return "" }
        let result = last.result == .sent ? "完攀" : "未完攀"
        return "\(problem.gradeLabel) · \(problem.wallAngle.chineseLabel) · \(result)"
    }

    private func refreshLines(previous: LineInputs, keepSelection: Bool) {
        let oldID = lines.indices.contains(relayIndex) ? lines[relayIndex].id : nil
        let next = draft.relay(from: store.relay)
        if page != .home && !still && ready {
            let before = relayBeforeReturn ?? RelaySnapshot(lines: lines, index: relayIndex,
                                                           attempts: previous.attempts, counters: previous.counters)
            relayBeforeReturn = before.lines.isEmpty == next.isEmpty ? nil : before
        } else if relayBeforeReturn?.lines.isEmpty == next.isEmpty {
            relayBeforeReturn = nil
        }
        let index = keepSelection ? next.firstIndex { $0.id == oldID } : nil
        relayIndex = index ?? min(relayIndex, max(0, next.count - 1))
        let newID = next.indices.contains(relayIndex) ? next[relayIndex].id : nil
        if oldID != newID && page == .home {
            crownOffset = 0
        }
        lines = next
        sends = draft.sends
    }

    // Build the adjacent surface only while dragging or settling. The crown,
    // touch targets and accessibility focus always belong to a single page.
    private var pages: some View {
        let visible = neighbor.map { [page, $0] } ?? [page]
        return ForEach(visible, id: \.rawValue) { item in
            surface(item)
                .frame(width: layout.size.width, height: layout.size.height)
                .offset(x: dragOffset + (item == page ? 0 : neighborSide * layout.size.width))
                .disabled(item != page)
                .allowsHitTesting(item == page)
                .accessibilityHidden(item != page)
                .transition(neighbor != nil || still ? .identity : .push(from: forward ? .trailing : .leading))
        }
    }

    @ViewBuilder private func surface(_ item: Page) -> some View {
        switch item {
        case .controls:
            WorkoutControls(draft: draft, layout: layout, phase: workout.phase, lastRestSeconds: lastRestSeconds,
                            pause: togglePause, end: {
                guard acceptsTouch, page == .controls else { return }
                withAnimation(still ? nil : .easeOut(duration: 0.16)) { confirming = true }
            }, rest: restAction, segment: {
                guard acceptsTouch, page == .controls, ready,
                      store.update({ $0.markSegment(at: .now) }) else { return }
                feedback(.success)
                returnToMetrics()
            })
        case .home:
            TrainingDashboard(
                draft: draft, layout: layout, heartRate: workout.liveHeartRate,
                calories: workout.capturedActiveKcal, dim: dim, still: still,
                active: page == .home && (phase == .active || dim), phase: workout.phase,
                totals: sends,
                lines: relayBeforeReturn?.lines ?? lines,
                index: relayBeforeReturn?.index ?? (draft.counter == nil ? relayIndex : actionIndex),
                canRestore: canRestore, frozen: relayBeforeReturn,
                progress: verticalProgress, activity: activityDay.map { Calendar.current.isDateInToday($0) } == true ? activity : nil,
                activityHint: activityHint,
                resume: { if page == .home && draft.pausedAt != nil { togglePause() } },
                newRoute: {
                    guard canTapHome else { return }
                    begin(nil)
                },
                selectLine: { line, hold in
                    guard canTapHome, lines.contains(where: { $0.id == line.id }) else { return }
                    selectLine(line, hold: hold)
                },
                projectAction: {
                    guard canTapHome else { return }
                    projectAction()
                },
                undo: {
                    if canTapHome, let last = draft.lastActive {
                        holdConsumed = touching
                        if draft.hasSavedCounter(for: last.problemId) {
                            store.recordingError = "这条线还有暂存把数，请先结算再撤销。"
                            return
                        }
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
                    layout: layout, band: band, entry: entry, count: sends[band.code, default: 0],
                    details: item == .details ? entry.attemptID.flatMap { draft.problem(for: $0) } : nil,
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
                    }, advance: {
                        guard acceptsTouch, entry.attemptID != nil, page == item else { return }
                        if item == .details { home(forward: true) } else { go(.details) }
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
        if page != .details && (page != .core || entry.attemptID == nil || pulse) {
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
                guard !holdConsumed, dragging || RecordingSwipe.moved(delta) else { return }
                if !dragging { dragging = true }
                if direction == nil { direction = RecordingSwipe.direction(delta) }
                guard !still, !pulse else { return }
                if direction == .vertical, page == .home {
                    verticalProgress = RecordingSwipe.progress(from: onRings, translation: delta.height, height: layout.size.height)
                    return
                }
                guard direction == .horizontal else { return }
                neighbor = destination(left: delta.width < 0)
                neighborSide = delta.width < 0 ? 1 : -1
                let distance = max(0, abs(delta.width) - 10)
                let travel = neighbor == nil ? min(layout.x(11), distance * 0.2) : min(layout.size.width, distance)
                dragOffset = -neighborSide * travel
            }
            .onEnded { value in
                defer { finishContact() }
                guard !pulse, !resting, !holdConsumed, !confirmUndo,
                      Date().timeIntervalSince(wokeAt) > 0.25 else { return }
                let axis = direction ?? RecordingSwipe.direction(value.translation)
                if axis == .vertical, page == .home {
                    onRings = RecordingSwipe.landsOnRings(from: onRings, delta: value.translation,
                                                         predicted: value.predictedEndTranslation, height: layout.size.height)
                    return
                }
                guard axis == .horizontal, RecordingSwipe.commits(value.translation, predicted: value.predictedEndTranslation,
                                             width: layout.size.width) else { return }
                lastSwipe = Date()
                let left = value.translation.width < 0
                guard let target = destination(left: left) else { return }
                if target == .home {
                    home(forward: left)
                } else if page == .home && target == .core {
                    begin(nil)
                } else {
                    go(target)
                }
            }
    }

    private func destination(left: Bool) -> Page? {
        switch (page, left) {
        case (.controls, true), (.core, false), (.details, true): return .home
        case (.home, false): return .controls
        case (.home, true) where ready && draft.counter == nil && !bands.isEmpty: return .core
        case (.core, true) where entry.attemptID != nil: return .details
        case (.details, false): return .core
        default: return nil
        }
    }

    private func finishContact() {
        direction = nil
        let target: CGFloat = onRings ? 1 : 0
        if verticalProgress != target {
            let duration = 0.16 + 0.14 * Double(abs(target - verticalProgress))
            withAnimation(still ? nil : .smooth(duration: duration)) { verticalProgress = target }
        }
        if dragging {
            lastSwipe = Date()
            dragging = false
        }
        if holdConsumed { holdConsumed = false }
        if dragOffset != 0 {
            settle()
        }
    }

    private func settle(to next: Page? = nil) {
        let duration = max(0.09, 0.19 - 0.1 * Double(abs(dragOffset / layout.size.width)))
        withAnimation(still ? nil : .easeOut(duration: duration)) {
            if let next {
                neighbor = page
                neighborSide = -neighborSide
                page = next
            }
            dragOffset = 0
        } completion: {
            if dragOffset == 0 {
                neighbor = nil
                if page == .home { relayBeforeReturn = nil }
            }
        }
    }

    private func go(_ next: Page, forward direction: Bool? = nil) {
        forward = direction ?? (next.rawValue > page.rawValue)
        if neighbor == next && dragOffset != 0 {
            settle(to: next)
        } else {
            neighbor = nil
            dragOffset = 0
            withAnimation(still ? nil : .easeOut(duration: 0.18)) {
                page = next
            } completion: {
                if page == .home && neighbor == nil { relayBeforeReturn = nil }
            }
        }
    }

    private func home(forward: Bool? = nil) {
        pulse = false
        go(.home, forward: forward)
    }

    private func begin(_ route: SyncProblemInput?, staged: Int = 0) {
        guard ready, draft.counter == nil, !bands.isEmpty else { return }
        canRestore = false
        entry = EntrySelection(angle: route?.wallAngle, route: route, staged: staged)
        go(.core)
    }

    private func selectLine(_ line: RelayLine, hold: Bool) {
        guard ready, draft.counter == nil else { return }
        switch draft.selection(for: line, held: hold) {
        case .count:
            holdConsumed = touching
            if store.update({ $0.startCounter(for: line) }) {
                actionIndex = 0
                canRestore = false
                feedback()
            }
        case .manual(let staged):
            begin(line.problem, staged: staged)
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

    private func returnToMetrics() {
        onRings = false
        verticalProgress = 0
        home()
    }

    private func restAction(_ held: Bool) {
        guard acceptsTouch, page == .controls, workout.phase == .running else { return }
        if draft.rest != nil && !held {
            if store.update({ $0.endRest() }) { feedback(.stop); returnToMetrics() }
        } else if ready {
            if held || lastRestSeconds == 0 {
                if held { feedback() }
                pickingRest = true
            } else {
                startRest(lastRestSeconds)
            }
        }
    }

    private func startRest(_ seconds: Int) {
        guard ready, !resting, store.update({ $0.startRest(seconds: seconds, at: .now) }) else { return }
        lastRestSeconds = seconds
        pickingRest = false
        feedback(.start)
        returnToMetrics()
    }

    private func togglePause() {
        guard acceptsTouch, workout.phase == .running else { return }
        let paused = draft.pausedAt == nil
        if store.update({ $0.setPaused(paused, at: Date()); return true }) {
            workout.setPaused(paused)
            feedback(paused ? .stop : .start)
            if page == .controls { returningFromPause = true }
        }
    }
}

import SwiftUI

private struct EditPanel<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let action: String
    let save: () async throws -> Void
    @ViewBuilder let content: () -> Content
    @State private var saving = false
    @State private var failure: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.headline).foregroundStyle(Ink.text)
                        .frame(width: 42, height: 42).background(Ink.control, in: Circle())
                }.accessibilityLabel("取消")
                Spacer()
                Text(title).font(.headline)
                Spacer()
                Button(action) {
                    saving = true
                    Task {
                        defer { saving = false }
                        do { try await save(); dismiss() }
                        catch { failure = error.localizedDescription }
                    }
                }.font(.subheadline.bold()).foregroundStyle(Ink.onAccent).padding(.horizontal, 18)
                    .frame(height: 38).background(Ink.accent, in: Capsule())
            }.padding(.horizontal, 20).padding(.vertical, 14)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) { content() }.padding(20)
            }.scrollDismissesKeyboard(.interactively)
        }
        .disabled(saving).interactiveDismissDisabled(saving)
        .background(Ink.panel.ignoresSafeArea()).foregroundStyle(Ink.text)
        .presentationDragIndicator(.visible).tint(Ink.accent)
        .alert("未能保存", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("知道了", role: .cancel) {}
        } message: { Text(failure ?? "") }
    }
}

private struct Choices<Value: Hashable>: View {
    let options: [Value]
    let columns: Int
    let label: (Value) -> String
    let selected: (Value) -> Bool
    let pick: (Value) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: columns), spacing: 9) {
            ForEach(options, id: \.self) { value in
                let active = selected(value)
                Button { pick(value) } label: {
                    Text(label(value)).font(.system(size: 13, weight: .medium))
                        .lineLimit(1).minimumScaleFactor(0.68).frame(maxWidth: .infinity, minHeight: 37)
                        .foregroundStyle(active ? Ink.accent : Ink.secondary)
                        .background(active ? Ink.accent.opacity(0.1) : Ink.control, in: Capsule())
                        .overlay(Capsule().strokeBorder(active ? Ink.accent.opacity(0.6) : Ink.text.opacity(0.08)))
                }.accessibilityAddTraits(active ? .isSelected : [])
            }
        }
    }
}

@MainActor
struct PostClimbSheet: View {
    @StateObject private var model: PostClimbViewModel
    let gyms: [GymRecord]
    @State private var target: String?
    @State private var mapping: [String: String] = [:]
    private let feelings = ["手指紧绷", "皮肤磨损", "肩背疲劳", "手腕不适", "肘部不适", "指节/滑车微痛"]

    init(document: SessionDocument, environment: AppEnvironment) {
        _model = StateObject(wrappedValue: PostClimbViewModel(document: document, editor: environment.store))
        gyms = environment.gyms.gyms.filter(\.isWorkoutGym)
    }

    var body: some View {
        EditPanel(title: "爬后补录", action: "保存", save: save) {
            HStack {
                Text("主观强度").bold()
                Text("sRPE").font(.footnote).foregroundStyle(Ink.muted)
                Spacer()
                if let rating = model.srpe {
                    Text("\(rating) / 10  ·  \(effort(rating))").font(.subheadline.bold()).foregroundStyle(Ink.accent)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 5), spacing: 9) {
                ForEach(1...10, id: \.self) { value in
                    let selected = model.srpe == value
                    Button { model.srpe = value } label: {
                        Text("\(value)").font(Ink.number(20)).frame(maxWidth: .infinity, minHeight: 48)
                            .foregroundStyle(selected ? Ink.onAccent : Ink.text)
                            .background(selected ? Ink.accent : Ink.control, in: Capsule())
                    }.accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            Button("清除评分") { model.srpe = nil }.font(.subheadline).foregroundStyle(Ink.accent)
            Divider()
            HStack { Text("身体感受").bold(); Spacer(); Text("选填 · 写入备注").font(.caption).foregroundStyle(Ink.muted) }
            Choices(options: feelings, columns: 3, label: { $0 }, selected: { value in
                model.notes.components(separatedBy: "\n").contains(value)
            }) { value in
                var lines = model.notes.components(separatedBy: "\n")
                if lines.contains(value) {
                    lines.removeAll { $0 == value }
                    model.notes = lines.joined(separator: "\n")
                } else {
                    model.notes += (model.notes.isEmpty || model.notes.hasSuffix("\n") ? "" : "\n") + value
                }
            }
            Text("备注").bold()
            TextField("记录感受或下次想试的动作", text: $model.notes, axis: .vertical)
                .lineLimit(3...8).font(.subheadline).padding(14)
                .background(Ink.canvas, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Ink.edge))
            gymPicker
        }.onChange(of: target) { _ in mapping.removeAll() }
    }

    private func effort(_ rating: Int) -> String {
        switch rating {
        case 1...2: return "轻松"
        case 3...4: return "适中"
        case 5...6: return "费力"
        case 7...8: return "吃力"
        default: return "极限"
        }
    }

    @ViewBuilder private var gymPicker: some View {
        let original = model.document.gymSnapshot
        let selected = gyms.first { $0.id == target }
        Text("所属岩馆").bold()
        Menu {
            Picker("所属岩馆", selection: $target) {
                Text(original.displayTitle).tag(nil as String?)
                ForEach(gyms.filter { $0.id != original.id }) { Text($0.displayTitle).tag(Optional($0.id)) }
            }
        } label: {
            HStack {
                Label(selected?.displayTitle ?? original.displayTitle, systemImage: "mappin.and.ellipse")
                    .foregroundStyle(Ink.text)
                Spacer()
                Text("更改  ›").foregroundStyle(Ink.accent)
            }.font(.subheadline)
        }
        if let selected {
            let codes = Set(model.document.payload.problems.map(\.gradeCode)).sorted()
            Text("色标不同须逐项指定。跨场共用的线路不能单场改馆。").font(.footnote).foregroundStyle(Ink.secondary)
            ForEach(codes, id: \.self) { code in
                let previous = original.gradeBands.first { $0.code == code }
                HStack {
                    BandDot(band: previous)
                    Text(previous?.shortTitle ?? code)
                    Spacer()
                    Picker("目标色标", selection: Binding(get: { mapping[code] }, set: { mapping[code] = $0 })) {
                        Text("匹配相同色标").tag(nil as String?)
                        ForEach(selected.sortedGradeBands) { Text($0.shortTitle).tag(Optional($0.code)) }
                    }.labelsHidden()
                }
            }
        }
    }

    private func save() async throws {
        model.gym = target.map { GymReassignment(targetGymID: $0, gradeMapping: mapping) }
        try await model.save()
    }
}

@MainActor
struct CorrectionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: AttemptEditorViewModel
    let event: TimelineEvent
    let store: PhoneStore
    @State private var styles: [ClimbStyle]
    @State private var techniques: [ClimbTechnique]
    @State private var grade: String?
    @State private var result: AttemptResult
    @State private var angle: WallAngle
    @State private var count: Int?
    @State private var history: TryTotal?
    @State private var removing = false
    @State private var error: String?

    init(document: SessionDocument, event: TimelineEvent, store: PhoneStore) {
        self.event = event
        self.store = store
        let problem = document.payload.problems.first { $0.id == event.problemID }
        _model = StateObject(wrappedValue: AttemptEditorViewModel(document: document, attemptID: event.id, editor: store))
        _styles = State(initialValue: problem?.styles ?? [])
        _techniques = State(initialValue: problem?.techniques ?? [])
        _angle = State(initialValue: event.angle)
        _grade = State(initialValue: event.band?.code)
        _result = State(initialValue: event.result)
    }

    var body: some View {
        EditPanel(title: event.isUndone ? "已撤回记录" : "修改记录", action: event.isUndone ? "恢复" : "保存", save: save) {
            HStack {
                Text(event.timestamp.phoneDate("HH:mm")).font(Ink.number(20))
                BandDot(band: event.band, size: 14)
                Text(event.band?.shortTitle ?? "未知色标").bold()
                Spacer()
                Text("线路 \(String(event.problemID.suffix(6)))").font(.caption.monospaced()).foregroundStyle(Ink.muted)
            }
            if event.isUndone {
                Text("\(event.attempts.description) · \(event.result == .sent ? "完攀" : "未完攀") · \(angle.chineseLabel)")
                Text("恢复后会重新计算本场统计与待续线路。").font(.subheadline).foregroundStyle(Ink.secondary)
            } else {
                fields
                Divider()
                Button("撤回这条记录", role: .destructive) { removing = true }
                    .foregroundStyle(Ink.danger).frame(maxWidth: .infinity, minHeight: 44)
            }
            if let error { Text(error).font(.footnote).foregroundStyle(Ink.warning) }
        }
        .task {
            do { history = try await store.historicalTries(problemID: event.problemID) }
            catch { self.error = error.localizedDescription }
        }
        .confirmationDialog("撤回后统计与待续线路会更新，仍可从时间轴恢复。", isPresented: $removing, titleVisibility: .visible) {
            Button("确认撤回", role: .destructive) {
                Task {
                    do { try await model.setUndone(true); dismiss() }
                    catch { self.error = error.localizedDescription }
                }
            }
        }
    }

    @ViewBuilder private var fields: some View {
        Text("色带").bold()
        let bands = model.document.gymSnapshot.sortedGradeBands
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: bands.count > 8 ? 5 : max(1, bands.count))) {
            ForEach(bands) { band in
                Button { grade = band.code } label: {
                    BandDot(band: band, size: 28).frame(width: 36, height: 42)
                        .overlay {
                            if grade == band.code {
                                Circle().strokeBorder(band.swatch, lineWidth: 2).frame(width: 36, height: 36)
                                Image(systemName: "checkmark").foregroundStyle(Color(vloadHex: band.textColorHex))
                            }
                        }
                }.accessibilityLabel(band.shortTitle).accessibilityAddTraits(grade == band.code ? .isSelected : [])
            }
        }
        Text("结果").bold()
        Picker("结果", selection: $result) {
            Text("完攀").tag(AttemptResult.sent)
            Text("未完攀").tag(AttemptResult.unfinished)
        }.pickerStyle(.segmented)
        HStack {
            Text("本次把数").bold()
            Spacer()
            let value = count ?? event.attempts.knownCount
            HStack(spacing: 8) {
                Button { count = max(1, value - 1) } label: { Image(systemName: "minus").frame(width: 44, height: 44) }
                    .disabled(value <= 1)
                Text(count.map(String.init) ?? event.attempts.display).font(Ink.number(22))
                    .frame(minWidth: 46).lineLimit(1).minimumScaleFactor(0.6)
                Button { count = value + 1 } label: { Image(systemName: "plus").frame(width: 44, height: 44) }
                    .disabled(value >= Int.max)
            }.foregroundStyle(Ink.accent).background(Ink.control, in: RoundedRectangle(cornerRadius: 13))
        }
        if !event.attempts.isExact && count == nil {
            Button("指定为 \(max(1, event.attempts.knownCount)) 把") { count = max(1, event.attempts.knownCount) }
        }
        if let history {
            Text("历史累计 \(history.description) · 含本次，保存后重算").font(.footnote).foregroundStyle(Ink.secondary)
        }
        Divider()
        Text("仰角").bold()
        Choices(options: WallAngle.allCases, columns: 5, label: { $0.chineseLabel }, selected: { $0 == angle }) { angle = $0 }
        tagHeader("风格")
        Choices(options: ClimbStyle.allCases, columns: 5, label: SessionAnalytics.styleLabel,
                selected: { styles.contains($0) }) { styles = toggle($0, in: styles) }
        tagHeader("技术")
        Choices(options: ClimbTechnique.allCases, columns: 5, label: SessionAnalytics.techniqueLabel,
                selected: { techniques.contains($0) }) { techniques = toggle($0, in: techniques) }
        Text("色带、仰角与标签会同时更新本场同线记录。跨场或已归档线路不能单场改色带和仰角。")
            .font(.footnote).foregroundStyle(Ink.muted)
    }

    private func tagHeader(_ title: String) -> some View {
        HStack { Text(title).bold(); Spacer(); Text("最多 2 项").font(.caption).foregroundStyle(Ink.muted) }
    }

    private func toggle<T: Equatable>(_ value: T, in items: [T]) -> [T] {
        if items.contains(value) { return items.filter { $0 != value } }
        return items.count < 2 ? items + [value] : items
    }

    private func save() async throws {
        if event.isUndone { try await model.setUndone(false); return }
        model.patch = AttemptPatch(gradeCode: grade == event.band?.code ? nil : grade,
                                   wallAngle: angle == event.angle ? nil : angle, attemptCount: count,
                                   result: result == event.result ? nil : result, styles: styles, techniques: techniques)
        try await model.save()
    }
}

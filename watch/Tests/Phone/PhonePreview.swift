import AppKit
import SwiftUI

/// Render the phone components at both widths with the isolated session fixture.
@MainActor
enum PhonePreview {
    static func render(to destination: URL) throws {
        _ = NSApplication.shared
        let fixture = PhoneFixtures.fixture()
        let document = PhoneFixtures.document(fixture.current)
        let history = fixture.previous.attempts[0]
        let analysis = try SessionAnalytics().analyze(document, earlierAttempts: [
            history.problemId: try SessionValidator.date(history.recordedAt)
        ])
        let item = try SessionListItem(id: document.id, gymID: document.gymSnapshot.id,
                                       gymSnapshot: document.gymSnapshot,
                                       startedAt: SessionValidator.date(fixture.current.session.startedAt),
                                       overview: analysis.overview, hasNotes: false, backup: .disabled)
        let prior = PhoneFixtures.document(fixture.previous)
        let previous = try SessionListItem(id: prior.id, gymID: prior.gymSnapshot.id, gymSnapshot: prior.gymSnapshot,
                                           startedAt: SessionValidator.date(fixture.previous.session.startedAt),
                                           overview: SessionAnalytics().analyze(prior, earlierAttempts: [:]).overview,
                                           hasNotes: false, backup: .disabled)
        try renderImage(columns { journal(item, previous: previous) },
                        to: destination.deletingLastPathComponent().appendingPathComponent("journal-layout.png"), scale: 1)
        try renderImage(columns { detail(document, analysis: analysis) }, to: destination, scale: 1)
        try renderImage(columns { recapColumn },
                        to: destination.deletingLastPathComponent().appendingPathComponent("recap-layout.png"), scale: 1)
    }

    private static func columns<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let column = content()
        return HStack(alignment: .top, spacing: 16) {
            ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
                ForEach([393, 320], id: \.self) { width in
                    column.padding(20).frame(width: CGFloat(width))
                        .foregroundStyle(Ink.text).tint(Ink.accent).background(Ink.canvas)
                        .environment(\.colorScheme, scheme)
                }
            }
        }.environment(\.locale, Locale(identifier: "zh_CN"))
    }

    private static func journal(_ item: SessionListItem, previous: SessionListItem) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                Text("训练").pageTitle()
                Spacer()
                Image(systemName: "line.3.horizontal.decrease.circle").font(.title2).frame(width: 44, height: 44)
                Label("写手记", systemImage: "square.and.pencil").font(.subheadline.weight(.semibold)).foregroundStyle(Ink.accent)
            }
            VStack(alignment: .leading, spacing: 14) {
                SessionHeader(gym: item.gymSnapshot.displayTitle, start: item.startedAt, overview: item.overview)
                Divider()
                HStack {
                    Label("开始复盘", systemImage: "square.and.pencil").font(.headline).foregroundStyle(Ink.accent)
                    Spacer()
                    Text("补评分").font(.subheadline.weight(.medium)).foregroundStyle(Ink.secondary)
                }.frame(minHeight: 44)
            }.padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 6)
                .background(Ink.answer, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(previous.startedAt.phoneDate("yyyy年M月")).font(.headline)
                JournalRow(item: previous)
            }.padding(.top, 12)
            Divider()
            Text("待续").pageTitle()
            RelayRow(band: item.overview.highestSentBand, grade: item.overview.highestSentBand?.shortTitle ?? "未知",
                     angle: "直壁", gym: item.gymSnapshot.displayTitle, tries: previous.overview.totalTries.description,
                     last: previous.startedAt)
            Divider()
            Text("我的").pageTitle()
            MetricStrip(entries: [("2", "训练场次"), ("12", "有效记录"), ("1", "岩馆")])
            SettingGroup {
                SettingRow(title: "复盘与订阅", icon: "text.bubble", value: "GPT-6.3")
                Divider().padding(.leading, 37)
                SettingRow(title: "备注类别", icon: "tag")
            }
            SettingGroup {
                SettingRow(title: "整库备份与恢复", icon: "folder", value: "12/19")
                Divider().padding(.leading, 37)
                SettingRow(title: "Windows 备份", icon: "desktopcomputer", value: "已关闭")
            }
        }
    }

    private static func detail(_ document: SessionDocument, analysis: SessionAnalysis) -> some View {
        let events = analysis.timeline.filter { !$0.isUndone }
        return VStack(alignment: .leading, spacing: 22) {
            ReviewSummary(document: document, overview: analysis.overview)
            BlockHeading("难度分布", "9 条线路")
            GradePanel(rows: analysis.gradeBands, selected: .constant("red"))
            BlockHeading("时间轴", "11 条有效")
            VStack(spacing: 0) {
                ForEach(events.indices, id: \.self) { index in
                    TimelineRow(event: events[index], gap: index + 1 < events.count ? events[index + 1].gapSincePreviousSec : nil)
                }
            }
            BlockHeading("地形与技术", "按线路去重")
            ProfilePanel(profile: analysis.profile)
            BlockHeading("时间与消耗")
            TrainingTimes(overview: analysis.overview)
        }
    }

    private static var recapColumn: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Text("训练复盘").font(.title.bold())
                Spacer()
                Label("听五问", systemImage: "play.fill").pill(active: true)
            }
            RecapQuestions(questions: RecapGuide.basic)
            RecapAnswer(text: "右脚外侧踩点，髋就能贴进去了。")
            Button("确认保存") {}.buttonStyle(PhoneAction())
            Divider()
            Text("备注类别").pageTitle()
            SettingGroup { CategoryRow(name: "攀岩鞋", count: 6) }
            BlockHeading("候选")
            SettingGroup { CategoryRow(name: "鞋子脚感", count: 2) }
            CategoryEmpty()
        }
    }

    private static func renderImage<V: View>(_ view: V, to destination: URL, scale: CGFloat) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        guard let image = renderer.cgImage,
              let bytes = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw PhoneStoreError.invalid("Unable to draw phone preview")
        }
        try bytes.write(to: destination)
    }
}

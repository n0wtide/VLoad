import AppKit
import SwiftUI

/// Exercise the phone's real summary and timeline views with §7.9 data only.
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
        let events = analysis.timeline.filter { !$0.isUndone }
        let sheet = HStack(alignment: .top, spacing: 24) {
            ForEach([320, 393], id: \.self) { width in
                VStack(spacing: 16) {
                    SessionCard(item: item)
                    ReviewSummary(document: document, overview: analysis.overview)
                    BlockHeading("色带战绩", "9 条线路")
                    GradePanel(rows: analysis.gradeBands, selected: .constant(nil))
                    BlockHeading("时间轴", "11 条有效")
                    VStack(spacing: 0) {
                        ForEach(events.indices, id: \.self) { index in
                            TimelineRow(event: events[index], gap: index + 1 < events.count ? events[index + 1].gapSincePreviousSec : nil)
                        }
                    }
                    BlockHeading("地形与技术", "按线路去重")
                    ProfilePanel(profile: analysis.profile)
                }.padding(16).frame(width: CGFloat(width)).background(Ink.canvas)
            }
        }.padding(12).foregroundStyle(Ink.text).tint(Ink.accent)
            .environment(\.colorScheme, .dark).environment(\.locale, Locale(identifier: "zh_CN"))
            .background(Color.black)
        try renderImage(sheet, to: destination, scale: 2)
        let recap = HStack(alignment: .top, spacing: 16) {
            ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
                ForEach([320, 393], id: \.self) { width in
                    recapColumn.frame(width: CGFloat(width))
                        .foregroundStyle(Ink.text).tint(Ink.accent)
                        .background(Ink.canvas)
                        .environment(\.colorScheme, scheme)
                }
            }
        }.environment(\.locale, Locale(identifier: "zh_CN"))
        try renderImage(recap, to: destination.deletingLastPathComponent().appendingPathComponent("recap-layout.png"), scale: 1)
    }

    private static var recapColumn: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("我的").font(.largeTitle.bold())
            SettingGroup {
                SettingRow(title: "复盘与订阅", icon: "text.bubble.fill", value: "GPT-6.3", emphasized: true)
                Divider().padding(.leading, 37)
                SettingRow(title: "备注类别", icon: "tag.fill", emphasized: true)
            }
            Text("备注类别").font(.largeTitle.bold())
            CategoryRow(name: "攀岩鞋", count: 6)
            Text("候选").font(.title3.bold())
            CategoryRow(name: "鞋子脚感", count: 2)
            CategoryEmpty()
            Text("训练复盘").font(.largeTitle.bold())
            RecapQuestions(questions: RecapGuide.basic)
            Text("右脚外侧踩点，髋就能贴进去了。").padding().background(Ink.answer, in: RoundedRectangle(cornerRadius: 19))
            Button("确认保存") {}.buttonStyle(PhoneAction())
        }.padding(20)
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

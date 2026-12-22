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
                    BlockHeading("训练复盘", "基础五问")
                    VStack(spacing: 14) {
                        ForEach(RecapGuide.basic.indices, id: \.self) { i in
                            RecapQuestionRow(number: i + 1, question: RecapGuide.basic[i])
                        }
                    }.phoneCard()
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
        }.padding(12).foregroundStyle(Ink.white).tint(Ink.accent)
            .environment(\.colorScheme, .dark).environment(\.locale, Locale(identifier: "zh_CN"))
            .background(Color.black)
        let renderer = ImageRenderer(content: sheet)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let bytes = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw PhoneStoreError.invalid("Unable to draw phone preview")
        }
        try bytes.write(to: destination)
    }
}

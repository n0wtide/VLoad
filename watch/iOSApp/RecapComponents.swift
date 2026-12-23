import SwiftUI

struct SettingRow: View {
    let title: String
    var icon: String? = nil
    var value: String? = nil
    var emphasized = false

    var body: some View {
        HStack(spacing: 13) {
            if let icon {
                Image(systemName: icon).frame(width: 24)
                    .foregroundStyle(emphasized ? Ink.accent : Ink.secondary)
            }
            Text(title).foregroundStyle(Ink.text).layoutPriority(1)
            Spacer(minLength: 0)
            if let value {
                Text(value).font(.subheadline).foregroundStyle(Ink.secondary)
                    .lineLimit(2).multilineTextAlignment(.trailing)
            }
            Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Ink.muted)
        }.frame(minHeight: 58).contentShape(Rectangle())
    }
}

struct SettingGroup<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.horizontal, 17).phoneCard(0)
    }
}

struct RecapQuestions: View {
    let questions: [String]
    var body: some View {
        VStack(spacing: 0) {
            ForEach(questions.indices, id: \.self) { index in
                if index > 0 { Divider().padding(.leading, 42) }
                RecapQuestionRow(number: index + 1, question: questions[index])
                    .padding(.vertical, 15).frame(minHeight: 66)
            }
        }.padding(.horizontal, 4)
    }
}

struct CategoryProgress: View {
    let count: Int
    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { index in
                Capsule().fill(index < count ? Ink.accent : Ink.muted.opacity(0.3))
                    .frame(maxWidth: .infinity).frame(height: 5)
            }
        }.accessibilityElement(children: .ignore).accessibilityLabel("已确认 \(count) 场，共需 3 场")
    }
}

struct CategoryRow: View {
    let name: String
    let count: Int
    var body: some View {
        HStack(spacing: 14) {
            Text(name).font(.body.weight(.medium)).foregroundStyle(Ink.text)
            Spacer(minLength: 0)
            if count < 3 {
                CategoryProgress(count: count).frame(width: 64)
                Text("\(count)/3").font(Ink.number(15, .medium)).accessibilityHidden(true)
            } else {
                Text("\(count) 场").font(.subheadline)
            }
            Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Ink.muted)
        }.foregroundStyle(Ink.secondary).frame(minHeight: 66).contentShape(Rectangle())
    }
}

struct CategoryEmpty: View {
    var body: some View {
        VStack(spacing: 32) {
            ZStack {
                ForEach(0..<3, id: \.self) { index in
                    VStack(alignment: .leading, spacing: 13) {
                        Circle().fill(index == 2 ? Ink.accent : Ink.muted).frame(width: 12, height: 12)
                        Capsule().frame(width: 105, height: 5)
                        Capsule().frame(width: 72, height: 5)
                    }.foregroundStyle(Ink.muted.opacity(0.55)).padding(20)
                        .background(index == 2 ? Ink.panel : Ink.control, in: RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Ink.canvas, lineWidth: 4))
                        .offset(x: CGFloat(1 - index) * 16, y: CGFloat(index - 1) * 24)
                }
                Image(systemName: "tag.fill").foregroundStyle(Ink.onAccent)
                    .frame(width: 52, height: 52).background(Ink.accent, in: Circle()).offset(x: 49, y: 55)
            }.frame(height: 174).accessibilityHidden(true)
            Text("同类备注在 3 场训练中确认后\n会自动归类")
                .foregroundStyle(Ink.secondary).multilineTextAlignment(.center).lineSpacing(4)
        }.frame(maxWidth: .infinity)
    }
}

import SwiftUI

struct SettingRow: View {
    let title: String
    var icon: String? = nil
    var value: String? = nil

    var body: some View {
        HStack(spacing: 13) {
            if let icon {
                Image(systemName: icon).frame(width: 24)
                    .foregroundStyle(Ink.secondary)
            }
            Text(title).foregroundStyle(Ink.text).layoutPriority(1)
            Spacer(minLength: 0)
            if let value {
                Text(value).font(.subheadline).foregroundStyle(Ink.secondary)
                    .lineLimit(2).multilineTextAlignment(.trailing)
            }
            RowChevron()
        }.frame(minHeight: 56).contentShape(Rectangle())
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
        VStack(alignment: .leading, spacing: 20) {
            ForEach(questions.indices, id: \.self) { index in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(String(format: "%02d", index + 1)).font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Ink.accent)
                    Text(questions[index]).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }.accessibilityElement(children: .combine)
            }
        }
    }
}

struct RecapAnswer: View {
    let text: String

    var body: some View {
        Text(text).lineSpacing(4).multilineTextAlignment(.leading).padding(14)
            .background(Ink.answer, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.leading, 30).frame(maxWidth: .infinity, alignment: .trailing)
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
            RowChevron()
        }.foregroundStyle(Ink.secondary).frame(minHeight: 66).contentShape(Rectangle())
    }
}

struct CategoryEmpty: View {
    var body: some View {
        EmptyPanel(symbol: "tag", title: "暂无备注类别", message: "在三场训练中确认同类备注后，自动归类。")
    }
}

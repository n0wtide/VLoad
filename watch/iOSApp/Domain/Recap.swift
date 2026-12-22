import Foundation

struct RecapMessage: Codable, Equatable, Identifiable {
    enum Kind: String, Codable { case checklist, user, question, summary, inference }
    var id = UUID()
    let kind: Kind
    var text: String
    var model: String?
    var created = Date()
}

struct RecapObservation: Codable, Equatable, Identifiable {
    static let topics = ["训练意图", "实际训练", "主观总结", "技术体会", "附加训练", "身体感受", "恢复记录", "备注"]
    enum Recovery: String, Codable, CaseIterable {
        case unknown = "未提及", fine = "明确无不适", ongoing = "仍有感受", resolved = "已经恢复"
    }
    var id = UUID()
    var topic = "备注"
    var text: String
    var source: UUID
    var target: String?
    var candidate = ""
    var meaning = ""
    var recovery: Recovery = .unknown
    var confirmed = false
}

struct Recap: Codable, Equatable, Identifiable {
    enum State: String, Codable { case draft = "草稿", skipped = "已跳过", confirmed = "已确认" }
    var id = UUID()
    var session: String?
    var created = Date()
    var revision: Int64 = 0
    var state: State = .draft
    var messages = [RecapMessage]()
    var observations = [RecapObservation]()
    var summary = ""
    var input = ""
    var testOnly = false

    var userMessages: [RecapMessage] { messages.filter { $0.kind == .user } }
    var title: String {
        if !summary.isEmpty { return summary }
        if !input.isEmpty { return input }
        return userMessages.first?.text ?? state.rawValue
    }

    mutating func keepInput() {
        if !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            messages.append(RecapMessage(kind: .user, text: input))
            input = ""
        }
    }

    mutating func assignSession(_ id: String?) {
        // Only observations tied to a known source session can follow a correction.
        // An empty target is an explicit pending decision, even on an unlinked draft.
        if let previous = session {
            for i in observations.indices where observations[i].target == previous {
                observations[i].target = id
            }
        }
        session = id
    }

    mutating func confirm() {
        keepInput()
        guard session != nil, !userMessages.isEmpty else { return }
        state = .confirmed
        for i in observations.indices {
            observations[i].confirmed = observations[i].target != nil && !observations[i].text.isEmpty
        }
    }

    func validate(sessions: Set<String>) throws {
        let authors = Set(userMessages.map(\.id))
        guard revision > 0, revision < Int64.max,
              session.map(sessions.contains) ?? true,
              state != .confirmed || (session != nil && !authors.isEmpty),
              Set(messages.map(\.id)).count == messages.count,
              Set(observations.map(\.id)).count == observations.count,
              observations.allSatisfy({ item in
                  authors.contains(item.source) && RecapObservation.topics.contains(item.topic) &&
                  (item.target.map(sessions.contains) ?? true) &&
                  (!item.confirmed || (state == .confirmed && item.target != nil && !item.text.isEmpty))
              }) else { throw PhoneStoreError.invalid("复盘场次、版本或原文引用无效") }
    }
}

struct RecapCategory: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var aliases = [String]()
    var hidden = false
    var revision: Int64 = 1
    var keys: Set<String> { Set(([name] + aliases).map(Self.key)) }

    static func key(_ name: String) -> String {
        name.filter { !$0.isWhitespace }.lowercased()
    }
}

struct RecapLibrary: Codable, Equatable {
    var entries = [Recap]()
    var categories = [RecapCategory]()
    var tests = [String]()

    func validate(sessions: Set<String>) throws {
        guard Set(entries.map(\.id)).count == entries.count,
              Set(categories.map(\.id)).count == categories.count,
              Set(tests).count == tests.count, Set(tests).isSubset(of: sessions)
        else { throw PhoneStoreError.invalid("复盘备份包含重复或未知记录") }
        var keys = Set(RecapObservation.topics.map(RecapCategory.key))
        for category in categories {
            guard category.revision > 0, category.revision < Int64.max, !category.keys.contains(""),
                  category.keys.isDisjoint(with: keys) else { throw PhoneStoreError.invalid("类别名称无效或重复") }
            keys.formUnion(category.keys)
        }
        for entry in entries { try entry.validate(sessions: sessions) }
    }

    func sorted() -> Self {
        Self(entries: entries.sorted { $0.id.uuidString < $1.id.uuidString },
             categories: categories.sorted { $0.id.uuidString < $1.id.uuidString }, tests: tests.sorted())
    }

    func personal(_ entry: Recap) -> Bool {
        !entry.testOnly && entry.session.map { !tests.contains($0) } == true
    }

    func linked(to session: String) -> [Recap] {
        entries.filter { entry in
            entry.session == session || entry.observations.contains { $0.confirmed && $0.target == session }
        }.sorted { $0.created > $1.created }
    }
}

struct RecapSession: Identifiable {
    let id: String
    let date: Date
    let gym: String
    let test: Bool
}

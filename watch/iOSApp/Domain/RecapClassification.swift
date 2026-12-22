import Foundation

struct CategoryEvidence: Identifiable {
    let id: UUID
    let session: String
    let original: String
    let meaning: String
    let candidate: String
}

extension RecapLibrary {
    var evidence: [CategoryEvidence] {
        entries.filter { personal($0) && $0.state == .confirmed }.flatMap { entry in
            entry.observations.compactMap { item -> CategoryEvidence? in
                let key = RecapCategory.key(item.candidate)
                guard item.confirmed, item.topic == "备注", !key.isEmpty,
                      !RecapObservation.topics.map(RecapCategory.key).contains(key),
                      let id = item.target, !tests.contains(id),
                      let source = entry.userMessages.first(where: { $0.id == item.source }) else { return nil }
                return CategoryEvidence(id: item.id, session: id, original: source.text,
                                        meaning: item.meaning, candidate: item.candidate)
            }
        }
    }

    func supporting(_ category: RecapCategory) -> [CategoryEvidence] {
        evidence.filter { category.keys.contains(RecapCategory.key($0.candidate)) }
    }

    func count(_ category: RecapCategory) -> Int { Set(supporting(category).map(\.session)).count }

    func isEstablished(_ category: RecapCategory) -> Bool { !category.hidden && count(category) >= 3 }

    mutating func discoverCategories() {
        var known = Set(categories.flatMap(\.keys))
        for item in evidence where known.insert(RecapCategory.key(item.candidate)).inserted {
            categories.append(RecapCategory(name: item.candidate.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
    }

    mutating func rename(_ id: UUID, to name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 32, let i = categories.firstIndex(where: { $0.id == id })
        else { throw PhoneStoreError.invalid("请输入 1 到 32 个字的类别名称") }
        let previous = categories[i].name
        if !categories[i].aliases.contains(previous) { categories[i].aliases.append(previous) }
        categories[i].name = trimmed
        categories[i].revision += 1
    }

    mutating func merge(_ id: UUID, into destination: UUID) throws {
        guard id != destination, let source = categories.first(where: { $0.id == id }),
              let i = categories.firstIndex(where: { $0.id == destination }) else { throw PhoneStoreError.staleRevision }
        categories[i].aliases += [source.name] + source.aliases
        categories[i].revision += 1
        categories.removeAll { $0.id == id }
    }
}

extension PhoneStore {
    func updateCategories(_ categories: [RecapCategory], replacing previous: [RecapCategory]) throws -> RecapLibrary {
        try database.transaction {
            let old = try recaps()
            guard old.categories == previous else { throw PhoneStoreError.staleRevision }
            var library = old
            library.categories = categories
            try library.validate(sessions: Set(recapSessions().map(\.id)))
            for item in previous where !categories.contains(where: { $0.id == item.id }) {
                try database.execute("DELETE FROM recap_categories WHERE id = ?", [.text(item.id.uuidString)])
            }
            try database.installRecaps(library, over: old)
            try database.bumpRevision()
            return library.sorted()
        }
    }
}

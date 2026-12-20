
import Combine
import Foundation

@MainActor
final class LibraryViewModel: ObservableObject {
    @Published var query = SessionQuery()
    @Published private(set) var items: [SessionListItem] = []
    @Published private(set) var nextCursor: SessionCursor?
    @Published private(set) var error: String?

    private let repository: any SessionRepository
    private var request = UUID()

    init(repository: any SessionRepository) { self.repository = repository }

    func refresh() async { await load(append: false) }

    func loadMore() async {
        guard nextCursor != nil else { return }
        await load(append: true)
    }

    private func load(append: Bool) async {
        let id = UUID()
        request = id
        var filters = query
        filters.cursor = append ? nextCursor : nil
        if !append {
            // Retain the number of loaded pages when background receipts change a badge.
            filters.limit = max(filters.limit, items.count)
        }
        do {
            let page = try await repository.list(filters)
            guard request == id else { return }
            items = append ? items + page.items : page.items
            nextCursor = page.nextCursor
            error = nil
        } catch {
            if request == id { self.error = error.localizedDescription }
        }
    }
}

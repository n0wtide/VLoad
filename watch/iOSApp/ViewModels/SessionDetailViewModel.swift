
import Combine
import Foundation

@MainActor
final class SessionDetailViewModel: ObservableObject {
    enum State {
        case loading
        case loaded(SessionDocument, SessionAnalysis)
        case failed(String)
    }

    @Published private(set) var state: State = .loading
    @Published private(set) var heartRate: HeartRateSeriesState = .notRequested
    private let store: PhoneStore
    private let provider: any HeartRateProviding
    private var request = UUID()

    init(store: PhoneStore, provider: any HeartRateProviding) {
        self.store = store
        self.provider = provider
    }

    func refresh(id: String) async {
        let token = UUID()
        request = token
        do {
            let (document, analysis) = try await store.analyzeSession(id)
            guard request == token else { return }
            state = .loaded(document, analysis)
        } catch {
            if request == token { state = .failed(error.localizedDescription) }
        }
    }

    func loadHeartRate() async {
        guard case .loaded(let document, _) = state,
              let start = VLoadDateCodec.date(document.payload.session.startedAt),
              let end = document.payload.session.endedAt.flatMap(VLoadDateCodec.date) else { return }
        let token = request
        heartRate = .loading
        let series = await provider.series(from: start, to: end)
        if request == token { heartRate = series }
        else if heartRate == .loading { heartRate = .notRequested }
    }
}

import SwiftUI
import WatchKit

@MainActor
final class ClimbProbeWatchDelegate: NSObject, WKApplicationDelegate {
    let workout = ClimbWorkoutManager()
    let store = WatchSessionStore()

    override init() {
        super.init()
        workout.pauseChanged = { [weak self] paused, date in
            guard let store = self?.store, let draft = store.draft,
                  draft.endedAt == nil, (draft.pausedAt != nil) != paused else { return }
            store.update { $0.setPaused(paused, at: date); return true }
        }
    }

    nonisolated func applicationDidFinishLaunching() {
        Task { @MainActor in
            if store.draft != nil { recoverWorkout() }
        }
    }

    nonisolated func handleActiveWorkoutRecovery() {
        Task { @MainActor in recoverWorkout() }
    }

    private func recoverWorkout() {
        if let summary = store.draft?.summary {
            store.complete(summary)
            return
        }

        workout.recoverActiveWorkout(
            startedAt: store.draft?.startedAt, endedAt: store.draft?.endedAt, save: store.complete
        )
    }
}

@main
@MainActor
struct ClimbProbeWatchApp: App {
    @WKApplicationDelegateAdaptor(ClimbProbeWatchDelegate.self) private var lifecycle
    @StateObject private var location = WatchLocationMatcher()

    var body: some Scene {
        WindowGroup {
            ContentView(workout: lifecycle.workout, store: lifecycle.store, location: location)
        }
    }
}

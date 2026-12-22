import UIKit
import UserNotifications
import SwiftUI

struct RecapDestination: Identifiable {
    let entry: Recap
    var id: UUID { entry.id }
}

@MainActor
final class RecapNotifications: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = RecapNotifications()
    @Published var destination: RecapDestination?
    private var pendingTap: String?
    private var store: PhoneStore?
    private var worker: Task<Void, Never>?
    private var queued = false
    private var retry = false

    func start(_ store: PhoneStore) {
        self.store = store
        if let pendingTap { open(pendingTap) }
    }

    func requestPermission() {
        Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
    }

    func received(_ id: String, store: PhoneStore) {
        Task {
            try? await store.scheduleGuide(id)
            resume(store, foreground: false)
        }
    }

    func resume(_ store: PhoneStore, foreground: Bool) {
        if foreground { PlanSession.shared.reload() }
        if worker != nil {
            queued = true
            retry = retry || foreground
            return
        }
        retry = foreground
        worker = Task {
            let app = UIApplication.shared
            let background = app.beginBackgroundTask(withName: "VLoad recap") { [weak self] in
                Task { @MainActor in self?.worker?.cancel() }
            }
            defer {
                if background != .invalid { app.endBackgroundTask(background) }
                worker = nil
                if queued && !Task.isCancelled { resume(store, foreground: retry) }
            }
            repeat {
                queued = false
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                if Task.isCancelled { return }
                if queued { continue }
                let plan = PlanSession.shared
                let shouldRetry = retry
                retry = false
                guard let since = plan.automaticSince,
                      let id = try? await store.claimGuide(retry: shouldRetry, enabledAt: since) else { return }
                do {
                    let context = try await store.recapContext(id)
                    guard try await store.guideState(id) == "running" else { continue }
                    try Task.checkCancellation()
                    let model = plan.model
                    guard plan.automaticSince == since else { throw PlanError.denied }
                    let questions = try RecapGuide.decode(await plan.reply(context.guidePrompt))
                    try Task.checkCancellation()
                    if try await store.completeGuide(id, questions: questions, model: model) {
                        await notify(id, store: store)
                    }
                } catch {
                    let recoverable = error is URLError || error is CancellationError ||
                        (error as? PlanError) == .busy || (error as? PlanError) == .interrupted
                    try? await store.failGuide(id, retry: recoverable)
                }
            } while queued
        }
    }

    private func notify(_ id: String, store: PhoneStore) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized, (try? await store.guideState(id)) == "ready" else { return }
        let content = UNMutableNotificationContent()
        content.title = "复盘清单已准备好"
        content.body = "轻点开始训练复盘"
        content.userInfo = ["recap": id]
        content.sound = .default
        try? await center.add(UNNotificationRequest(identifier: "recap." + id, content: content, trigger: nil))
        if (try? await store.guideState(id)) != "ready" { clear(id) }
    }

    func clear(_ id: String) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["recap." + id])
        center.removeDeliveredNotifications(withIdentifiers: ["recap." + id])
    }

    private func open(_ id: String) {
        guard let store else { pendingTap = id; return }
        pendingTap = nil
        Task {
            guard (try? await store.guideState(id)) == "ready",
                  let library = try? await store.recaps(), !library.tests.contains(id),
                  !library.entries.contains(where: { $0.session == id }) else { return }
            destination = RecapDestination(entry: Recap(session: id))
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        if let id = response.notification.request.content.userInfo["recap"] as? String {
            Task { @MainActor in self.open(id) }
        }
        completionHandler()
    }
}

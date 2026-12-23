
import SwiftUI
import UserNotifications

@main
@MainActor
struct ClimbProbeApp: App {
    init() {
        UNUserNotificationCenter.current().delegate = RecapNotifications.shared
    }
    @AppStorage("phone.appearance") private var appearance = PhoneAppearance.system
    @State private var sync: iOSSyncCoordinator?
    @State private var recoveryError: String?
    @StateObject private var location = iOSLocationHelper()

    var body: some Scene {
        WindowGroup {
            Group {
                if let sync {
                    ContentView(sync: sync, location: location)
                        .task { await sync.start() }
                } else if let recoveryError {
                    VStack(spacing: 12) {
                        Text("本机训练库需要恢复").font(.headline)
                        Text(recoveryError).font(.footnote)
                        Button("重新打开") { Task { await open() } }
                    }
                    .padding()
                } else {
                    ProgressView("正在打开本机训练库")
                }
            }
            .preferredColorScheme(appearance.scheme)
            .tint(Ink.accent)
            .task { if sync == nil && recoveryError == nil { await open() } }
        }
    }

    private func open() async {
        do {
            let environment = try await AppEnvironment.open()
            RecapNotifications.shared.start(environment.store)
            location.updateGyms(try await environment.store.gyms())
            sync = iOSSyncCoordinator(environment: environment)
            recoveryError = nil
        } catch {
            recoveryError = error.localizedDescription
        }
    }
}

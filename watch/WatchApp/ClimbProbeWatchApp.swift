import SwiftUI

@main
struct ClimbProbeWatchApp: App {
    @StateObject private var probeManager = HealthProbeManager()

    var body: some Scene {
        WindowGroup {
            ContentView(manager: probeManager)
        }
    }
}

import SwiftUI

@main
@MainActor
struct ClimbProbeApp: App {
    @StateObject private var sync = iOSSyncCoordinator()
    @StateObject private var location = iOSLocationHelper()

    var body: some Scene {
        WindowGroup {
            ContentView(sync: sync, location: location)
        }
    }
}

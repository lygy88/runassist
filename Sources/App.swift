import SwiftUI

@main
struct RunAssistantApp: App {
    @StateObject private var capture = RunnerCaptureManager.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(capture)
        }
    }
}

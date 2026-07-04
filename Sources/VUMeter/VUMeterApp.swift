import SwiftUI

@main
struct VUMeterApp: App {
    init() {
        PreviewRenderer.runIfRequested()
        Diagnostics.runIfRequested()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
    }
}

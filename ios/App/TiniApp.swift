import SwiftUI

@main
struct TiniApp: App {
    @Environment(\.scenePhase) private var phase
    init() { if Demo.on { Demo.run() } }
    var body: some Scene {
        WindowGroup {
            WebScreen().ignoresSafeArea().background(Color.black).preferredColorScheme(.dark).persistentSystemOverlays(.hidden)
        }
        .onChange(of: phase, initial: true) { _, now in
            if now == .active { Engine.shared.foreground() }
        }
    }
}

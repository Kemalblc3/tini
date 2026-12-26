import ActivityKit
import SwiftUI

/// Uygulama kapatılınca (uygulama değiştiricide yukarı atılınca) kart da kapanır
final class AppDelegate: NSObject, UIApplicationDelegate {
    func applicationWillTerminate(_ application: UIApplication) { Self.endAll() }

    /// Süreç ölmeden bitsin diye bekler
    static func endAll() {
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            for item in Activity<TiniAttributes>.activities { await item.end(nil, dismissalPolicy: .immediate) }
            done.signal()
        }
        _ = done.wait(timeout: .now() + 3)
    }
}

@main
struct TiniApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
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

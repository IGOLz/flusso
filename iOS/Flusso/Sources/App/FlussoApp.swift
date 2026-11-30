import SwiftUI
import UIKit

@main
struct FlussoApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase
    @State private var wasActive = false

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(.accentColor)
                .onOpenURL { url in
                    // Opened from another app (the keyboard) vs. already in front.
                    model.handle(url: url, appWasActive: wasActive)
                }
                .onAppear {
                    delegate.model = model
                    #if DEBUG
                    TestHooks.run(model: model)
                    #endif
                }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                model.refreshStatus()
                // Let onOpenURL (delivered around activation) see the previous state first.
                Task { @MainActor in wasActive = true }
            case .background:
                wasActive = false
                // Drops in-app starts still waiting for the microphone and
                // cancels an in-app dictation without a keyboard session.
                model.session.didEnterBackground()
            default:
                wasActive = false
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    weak var model: AppModel?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // Reconnect the background download session at every launch, also
        // a background relaunch with no UI, before any session event arrives.
        if !LaunchOptions.demo { _ = ModelStore.shared }
        return true
    }

    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        guard identifier == ModelStore.sessionID, !LaunchOptions.demo else {
            completionHandler()
            return
        }
        // Called by the store once the finished download is staged on disk
        // and verified (or recorded for verification at the next launch).
        ModelStore.shared.backgroundCompletion = completionHandler
    }
}

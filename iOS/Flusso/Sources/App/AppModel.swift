import AVFoundation
import Foundation
import Observation
import UIKit

/// Launch arguments (also settable as user defaults):
/// - `-FlussoDemo YES`: finished, ready state with sample history and stats,
///   no onboarding, nothing written to disk (App Store screenshots).
/// - `-FlussoOnboardingPage <n>`: open onboarding at page n (0-based).
/// - DEBUG only: `-FlussoTranscribeWAV <path>` and `-FlussoFakeMicWAV <path>`
///   (see TestHooks.swift).
enum LaunchOptions {
    static var demo: Bool { UserDefaults.standard.bool(forKey: "FlussoDemo") }

    static var onboardingPage: Int? {
        guard UserDefaults.standard.object(forKey: "FlussoOnboardingPage") != nil else { return nil }
        return UserDefaults.standard.integer(forKey: "FlussoOnboardingPage")
    }
}

enum AppTab: Hashable {
    case home, history, settings
}

@Observable
final class AppModel {
    let demo: Bool
    let settings: Settings
    let history: HistoryStore
    let models: ModelStore
    let transcriber: Transcriber
    let session: DictationSession

    var tab: AppTab = .home
    var showOnboarding: Bool
    var onboardingPage: Int
    private(set) var micPermission: AVAudioApplication.recordPermission = .undetermined
    /// Flusso Keyboard has run with Full Access at least once.
    private(set) var keyboardReady = false

    init() {
        let demo = LaunchOptions.demo
        self.demo = demo
        if demo {
            let defaults = UserDefaults(suiteName: "dev.igol.flusso.demo") ?? .standard
            defaults.removePersistentDomain(forName: "dev.igol.flusso.demo")
            settings = Settings(defaults: defaults)
            settings.dictionary = DemoData.dictionary
            settings.snippets = DemoData.snippets
        } else {
            settings = Settings()
        }
        history = HistoryStore(demo: demo)
        // The app delegate created the shared store at launch (background
        // download events); demo mode gets its own, never touching disk.
        models = demo ? ModelStore(demo: true) : ModelStore.shared
        transcriber = Transcriber(settings: settings, demo: demo)
        session = DictationSession(settings: settings, transcriber: transcriber, history: history, demo: demo)

        if let page = LaunchOptions.onboardingPage {
            showOnboarding = true
            onboardingPage = page
        } else {
            showOnboarding = !demo && !settings.onboardingDone
            onboardingPage = 0
        }

        models.onReady = { [weak self] in self?.transcriber.loadIfAvailable() }
        transcriber.loadIfAvailable()
        refreshStatus()
    }

    func refreshStatus() {
        if demo {
            micPermission = .granted
            keyboardReady = true
            return
        }
        micPermission = AVAudioApplication.shared.recordPermission
        keyboardReady = SessionChannel.read(KeyboardPresence.self, from: KeyboardPresence.file) != nil
    }

    var isReady: Bool {
        micPermission == .granted && models.isReady && keyboardReady
    }

    func requestMicrophone() async {
        _ = await AVAudioApplication.requestRecordPermission()
        refreshStatus()
    }

    func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    func finishOnboarding() {
        settings.onboardingDone = true
        showOnboarding = false
        onboardingPage = 0
        refreshStatus()
    }

    func replayOnboarding() {
        replayOnboardingAt(page: 0)
    }

    func replayOnboardingAt(page: Int) {
        onboardingPage = page
        showOnboarding = true
    }

    /// `flusso://dictate?nonce=…`. The microphone starts only if the nonce
    /// matches the one Flusso Keyboard just wrote to the App Group (fresh,
    /// single use); any other caller gets the session screen with a Start
    /// button.
    func handle(url: URL, appWasActive: Bool) {
        guard url.scheme == SessionChannel.urlScheme else { return }
        switch url.host() {
        case "dictate":
            tab = .home
            let nonce = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "nonce" }?.value.flatMap(UUID.init(uuidString:))
            if let token = SessionChannel.consumeLaunchToken(nonce: nonce) {
                session.openedFromKeyboard(appWasActive: appWasActive, recordingID: token.recordingID,
                                           documentID: token.documentID)
            } else {
                Log.session.info("Dictation link without a valid keyboard nonce")
                session.openedWithoutToken()
            }
        default:
            break
        }
    }

    /// Ends the session, waits for the engine to free the model, then
    /// removes the file. The model shows as deleted only once it is gone.
    func deleteModel() async {
        guard !models.isDeleting else { return }
        models.setDeleting(true)
        defer { models.setDeleting(false) }
        session.endSession()
        await transcriber.unload()
        let deleted = await models.delete()
        if !deleted {
            // Still on disk: keep using it.
            transcriber.loadIfAvailable()
        }
    }
}

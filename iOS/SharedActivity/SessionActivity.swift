import ActivityKit
import AppIntents
import Foundation

/// Live Activity / Dynamic Island shown while a keyboard session keeps the
/// microphone ready.
nonisolated struct SessionActivityAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable, Sendable {
        nonisolated enum Phase: String, Codable, Hashable, Sendable {
            case ready, listening, transcribing
        }

        var phase: Phase
        /// When the session ends if left idle.
        var endsAt: Date
    }

    /// Shown once the activity is past its stale date (the app didn't end it).
    static let staleText = "Tap the mic on Flusso Keyboard to start again."
}

/// The "End" button of the Live Activity. Live Activity intents run in the
/// app's process, where `SessionIntentBridge.end` is set.
struct EndSessionIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "End Flusso Session"
    static let description = IntentDescription("Stops the microphone and ends the dictation session.")
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        await SessionIntentBridge.endSession()
        return .result()
    }
}

@MainActor
enum SessionIntentBridge {
    /// Set by the app at launch.
    static var end: (() -> Void)?

    static func endSession() async {
        if let end {
            end()
        } else {
            // Not in the app (or the app has no session): just remove the activity.
            for activity in Activity<SessionActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}

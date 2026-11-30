import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct FlussoWidgets: WidgetBundle {
    var body: some Widget {
        SessionLiveActivity()
    }
}

/// "Flusso session active · End" on the Lock Screen and in the Dynamic Island.
struct SessionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionActivityAttributes.self) { context in
            LockScreenView(state: context.state, isStale: context.isStale)
                .activityBackgroundTint(nil)
                .activitySystemActionForegroundColor(.accentColor)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: context.state.phase.symbol)
                        .font(.title2)
                        .foregroundStyle(context.state.phase.color)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text(context.isStale ? "Flusso session ended" : "Flusso session active").font(.headline)
                        Text(context.isStale ? SessionActivityAttributes.staleText : context.state.phase.title)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    EndButton()
                }
            } compactLeading: {
                Image(systemName: context.state.phase.symbol)
                    .foregroundStyle(context.state.phase.color)
            } compactTrailing: {
                Text("Flusso").font(.caption2.weight(.semibold))
            } minimal: {
                Image(systemName: context.state.phase.symbol)
                    .foregroundStyle(context.state.phase.color)
            }
            .keylineTint(.accentColor)
        }
    }
}

private struct LockScreenView: View {
    let state: SessionActivityAttributes.ContentState
    /// Past the session's timeout without an update: the app is gone.
    let isStale: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isStale ? "mic.slash" : state.phase.symbol)
                .font(.title2)
                .foregroundStyle(isStale ? Color.secondary : state.phase.color)
                .frame(width: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(isStale ? "Flusso session ended" : "Flusso session active").font(.headline)
                if isStale {
                    Text(SessionActivityAttributes.staleText).font(.caption).foregroundStyle(.secondary)
                } else if state.phase == .ready, state.endsAt > Date() {
                    Text("Ends in \(Text(timerInterval: Date()...state.endsAt, countsDown: true)) if unused")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text(state.phase.title).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            EndButton()
        }
        .padding(16)
    }
}

private struct EndButton: View {
    var body: some View {
        Button(intent: EndSessionIntent()) {
            Text("End")
                .font(.subheadline.weight(.semibold))
        }
        .buttonStyle(.borderedProminent)
        .tint(.accentColor)
        .accessibilityLabel("End Flusso session")
    }
}

private extension SessionActivityAttributes.ContentState.Phase {
    var symbol: String {
        switch self {
        case .ready: "mic.fill"
        case .listening: "waveform"
        case .transcribing: "ellipsis"
        }
    }

    var title: String {
        switch self {
        case .ready: "Microphone ready for Flusso Keyboard"
        case .listening: "Listening…"
        case .transcribing: "Transcribing on your iPhone…"
        }
    }

    var color: Color {
        switch self {
        case .listening: .red
        default: .accentColor
        }
    }
}

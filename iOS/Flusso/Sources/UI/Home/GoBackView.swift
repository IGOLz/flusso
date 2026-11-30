import SwiftUI

/// Shown after Flusso Keyboard opened the app to start a session: recording
/// has started, the user should return to the app they were typing in.
/// Opened by a link without the keyboard's nonce, it asks first
/// ("Start Dictating") instead of turning the microphone on by itself.
struct GoBackView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var nudge = false

    var body: some View {
        if model.session.awaitingConfirmation {
            confirmation
        } else {
            goBack
        }
    }

    private var confirmation: some View {
        let session = model.session
        return VStack(spacing: 24) {
            Spacer()
            Image(systemName: "mic.circle.fill")
                .font(.system(size: 88))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            VStack(spacing: 10) {
                Text("Start dictating?")
                    .font(.largeTitle.weight(.bold))
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text("Flusso was opened by a link. The microphone turns on only when you tap Start Dictating.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                MicDisclosure(minutes: model.settings.sessionTimeout)
            }
            .padding(.horizontal, 28)
            Spacer()
            VStack(spacing: 8) {
                Button {
                    session.confirmStart()
                } label: {
                    Label("Start Dictating", systemImage: "mic.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                Button("Not Now", role: .cancel) { session.endSession() }
                    .controlSize(.large)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
    }

    private var goBack: some View {
        let session = model.session
        return VStack(spacing: 22) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.backward")
                Text("Tap here to return")
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.accentColor)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .offset(x: nudge && !reduceMotion ? -6 : 0)
            .accessibilityHidden(true)

            Spacer()

            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.12))
                    .frame(width: 150, height: 150)
                    .scaleEffect(1 + CGFloat(session.level) * 0.25)
                Circle()
                    .fill(session.isRecording ? Color.red.gradient : Color.accentColor.gradient)
                    .frame(width: 96, height: 96)
                Image(systemName: session.phase == .transcribing ? "ellipsis" : "mic.fill")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .animation(.easeOut(duration: 0.12), value: session.level)
            .accessibilityHidden(true)

            VStack(spacing: 10) {
                Text(session.isRecording ? "Listening" : "Session ready")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(session.isRecording ? Color.red : Color.accentColor)
                Text("Go back to your app")
                    .font(.largeTitle.weight(.bold))
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text("Swipe right along the bottom edge of the screen, or tap the arrow at the top left. Speak, then tap the mic on Flusso Keyboard to insert the text.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                MicDisclosure(minutes: model.settings.sessionTimeout)
            }
            .padding(.horizontal, 28)

            SwipeHint(animate: !reduceMotion)
                .accessibilityHidden(true)

            Spacer()

            VStack(spacing: 8) {
                if session.isRecording {
                    Button("Cancel Dictation") { session.cancelDictation() }
                        .buttonStyle(.glass)
                        .controlSize(.large)
                }
                Button("End Session", role: .destructive) { session.endSession() }
                    .controlSize(.large)
            }
            .padding(.bottom, 24)
        }
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
        .onAppear {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { nudge = true }
        }
        .onChange(of: session.keyboardSessionActive) { _, active in
            if !active { session.showGoBack = false }
        }
    }
}

/// A finger sliding right along a home-indicator-like bar.
private struct SwipeHint: View {
    var animate: Bool
    @State private var progress: CGFloat = 0

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(Color.secondary.opacity(0.2))
                .frame(width: 160, height: 6)
            Image(systemName: "hand.point.up.left.fill")
                .font(.title2)
                .foregroundStyle(Color.accentColor)
                .offset(x: progress * 130, y: 18)
        }
        .frame(width: 160, height: 50)
        .onAppear {
            guard animate else { return }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: false)) { progress = 1 }
        }
    }
}

/// Says, before and during the first session, that the microphone stays on
/// in the background until the session ends.
struct MicDisclosure: View {
    let minutes: Int

    var body: some View {
        Label("The microphone stays on in the background (orange dot) until the session ends: after \(Format.minutes(minutes)) without dictating, or when you tap End. Audio is kept only while you dictate.",
              systemImage: "mic.badge.xmark")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(12)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

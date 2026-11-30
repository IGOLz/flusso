import SwiftUI

enum OnboardingPage: Int, CaseIterable {
    case welcome, howItWorks, microphone, model, keyboard, tryIt, done
}

struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @State private var page: OnboardingPage

    init(startPage: Int) {
        _page = State(initialValue: OnboardingPage(rawValue: startPage) ?? .welcome)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                content
                    .padding(.horizontal, 24)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                    .frame(maxWidth: .infinity)
                    .id(page)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                            removal: .move(edge: .leading).combined(with: .opacity)))
            }
            .scrollBounceBehavior(.basedOnSize)
            footer
        }
        .background(Color(.systemGroupedBackground))
        .animation(.snappy, value: page)
    }

    // MARK: - Chrome

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                go(to: page.rawValue - 1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .opacity(page == .welcome ? 0 : 1)
            .disabled(page == .welcome)
            .accessibilityLabel("Back")

            HStack(spacing: 4) {
                ForEach(OnboardingPage.allCases, id: \.self) { step in
                    Capsule()
                        .fill(step.rawValue <= page.rawValue ? Color.accentColor : Color.secondary.opacity(0.25))
                        .frame(height: 4)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Step \(page.rawValue + 1) of \(OnboardingPage.allCases.count)")

            Button("Skip") { model.finishOnboarding() }
                .font(.subheadline)
                .opacity(page == .done ? 0 : 1)
                .disabled(page == .done)
                .accessibilityHint("Closes the setup. You can replay it from Settings.")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .welcome: WelcomePage()
        case .howItWorks: HowItWorksPage()
        case .microphone: MicrophonePage()
        case .model: ModelPage()
        case .keyboard: KeyboardSetupPage()
        case .tryIt: TryItPage()
        case .done: DonePage()
        }
    }

    private var footer: some View {
        VStack(spacing: 6) {
            primaryButton
                .buttonStyle(.glassProminent)
                .controlSize(.large)
            if let secondary = secondaryTitle {
                Button(secondary) { next() }
                    .controlSize(.large)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    @ViewBuilder private var primaryButton: some View {
        switch page {
        case .welcome:
            wideButton("Get Started") { next() }
        case .microphone where model.micPermission == .undetermined:
            wideButton("Allow Microphone") {
                Task {
                    await model.requestMicrophone()
                    next()
                }
            }
        case .model where model.models.state == .missing:
            wideButton("Download (\(Format.modelSize))") { startDownload() }
        case .keyboard where !model.keyboardReady:
            wideButton("Open Settings") { model.openSettings() }
        case .done:
            wideButton("Start Using Flusso") { model.finishOnboarding() }
        default:
            wideButton("Continue") { next() }
        }
    }

    /// "Later" for steps that can be done afterwards.
    private var secondaryTitle: String? {
        switch page {
        case .microphone where model.micPermission == .undetermined: "Not Now"
        case .model where model.models.state == .missing: "Later"
        case .keyboard where !model.keyboardReady: "Continue"
        default: nil
        }
    }

    private func wideButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).frame(maxWidth: .infinity)
        }
    }

    private func startDownload() {
        model.models.download()
    }

    private func next() { go(to: page.rawValue + 1) }

    private func go(to index: Int) {
        guard let target = OnboardingPage(rawValue: index) else { return }
        model.refreshStatus()
        page = target
    }
}

// MARK: - Pages

private struct PageTitle: View {
    let symbol: String?
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: 12) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(height: 56)
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(.largeTitle.weight(.bold))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(text)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct Bullet: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(Color.accentColor)
                .frame(width: 30)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct WelcomePage: View {
    var body: some View {
        VStack(spacing: 28) {
            AppMark(size: 112)
                .padding(.top, 24)
            VStack(spacing: 10) {
                Text("Flusso")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text("Speak. It types. Privately, on your phone.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            VStack(alignment: .leading, spacing: 18) {
                Bullet(symbol: "keyboard", title: "Works in any app",
                       text: "Dictate with Flusso Keyboard wherever you type.")
                Bullet(symbol: "lock.shield", title: "Private by design",
                       text: "Speech is transcribed on your iPhone. Audio never leaves it.")
                Bullet(symbol: "globe.europe.africa", title: "25 languages",
                       text: "Speak any of them, Flusso detects the language.")
                Bullet(symbol: "heart", title: "Free and open source",
                       text: "No account, no ads, no tracking.")
            }
            .card()
        }
    }
}

private struct HowItWorksPage: View {
    var body: some View {
        VStack(spacing: 24) {
            PageTitle(symbol: nil, title: "How it works",
                      text: "iOS doesn't let keyboards use the microphone, so Flusso Keyboard asks the Flusso app to listen for it.")
            VStack(spacing: 14) {
                Step(number: 1, title: "Tap the mic on Flusso Keyboard",
                     text: "The first time, Flusso opens and starts listening.") {
                    MiniKeyboard(highlightMic: true)
                }
                Step(number: 2, title: "Go back to your app",
                     text: "Swipe right along the bottom edge, or tap the back arrow at the top left. Keep talking.") {
                    GoBackIllustration()
                }
                Step(number: 3, title: "Tap the mic again",
                     text: "Flusso transcribes on your iPhone and types the text for you.") {
                    TypedIllustration()
                }
            }
            Label("For the next few minutes the mic works right from the keyboard, with no app switch. The orange dot shows while the microphone is ready.",
                  systemImage: "info.circle")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private struct Step<Visual: View>: View {
        let number: Int
        let title: String
        let text: String
        @ViewBuilder var visual: () -> Visual

        var body: some View {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    Text("\(number)")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(Color.accentColor, in: Circle())
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.headline)
                        Text(text).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Step \(number): \(title). \(text)")
                }
                visual()
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
            }
            .card()
        }
    }
}

/// A tiny drawing of Flusso Keyboard's top bar and first row.
struct MiniKeyboard: View {
    var highlightMic: Bool
    var listening = false

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "text.badge.plus").font(.caption).foregroundStyle(.secondary)
                Text(listening ? "Listening…" : "Tap to dictate")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Image(systemName: listening ? "stop.fill" : "mic.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 26)
                    .background(listening ? Color.red : Color.accentColor, in: Capsule())
                    .overlay {
                        if highlightMic {
                            Capsule().stroke(Color.accentColor.opacity(0.4), lineWidth: 6).padding(-5)
                        }
                    }
            }
            HStack(spacing: 4) {
                ForEach(Array("QWERTYUIOP"), id: \.self) { key in
                    Text(String(key))
                        .font(.system(size: 10, weight: .medium))
                        .frame(maxWidth: .infinity, minHeight: 20)
                        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 4))
                }
            }
        }
        .padding(10)
        .background(Color(.systemGray5), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct GoBackIllustration: View {
    var body: some View {
        HStack(spacing: 10) {
            Label("Messages", systemImage: "chevron.backward")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.accentColor)
            Spacer()
            Image(systemName: "hand.draw")
                .foregroundStyle(.secondary)
            Image(systemName: "arrow.right")
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .background(Color(.systemGray5), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct TypedIllustration: View {
    var body: some View {
        HStack {
            Text("See you at 9:30 by the window.")
                .font(.caption)
            Rectangle().fill(Color.accentColor).frame(width: 2, height: 14)
            Spacer()
        }
        .padding(10)
        .background(Color(.systemGray5), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct MicrophonePage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 24) {
            PageTitle(symbol: "mic.fill", title: "Microphone",
                      text: "Flusso needs the microphone to hear you. It listens only while you dictate or while a keyboard session is active, and transcribes on your iPhone.")
            VStack(alignment: .leading, spacing: 16) {
                Bullet(symbol: "waveform", title: "Only while you dictate",
                       text: "Audio outside a dictation is discarded immediately, never stored.")
                Bullet(symbol: "iphone", title: "Never leaves your iPhone",
                       text: "No servers, no recordings kept.")
            }
            .card()
            switch model.micPermission {
            case .granted:
                Label("Microphone allowed", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.headline)
            case .denied:
                VStack(spacing: 8) {
                    Label("Microphone access is off", systemImage: "exclamationmark.circle.fill")
                        .foregroundStyle(.orange)
                        .font(.headline)
                    Button("Open Settings") { model.openSettings() }
                }
            default:
                EmptyView()
            }
        }
    }
}

private struct ModelPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let models = model.models
        VStack(spacing: 24) {
            PageTitle(symbol: "cpu", title: "Speech model",
                      text: "Flusso transcribes with Parakeet Ultra, a speech model that runs on your iPhone. Download it once.")
            VStack(alignment: .leading, spacing: 14) {
                LabeledContent("Size", value: "\(Format.modelSize), use Wi-Fi")
                LabeledContent("Languages", value: "25, detected automatically")
                LabeledContent("Works offline", value: "Yes")
                Divider()
                ModelStatusRow()
                if models.isDownloading {
                    Text("You can continue while it downloads. It keeps going in the background.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .card()
            if models.isExpensiveNetwork, !models.isReady {
                Label("You're on cellular data. Connect to Wi-Fi to avoid using your data plan.",
                      systemImage: "antenna.radiowaves.left.and.right")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        }
    }
}

private struct KeyboardSetupPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 24) {
            PageTitle(symbol: "keyboard", title: "Add Flusso Keyboard",
                      text: "Use it in any app: type as usual, tap the mic to dictate.")
            VStack(alignment: .leading, spacing: 14) {
                Text("In Settings").font(.headline)
                Numbered(1, "Tap **Open Settings** below, then **Keyboards**.")
                Numbered(2, "Turn on **Flusso Keyboard**.")
                Numbered(3, "Turn on **Allow Full Access**.")
                Text("Or go to General › Keyboard › Keyboards › Add New Keyboard › Flusso.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .card()
            VStack(alignment: .leading, spacing: 10) {
                Label("Why Full Access?", systemImage: "lock.shield")
                    .font(.headline)
                Text("Full Access lets the keyboard talk to the Flusso app, which listens and transcribes for it, and receive the text back. iOS shows a generic warning about it; Flusso has no network code in the keyboard and nothing you type or say leaves your iPhone.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("Without Full Access the keyboard still types, it just can't dictate.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .card()
            VStack(alignment: .leading, spacing: 10) {
                Label("The microphone during a session", systemImage: "mic.badge.xmark")
                    .font(.headline)
                Text("When you dictate from Flusso Keyboard, Flusso starts a keyboard session: the microphone stays on in the background, with the orange dot, until the session ends. It ends after \(Format.minutes(model.settings.sessionTimeout)) without dictating (change it in Settings) or when you tap End in Flusso or on the Lock Screen.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("Audio is kept only while you dictate, up to \(Format.recordingLimit) at a time, and never leaves your iPhone.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .card()
            if model.keyboardReady {
                Label("Flusso Keyboard is set up", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.headline)
            }
        }
    }

    private struct Numbered: View {
        let number: Int
        let text: LocalizedStringKey

        init(_ number: Int, _ text: LocalizedStringKey) {
            self.number = number
            self.text = text
        }

        var body: some View {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(number).").font(.body.monospacedDigit()).foregroundStyle(.secondary)
                Text(text)
            }
        }
    }
}

private struct TryItPage: View {
    @Environment(AppModel.self) private var model
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 20) {
            PageTitle(symbol: "text.cursor", title: "Try it",
                      text: "Tap the field, switch to Flusso Keyboard with the globe key, then tap the mic and say something.")
            TextField("Dictate something here…", text: $text, axis: .vertical)
                .lineLimit(4...8)
                .focused($focused)
                .padding(14)
                .background(.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.accentColor.opacity(focused ? 0.8 : 0.2), lineWidth: 1.5))
            if !model.models.isReady {
                Label("Dictation works once the speech model has downloaded.", systemImage: "arrow.down.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct DonePage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 64))
                .foregroundStyle(Color.accentColor)
                .symbolEffect(.bounce, options: .nonRepeating)
                .padding(.top, 32)
                .accessibilityHidden(true)
            PageTitle(symbol: nil, title: "You're all set",
                      text: "Tap the mic on Flusso Keyboard in any app. You can also dictate right in Flusso, and find everything you said in History.")
            if !model.isReady {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Still to do").font(.headline)
                    if model.micPermission != .granted {
                        StatusRow(symbol: "mic.slash", title: "Microphone", detail: "Not allowed yet", ok: false)
                    }
                    if !model.models.isReady {
                        ModelStatusRow()
                    }
                    if !model.keyboardReady {
                        StatusRow(symbol: "keyboard", title: "Flusso Keyboard", detail: "Add it and allow Full Access", ok: false)
                    }
                }
                .card()
            }
        }
    }
}

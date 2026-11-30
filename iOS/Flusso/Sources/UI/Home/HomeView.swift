import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                StatusCard()
                if model.session.keyboardSessionActive {
                    SessionCard()
                } else if !KeyboardLaunch.opensContainerApp, !model.demo {
                    StartSessionCard()
                }
                if let problem = model.session.channelProblem {
                    StatusRow(symbol: "exclamationmark.triangle", title: "Flusso Keyboard can't hear from the app",
                              detail: problem, ok: false)
                        .card()
                }
                DictateCard()
                StatsRow()
                RecentCard()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .navigationTitle("Flusso")
        .background(Color(.systemGroupedBackground))
        .navigationDestination(for: HistoryItem.self) { item in
            HistoryDetailView(item: item)
        }
    }
}

// MARK: - Status

private struct StatusCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if model.isReady {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title2)
                        .foregroundStyle(.green)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ready to dictate").font(.headline)
                        Text("Tap the mic on Flusso Keyboard in any app.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
            } else {
                Text("Finish setting up").font(.headline)
                if model.micPermission != .granted {
                    StatusRow(symbol: "mic.slash", title: "Microphone",
                              detail: model.micPermission == .denied ? "Access is off" : "Not allowed yet", ok: false) {
                        Button(model.micPermission == .denied ? "Settings" : "Allow") {
                            if model.micPermission == .denied {
                                model.openSettings()
                            } else {
                                Task { await model.requestMicrophone() }
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                }
                ModelStatusRow()
                if !model.keyboardReady {
                    StatusRow(symbol: "keyboard", title: "Flusso Keyboard",
                              detail: "Add it and allow Full Access", ok: false) {
                        Button("Set Up") { model.replayOnboardingAt(page: OnboardingPage.keyboard.rawValue) }
                            .buttonStyle(.bordered)
                    }
                }
            }
        }
        .card()
    }
}

struct ModelStatusRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let models = model.models
        switch models.state {
        case .ready:
            switch model.transcriber.status {
            case .failed(let reason):
                StatusRow(symbol: "exclamationmark.triangle", title: "Speech model", detail: reason, ok: false)
            case .loading:
                StatusRow(symbol: "hourglass", title: "Speech model", detail: "Loading…", ok: false)
            default:
                StatusRow(symbol: "cpu", title: "Speech model", detail: "Ready", ok: true)
            }
        case .downloading:
            VStack(alignment: .leading, spacing: 8) {
                StatusRow(symbol: "arrow.down.circle", title: "Speech model",
                          detail: "Downloading… \(Int(models.progress * 100))%", ok: false)
                ProgressView(value: models.progress)
                    .accessibilityLabel("Download progress")
            }
        case .verifying:
            StatusRow(symbol: "checkmark.shield", title: "Speech model", detail: "Checking the download…", ok: false)
        case .missing:
            StatusRow(symbol: "arrow.down.circle", title: "Speech model",
                      detail: "\(Format.modelSize) download, use Wi-Fi", ok: false) {
                DownloadButton(compact: true)
            }
        case .failed(let reason):
            StatusRow(symbol: "exclamationmark.triangle", title: "Speech model", detail: reason, ok: false) {
                DownloadButton(compact: true)
            }
        }
    }
}

/// Starts the model download, after a warning on cellular data.
struct DownloadButton: View {
    @Environment(AppModel.self) private var model
    var compact = false
    @State private var confirmCellular = false

    var body: some View {
        Group {
            if compact {
                Button("Download") { start() }
                    .buttonStyle(.bordered)
            } else {
                Button {
                    start()
                } label: {
                    Label("Download (\(Format.modelSize))", systemImage: "arrow.down.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
            }
        }
        .accessibilityHint("Downloads the \(Format.modelSize) speech model")
        .confirmationDialog("You're on cellular data", isPresented: $confirmCellular, titleVisibility: .visible) {
            Button("Download \(Format.modelSize) Anyway") { model.models.download() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The speech model is \(Format.modelSize). Connect to Wi-Fi to avoid using your data plan.")
        }
    }

    private func start() {
        if model.models.isExpensiveNetwork {
            confirmCellular = true
        } else {
            model.models.download()
        }
    }
}

// MARK: - Session

private struct SessionCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "mic.circle.fill")
                .font(.title2)
                .foregroundStyle(Color.accentColor)
                .symbolEffect(.pulse, options: .repeating)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Keyboard session active").font(.subheadline.weight(.semibold))
                if let endsAt = model.session.endsAt, model.session.phase == .idle {
                    Text("Ends in \(Text(timerInterval: Date()...max(Date(), endsAt), countsDown: true)) if unused")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    Text("The microphone is ready for Flusso Keyboard.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer()
            Button("End") { model.session.endSession() }
                .buttonStyle(.bordered)
                .accessibilityLabel("End keyboard session")
        }
        .card()
    }
}

/// Shown when Flusso Keyboard doesn't open the app itself
/// (`KeyboardLaunch.opensContainerApp` off): sessions start here.
private struct StartSessionCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Dictate with Flusso Keyboard").font(.headline)
            Text("Start a keyboard session, go back to your app and tap the mic on Flusso Keyboard. The microphone stays on in the background until the session ends: after \(Format.minutes(model.settings.sessionTimeout)) without dictating, or when you tap End.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button {
                model.session.startSessionFromApp()
            } label: {
                Label("Start Keyboard Session", systemImage: "keyboard.badge.waveform")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
        }
        .card()
    }
}

// MARK: - Dictate

private struct DictateCard: View {
    @Environment(AppModel.self) private var model
    @State private var copied = false

    var body: some View {
        let session = model.session
        VStack(spacing: 16) {
            Button {
                session.toggleAppDictation()
            } label: {
                ZStack {
                    Circle()
                        .fill(session.isRecording ? Color.red.gradient : Color.accentColor.gradient)
                        .frame(width: 112, height: 112)
                        .shadow(color: (session.isRecording ? Color.red : Color.accentColor).opacity(0.35), radius: 18, y: 8)
                    if session.phase == .transcribing {
                        ProgressView().controlSize(.large).tint(.white)
                    } else {
                        Image(systemName: session.isRecording ? "stop.fill" : "mic.fill")
                            .font(.system(size: 44, weight: .semibold))
                            .foregroundStyle(.white)
                            .contentTransition(.symbolEffect(.replace))
                    }
                }
                .scaleEffect(session.isRecording ? 1 + CGFloat(session.level) * 0.08 : 1)
                .animation(.easeOut(duration: 0.12), value: session.level)
            }
            .buttonStyle(.plain)
            .disabled(session.phase == .transcribing)
            .sensoryFeedback(.impact, trigger: session.isRecording)
            .accessibilityLabel(session.isRecording ? "Stop dictating" : "Dictate")
            .accessibilityHint(session.isRecording ? "Transcribes what you said" : "Starts recording")

            VStack(spacing: 4) {
                Text(title).font(.headline)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .accessibilityElement(children: .combine)

            if session.isRecording {
                HStack(spacing: 16) {
                    LevelBars(level: session.level, active: true, barCount: 7)
                    Button("Cancel", role: .cancel) { session.cancelDictation() }
                        .buttonStyle(.bordered)
                }
            }

            if let notice = session.notice {
                Label(notice, systemImage: "timer")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            }

            if let result = session.lastAppResult, session.phase == .idle {
                ResultCard(text: result, copied: $copied) { session.dismissResult() }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .card()
        .animation(.snappy, value: session.phase)
        .animation(.snappy, value: session.lastAppResult)
    }

    private var title: String {
        switch model.session.phase {
        case .idle: "Dictate here"
        case .listening: "Listening… \(Duration.seconds(model.session.elapsed).formatted(.time(pattern: .minuteSecond)))"
        case .transcribing: "Transcribing on your iPhone…"
        }
    }

    private var subtitle: String {
        switch model.session.phase {
        case .idle: "Tap the mic, speak, then tap again. The text is saved to History."
        case .listening: "Tap the button when you're done (up to \(Format.recordingLimit))."
        case .transcribing: "Nothing leaves your device."
        }
    }
}

struct ResultCard: View {
    let text: String
    @Binding var copied: Bool
    var onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Result").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Button {
                    onClose()
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss result")
            }
            Text(text)
                .font(.body)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                Button {
                    UIPasteboard.general.string = text
                    copied = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        copied = false
                    }
                } label: {
                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.bordered)
                .sensoryFeedback(.success, trigger: copied) { _, new in new }
                ShareLink(item: text) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(14)
        .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// MARK: - Stats and recent

private struct StatsRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let stats = model.history.stats
        HStack(spacing: 12) {
            stat(Format.number(stats.dictations), "Dictations", "waveform")
            stat(Format.number(stats.words), "Words", "text.word.spacing")
        }
    }

    private func stat(_ value: String, _ label: String, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol).foregroundStyle(Color.accentColor).accessibilityHidden(true)
            Text(value).font(.title2.weight(.bold)).monospacedDigit()
            Text(label).font(.subheadline).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .card()
    }
}

private struct RecentCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let recent = Array(model.history.items.prefix(3))
        if !recent.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Recent").font(.headline)
                    Spacer()
                    Button("See All") { model.tab = .history }
                }
                ForEach(recent) { item in
                    NavigationLink(value: item) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.text).lineLimit(2).foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                            Text(item.date, format: .relative(presentation: .named))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    if item.id != recent.last?.id { Divider() }
                }
            }
            .card()
        }
    }
}

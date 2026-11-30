import ObjectiveC
import UIKit

/// Plays the standard key click (respects the user's Keyboard Clicks setting).
final class KeyboardInputView: UIInputView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
}

/// Flusso Keyboard. Types like a normal keyboard without Full Access; with
/// it, the mic asks the Flusso app (which owns the microphone and the
/// speech model) to dictate, and inserts the text it sends back.
final class KeyboardViewController: UIInputViewController {
    private let bar = DictationBar()
    private let keyboard = KeyboardView()
    private var heightConstraint: NSLayoutConstraint?
    private var barHeightConstraint: NSLayoutConstraint?

    private var state = SessionState.off
    private var stateObserver: DarwinObserver?
    /// Re-reads the state while visible: catches missed notifications and a
    /// session that went silent (app killed or suspended).
    private var refreshTimer: Timer?

    /// A command the app hasn't acknowledged yet. Unanswered after
    /// `KeyboardCommand.answerTimeout`, it is taken back (the app no longer
    /// acts on it by then) and the keyboard falls back.
    private var pending: KeyboardCommand?
    private var pendingTimeout: Task<Void, Never>?

    /// The bar showed a dictation in progress (listening or transcribing).
    private var wasBusy = false
    private var showingMessage: String?
    private var messageTask: Task<Void, Never>?
    /// Results this keyboard already pointed to the paste button.
    private var announcedResults: Set<UUID> = []

    private let keysHeight: CGFloat = 216

    override func loadView() {
        let barHeight = bar.preferredHeight
        let input = KeyboardInputView(frame: CGRect(x: 0, y: 0, width: 320, height: barHeight + keysHeight),
                                      inputViewStyle: .keyboard)
        input.allowsSelfSizing = true
        inputView = input
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        keyboard.delegate = self
        keyboard.globeButton.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        // VoiceOver / Switch Control activate the globe key without touches.
        keyboard.globeButton.onActivate = { [weak self] in self?.advanceToNextInputMode() }

        bar.onMic = { [weak self] in self?.micTapped() }
        bar.onPasteLast = { [weak self] in self?.pasteLast() }
        bar.onCancel = { [weak self] in self?.cancelTapped() }

        for sub in [bar, keyboard] as [UIView] {
            sub.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(sub)
        }
        let barHeight = bar.preferredHeight
        let height = view.heightAnchor.constraint(equalToConstant: barHeight + keysHeight)
        height.priority = .init(999)
        heightConstraint = height
        let barHeightConstraint = bar.heightAnchor.constraint(equalToConstant: barHeight)
        self.barHeightConstraint = barHeightConstraint
        NSLayoutConstraint.activate([
            height,
            bar.topAnchor.constraint(equalTo: view.topAnchor),
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            barHeightConstraint,
            keyboard.topAnchor.constraint(equalTo: bar.bottomAnchor),
            keyboard.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keyboard.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keyboard.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        // Large accessibility text sizes: the bar grows instead of clipping.
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (controller: KeyboardViewController, _) in
            controller.updateHeights()
        }
    }

    private func updateHeights() {
        let barHeight = bar.preferredHeight
        guard barHeightConstraint?.constant != barHeight else { return }
        barHeightConstraint?.constant = barHeight
        heightConstraint?.constant = barHeight + keysHeight
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        keyboard.showsGlobe = needsInputModeSwitchKey
        updateHeights()
        updateForDocument()
        if hasFullAccess {
            if !SessionChannel.write(KeyboardPresence(lastSeen: Date()), to: KeyboardPresence.file) {
                showMessage("Can't reach the Flusso app's folder", seconds: 4)
            }
            stateObserver = DarwinObserver(SessionChannel.stateNotification) { [weak self] in
                self?.stateChanged()
            }
            refreshTimer?.invalidate()
            refreshTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.stateChanged() }
            }
        }
        stateChanged()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stateObserver = nil
        refreshTimer?.invalidate()
        refreshTimer = nil
        pendingTimeout?.cancel()
        pendingTimeout = nil
        pending = nil
    }

    override func viewWillLayoutSubviews() {
        keyboard.showsGlobe = needsInputModeSwitchKey
        updateHeights()
        super.viewWillLayoutSubviews()
    }

    override func textDidChange(_ textInput: (any UITextInput)?) {
        super.textDidChange(textInput)
        updateForDocument()
    }

    // MARK: - Document

    private func updateForDocument() {
        let proxy = textDocumentProxy
        // Colors follow the trait collection, which iOS sets to the
        // keyboard appearance it actually draws behind us
        // (`keyboardAppearance` can disagree after an app switch).
        let (title, action) = Self.returnLabel(proxy.returnKeyType ?? .default)
        keyboard.returnTitle = title
        keyboard.returnIsAction = action
        updateAutoShift()
    }

    private static func returnLabel(_ type: UIReturnKeyType) -> (String?, Bool) {
        switch type {
        case .go: ("go", true)
        case .google, .yahoo, .search: ("search", true)
        case .join: ("join", true)
        case .next: ("next", false)
        case .route: ("route", true)
        case .send: ("send", true)
        case .done: ("done", true)
        case .emergencyCall: ("SOS", true)
        case .continue: ("continue", false)
        default: (nil, false)
        }
    }

    private func updateAutoShift() {
        guard keyboard.shift != .locked, keyboard.page == .letters else { return }
        let proxy = textDocumentProxy
        let before = proxy.documentContextBeforeInput ?? ""
        let shouldShift: Bool
        switch proxy.autocapitalizationType ?? .sentences {
        case .none:
            shouldShift = false
        case .allCharacters:
            shouldShift = true
        case .words:
            shouldShift = before.isEmpty || before.last?.isWhitespace == true
        default:
            let trimmed = before.trimmingCharacters(in: .whitespaces)
            shouldShift = trimmed.isEmpty || trimmed.hasSuffix("\n")
                || ((trimmed.hasSuffix(".") || trimmed.hasSuffix("!") || trimmed.hasSuffix("?")) && before.last == " ")
        }
        keyboard.shift = shouldShift ? .on : .off
    }

    // MARK: - Session

    private func readState() -> SessionState {
        SessionChannel.read(SessionState.self, from: SessionState.file) ?? .off
    }

    private func stateChanged() {
        guard hasFullAccess else {
            bar.update(.noFullAccess, canPasteLast: false)
            return
        }
        state = readState()
        checkPending()
        // No heartbeat for `heartbeatTolerance` while a dictation was shown:
        // the app was killed or suspended. Say so and reset.
        let busy = state.isLive && (state.phase == .listening || state.phase == .transcribing)
        // (A session the app ended on purpose says `sessionAlive: false`.)
        if wasBusy, !state.isLive, state.sessionAlive {
            showMessage("Flusso stopped. Tap the mic to try again", seconds: 5)
        }
        wasBusy = busy
        deliverResult()
        refreshBar()
    }

    /// Follows up on the command we sent: acknowledged, or no answer.
    private func checkPending() {
        guard let pending else { return }
        if let ack = state.ack(for: pending.id) {
            clearPending()
            switch ack.outcome {
            case .accepted:
                break
            case .needsApp:
                if pending.kind == .start { startSessionInApp() }
            case .rejected:
                if let reason = ack.reason { showMessage(reason, seconds: 3) }
            }
        } else if Date().timeIntervalSince(pending.date) >= KeyboardCommand.answerTimeout {
            clearPending()
            SessionChannel.withdraw(pending)
            if pending.kind == .start {
                // Killed, or the session just ended: start a new one.
                startSessionInApp()
            } else {
                showMessage("Flusso isn't responding", seconds: 3)
            }
        }
    }

    private func clearPending() {
        pending = nil
        pendingTimeout?.cancel()
        pendingTimeout = nil
    }

    private func refreshBar() {
        // Without Full Access the container can't be read: no paste button.
        let lastText = hasFullAccess ? SessionChannel.read(DictationResult.self, from: DictationResult.file)?.text : nil
        let canPasteLast = lastText?.isEmpty == false
        if let showingMessage {
            bar.update(.message(showingMessage), canPasteLast: canPasteLast)
            return
        }
        guard hasFullAccess else {
            bar.update(.noFullAccess, canPasteLast: false)
            return
        }
        let mode: DictationBar.Mode
        if pending?.kind == .start {
            mode = .starting
        } else if state.isLive {
            switch state.phase {
            case .idle: mode = state.notice.map { .message($0) } ?? .ready(sessionLive: true)
            case .listening: mode = .listening(level: state.level)
            case .transcribing: mode = .transcribing(note: state.notice)
            case .error: mode = .message(state.message ?? "Something went wrong")
            }
        } else if state.phase == .error, let message = state.message,
                  Date().timeIntervalSince(state.heartbeat) < SessionChannel.heartbeatTolerance {
            // A start that failed before any session existed (e.g. the
            // microphone was taken while starting).
            mode = .message(message)
        } else {
            mode = .ready(sessionLive: false)
        }
        bar.update(mode, canPasteLast: canPasteLast)
    }

    private func micTapped() {
        guard hasFullAccess else {
            showMessage("Allow Full Access: Settings › General › Keyboard › Keyboards › Flusso", seconds: 6)
            return
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        state = readState()
        guard state.isLive else {
            startSessionInApp()
            return
        }
        switch state.phase {
        case .listening:
            guard state.recordingFromKeyboard, let recordingID = state.recordingID else {
                showMessage("Flusso is dictating in the app", seconds: 3)
                return
            }
            // The text goes where Stop was tapped: iOS gives the field a new
            // documentIdentifier after a trip to the Flusso app.
            send(.stop, recordingID: recordingID, documentID: textDocumentProxy.documentIdentifier)
        case .transcribing:
            break
        case .idle, .error:
            guard pending == nil else { return }
            send(.start, recordingID: UUID())
        }
    }

    private func cancelTapped() {
        state = readState()
        guard state.isLive, state.phase == .listening, state.recordingFromKeyboard, let id = state.recordingID else { return }
        send(.cancel, recordingID: id)
    }

    private func send(_ kind: KeyboardCommand.Kind, recordingID: UUID?, documentID: UUID? = nil) {
        let command = KeyboardCommand(kind: kind, sessionID: state.sessionID, recordingID: recordingID,
                                      documentID: documentID)
        do {
            try SessionChannel.send(command)
        } catch {
            showMessage("Can't reach Flusso: \(error.localizedDescription)", seconds: 5)
            return
        }
        pending = command
        pendingTimeout?.cancel()
        pendingTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(KeyboardCommand.answerTimeout))
            guard let self, !Task.isCancelled else { return }
            self.stateChanged()
        }
        refreshBar()
    }

    /// No live session: open the app with a one-time nonce (or, with
    /// `KeyboardLaunch.opensContainerApp` off, ask the user to open it).
    private func startSessionInApp() {
        guard KeyboardLaunch.opensContainerApp else {
            showMessage("Open Flusso to start dictating", seconds: 5)
            return
        }
        let token = LaunchToken()
        do {
            try SessionChannel.saveLaunchToken(token)
        } catch {
            showMessage("Can't reach Flusso: \(error.localizedDescription)", seconds: 5)
            return
        }
        if !openApp(SessionChannel.dictateURL(nonce: token.nonce)) {
            SessionChannel.removeLaunchToken(token.nonce)
            showMessage("Open Flusso to start dictating", seconds: 4)
        }
    }

    /// Inserts a finished keyboard dictation once: only in the text field
    /// that asked for it, and only in the first keyboard instance to claim
    /// it. Elsewhere it stays available through "paste last dictation".
    private func deliverResult() {
        guard let result = SessionChannel.read(DictationResult.self, from: DictationResult.file),
              result.source == .keyboard,
              Date().timeIntervalSince(result.date) < SessionChannel.resultLifetime,
              !SessionChannel.isClaimed(result.id)
        else { return }
        guard let documentID = result.documentID, documentID == textDocumentProxy.documentIdentifier else {
            if !announcedResults.contains(result.id) {
                announcedResults.insert(result.id)
                showMessage("Dictation ready: tap the paste button", seconds: 5)
            }
            return
        }
        guard SessionChannel.claim(result.id) else { return }
        insertDictation(result.text)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func pasteLast() {
        guard let result = SessionChannel.read(DictationResult.self, from: DictationResult.file),
              !result.text.isEmpty else { return }
        // Pasted by hand: no automatic insertion anywhere later.
        _ = SessionChannel.claim(result.id)
        insertDictation(result.text)
    }

    private func insertDictation(_ text: String) {
        let proxy = textDocumentProxy
        let prepared = TextInsertion.prepare(text, before: proxy.documentContextBeforeInput,
                                             after: proxy.documentContextAfterInput)
        guard !prepared.isEmpty else { return }
        proxy.insertText(prepared)
        updateAutoShift()
        if UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .announcement, argument: "Inserted: \(prepared)")
        }
    }

    private func showMessage(_ text: String, seconds: Double) {
        showingMessage = text
        refreshBar()
        if UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .announcement, argument: text)
        }
        messageTask?.cancel()
        messageTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, !Task.isCancelled else { return }
            self.showingMessage = nil
            self.refreshBar()
        }
    }

    // MARK: - Opening the app

    /// Opens `flusso://dictate?nonce=…`. Keyboards have no
    /// `extensionContext.open` that works, so walk the responder chain to the
    /// UIApplication object and call `open(_:options:completionHandler:)`
    /// through the runtime (the method is unavailable to extension code at
    /// compile time). Switched off with `KeyboardLaunch.opensContainerApp`.
    private func openApp(_ url: URL) -> Bool {
        var responder: UIResponder? = self
        while let current = responder {
            if current.isKind(of: UIApplication.self) {
                let selector = NSSelectorFromString("openURL:options:completionHandler:")
                if let method = class_getInstanceMethod(type(of: current), selector) {
                    typealias Open = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, AnyObject?) -> Void
                    let open = unsafeBitCast(method_getImplementation(method), to: Open.self)
                    open(current, selector, url as NSURL, NSDictionary(), nil)
                    return true
                }
            }
            responder = current.next
        }
        return false
    }
}

// MARK: - Typing

extension KeyboardViewController: KeyboardViewDelegate {
    func keyboardInsert(_ text: String) {
        textDocumentProxy.insertText(text)
        updateAutoShift()
    }

    func keyboardDelete() {
        textDocumentProxy.deleteBackward()
        updateAutoShift()
    }

    func keyboardSpace() {
        let proxy = textDocumentProxy
        let before = proxy.documentContextBeforeInput ?? ""
        // Double space types a period, like the system keyboard.
        if before.hasSuffix(" "), before.count >= 2 {
            let previous = before[before.index(before.endIndex, offsetBy: -2)]
            if previous.isLetter || previous.isNumber {
                proxy.deleteBackward()
                proxy.insertText(". ")
                updateAutoShift()
                return
            }
        }
        proxy.insertText(" ")
        updateAutoShift()
    }

    func keyboardReturn() {
        textDocumentProxy.insertText("\n")
        updateAutoShift()
    }

    func keyboardMoveCursor(by offset: Int) {
        textDocumentProxy.adjustTextPosition(byCharacterOffset: offset)
    }

    func keyboardPlayClick() {
        UIDevice.current.playInputClick()
    }

    func keyboardDidChangeShift() {}
}

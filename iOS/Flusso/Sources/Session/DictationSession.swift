import ActivityKit
@preconcurrency import AVFoundation
import Foundation
import Observation
import UIKit

/// Owns the microphone and runs dictations, for the in-app Dictate button and
/// for Flusso Keyboard.
///
/// A keyboard session starts when the keyboard opens `flusso://dictate`
/// (with a one-time nonce) or from the app's "Start Keyboard Session"
/// button: the audio session is activated and AVAudioEngine runs
/// (UIBackgroundModes audio keeps the app alive while the user is back in
/// their app). The keyboard then starts and stops dictations through
/// `SessionChannel`. After `settings.sessionTimeout` idle minutes the engine
/// stops and the session ends, turning the microphone indicator off.
@Observable
final class DictationSession {
    enum Phase: Equatable {
        case idle, listening, transcribing
    }

    enum Origin {
        case keyboard, app
    }

    /// One dictation, from the mic tap to its result.
    struct Recording {
        var id: UUID
        var origin: Origin
        /// The keyboard's text field to insert into, set only by the
        /// keyboard's Stop (where it was tapped). Nil when the dictation ends
        /// another way (length limit, interruption, stopped in the app): the
        /// result is then only offered through "paste last dictation".
        var documentID: UUID?
        var started = Date()
    }

    private enum AudioState {
        case stopped, starting, running, interrupted
    }

    private(set) var phase: Phase = .idle
    private(set) var recording: Recording?
    /// The keyboard session (microphone kept ready in the background).
    private(set) var keyboardSessionActive = false
    private(set) var sessionID: UUID?
    private(set) var endsAt: Date?
    private(set) var level: Float = 0
    private(set) var elapsed: Double = 0
    /// The latest in-app dictation, for the result card.
    private(set) var lastAppResult: String?
    /// Shown under the result (e.g. the length limit was reached).
    private(set) var notice: String?
    /// The shared folder couldn't be written: the keyboard can't hear from us.
    private(set) var channelProblem: String?
    /// Shown in the app (alert) when something went wrong.
    var alert: SessionAlert?
    /// "Go back to your app" screen after the keyboard opened the app.
    var showGoBack = false
    /// The dictation link was opened without a valid keyboard nonce: ask
    /// before turning the microphone on.
    private(set) var awaitingConfirmation = false

    private let capture = AudioCapture()
    private let settings: Settings
    private let transcriber: Transcriber
    private let history: HistoryStore
    private let demo: Bool

    private var audioState = AudioState.stopped
    /// Bumped whenever the audio is started, restarted or stopped; an await
    /// that comes back to a different generation was overtaken.
    private var audioGeneration = 0
    /// The audio generation whose start an interruption cut short: that
    /// start reports the failure.
    private var interruptedStart: Int?
    /// Bumped when the app goes to the background: a start made inside the
    /// app that is still waiting (permission, microphone) must not begin
    /// capture afterwards.
    private var foregroundGeneration = 0
    /// Starts from the keyboard's launch link in progress: the only starts
    /// allowed to finish in the background.
    private var linkStarts = 0
    private var commandObserver: DarwinObserver?
    private var handledCommands: [UUID] = []
    private var acks: [CommandAck] = []
    private var heartbeatTask: Task<Void, Never>?
    private var levelTask: Task<Void, Never>?
    private var messageResetTask: Task<Void, Never>?
    private var keyboardMessage: String?
    private var keyboardNotice: String?
    private var activity: Activity<SessionActivityAttributes>?
    private var observers: [NSObjectProtocol] = []

    #if DEBUG
    /// `-FlussoFakeMicWAV <path>`: dictations use this file instead of the
    /// microphone (the simulator often has no usable input).
    var fakeMicSamples: [Float]? {
        didSet { if fakeMicSamples != nil { capture.useSimulatedInput() } }
    }
    #endif

    init(settings: Settings, transcriber: Transcriber, history: HistoryStore, demo: Bool) {
        self.settings = settings
        self.transcriber = transcriber
        self.history = history
        self.demo = demo
        guard !demo else {
            keyboardSessionActive = true
            endsAt = Date().addingTimeInterval(4 * 60 + 32)
            return
        }
        SessionChannel.migrateLegacyFiles()
        SessionChannel.pruneClaims()
        // A previous run may have been killed mid-session.
        publish()
        // Commands left by the keyboard for a previous run are stale.
        for pending in SessionChannel.pendingCommands() {
            try? FileManager.default.removeItem(at: pending.url)
        }
        commandObserver = DarwinObserver(SessionChannel.commandNotification) { [weak self] in
            self?.processCommands()
        }
        SessionIntentBridge.end = { [weak self] in self?.endSession() }
        observeAudioNotifications()
        endStaleActivities()
    }

    var isRecording: Bool { phase == .listening }

    // MARK: - Entry points

    /// The keyboard opened `flusso://dictate` with a valid nonce: start (or
    /// keep) the session and start recording right away. This start may
    /// finish after the user went back to their app.
    func openedFromKeyboard(appWasActive: Bool, recordingID: UUID) {
        guard !demo else { return }
        awaitingConfirmation = false
        Task {
            guard await startKeyboardDictation(recordingID: recordingID, inFront: nil) else { return }
            showGoBack = !appWasActive && UIApplication.shared.applicationState != .background
        }
    }

    /// The dictation link without a valid nonce (another app, or too old):
    /// show the session screen and let the user start.
    func openedWithoutToken() {
        guard !demo else { return }
        if keyboardSessionActive {
            showGoBack = true
            return
        }
        awaitingConfirmation = true
        showGoBack = true
    }

    /// "Start Dictating" on the session screen.
    func confirmStart() {
        awaitingConfirmation = false
        let generation = foregroundGeneration
        Task {
            // On failure close the screen so the alert can show.
            let started = await startKeyboardDictation(recordingID: UUID(), inFront: generation)
            if !started { showGoBack = false }
        }
    }

    /// "Start Keyboard Session" in the app: the microphone stays ready for
    /// Flusso Keyboard, nothing is recorded yet.
    func startSessionFromApp() {
        guard !demo, !keyboardSessionActive else {
            showGoBack = true
            return
        }
        let generation = foregroundGeneration
        Task {
            guard await prepareToRecord(forKeyboard: false) else { return }
            guard await stillInFront(generation) else { return abandonStart() }
            if !keyboardSessionActive { startKeyboardSession() }
            publish()
            showGoBack = true
        }
    }

    /// The in-app Dictate button.
    func toggleAppDictation() {
        switch phase {
        case .idle:
            if demo {
                lastAppResult = DemoData.sampleResult
                return
            }
            let generation = foregroundGeneration
            Task {
                guard await prepareToRecord(forKeyboard: false) else { return }
                guard await stillInFront(generation) else { return abandonStart() }
                guard phase == .idle else { return }
                beginRecording(Recording(id: UUID(), origin: .app))
            }
        case .listening:
            finishRecording()
        case .transcribing:
            break
        }
    }

    func cancelDictation() {
        guard phase == .listening else { return }
        capture.discardRecording()
        levelTask?.cancel()
        level = 0
        phase = .idle
        recording = nil
        if !keyboardSessionActive { stopAudio() }
        touch()
        publish()
        updateActivity()
    }

    func endSession() {
        awaitingConfirmation = false
        guard keyboardSessionActive || audioState != .stopped else {
            showGoBack = false
            return
        }
        if phase == .listening {
            capture.discardRecording()
            phase = .idle
            recording = nil
        }
        levelTask?.cancel()
        heartbeatTask?.cancel()
        level = 0
        keyboardSessionActive = false
        sessionID = nil
        endsAt = nil
        showGoBack = false
        stopAudio()
        endActivity()
        publish()
        Log.session.info("Session ended")
    }

    func dismissResult() {
        lastAppResult = nil
        notice = nil
    }

    /// The user left the app. Starts made inside the app that are still
    /// waiting are dropped, and without a keyboard session an in-app
    /// dictation is cancelled: nothing records in the background unless
    /// the keyboard asked for it.
    func didEnterBackground() {
        foregroundGeneration += 1
        // The user went back to their app: the hint did its job.
        showGoBack = false
        guard !demo, !keyboardSessionActive else { return }
        if phase == .listening {
            cancelDictation()
        } else if audioState != .stopped, linkStarts == 0 {
            Log.session.info("Left the app while the microphone was starting: start dropped")
            stopAudio()
        }
    }

    /// A start made inside the app may begin capture only while the app is
    /// in front and hasn't been in the background since. Waits a moment
    /// while the app is just inactive (e.g. the permission alert closing).
    private func stillInFront(_ generation: Int) async -> Bool {
        for _ in 0..<20 where UIApplication.shared.applicationState == .inactive && generation == foregroundGeneration {
            try? await Task.sleep(for: .milliseconds(50))
        }
        return generation == foregroundGeneration && UIApplication.shared.applicationState == .active
    }

    /// An in-app start found the app in the background: release the
    /// microphone unless something else uses it.
    private func abandonStart() {
        Log.session.info("In-app start dropped: Flusso is no longer in front")
        guard !keyboardSessionActive, phase != .listening, linkStarts == 0, audioState != .stopped else { return }
        stopAudio()
    }

    // MARK: - Keyboard commands

    /// Handles every command file, oldest first, and acknowledges each one
    /// in the state file. A command is acted on only if it names the current
    /// session and dictation.
    private func processCommands() {
        guard !demo else { return }
        var answered = false
        for (command, url) in SessionChannel.pendingCommands() {
            // Removing the file claims the command: one the keyboard took back
            // after giving up on it is never acted on.
            guard (try? FileManager.default.removeItem(at: url)) != nil else { continue }
            guard !handledCommands.contains(command.id) else { continue }
            handledCommands.append(command.id)
            if handledCommands.count > 64 { handledCommands.removeFirst(handledCommands.count - 64) }
            guard Date().timeIntervalSince(command.date) < KeyboardCommand.lifetime else { continue }
            let ack = handle(command)
            Log.session.info("Keyboard command \(command.kind.rawValue, privacy: .public): \(ack.outcome.rawValue, privacy: .public)")
            acks.append(ack)
            if acks.count > 8 { acks.removeFirst(acks.count - 8) }
            answered = true
        }
        if answered { publish() }
    }

    private func handle(_ command: KeyboardCommand) -> CommandAck {
        func ack(_ outcome: CommandAck.Outcome, _ reason: String? = nil) -> CommandAck {
            CommandAck(id: command.id, outcome: outcome, reason: reason)
        }
        // Every command names the session the keyboard saw; one for another
        // (ended or newer) session is never acted on.
        guard keyboardSessionActive, let sessionID, command.sessionID == sessionID else {
            if command.kind == .start, !keyboardSessionActive { return ack(.needsApp) }
            return ack(.rejected, command.kind == .start ? "Tap the mic again" : nil)
        }
        switch command.kind {
        case .start:
            let recordingID = command.recordingID ?? UUID()
            guard phase == .idle else {
                return ack(.rejected, phase == .transcribing ? "Still transcribing" : "Flusso is already listening")
            }
            if audioState == .running, capture.isRunning {
                beginRecording(Recording(id: recordingID, origin: .keyboard))
                return ack(.accepted)
            }
            if UIApplication.shared.applicationState == .active {
                // Flusso Keyboard used inside Flusso while the microphone is
                // off: no need to bounce through the URL.
                let generation = foregroundGeneration
                Task { await startKeyboardDictation(recordingID: recordingID, inFront: generation) }
                return ack(.accepted)
            }
            if audioState == .interrupted {
                // A call or another app holds the microphone.
                return ack(.rejected, "The microphone is in use")
            }
            return ack(.needsApp)
        case .stop, .cancel:
            guard let recording, command.recordingID == recording.id, phase == .listening else {
                return ack(.rejected)
            }
            if command.kind == .stop {
                // Insert where Stop was tapped (the field may have a new id
                // since the start, e.g. after the trip through this app).
                // Without a Stop nothing is inserted automatically.
                if let documentID = command.documentID { self.recording?.documentID = documentID }
                finishRecording()
            } else {
                cancelDictation()
            }
            return ack(.accepted)
        case .end:
            endSession()
            return ack(.accepted)
        }
    }

    // MARK: - Recording

    /// Starts the keyboard session if needed, then a keyboard dictation.
    /// `inFront`: the foreground generation of a start made inside the app,
    /// which may begin capture only while the app is in front; nil for the
    /// keyboard's launch link, which may finish in the background.
    @discardableResult
    private func startKeyboardDictation(recordingID: UUID, inFront generation: Int?) async -> Bool {
        let fromLink = generation == nil
        if fromLink { linkStarts += 1 }
        defer { if fromLink { linkStarts -= 1 } }
        guard await prepareToRecord(forKeyboard: true) else { return false }
        if let generation, !(await stillInFront(generation)) {
            abandonStart()
            return false
        }
        if !keyboardSessionActive { startKeyboardSession() }
        if phase == .idle {
            beginRecording(Recording(id: recordingID, origin: .keyboard))
        } else {
            publish()
        }
        return true
    }

    /// Permission, model and audio session.
    private func prepareToRecord(forKeyboard: Bool) async -> Bool {
        switch transcriber.status {
        case .noModel, .failed:
            fail(.noModel, keyboard: forKeyboard)
            return false
        case .loading, .ready:
            break
        }
        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            break
        case .undetermined:
            guard await AVAudioApplication.requestRecordPermission() else {
                fail(.microphoneDenied, keyboard: forKeyboard)
                return false
            }
        default:
            fail(.microphoneDenied, keyboard: forKeyboard)
            return false
        }
        return await ensureAudio(forKeyboard: forKeyboard)
    }

    /// Starts the audio session and engine unless they already run.
    private func ensureAudio(forKeyboard: Bool) async -> Bool {
        if audioState == .running, capture.isRunning { return true }
        if audioState == .starting {
            // Another caller is starting it: wait for that attempt.
            let generation = audioGeneration
            while audioState == .starting, generation == audioGeneration {
                try? await Task.sleep(for: .milliseconds(50))
            }
            return audioState == .running
        }
        audioGeneration += 1
        let generation = audioGeneration
        audioState = .starting
        var failure: Error?
        do {
            try await capture.activateAndStart()
        } catch {
            failure = error
        }
        guard generation == audioGeneration else {
            if interruptedStart == generation {
                // A call or another app took the microphone while it was
                // starting; the interruption handler rolled the start back.
                interruptedStart = nil
                Log.session.info("Audio start interrupted")
                fail(.audio("A call or another app is using the microphone. Try again when it's free."),
                     keyboard: forKeyboard)
            } else {
                // Ended (or restarted) while starting. `stopAudio` queued its
                // deactivation after this start, so nothing is left running.
                Log.session.info("Audio start overtaken")
            }
            return false
        }
        if let failure {
            audioState = .stopped
            Log.session.error("Audio start failed: \(failure.localizedDescription, privacy: .public)")
            fail(.audio(failure.localizedDescription), keyboard: forKeyboard)
            return false
        }
        audioState = .running
        return true
    }

    private func stopAudio() {
        audioGeneration += 1
        audioState = .stopped
        capture.stopAndDeactivate()
    }

    private func beginRecording(_ new: Recording) {
        recording = new
        if new.origin == .app { lastAppResult = nil }
        notice = nil
        keyboardNotice = nil
        keyboardMessage = nil
        capture.beginRecording()
        phase = .listening
        elapsed = 0
        touch()
        publish()
        updateActivity()
        levelTask?.cancel()
        levelTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self, self.phase == .listening, let recording = self.recording else { return }
                self.level = self.capture.currentLevel
                #if DEBUG
                if self.fakeMicSamples != nil { self.level = Float.random(in: 0.3...0.8) }
                #endif
                self.elapsed = Date().timeIntervalSince(recording.started)
                if self.capture.reachedLimit || self.elapsed >= AudioCapture.maxSeconds {
                    Log.session.info("Recording limit reached")
                    self.finishRecording(atLimit: true)
                    return
                }
                if self.keyboardSessionActive { self.publish() }
            }
        }
    }

    private func finishRecording(atLimit: Bool = false) {
        guard phase == .listening, let recording else { return }
        levelTask?.cancel()
        var samples = capture.endRecording()
        #if DEBUG
        if let fake = fakeMicSamples { samples = fake }
        #endif
        let duration = Double(samples.count) / AudioCapture.sampleRate
        level = 0
        phase = .transcribing
        if atLimit {
            let minutes = Int(AudioCapture.maxSeconds / 60)
            let limit = minutes >= 1 ? "\(minutes)-minute" : "\(Int(AudioCapture.maxSeconds))-second"
            notice = "Stopped at the \(limit) limit. Everything up to it is transcribed."
            keyboardNotice = "Limit reached"
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
        publish()
        updateActivity()
        if !keyboardSessionActive { stopAudio() }

        Task {
            defer {
                if self.recording?.id == recording.id { self.recording = nil }
                phase = .idle
                touch()
                publish()
                updateActivity()
                if atLimit { clearKeyboardNotice(after: 4) }
            }
            do {
                // The model may still be loading right after launch.
                while transcriber.status == .loading { try await Task.sleep(for: .milliseconds(100)) }
                let text = try await transcriber.transcribe(samples)
                guard !text.isEmpty else {
                    showKeyboardError("No speech detected")
                    if recording.origin == .app { alert = .noSpeech }
                    return
                }
                let result = DictationResult(id: recording.id, text: text,
                                             source: recording.origin == .keyboard ? .keyboard : .app,
                                             documentID: recording.origin == .keyboard ? recording.documentID : nil)
                do {
                    try SessionChannel.save(result, to: DictationResult.file)
                    channelProblem = nil
                } catch {
                    Log.session.error("Couldn't share the result: \(error.localizedDescription, privacy: .public)")
                    channelProblem = error.localizedDescription
                    // The state file may still reach the keyboard: say it there too.
                    if recording.origin == .keyboard { fail(.sharing(error.localizedDescription), keyboard: true) }
                }
                history.record(text: text, duration: duration, fromKeyboard: recording.origin == .keyboard,
                               keep: settings.keepHistory)
                if recording.origin == .app { lastAppResult = text }
                Log.session.info("Dictation done: \(text.count) characters from \(duration, format: .fixed(precision: 1)) s")
            } catch {
                Log.session.error("Transcription failed: \(error.localizedDescription, privacy: .public)")
                showKeyboardError("Transcription failed")
                if recording.origin == .app { alert = .transcription(error.localizedDescription) }
            }
        }
    }

    // MARK: - Session

    private func startKeyboardSession() {
        keyboardSessionActive = true
        sessionID = UUID()
        touch()
        startActivity()
        heartbeatTask?.cancel()
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(SessionChannel.heartbeatInterval))
                guard let self, self.keyboardSessionActive else { return }
                if self.phase == .idle, let endsAt = self.endsAt, Date() >= endsAt {
                    Log.session.info("Session timed out")
                    self.endSession()
                    return
                }
                // A missed Darwin notification is picked up here.
                self.processCommands()
                self.publish()
            }
        }
        Log.session.info("Keyboard session started (\(self.settings.sessionTimeout) min)")
    }

    /// Restarts the idle countdown.
    private func touch() {
        guard keyboardSessionActive else { return }
        endsAt = Date().addingTimeInterval(TimeInterval(settings.sessionTimeout * 60))
    }

    // MARK: - State for the keyboard

    private func publish() {
        guard !demo else { return }
        let state = SessionState(
            sessionAlive: keyboardSessionActive,
            sessionID: sessionID,
            phase: keyboardMessage != nil ? .error : phase.shared,
            recordingID: recording?.id,
            recordingFromKeyboard: recording?.origin == .keyboard,
            level: phase == .listening ? level : 0,
            message: keyboardMessage,
            notice: keyboardNotice,
            heartbeat: Date(),
            endsAt: endsAt,
            modelReady: transcriber.isReady,
            acks: acks)
        do {
            try SessionChannel.save(state, to: SessionState.file)
            if channelProblem != nil, phase != .transcribing { channelProblem = nil }
        } catch {
            if channelProblem == nil {
                Log.session.error("Couldn't publish the session state: \(error.localizedDescription, privacy: .public)")
            }
            channelProblem = error.localizedDescription
        }
        SessionChannel.post(SessionChannel.stateNotification)
    }

    private func showKeyboardError(_ message: String) {
        keyboardMessage = message
        publish()
        messageResetTask?.cancel()
        messageResetTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard let self, !Task.isCancelled else { return }
            self.keyboardMessage = nil
            self.publish()
        }
    }

    private func clearKeyboardNotice(after seconds: Double) {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, self.phase == .idle else { return }
            self.keyboardNotice = nil
            self.publish()
        }
    }

    private func fail(_ alert: SessionAlert, keyboard: Bool) {
        if keyboard { showKeyboardError(alert.keyboardText) }
        self.alert = alert
    }

    // MARK: - Interruptions, configuration changes, media services reset

    private func observeAudioNotifications() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let type = raw.flatMap(AVAudioSession.InterruptionType.init(rawValue:))
            let rawOptions = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: rawOptions)
            MainActor.assumeIsolated { self?.handleInterruption(type, options: options) }
        })
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleConfigurationChange() }
        })
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleMediaServicesReset() }
        })
    }

    private func handleInterruption(_ type: AVAudioSession.InterruptionType?, options: AVAudioSession.InterruptionOptions) {
        switch type {
        case .began:
            Log.session.info("Audio interrupted")
            // Keep what was said so far.
            if phase == .listening { finishRecording() }
            switch audioState {
            case .starting:
                // The start in progress reports the failure.
                interruptedStart = audioGeneration
                if keyboardSessionActive {
                    // Resumed when the interruption ends.
                    audioGeneration += 1
                    audioState = .interrupted
                } else {
                    // The first start: there is no session to resume later.
                    // Roll it back (queued after the activation).
                    stopAudio()
                }
            case .running:
                audioGeneration += 1
                audioState = .interrupted
            case .stopped, .interrupted:
                break
            }
        case .ended:
            guard keyboardSessionActive, audioState == .interrupted else { return }
            guard options.contains(.shouldResume) else {
                Log.session.info("Interruption ended without resume: ending the session")
                endSession()
                return
            }
            restartAudio(reason: "interruption")
        default:
            break
        }
    }

    private func handleConfigurationChange() {
        guard audioState == .running, keyboardSessionActive || phase == .listening else { return }
        restartAudio(reason: "configuration change")
    }

    private func restartAudio(reason: String) {
        audioGeneration += 1
        let generation = audioGeneration
        audioState = .starting
        Task {
            do {
                try await capture.restart()
                guard generation == audioGeneration else { return }
                audioState = .running
                publish()
            } catch {
                guard generation == audioGeneration else { return }
                Log.session.error("Couldn't restart audio after \(reason, privacy: .public): \(error.localizedDescription, privacy: .public)")
                audioState = .stopped
                if phase == .listening { finishRecording() }
                endSession()
            }
        }
    }

    /// Every audio object is gone: keep what was said, rebuild the engine and
    /// bring the session back if there was one.
    private func handleMediaServicesReset() {
        Log.session.info("Media services were reset")
        if phase == .listening { finishRecording() }
        let hadSession = keyboardSessionActive
        audioGeneration += 1
        audioState = .stopped
        Task {
            await capture.rebuild()
            guard hadSession, keyboardSessionActive else { return }
            let restarted = await ensureAudio(forKeyboard: true)
            if restarted { publish() } else { endSession() }
        }
    }

    // MARK: - Live Activity

    private func startActivity() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled, activity == nil else { return }
        do {
            activity = try Activity.request(
                attributes: SessionActivityAttributes(),
                content: .init(state: activityState, staleDate: activityStaleDate))
        } catch {
            Log.session.error("Live Activity failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private var activityState: SessionActivityAttributes.ContentState {
        let phase: SessionActivityAttributes.ContentState.Phase = switch self.phase {
        case .idle: .ready
        case .listening: .listening
        case .transcribing: .transcribing
        }
        return .init(phase: phase, endsAt: endsAt ?? Date())
    }

    /// When the Live Activity should read as ended if the app couldn't update
    /// it (killed): the idle timeout, or the longest dictation plus the
    /// timeout while recording.
    private var activityStaleDate: Date {
        let timeout = TimeInterval(settings.sessionTimeout * 60)
        let grace = SessionChannel.heartbeatTolerance
        switch phase {
        case .idle:
            return (endsAt ?? Date().addingTimeInterval(timeout)).addingTimeInterval(grace)
        case .listening:
            let started = recording?.started ?? Date()
            return started.addingTimeInterval(AudioCapture.maxSeconds + timeout + grace)
        case .transcribing:
            return Date().addingTimeInterval(timeout + 120)
        }
    }

    // Activity isn't Sendable: look it up again off the main actor by id.
    private func updateActivity() {
        guard let id = activity?.id, keyboardSessionActive else { return }
        let content = ActivityContent(state: activityState, staleDate: activityStaleDate)
        Task.detached {
            for activity in Activity<SessionActivityAttributes>.activities where activity.id == id {
                await activity.update(content)
            }
        }
    }

    private func endActivity() {
        guard let id = activity?.id else { return }
        activity = nil
        Task.detached {
            for activity in Activity<SessionActivityAttributes>.activities where activity.id == id {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    private func endStaleActivities() {
        Task {
            for activity in Activity<SessionActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}

private extension DictationSession.Phase {
    var shared: SessionState.Phase {
        switch self {
        case .idle: .idle
        case .listening: .listening
        case .transcribing: .transcribing
        }
    }
}

enum SessionAlert: Identifiable, Equatable {
    case noModel
    case microphoneDenied
    case audio(String)
    case transcription(String)
    case noSpeech
    case sharing(String)

    var id: String { title }

    var title: String {
        switch self {
        case .noModel: "Download the speech model first"
        case .microphoneDenied: "Microphone access is off"
        case .audio: "The microphone couldn't start"
        case .transcription: "Transcription failed"
        case .noSpeech: "No speech detected"
        case .sharing: "Flusso Keyboard couldn't get the text"
        }
    }

    var message: String {
        switch self {
        case .noModel: "Flusso transcribes on your iPhone with a speech model you download once (740 MB)."
        case .microphoneDenied: "Allow Flusso to use the microphone in Settings to dictate."
        case .audio(let reason): reason
        case .transcription(let reason): reason
        case .noSpeech: "Flusso didn't hear any words. Try again a little closer to the microphone."
        case .sharing(let reason): "\(reason) Your dictation is in History."
        }
    }

    var keyboardText: String {
        switch self {
        case .noModel: "Open Flusso to download the model"
        case .microphoneDenied: "Allow the microphone in Flusso"
        case .audio: "The microphone couldn't start"
        case .transcription: "Transcription failed"
        case .noSpeech: "No speech detected"
        case .sharing: "Couldn't send the text: it's in Flusso History"
        }
    }
}

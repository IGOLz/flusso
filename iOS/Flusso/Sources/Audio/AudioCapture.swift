@preconcurrency import AVFoundation
import Foundation

nonisolated enum AudioCaptureError: LocalizedError {
    case noInput
    case startFailed(String)

    var errorDescription: String? {
        switch self {
        case .noInput: "No microphone is available."
        case .startFailed(let reason): "The microphone couldn't start (\(reason))."
        }
    }
}

/// Microphone input through AVAudioEngine, converted to 16 kHz mono float.
///
/// The engine keeps running for the whole keyboard session (that is what
/// keeps the app alive in the background), but samples are kept only
/// between `beginRecording()` and `endRecording()`: anything else is dropped
/// in the tap callback, never stored.
nonisolated final class AudioCapture: @unchecked Sendable {
    static let sampleRate = 16_000.0
    /// Longest dictation; the session stops and transcribes at this point.
    /// DEBUG: `-FlussoMaxRecordingSeconds <s>` shortens it for testing.
    static let maxSeconds: Double = {
        #if DEBUG
        let override = UserDefaults.standard.double(forKey: "FlussoMaxRecordingSeconds")
        if override > 0 { return override }
        #endif
        return 600
    }()
    static var maxSamples: Int { Int(sampleRate * maxSeconds) }

    #if DEBUG
    /// `-FlussoAudioStartDelay <s>`: slows every microphone start, to test
    /// leaving the app while it starts.
    private static let startDelay = UserDefaults.standard.double(forKey: "FlussoAudioStartDelay")
    #endif

    /// Only touched on `queue` (replaced after a media services reset).
    private var engine = AVAudioEngine()
    /// Every AVAudioSession / AVAudioEngine call runs here, never on the main
    /// thread (activation can block for seconds).
    private let queue = DispatchQueue(label: "dev.igol.flusso.audio", qos: .userInitiated)
    private let lock = NSLock()
    // Guarded by `lock`.
    private var recording = false
    private var samples: [Float] = []
    private var converter: AVAudioConverter?
    private var level: Float = 0
    private var running = false
    private var limitReached = false
    /// DEBUG simulator testing: no microphone input, silence played instead
    /// so background audio keeps the app alive (see TestHooks).
    private var simulated = false
    // Only touched on `queue`.
    private var silence: AVAudioSourceNode?

    private let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate,
                                       channels: 1, interleaved: false)!

    var isRunning: Bool { lock.withLock { running } }

    /// Smoothed input level, 0…1 (only meaningful while recording).
    var currentLevel: Float {
        lock.withLock { level }
    }

    /// The current dictation hit `maxSeconds`; later audio is dropped.
    var reachedLimit: Bool {
        lock.withLock { limitReached }
    }

    func useSimulatedInput() {
        lock.withLock { simulated = true }
    }

    /// Activates the audio session (play and record, mixing with other
    /// audio so the user's music keeps playing) and starts the engine. A
    /// failed start deactivates the session again.
    func activateAndStart() async throws {
        try await onQueue {
            #if DEBUG
            if Self.startDelay > 0 { Thread.sleep(forTimeInterval: Self.startDelay) }
            #endif
            let session = AVAudioSession.sharedInstance()
            if self.lock.withLock({ self.simulated }) {
                // No input device at all (it can hang in the simulator).
                try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            } else {
                // HFP: headset and AirPods microphones; A2DP: high-quality
                // output for the user's music while the mic is ready.
                try session.setCategory(.playAndRecord, mode: .default,
                                        options: [.mixWithOthers, .allowBluetoothHFP, .allowBluetoothA2DP, .defaultToSpeaker])
            }
            try session.setActive(true)
            do {
                try self.startEngine()
            } catch {
                self.rollBack()
                throw error
            }
        }
    }

    /// Stops the engine and releases the audio session (the microphone
    /// indicator turns off, other apps' audio is told it can resume).
    func stopAndDeactivate() {
        lock.withLock {
            recording = false
            samples = []
            level = 0
            running = false
            limitReached = false
            converter?.reset()
        }
        queue.async {
            self.rollBack()
        }
    }

    /// After an interruption or a configuration change. A failed restart
    /// deactivates the session.
    func restart() async throws {
        try await onQueue {
            self.stopEngine()
            do {
                try AVAudioSession.sharedInstance().setActive(true)
                try self.startEngine()
            } catch {
                self.rollBack()
                throw error
            }
        }
    }

    /// After a media services reset every audio object is invalid: throw
    /// the engine away and make a new one (stopped; call `activateAndStart`).
    func rebuild() async {
        try? await onQueue {
            self.silence = nil
            self.engine = AVAudioEngine()
            self.lock.withLock {
                self.converter = nil
                self.running = false
            }
        }
    }

    // MARK: - Engine (on `queue`)

    private func onQueue(_ work: @escaping @Sendable () throws -> Void) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    try work()
                    cont.resume()
                } catch {
                    cont.resume(throwing: error)
                }
            }
        }
    }

    private func rollBack() {
        stopEngine()
        lock.withLock { running = false }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func startEngine() throws {
        if engine.isRunning {
            lock.withLock { running = true }
            return
        }
        if lock.withLock({ simulated }) {
            let output = engine.outputNode.inputFormat(forBus: 0)
            let format = AVAudioFormat(standardFormatWithSampleRate: output.sampleRate > 0 ? output.sampleRate : 48_000, channels: 1)!
            let node = AVAudioSourceNode(format: format) { silent, _, frames, buffers in
                for buffer in UnsafeMutableAudioBufferListPointer(buffers) {
                    memset(buffer.mData, 0, Int(buffer.mDataByteSize))
                }
                silent.pointee = true
                _ = frames
                return noErr
            }
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            silence = node
        } else {
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { throw AudioCaptureError.noInput }
            let converter = AVAudioConverter(from: format, to: target)
            converter?.downmix = true
            lock.withLock { self.converter = converter }
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
                self?.process(buffer)
            }
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            stopEngine()
            throw AudioCaptureError.startFailed(error.localizedDescription)
        }
        lock.withLock { running = true }
    }

    private func stopEngine() {
        if !lock.withLock({ simulated }) {
            engine.inputNode.removeTap(onBus: 0)
        }
        engine.stop()
        if let silence {
            engine.detach(silence)
            self.silence = nil
        }
    }

    // MARK: - Recording

    func beginRecording() {
        lock.withLock {
            // A fresh resampler: nothing from the previous dictation leaks in.
            converter?.reset()
            samples = []
            samples.reserveCapacity(Int(Self.sampleRate * 30))
            level = 0
            limitReached = false
            recording = true
        }
    }

    func endRecording() -> [Float] {
        lock.withLock {
            recording = false
            level = 0
            // The resampler holds a few milliseconds back: flush them.
            flushConverter()
            converter?.reset()
            let out = samples
            samples = []
            return out
        }
    }

    func discardRecording() {
        lock.withLock {
            recording = false
            level = 0
            samples = []
            converter?.reset()
        }
    }

    /// Lock held.
    private func flushConverter() {
        guard let converter, !limitReached,
              let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: 4096) else { return }
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            status.pointee = .endOfStream
            return nil
        }
        guard error == nil, let channel = out.floatChannelData?[0] else { return }
        append(UnsafeBufferPointer(start: channel, count: Int(out.frameLength)))
    }

    /// Lock held. Keeps at most `maxSamples`.
    private func append(_ chunk: UnsafeBufferPointer<Float>) {
        let room = Self.maxSamples - samples.count
        guard room > 0 else {
            limitReached = true
            return
        }
        if chunk.count >= room {
            samples.append(contentsOf: chunk.prefix(room))
            limitReached = true
        } else {
            samples.append(contentsOf: chunk)
        }
    }

    // MARK: - Audio thread

    private func process(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        defer { lock.unlock() }
        // Outside a dictation the audio is dropped right here.
        guard recording, !limitReached, let converter else { return }

        let ratio = Self.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
        guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }
        let feed = FeedOnce(buffer)
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            feed.next(status)
        }
        guard error == nil, let channel = out.floatChannelData?[0] else { return }
        let count = Int(out.frameLength)
        let chunk = UnsafeBufferPointer(start: channel, count: count)
        append(chunk)

        // RMS → 0…1 on a rough dB scale, smoothed.
        var sum: Float = 0
        for s in chunk { sum += s * s }
        let rms = count > 0 ? (sum / Float(count)).squareRoot() : 0
        let db = 20 * log10(max(rms, 1e-6))
        let normalized = max(0, min(1, (db + 55) / 45))
        level = level * 0.6 + normalized * 0.4
    }
}

/// Hands one buffer to AVAudioConverter, then reports "no data for now".
nonisolated private final class FeedOnce: @unchecked Sendable {
    private var buffer: AVAudioPCMBuffer?

    init(_ buffer: AVAudioPCMBuffer) { self.buffer = buffer }

    func next(_ status: UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer? {
        guard let buffer else {
            status.pointee = .noDataNow
            return nil
        }
        self.buffer = nil
        status.pointee = .haveData
        return buffer
    }
}

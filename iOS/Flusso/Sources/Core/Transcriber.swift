import Foundation
import Observation
import os

extension Log {
    nonisolated static let session = Logger(subsystem: "dev.igol.flusso", category: "session")
}

/// The speech engine (transcribe.cpp, shared with the Mac app) plus the
/// same text pipeline the Mac app uses:
/// cleanup → numbers as digits → snippets, with the dictionary around them.
@Observable
final class Transcriber {
    enum Status: Equatable {
        case noModel, loading, ready
        case failed(String)
    }

    private(set) var status: Status = .noModel
    private let engine = TranscriptionEngine()
    private let settings: Settings
    private let demo: Bool
    /// Bumped by every load and unload: a load that finishes after an
    /// unload (model deleted meanwhile) doesn't mark the engine ready.
    private var generation = 0

    init(settings: Settings, demo: Bool = false) {
        self.settings = settings
        self.demo = demo
        if demo { status = .ready }
    }

    var isReady: Bool { status == .ready }

    /// Loads and warms up the model if it is on disk.
    func loadIfAvailable() {
        guard !demo, status != .loading, status != .ready else { return }
        let path = ModelStore.fileURL.path
        guard FileManager.default.fileExists(atPath: path) else {
            status = .noModel
            return
        }
        status = .loading
        generation += 1
        let generation = generation
        Task {
            do {
                try await engine.load(path: path)
                guard generation == self.generation else { return }
                status = .ready
            } catch {
                guard generation == self.generation else { return }
                Log.engine.error("Model load failed: \(error.localizedDescription, privacy: .public)")
                status = .failed(error.localizedDescription)
            }
        }
    }

    /// Stops new transcriptions right away and returns once the engine has
    /// freed the model (a transcription in progress finishes first).
    func unload() async {
        generation += 1
        status = .noModel
        await engine.unloadAndWait()
    }

    /// 16 kHz mono float samples → final text (empty when nothing was said).
    func transcribe(_ samples: [Float]) async throws -> String {
        if demo { return DemoData.sampleResult }
        guard status == .ready else { throw EngineError.notLoaded }
        // Automatic language detection: Parakeet Ultra knows 25 languages.
        let raw = try await engine.transcribe(samples, language: nil, skipSilence: true)
        return await process(raw)
    }

    /// The text pipeline alone (also used by the self-test hook).
    func process(_ raw: String) async -> String {
        var text = TextCleanup.clean(raw, removeFillers: settings.removeFillers)
        if settings.numbersAsDigits { text = SpokenNumbers.normalize(text) }
        let entries = settings.dictionary
        let snippets = settings.snippets
        guard !text.isEmpty, !entries.isEmpty || !snippets.isEmpty else { return text }
        let input = text
        return await Task.detached(priority: .userInitiated) {
            Snippets.expand(input, snippets: snippets) { CustomDictionary.apply($0, entries: entries) }
        }.value
    }
}

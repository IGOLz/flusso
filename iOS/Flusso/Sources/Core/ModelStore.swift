import CryptoKit
import Foundation
import Network
import Observation
import UIKit

/// Parakeet Ultra (Q8_0 GGUF, CC-BY-4.0): download on request, resume,
/// SHA-256 check, delete. Same file and checksum as the Mac and Android apps.
///
/// One long-lived instance (`shared`) owns the background URLSession, created
/// at launch by the app delegate so a relaunch for background events always
/// finds it. Every download, cancel and delete bumps `generation`; callbacks
/// and verifications from an older generation are ignored.
@Observable
final class ModelStore {
    nonisolated static let fileName = "parakeet-ultra-Q8_0.gguf"
    nonisolated static let remoteURL = URL(string: "https://huggingface.co/handy-computer/parakeet-ultra-gguf/resolve/39eeb55181f0d354fd934f06e92fd8d5037fed8e/parakeet-ultra-Q8_0.gguf")!
    nonisolated static let sha256 = "007a59761e9258779f189df396b50d12b83bb5b79e66df4b955c230d2f2a0a59"
    nonisolated static let sizeBytes: Int64 = 740_363_168
    nonisolated static let sessionID = "dev.igol.flusso.model-download"

    /// The app's store (not for demo mode).
    static let shared = ModelStore()

    enum State: Equatable {
        case missing
        case downloading(received: Int64, total: Int64)
        case verifying
        case ready
        case failed(String)
    }

    private(set) var state: State = .missing
    /// Wi-Fi off / cellular data: shown before downloading.
    private(set) var isExpensiveNetwork = false
    /// Deleting the model (engine unloading, file being removed).
    private(set) var isDeleting = false
    /// The last delete failed.
    var deleteError: String?

    nonisolated static var directory: URL {
        URL.applicationSupportDirectory.appending(path: "Models", directoryHint: .isDirectory)
    }

    nonisolated static var fileURL: URL { directory.appending(path: fileName) }
    nonisolated private static var resumeDataURL: URL { directory.appending(path: "download.resume") }
    /// The single record used before one record per task.
    nonisolated private static var legacyPendingInstallURL: URL { directory.appending(path: "pending-install.json") }
    nonisolated private static let pendingSuffix = ".pending.json"

    /// Written next to a task's staged file (`staged-<generation>-<task>.gguf`
    /// → `staged-<generation>-<task>.pending.json`) before the finished
    /// download is acknowledged, so a relaunch can verify and install it.
    /// One record per task: cleaning up one task never touches another's.
    nonisolated static func pendingRecordURL(for staged: URL) -> URL {
        directory.appending(path: staged.deletingPathExtension().lastPathComponent + pendingSuffix)
    }
    nonisolated static let generationKey = "modelDownloadGeneration"

    /// Called on the main actor when a verified model is in place.
    var onReady: (() -> Void)?
    /// The system's completion handler for background session events.
    @ObservationIgnored var backgroundCompletion: (() -> Void)? {
        didSet { callBackgroundCompletionIfDone() }
    }

    private let demo: Bool
    private var session: URLSession!
    private let delegate = DownloadDelegate()
    private let pathMonitor = NWPathMonitor()
    @ObservationIgnored private var generation: Int {
        didSet { UserDefaults.standard.set(generation, forKey: Self.generationKey) }
    }
    @ObservationIgnored private var backgroundEventsDone = false

    init(demo: Bool = false) {
        self.demo = demo
        generation = UserDefaults.standard.integer(forKey: Self.generationKey)
        if demo {
            state = .ready
            return
        }
        if FileManager.default.fileExists(atPath: Self.fileURL.path) {
            state = .ready
        }
        // Before the session exists, so no delegate callback races it.
        resumePendingInstall()
        delegate.owner = self
        let config = URLSessionConfiguration.background(withIdentifier: Self.sessionID)
        config.isDiscretionary = false
        config.sessionSendsLaunchEvents = true
        config.allowsCellularAccess = true
        session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        // Reattach to a download that continued while the app wasn't running.
        let current = generation
        session.getAllTasks { tasks in
            var running = false
            for task in tasks where task.state == .running || task.state == .suspended {
                if DownloadDelegate.generation(of: task) == current {
                    running = true
                } else {
                    task.cancel()
                }
            }
            Task { @MainActor in
                if running, self.state == .missing, self.generation == current {
                    self.state = .downloading(received: 0, total: Self.sizeBytes)
                }
            }
        }
        pathMonitor.pathUpdateHandler = { path in
            let expensive = path.isExpensive
            Task { @MainActor in self.isExpensiveNetwork = expensive }
        }
        pathMonitor.start(queue: .global(qos: .utility))
    }

    var isReady: Bool { state == .ready }

    var isDownloading: Bool {
        switch state {
        case .downloading, .verifying: true
        default: false
        }
    }

    var progress: Double {
        if case .downloading(let received, let total) = state, total > 0 {
            return Double(received) / Double(total)
        }
        return state == .verifying || state == .ready ? 1 : 0
    }

    /// Bytes on disk, for Settings.
    var sizeOnDisk: Int64? {
        if demo { return Self.sizeBytes }
        let values = try? Self.fileURL.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey])
        return (values?.totalFileAllocatedSize ?? values?.fileSize).map(Int64.init)
    }

    /// Free space the system will make available for an important download.
    nonisolated static func availableCapacity() -> Int64? {
        let values = try? URL.applicationSupportDirectory.deletingLastPathComponent()
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }

    // MARK: - Actions

    func download() {
        guard !demo, !isReady, !isDownloading, !isDeleting else { return }
        if let free = Self.availableCapacity(), free < Self.sizeBytes + 200_000_000 {
            state = .failed("Not enough storage. Flusso needs about 940 MB free to download the speech model.")
            return
        }
        do {
            try FileManager.default.createDirectory(at: Self.directory, withIntermediateDirectories: true)
            var dir = Self.directory
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try dir.setResourceValues(values)
        } catch {
            state = .failed(error.localizedDescription)
            return
        }
        generation += 1
        let task: URLSessionDownloadTask
        if let data = try? Data(contentsOf: Self.resumeDataURL) {
            try? FileManager.default.removeItem(at: Self.resumeDataURL)
            task = session.downloadTask(withResumeData: data)
            Log.models.info("Resuming the model download")
        } else {
            task = session.downloadTask(with: Self.remoteURL)
        }
        task.taskDescription = String(generation)
        task.countOfBytesClientExpectsToReceive = Self.sizeBytes
        task.priority = URLSessionTask.highPriority
        state = .downloading(received: 0, total: Self.sizeBytes)
        task.resume()
    }

    func cancelDownload() {
        guard !demo else { return }
        generation += 1
        let current = generation
        session?.getAllTasks { tasks in
            for task in tasks {
                if let task = task as? URLSessionDownloadTask {
                    task.cancel(byProducingResumeData: { data in
                        guard let data else { return }
                        Task { @MainActor in
                            // Not if the model was deleted in the meantime.
                            if self.generation == current { try? data.write(to: Self.resumeDataURL) }
                        }
                    })
                } else {
                    task.cancel()
                }
            }
        }
        // A verification in progress is dropped too (stale generation).
        Self.removeStagedFiles()
        if state != .ready { state = .missing }
    }

    /// Removes the model file. The caller unloads the engine first; the
    /// state changes only once the file is really gone.
    func delete() async -> Bool {
        guard !demo else { return true }
        generation += 1
        session?.getAllTasks { tasks in tasks.forEach { $0.cancel() } }
        Self.removeStagedFiles()
        try? FileManager.default.removeItem(at: Self.resumeDataURL)
        do {
            if FileManager.default.fileExists(atPath: Self.fileURL.path) {
                try FileManager.default.removeItem(at: Self.fileURL)
            }
        } catch {
            Log.models.error("Couldn't delete the model: \(error.localizedDescription, privacy: .public)")
            deleteError = error.localizedDescription
            return false
        }
        state = .missing
        Log.models.info("Model deleted")
        return true
    }

    func setDeleting(_ deleting: Bool) {
        isDeleting = deleting
    }

    // MARK: - Delegate callbacks (main actor)

    fileprivate func progressed(received: Int64, total: Int64, generation: Int) {
        guard generation == self.generation, state != .ready, state != .verifying else { return }
        state = .downloading(received: received, total: total > 0 ? total : Self.sizeBytes)
    }

    /// The delegate already moved the file to `staged` and wrote its
    /// pending-install record.
    fileprivate func downloaded(to staged: URL, generation: Int) {
        guard generation == self.generation, state != .ready else {
            Log.models.info("Ignoring a stale download")
            try? FileManager.default.removeItem(at: staged)
            Self.removePendingRecord(for: staged)
            callBackgroundCompletionIfDone()
            return
        }
        verify(staged)
    }

    fileprivate func failed(_ error: Error, resumeData: Data?, generation: Int) {
        guard generation == self.generation else { return }
        if let resumeData { try? resumeData.write(to: Self.resumeDataURL) }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorCancelled {
            if state != .ready { state = .missing }
            return
        }
        Log.models.error("Download failed: \(error.localizedDescription, privacy: .public)")
        state = .failed("The download stopped (\(error.localizedDescription)). Tap Download to continue.")
    }

    fileprivate func backgroundEventsFinished() {
        backgroundEventsDone = true
        callBackgroundCompletionIfDone()
    }

    /// Tells the system we're done with background events once nothing is
    /// left to verify (the staged file is already on disk either way).
    private func callBackgroundCompletionIfDone() {
        guard backgroundEventsDone, state != .verifying, let completion = backgroundCompletion else { return }
        backgroundCompletion = nil
        backgroundEventsDone = false
        completion()
    }

    // MARK: - Verification and installation

    /// Downloads that finished while the app was being suspended or killed:
    /// the current generation's is verified, anything else is removed.
    private func resumePendingInstall() {
        let fm = FileManager.default
        try? fm.removeItem(at: Self.legacyPendingInstallURL)
        guard let files = try? fm.contentsOfDirectory(at: Self.directory, includingPropertiesForKeys: nil) else { return }
        var toVerify: URL?
        for file in files where file.lastPathComponent.hasSuffix(Self.pendingSuffix) {
            let record = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(PendingInstall.self, from: $0) }
            // The record names its staged file (a plain file name).
            let staged = record.map { Self.directory.appending(path: URL(filePath: $0.file).lastPathComponent) }
            if let record, let staged, toVerify == nil, state != .ready, record.generation == generation,
               Self.pendingRecordURL(for: staged).lastPathComponent == file.lastPathComponent,
               fm.fileExists(atPath: staged.path) {
                toVerify = staged
            } else {
                try? fm.removeItem(at: file)
            }
        }
        // Staged files without a record to verify are leftovers.
        for file in files where file.lastPathComponent.hasPrefix("staged-") && file.pathExtension == "gguf"
            && file.lastPathComponent != toVerify?.lastPathComponent {
            try? fm.removeItem(at: file)
        }
        guard let toVerify else { return }
        Log.models.info("Resuming the verification of a finished download")
        verify(toVerify)
    }

    private func verify(_ staged: URL) {
        state = .verifying
        let generation = generation
        let background = UIApplication.shared.beginBackgroundTask(withName: "Verify speech model", expirationHandler: nil)
        Task.detached(priority: .userInitiated) {
            let result = Self.checksum(staged)
            await MainActor.run {
                defer {
                    if background != .invalid { UIApplication.shared.endBackgroundTask(background) }
                }
                guard generation == self.generation else {
                    // Cancelled or deleted meanwhile: never install.
                    try? FileManager.default.removeItem(at: staged)
                    Self.removePendingRecord(for: staged)
                    self.callBackgroundCompletionIfDone()
                    return
                }
                switch result.flatMap({ _ in Self.install(staged) }) {
                case .success:
                    self.state = .ready
                    Log.models.info("Model installed")
                    self.onReady?()
                case .failure(let error):
                    try? FileManager.default.removeItem(at: staged)
                    self.state = .failed(error.message)
                }
                Self.removePendingRecord(for: staged)
                self.callBackgroundCompletionIfDone()
            }
        }
    }

    nonisolated struct InstallError: Error {
        let message: String
    }

    nonisolated struct PendingInstall: Codable {
        var file: String
        var generation: Int
    }

    /// Size and SHA-256, off the main actor.
    nonisolated private static func checksum(_ file: URL) -> Result<Void, InstallError> {
        guard let handle = try? FileHandle(forReadingFrom: file) else {
            return .failure(InstallError(message: "The downloaded file could not be read. Try again."))
        }
        var hasher = SHA256()
        var size: Int64 = 0
        while true {
            let chunk: Data? = autoreleasepool { try? handle.read(upToCount: 8 << 20) }
            guard let chunk, !chunk.isEmpty else { break }
            hasher.update(data: chunk)
            size += Int64(chunk.count)
        }
        try? handle.close()
        let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        guard size == sizeBytes, digest == sha256 else {
            Log.models.error("Checksum mismatch: \(size) bytes, \(digest, privacy: .public)")
            return .failure(InstallError(message: "The download was damaged. Tap Download to try again."))
        }
        return .success(())
    }

    /// A rename on the same volume: quick, done on the main actor right
    /// after the generation check.
    nonisolated private static func install(_ staged: URL) -> Result<Void, InstallError> {
        do {
            try? FileManager.default.removeItem(at: fileURL)
            try FileManager.default.moveItem(at: staged, to: fileURL)
            var url = fileURL
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try url.setResourceValues(values)
            return .success(())
        } catch {
            return .failure(InstallError(message: "The model could not be saved (\(error.localizedDescription))."))
        }
    }

    /// This task's record only (records are per task).
    nonisolated private static func removePendingRecord(for staged: URL) {
        try? FileManager.default.removeItem(at: pendingRecordURL(for: staged))
    }

    /// Every staged file and record (cancel, delete): all of them belong to
    /// generations that are now stale.
    nonisolated private static func removeStagedFiles() {
        let fm = FileManager.default
        try? fm.removeItem(at: legacyPendingInstallURL)
        guard let files = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        for file in files where file.lastPathComponent.hasPrefix("staged-") || file.lastPathComponent == "download.tmp" {
            try? fm.removeItem(at: file)
        }
    }
}

/// URLSession calls back on its own queue; hop to the main actor.
nonisolated private final class DownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    weak var owner: ModelStore?
    private var lastReport = Date.distantPast

    /// The generation a task was started for (its `taskDescription`).
    static func generation(of task: URLSessionTask) -> Int {
        task.taskDescription.flatMap(Int.init) ?? UserDefaults.standard.integer(forKey: ModelStore.generationKey)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        // A few updates per second are plenty for a progress bar.
        let now = Date()
        guard now.timeIntervalSince(lastReport) > 0.25 else { return }
        lastReport = now
        let generation = Self.generation(of: downloadTask)
        Task { @MainActor in
            self.owner?.progressed(received: totalBytesWritten, total: totalBytesExpectedToWrite, generation: generation)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        let generation = Self.generation(of: downloadTask)
        if let http = downloadTask.response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            let code = http.statusCode
            Task { @MainActor in
                self.owner?.failed(NSError(domain: "Flusso", code: code, userInfo: [
                    NSLocalizedDescriptionKey: "server error \(code)",
                ]), resumeData: nil, generation: generation)
            }
            return
        }
        // The temporary file is deleted when this returns: move it to a
        // per-task staging file and record it before acknowledging.
        let staged = ModelStore.directory.appending(path: "staged-\(generation)-\(downloadTask.taskIdentifier).gguf")
        do {
            let fm = FileManager.default
            try fm.createDirectory(at: ModelStore.directory, withIntermediateDirectories: true)
            try? fm.removeItem(at: staged)
            try fm.moveItem(at: location, to: staged)
            let record = ModelStore.PendingInstall(file: staged.lastPathComponent, generation: generation)
            try JSONEncoder().encode(record).write(to: ModelStore.pendingRecordURL(for: staged), options: .atomic)
        } catch {
            Task { @MainActor in self.owner?.failed(error, resumeData: nil, generation: generation) }
            return
        }
        Task { @MainActor in self.owner?.downloaded(to: staged, generation: generation) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        let resume = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data
        let generation = Self.generation(of: task)
        Task { @MainActor in self.owner?.failed(error, resumeData: resume, generation: generation) }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        Task { @MainActor in self.owner?.backgroundEventsFinished() }
    }
}

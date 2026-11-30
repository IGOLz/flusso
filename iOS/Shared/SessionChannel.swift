import Foundation

/// How Flusso Keyboard starts a session when the app isn't running one.
nonisolated enum KeyboardLaunch {
    /// `true`: the keyboard mic opens the Flusso app (`flusso://dictate`)
    /// through the responder chain, the established pattern for dictation
    /// keyboards. `false` (if App Review objects): the keyboard only says
    /// "Open Flusso to start dictating" and the app's Home shows a
    /// prominent "Start Keyboard Session" button instead.
    static let opensContainerApp = true
}

/// The link between the app (which owns the microphone and the model) and
/// Flusso Keyboard (which can't record): small JSON files in the App Group
/// container plus Darwin notifications to say "something changed".
///
/// Files rather than shared UserDefaults: a read always sees the latest
/// write, without cross-process preference caching. The keyboard can only
/// reach the container with Full Access.
///
/// Everything lives in `Channel/`, excluded from backups (it holds the
/// latest transcript).
nonisolated enum SessionChannel {
    static let appGroup = "group.dev.igol.flusso"
    static let urlScheme = "flusso"

    /// App → keyboard: the state file changed.
    static let stateNotification = "dev.igol.flusso.state"
    /// Keyboard → app: a new command was written.
    static let commandNotification = "dev.igol.flusso.command"

    /// The app refreshes its heartbeat this often while a session is alive…
    static let heartbeatInterval: TimeInterval = 3
    /// …and the keyboard treats the session as gone after this long without one.
    static let heartbeatTolerance: TimeInterval = 10
    /// A finished dictation is inserted automatically only this long.
    static let resultLifetime: TimeInterval = 30

    static var container: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
    }

    static var directory: URL? {
        container?.appendingPathComponent("Channel", isDirectory: true)
    }

    static var commandsDirectory: URL? {
        directory?.appendingPathComponent("Commands", isDirectory: true)
    }

    static var claimsDirectory: URL? {
        directory?.appendingPathComponent("Claims", isDirectory: true)
    }

    private static func url(_ name: String) -> URL? {
        directory?.appendingPathComponent(name, isDirectory: false)
    }

    /// `flusso://dictate?nonce=…`, opened by the keyboard.
    static func dictateURL(nonce: UUID) -> URL {
        var components = URLComponents()
        components.scheme = urlScheme
        components.host = "dictate"
        components.queryItems = [URLQueryItem(name: "nonce", value: nonce.uuidString)]
        return components.url!
    }

    // MARK: - Errors

    nonisolated enum ChannelError: LocalizedError {
        case noContainer
        case writeFailed(String)

        var errorDescription: String? {
            switch self {
            case .noContainer: "The shared Flusso folder isn't available."
            case .writeFailed(let reason): "Couldn't write to the shared Flusso folder (\(reason))."
            }
        }
    }

    // MARK: - Directories

    /// Creates `Channel/` (and a subfolder) excluded from backups.
    @discardableResult
    static func prepare(_ subdirectory: URL? = nil) throws -> URL {
        guard let directory else { throw ChannelError.noContainer }
        for var dir in [directory, subdirectory].compactMap({ $0 }) {
            if !FileManager.default.fileExists(atPath: dir.path) {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            }
            try? excludeFromBackup(&dir)
        }
        return directory
    }

    static func excludeFromBackup(_ url: inout URL) throws {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }

    // MARK: - Files

    static func read<T: Decodable>(_ type: T.Type, from name: String) -> T? {
        guard let url = url(name), let data = try? Data(contentsOf: url) else { return nil }
        return try? decoder.decode(type, from: data)
    }

    /// Atomic write; the backup exclusion is re-applied to the new file.
    static func save<T: Encodable>(_ value: T, to name: String) throws {
        do {
            try prepare()
            guard var url = url(name) else { throw ChannelError.noContainer }
            let data = try encoder.encode(value)
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            try? excludeFromBackup(&url)
        } catch let error as ChannelError {
            throw error
        } catch {
            throw ChannelError.writeFailed(error.localizedDescription)
        }
    }

    /// `save` that only reports success (for callers that just log).
    @discardableResult
    static func write<T: Encodable>(_ value: T, to name: String) -> Bool {
        (try? save(value, to: name)) != nil
    }

    static func remove(_ name: String) {
        guard let url = url(name) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - Commands (keyboard → app)

    /// One file per command, so commands never overwrite each other.
    static func send(_ command: KeyboardCommand) throws {
        do {
            let dir = try prepareCommands()
            var url = dir.appendingPathComponent(command.fileName, isDirectory: false)
            let data = try encoder.encode(command)
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            try? excludeFromBackup(&url)
        } catch let error as ChannelError {
            throw error
        } catch {
            throw ChannelError.writeFailed(error.localizedDescription)
        }
        post(commandNotification)
    }

    private static func prepareCommands() throws -> URL {
        guard let dir = commandsDirectory else { throw ChannelError.noContainer }
        try prepare(dir)
        return dir
    }

    /// Commands waiting for the app, oldest first.
    static func pendingCommands() -> [(command: KeyboardCommand, url: URL)] {
        guard let dir = commandsDirectory,
              let urls = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        else { return [] }
        var out: [(KeyboardCommand, URL)] = []
        for url in urls where url.pathExtension == "json" {
            guard let data = try? Data(contentsOf: url),
                  let command = try? decoder.decode(KeyboardCommand.self, from: data) else {
                try? FileManager.default.removeItem(at: url)
                continue
            }
            out.append((command, url))
        }
        return out.sorted { $0.0.date < $1.0.date }
    }

    // MARK: - Claims (exactly-once insertion)

    /// Atomically claims a dictation for insertion. Only the first caller
    /// for a given id gets `true`, across keyboard instances and processes.
    static func claim(_ id: UUID) -> Bool {
        guard let dir = claimsDirectory, (try? prepare(dir)) != nil else { return false }
        let path = dir.appendingPathComponent(id.uuidString, isDirectory: false).path
        let fd = open(path, O_CREAT | O_EXCL | O_WRONLY, 0o600)
        guard fd >= 0 else { return false }
        close(fd)
        return true
    }

    static func isClaimed(_ id: UUID) -> Bool {
        guard let dir = claimsDirectory else { return false }
        return FileManager.default.fileExists(atPath: dir.appendingPathComponent(id.uuidString).path)
    }

    /// Removes claims older than a day.
    static func pruneClaims() {
        guard let dir = claimsDirectory,
              let urls = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.creationDateKey])
        else { return }
        let cutoff = Date().addingTimeInterval(-86_400)
        for url in urls {
            let created = (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast
            if created < cutoff { try? FileManager.default.removeItem(at: url) }
        }
    }

    // MARK: - Launch token (keyboard → app, through the URL)

    /// Written by the keyboard right before it opens `flusso://dictate`.
    /// Only a URL carrying this fresh nonce may start the microphone.
    static func consumeLaunchToken(nonce: UUID?) -> LaunchToken? {
        guard let nonce, let token = read(LaunchToken.self, from: LaunchToken.file), token.nonce == nonce else {
            return nil
        }
        remove(LaunchToken.file)
        let age = Date().timeIntervalSince(token.date)
        guard age < LaunchToken.lifetime, age > -5 else { return nil }
        return token
    }

    // MARK: - Migration

    /// Files from before `Channel/` lived at the container root.
    static func migrateLegacyFiles() {
        guard let container, (try? prepare()) != nil, let directory else { return }
        let fm = FileManager.default
        for name in [DictationResult.file, KeyboardPresence.file] {
            let old = container.appendingPathComponent(name)
            guard fm.fileExists(atPath: old.path) else { continue }
            let new = directory.appendingPathComponent(name)
            if !fm.fileExists(atPath: new.path) { try? fm.moveItem(at: old, to: new) }
            try? fm.removeItem(at: old)
            var url = new
            try? excludeFromBackup(&url)
        }
        for name in ["state.json", "command.json", "consumed.json"] {
            try? fm.removeItem(at: container.appendingPathComponent(name))
        }
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return d
    }()

    // MARK: - Darwin notifications

    static func post(_ name: String) {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(name as CFString), nil, nil, true)
    }
}

/// What the app is doing, written by the app, read by the keyboard.
nonisolated struct SessionState: Codable, Equatable, Sendable {
    nonisolated enum Phase: String, Codable, Sendable {
        /// Session alive, waiting for the keyboard's mic.
        case idle
        case listening
        case transcribing
        case error
    }

    static let file = "state.json"

    var sessionAlive: Bool
    /// The keyboard session; commands name it so a stale command can't act
    /// on a newer session.
    var sessionID: UUID?
    var phase: Phase
    /// The dictation being recorded or transcribed.
    var recordingID: UUID?
    /// That dictation was started from the keyboard (not the in-app button).
    var recordingFromKeyboard = false
    /// Microphone level, 0…1, while listening.
    var level: Float
    /// Error to show in the keyboard (phase `.error`).
    var message: String?
    /// Information to show alongside the phase (e.g. the length limit).
    var notice: String?
    /// Refreshed every few seconds while the session is alive.
    var heartbeat: Date
    /// When the session will end if left idle.
    var endsAt: Date?
    var modelReady: Bool
    /// The latest commands the app handled, newest last.
    var acks: [CommandAck] = []

    static let off = SessionState(sessionAlive: false, sessionID: nil, phase: .idle, recordingID: nil,
                                  level: 0, message: nil, notice: nil,
                                  heartbeat: .distantPast, endsAt: nil, modelReady: false)

    /// The app is running a session right now (not a stale file left by a
    /// killed or suspended app).
    var isLive: Bool {
        sessionAlive && Date().timeIntervalSince(heartbeat) < SessionChannel.heartbeatTolerance
    }

    func ack(for id: UUID) -> CommandAck? {
        acks.last { $0.id == id }
    }
}

/// Keyboard → app, one file per command in `Channel/Commands`.
nonisolated struct KeyboardCommand: Codable, Equatable, Sendable {
    nonisolated enum Kind: String, Codable, Sendable {
        case start, stop, cancel, end
    }

    /// Commands older than this are dropped unanswered (e.g. after a relaunch).
    static let lifetime: TimeInterval = 10

    var id = UUID()
    var kind: Kind
    var date = Date()
    /// The session the keyboard saw (nil: none was live).
    var sessionID: UUID?
    /// `start`: the id for the new dictation. `stop`/`cancel`: the dictation
    /// to act on; anything else (e.g. an in-app dictation) is left alone.
    var recordingID: UUID?
    /// `start` and `stop`: the text field asking, so only it inserts the
    /// result (the one where Stop was tapped wins).
    var documentID: UUID?

    var fileName: String {
        "\(Int(date.timeIntervalSince1970 * 1000))-\(id.uuidString).json"
    }
}

/// The app's answer to a command.
nonisolated struct CommandAck: Codable, Equatable, Sendable {
    nonisolated enum Outcome: String, Codable, Sendable {
        case accepted
        /// No usable session in the app: the keyboard should open it.
        case needsApp
        case rejected
    }

    var id: UUID
    var outcome: Outcome
    var reason: String?
}

/// The latest finished dictation. Auto-inserted once, only by a keyboard
/// showing the text field that asked for it; "paste last dictation" reuses
/// it anywhere. Never deleted on insertion.
nonisolated struct DictationResult: Codable, Equatable, Sendable {
    nonisolated enum Source: String, Codable, Sendable {
        case keyboard, app
    }

    static let file = "result.json"

    /// The recording id.
    var id = UUID()
    var text: String
    var date = Date()
    var source: Source
    /// The text field to insert into (keyboard dictations): where Stop was
    /// tapped, or where the dictation started if it ended another way.
    var documentID: UUID?
}

/// Written by the keyboard before it opens `flusso://dictate?nonce=…`.
nonisolated struct LaunchToken: Codable, Sendable {
    static let file = "launch.json"
    static let lifetime: TimeInterval = 30

    var nonce = UUID()
    var date = Date()
    var recordingID = UUID()
    var documentID: UUID?
}

/// Written by the keyboard whenever it runs with Full Access, so the app can
/// tell the keyboard is set up.
nonisolated struct KeyboardPresence: Codable, Sendable {
    static let file = "keyboard.json"
    var lastSeen: Date
}

/// Observes Darwin notifications and calls the handler on the main actor.
nonisolated final class DarwinObserver: @unchecked Sendable {
    private let name: String
    private let handler: @MainActor () -> Void

    init(_ name: String, handler: @escaping @MainActor () -> Void) {
        self.name = name
        self.handler = handler
        let observer = Unmanaged.passUnretained(self).toOpaque()
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), observer,
            { _, observer, _, _, _ in
                guard let observer else { return }
                let me = Unmanaged<DarwinObserver>.fromOpaque(observer).takeUnretainedValue()
                me.fire()
            },
            name as CFString, nil, .deliverImmediately)
    }

    private func fire() {
        let handler = handler
        DispatchQueue.main.async { MainActor.assumeIsolated { handler() } }
    }

    deinit {
        CFNotificationCenterRemoveObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque(),
            CFNotificationName(name as CFString), nil)
    }
}

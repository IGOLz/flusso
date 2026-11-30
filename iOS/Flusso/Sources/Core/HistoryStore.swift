import Foundation
import Observation

nonisolated struct HistoryItem: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var text: String
    var date: Date
    /// Seconds of audio.
    var duration: Double
    /// Dictated through the keyboard (true) or in the app.
    var fromKeyboard: Bool

    var wordCount: Int { text.wordCount }
}

/// Lifetime totals, kept even when history is off or cleared.
nonisolated struct Stats: Codable, Equatable, Sendable {
    var dictations = 0
    var words = 0
    var seconds = 0.0
}

/// History and statistics, saved together in one atomic write.
nonisolated struct HistorySnapshot: Codable, Sendable {
    var items: [HistoryItem]
    var stats: Stats
}

/// Local history (newest first, at most 1000 items) and statistics, in
/// Application Support/History, excluded from backups. Nothing leaves the
/// device.
@Observable
final class HistoryStore {
    static let limit = 1000

    private(set) var items: [HistoryItem] = []
    private(set) var stats = Stats()
    /// The last save failed (shown as an alert, then cleared).
    var saveError: String?
    /// Demo mode: sample data, never written to disk.
    private let persistent: Bool

    nonisolated static var directory: URL {
        URL.applicationSupportDirectory.appending(path: "History", directoryHint: .isDirectory)
    }

    nonisolated static var fileURL: URL { directory.appending(path: "history.json") }
    /// Before 1.0 shipped: two files in Application Support, backed up.
    nonisolated private static var legacyHistoryURL: URL { URL.applicationSupportDirectory.appending(path: "history.json") }
    nonisolated private static var legacyStatsURL: URL { URL.applicationSupportDirectory.appending(path: "stats.json") }

    init(demo: Bool = false) {
        persistent = !demo
        if demo {
            items = DemoData.history()
            stats = DemoData.stats
            return
        }
        if let snapshot = Self.read(HistorySnapshot.self, from: Self.fileURL) {
            items = snapshot.items
            stats = snapshot.stats
            Self.removeLegacyFiles()
        } else {
            let legacyItems = Self.read([HistoryItem].self, from: Self.legacyHistoryURL)
            let legacyStats = Self.read(Stats.self, from: Self.legacyStatsURL)
            items = legacyItems ?? []
            stats = legacyStats ?? Stats()
            if legacyItems != nil || legacyStats != nil {
                do {
                    try Self.write(HistorySnapshot(items: items, stats: stats))
                    Self.removeLegacyFiles()
                    Log.app.info("History moved to the backup-excluded folder")
                } catch {
                    Log.app.error("Couldn't migrate history: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
        // Make sure an existing folder carries the flag too.
        if FileManager.default.fileExists(atPath: Self.directory.path) {
            var dir = Self.directory
            try? Self.excludeFromBackup(&dir)
        }
    }

    /// Adds a dictation. The statistics always count it; the text is kept
    /// only with `keep`. Returns false (and sets `saveError`) if the save failed.
    @discardableResult
    func record(text: String, duration: Double, fromKeyboard: Bool, keep: Bool) -> Bool {
        var newItems = items
        var newStats = stats
        newStats.dictations += 1
        newStats.words += text.wordCount
        newStats.seconds += duration
        if keep {
            newItems.insert(HistoryItem(text: text, date: Date(), duration: duration, fromKeyboard: fromKeyboard), at: 0)
            if newItems.count > Self.limit { newItems.removeLast(newItems.count - Self.limit) }
        }
        // Shown for this run even if the save fails.
        items = newItems
        stats = newStats
        return save("Couldn't save the dictation to History")
    }

    /// Deletes items only if the change could be saved.
    @discardableResult
    func delete(_ ids: Set<HistoryItem.ID>) -> Bool {
        commit(items.filter { !ids.contains($0.id) }, failure: "Couldn't delete from History")
    }

    @discardableResult
    func clear() -> Bool {
        commit([], failure: "Couldn't clear History")
    }

    private func commit(_ newItems: [HistoryItem], failure: String) -> Bool {
        guard persistent else {
            items = newItems
            return true
        }
        do {
            try Self.write(HistorySnapshot(items: newItems, stats: stats))
            items = newItems
            return true
        } catch {
            Log.app.error("\(failure, privacy: .public): \(error.localizedDescription, privacy: .public)")
            saveError = "\(failure). \(error.localizedDescription)"
            return false
        }
    }

    private func save(_ failure: String) -> Bool {
        guard persistent else { return true }
        do {
            try Self.write(HistorySnapshot(items: items, stats: stats))
            return true
        } catch {
            Log.app.error("\(failure, privacy: .public): \(error.localizedDescription, privacy: .public)")
            saveError = "\(failure). \(error.localizedDescription)"
            return false
        }
    }

    // MARK: - Files

    nonisolated private static func read<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder.iso.decode(type, from: data)
    }

    /// Atomic write into the backup-excluded folder; the flag is re-applied
    /// to the replaced file.
    nonisolated private static func write(_ snapshot: HistorySnapshot) throws {
        var dir = directory
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try excludeFromBackup(&dir)
        let data = try JSONEncoder.iso.encode(snapshot)
        var url = fileURL
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        try? excludeFromBackup(&url)
    }

    nonisolated private static func excludeFromBackup(_ url: inout URL) throws {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }

    nonisolated private static func removeLegacyFiles() {
        try? FileManager.default.removeItem(at: legacyHistoryURL)
        try? FileManager.default.removeItem(at: legacyStatsURL)
    }
}

extension JSONEncoder {
    nonisolated static var iso: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }
}

extension JSONDecoder {
    nonisolated static var iso: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}

extension String {
    nonisolated var wordCount: Int {
        split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
    }
}

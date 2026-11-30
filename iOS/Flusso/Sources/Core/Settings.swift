import Foundation
import Observation

/// User preferences, stored in the app's own UserDefaults. The pipeline runs
/// in the app, so the keyboard never needs them.
@Observable
final class Settings {
    private let defaults: UserDefaults

    var removeFillers: Bool { didSet { defaults.set(removeFillers, forKey: Keys.removeFillers) } }
    var numbersAsDigits: Bool { didSet { defaults.set(numbersAsDigits, forKey: Keys.numbersAsDigits) } }
    var keepHistory: Bool { didSet { defaults.set(keepHistory, forKey: Keys.keepHistory) } }
    /// Minutes a keyboard session stays ready without dictations.
    var sessionTimeout: Int { didSet { defaults.set(sessionTimeout, forKey: Keys.sessionTimeout) } }
    var dictionary: [DictionaryEntry] { didSet { save(dictionary, Keys.dictionary) } }
    var snippets: [Snippet] { didSet { save(snippets, Keys.snippets) } }
    var onboardingDone: Bool { didSet { defaults.set(onboardingDone, forKey: Keys.onboardingDone) } }

    static let timeoutChoices = [1, 5, 15, 60]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Keys.removeFillers: true,
            Keys.numbersAsDigits: true,
            Keys.keepHistory: true,
            Keys.sessionTimeout: 5,
        ])
        removeFillers = defaults.bool(forKey: Keys.removeFillers)
        numbersAsDigits = defaults.bool(forKey: Keys.numbersAsDigits)
        keepHistory = defaults.bool(forKey: Keys.keepHistory)
        let timeout = defaults.integer(forKey: Keys.sessionTimeout)
        sessionTimeout = Self.timeoutChoices.contains(timeout) ? timeout : 5
        dictionary = Self.load([DictionaryEntry].self, Keys.dictionary, defaults) ?? []
        snippets = Self.load([Snippet].self, Keys.snippets, defaults) ?? []
        onboardingDone = defaults.bool(forKey: Keys.onboardingDone)
    }

    private func save<T: Encodable>(_ value: T, _ key: String) {
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
    }

    private static func load<T: Decodable>(_ type: T.Type, _ key: String, _ defaults: UserDefaults) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private enum Keys {
        static let removeFillers = "removeFillers"
        static let numbersAsDigits = "numbersAsDigits"
        static let keepHistory = "keepHistory"
        static let sessionTimeout = "sessionTimeout"
        static let dictionary = "dictionary"
        static let snippets = "snippets"
        static let onboardingDone = "onboardingDone"
    }
}

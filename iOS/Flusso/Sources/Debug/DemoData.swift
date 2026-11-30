import Foundation

/// Sample content for `-FlussoDemo YES` (App Store screenshots). Never saved.
enum DemoData {
    static let sampleResult = "Running ten minutes late, grab a table by the window and order me a flat white. See you at 9:30."

    static let stats = Stats(dictations: 248, words: 9_412, seconds: 3_960)

    static let dictionary: [DictionaryEntry] = [
        DictionaryEntry(term: "Flusso"),
        DictionaryEntry(term: "SwiftUI", spokenAs: "swift ui"),
        DictionaryEntry(term: "Kubernetes"),
    ]

    static let snippets: [Snippet] = [
        Snippet(trigger: "my address", text: "1 Market Street, San Francisco, CA 94105"),
        Snippet(trigger: "my calendar link", text: "https://example.com/book-a-call"),
    ]

    static func history(now: Date = Date()) -> [HistoryItem] {
        let samples: [(String, Double, Bool, Double)] = [
            (sampleResult, 0.1, true, 6.2),
            ("Can you send me the slides from this morning? I'd like to go through them before the call at 4.", 0.6, true, 5.1),
            ("Grocery list: eggs, oat milk, 2 avocados, basil and a loaf of sourdough.", 2.5, false, 4.8),
            ("Thanks for the quick turnaround, the new layout looks great. Let's ship it on Thursday.", 4, true, 5.6),
            ("Ci vediamo alle 8 davanti al cinema, porto io i biglietti.", 22, true, 3.9),
            ("Idea for the weekend: take the train to the coast, rent bikes and have lunch by the harbour.", 26, false, 6.4),
            ("Reminder to call the dentist on Monday and move the appointment to the afternoon.", 49, true, 4.4),
            ("The meeting notes are in the shared folder. Action items: update the budget, confirm the venue and send invites.", 51, true, 8.3),
            ("Happy birthday! Hope you have a wonderful day, dinner is on me next week.", 75, true, 4.0),
            ("Flight lands at 7:45 at gate B12, I'll text you when I get my bag.", 98, true, 4.6),
        ]
        return samples.map { text, hoursAgo, keyboard, seconds in
            HistoryItem(text: text, date: now.addingTimeInterval(-hoursAgo * 3600),
                        duration: seconds, fromKeyboard: keyboard)
        }
    }
}

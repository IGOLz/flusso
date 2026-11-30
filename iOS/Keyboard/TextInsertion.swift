import Foundation

/// Fits dictated text into what is already in the field: a space before it
/// when it follows a word, none before punctuation, a capital letter at the
/// start of a sentence, a space after it when a word follows.
enum TextInsertion {
    static func prepare(_ text: String, before: String?, after: String?) -> String {
        var out = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !out.isEmpty else { return "" }
        let before = before ?? ""
        let after = after ?? ""

        let startsWithPunctuation = out.first.map { ",.;:!?)]}…%".contains($0) } ?? false
        if let last = before.last, !last.isWhitespace, !"([{“‘/@#".contains(last), !startsWithPunctuation {
            out = " " + out
        }

        // Sentence start: capitalize the first letter.
        let trimmed = before.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty || trimmed.hasSuffix("\n") || [".", "!", "?"].contains(where: trimmed.hasSuffix) {
            if let index = out.firstIndex(where: { !$0.isWhitespace }), out[index].isLowercase {
                out.replaceSubrange(index...index, with: out[index].uppercased())
            }
        }

        if let next = after.first, !next.isWhitespace, !",.;:!?)]}…".contains(next) {
            out += " "
        }
        return out
    }
}

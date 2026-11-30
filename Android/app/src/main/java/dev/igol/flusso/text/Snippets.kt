package dev.igol.flusso.text

import java.util.Locale
import java.util.UUID
import java.util.regex.Matcher
import java.util.regex.Pattern
import java.util.regex.PatternSyntaxException

/**
 * A voice shortcut: saying [trigger] inserts [text] instead (an address, a
 * link, a signature…).
 */
data class Snippet(
    val id: String = UUID.randomUUID().toString(),
    /** What the user says, e.g. "my calendly link". */
    val trigger: String,
    /** What gets inserted, possibly several lines. */
    val text: String,
)

/**
 * Expands snippets in a transcript.
 *
 * The trigger matches as whole words, case-insensitively, with any spaces or
 * light punctuation the model put between its words ("my calendly, link").
 * When the dictation is only the trigger (plus the model's final period),
 * the result is exactly the snippet text.
 */
object Snippets {
    /**
     * @param transform applied to the text *around* the snippets only
     *   (the dictionary), so an expansion is always inserted verbatim.
     */
    fun expand(text: String, snippets: List<Snippet>, transform: (String) -> String = { it }): String {
        val usable = snippets
            .map { it to normalizedTrigger(it.trigger) }
            .filter { it.second.isNotEmpty() && it.first.text.isNotEmpty() }
            // Longest first, so "my work email" wins over "my work".
            .sortedByDescending { pair -> pair.second.joinToString(" ").let { it.codePointCount(0, it.length) } }
        if (usable.isEmpty() || text.isEmpty()) return transform(text)
        val regex = try {
            Pattern.compile(
                "(?<![\\p{L}\\p{M}\\p{N}])(?:" + usable.joinToString("|") { "(" + pattern(it.second) + ")" } +
                    ")(?![\\p{L}\\p{M}\\p{N}])",
                Chars.REGEX_FLAGS,
            )
        } catch (_: PatternSyntaxException) {
            return transform(text)
        }

        val normalized = Chars.nfc(text)
        val matcher = regex.matcher(normalized)
        val matches = ArrayList<Pair<IntRange, String>>()
        while (matcher.find()) matches += (matcher.start() until matcher.end()) to expansion(matcher, usable)
        if (matches.isEmpty()) return transform(normalized)

        // Only the trigger was said: insert the snippet as is.
        if (matches.size == 1) {
            val (range, expansion) = matches[0]
            if (Chars.isFiller(normalized.substring(0, range.first)) && Chars.isFiller(normalized.substring(range.last + 1))) {
                return expansion
            }
        }

        val out = StringBuilder()
        var cursor = 0
        for ((range, expansion) in matches) {
            out.append(transform(normalized.substring(cursor, range.first))).append(expansion)
            cursor = range.last + 1
        }
        return out.append(transform(normalized.substring(cursor))).toString()
    }

    /** The trigger's words, lowercased, without surrounding punctuation. */
    fun normalizedTrigger(trigger: String): List<String> =
        Chars.splitOnWhitespace(Chars.nfc(trigger))
            .map { trimPunctuation(it).lowercase(Locale.ROOT) }
            .filter { it.isNotEmpty() }

    /**
     * Compares triggers the way the case-insensitive matcher does ("straße"
     * and "STRASSE" are the same trigger).
     */
    fun triggerKey(trigger: String): String = Chars.foldCase(normalizedTrigger(trigger).joinToString(" "))

    private fun expansion(matcher: Matcher, usable: List<Pair<Snippet, List<String>>>): String {
        for (index in usable.indices) {
            if (matcher.start(index + 1) >= 0) return usable[index].first.text
        }
        return matcher.group()
    }

    private fun pattern(words: List<String>): String = words.joinToString("[${Chars.SPACE},.;:!?…-]+") { Chars.regexLiteral(it) }

    private fun trimPunctuation(word: String): String {
        var start = 0
        var end = word.length
        while (start < end && Chars.isPunctuation(word.codePointAt(start))) start += Character.charCount(word.codePointAt(start))
        while (end > start && Chars.isPunctuation(word.codePointBefore(end))) end -= Character.charCount(word.codePointBefore(end))
        return word.substring(start, end)
    }
}

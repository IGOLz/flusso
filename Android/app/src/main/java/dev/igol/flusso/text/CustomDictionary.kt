package dev.igol.flusso.text

import java.util.Locale
import java.util.UUID
import java.util.regex.Matcher
import java.util.regex.Pattern
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * A word the user wants transcribed exactly as written (names, brands,
 * jargon). Optionally with what the model typically writes instead, for
 * words too different to be caught by fuzzy matching.
 */
data class DictionaryEntry(
    val id: String = UUID.randomUUID().toString(),
    /** How it must be written, e.g. "Flusso", "SwiftUI", "Craciun". */
    val term: String,
    /**
     * Optional: what the transcript contains instead, e.g. "suift ui".
     * Replaced exactly (case-insensitive, whole words).
     */
    val spokenAs: String? = null,
)

/**
 * Applies the user dictionary to a transcript.
 *
 * Same approach as Handy's custom words: every 1–3 word window of the
 * transcript is compared to each dictionary term with a normalized
 * Levenshtein distance, boosted when the two also sound alike (Soundex);
 * the closest match under the threshold replaces the window, keeping the
 * surrounding punctuation and the capitalization of the first word.
 */
object CustomDictionary {
    /** Handy's default `word_correction_threshold`. */
    const val THRESHOLD = 0.18

    /**
     * Phonetic similarity may only rescue near misses: above this raw
     * edit ratio ("pane" vs "Pino" = 0.5) words count as different.
     */
    const val MAX_PHONETIC_RATIO = 0.34

    fun apply(text: String, entries: List<DictionaryEntry>): String {
        if (entries.isEmpty() || text.isEmpty()) return text
        val out = applyReplacements(text, entries)
        return applyFuzzy(out, entries.map { it.term })
    }

    // Exact replacements ("spoken as" → term)

    private fun applyReplacements(text: String, entries: List<DictionaryEntry>): String {
        var out = text
        // Longest first, so "open ai api" wins over "open ai".
        val pairs = entries.mapNotNull { entry ->
            val spoken = entry.spokenAs?.let(Chars::trim)
            if (spoken.isNullOrEmpty()) null else spoken to entry.term
        }.sortedByDescending { it.first.codePointCount(0, it.first.length) }

        for ((spoken, term) in pairs) {
            val words = Chars.splitOnWhitespace(spoken).map(Chars::regexLiteral)
            // Words may be separated by spaces or light punctuation in the transcript.
            val pattern = "(?<![\\p{L}\\p{N}])" + words.joinToString("[${Chars.SPACE},]+") + "(?![\\p{L}\\p{N}])"
            out = Pattern.compile(pattern, Chars.REGEX_FLAGS).matcher(out).replaceAll(Matcher.quoteReplacement(term))
        }
        return out
    }

    // Fuzzy matching

    /** A dictionary term, normalized once per call. */
    private class Key(val termIndex: Int, val chars: IntArray, val soundex: String?)

    /** A non-whitespace run of the transcript, with its UTF-16 range in the original. */
    private class Token(val start: Int, val end: Int, val text: String, val key: String)

    private class Match(val n: Int, val termIndex: Int, val score: Double)

    private fun applyFuzzy(text: String, terms: List<String>): String {
        val keys = ArrayList<Key>()
        terms.forEachIndexed { index, term ->
            val variants = mutableListOf(matchKey(term))
            if ("&" in term) variants += matchKey(term.replace("&", " and "))
            for (key in variants.distinct()) {
                if (isSupported(key)) keys += Key(index, codePoints(key), if (isAlphabetic(key)) soundex(key) else null)
            }
        }
        if (keys.isEmpty()) return text

        val tokens = ArrayList<Token>()
        var cursor = 0
        while (cursor < text.length) {
            val start = indexOf(text, cursor) { !Chars.isWhitespace(it) }
            if (start < 0) break
            val end = indexOf(text, start) { Chars.isWhitespace(it) }.let { if (it < 0) text.length else it }
            val word = text.substring(start, end)
            tokens += Token(start, end, word, matchKey(word))
            cursor = end
        }

        val edits = ArrayList<Triple<Int, Int, String>>()
        var i = 0
        while (i < tokens.size) {
            var best: Match? = null
            for (n in 3 downTo 1) {
                if (i + n > tokens.size) continue
                val window = tokens.subList(i, i + n)
                // Don't merge across punctuation ("Charge B, che").
                if (window.dropLast(1).any { punctuation(it.text).second.isNotEmpty() }) continue
                val candidate = codePoints(window.joinToString("") { it.key })
                val (termIndex, matchScore) = bestMatch(candidate, keys) ?: continue
                if (best != null && matchScore >= best.score) continue
                // An extra leading/trailing word ("a ChatGPT") must not be
                // swallowed: skip the window if it matches as well without it.
                if (n > 1) {
                    val withoutFirst = codePoints(window.drop(1).joinToString("") { it.key })
                    val withoutLast = codePoints(window.dropLast(1).joinToString("") { it.key })
                    if (keys.any {
                            it.termIndex == termIndex &&
                                (score(withoutFirst, it) <= matchScore || score(withoutLast, it) <= matchScore)
                        }
                    ) continue
                }
                best = Match(n, termIndex, matchScore)
            }
            if (best == null) {
                i += 1
                continue
            }
            val first = tokens[i]
            val last = tokens[i + best.n - 1]
            val term = terms[best.termIndex]
            val original = text.substring(first.start, last.end)
            if (!sameText(original, term)) {
                val replacement = rebuild(term, first.text, last.text)
                if (!sameText(replacement, original)) edits += Triple(first.start, last.end, replacement)
            }
            i += best.n
        }

        if (edits.isEmpty()) return text
        val out = StringBuilder()
        var position = 0
        for ((start, end, replacement) in edits) {
            out.append(text, position, start).append(replacement)
            position = end
        }
        return out.append(text, position, text.length).toString()
    }

    /**
     * The term with the window's surrounding punctuation and capitalization.
     * Punctuation that belongs to the term itself ("C++", ".NET") is not
     * duplicated.
     */
    private fun rebuild(term: String, firstWord: String, lastWord: String): String {
        var prefix = punctuation(firstWord).first
        var suffix = punctuation(lastWord).second
        val (termPrefix, termSuffix) = punctuation(term)
        if (termPrefix.isNotEmpty() && prefix.endsWith(termPrefix)) prefix = prefix.dropLast(termPrefix.length)
        if (termSuffix.isNotEmpty() && suffix.startsWith(termSuffix)) suffix = suffix.drop(termSuffix.length)
        return prefix + preserveCase(firstWord, term) + suffix
    }

    private fun bestMatch(candidate: IntArray, keys: List<Key>): Pair<Int, Double>? {
        if (candidate.isEmpty() || candidate.size > 50 || !candidate.all { isAsciiAlphanumeric(it) }) return null
        val candidateSoundex = if (candidate.all { Chars.isLetter(it) }) soundex(String(candidate, 0, candidate.size)) else null
        var best: Pair<Int, Double>? = null
        for (key in keys) {
            val s = score(candidate, key, candidateSoundex)
            if (s < THRESHOLD && (best == null || s < best.second)) best = key.termIndex to s
        }
        return best
    }

    /** 0 = identical; lower is closer; infinity when clearly different. */
    private fun score(candidate: IntArray, key: Key, candidateSoundex: String? = null): Double {
        if (candidate.isEmpty()) return Double.POSITIVE_INFINITY
        val maxLen = max(candidate.size, key.chars.size)
        val lenDiff = abs(candidate.size - key.chars.size)
        if (lenDiff.toDouble() > max(maxLen * 0.25, 2.0)) return Double.POSITIVE_INFINITY
        // Nothing above this many edits can pass, even with the phonetic boost.
        val maxEdits = (maxLen * MAX_PHONETIC_RATIO).toInt()
        val distance = levenshtein(candidate, key.chars, maxEdits) ?: return Double.POSITIVE_INFINITY
        var s = distance.toDouble() / maxLen
        val phonetic = candidateSoundex
            ?: if (candidate.all { Chars.isLetter(it) }) soundex(String(candidate, 0, candidate.size)) else null
        if (phonetic != null && key.soundex != null && phonetic == key.soundex) {
            s *= 0.3 // sounds alike: strong boost
        }
        return s
    }

    // Helpers

    /** Lowercased letters and digits only, diacritics folded ("Perché" → "perche"). */
    private fun matchKey(word: String): String {
        val folded = Chars.fold(word)
        val out = StringBuilder()
        folded.codePoints().forEach { if (Chars.isLetter(it) || Chars.isNumber(it)) out.appendCodePoint(it) }
        return out.toString().lowercase(Locale.ROOT)
    }

    private fun isAsciiAlphanumeric(cp: Int) = cp in '0'.code..'9'.code || cp in 'a'.code..'z'.code || cp in 'A'.code..'Z'.code

    private fun isSupported(key: String) = key.isNotEmpty() && Chars.all(key, ::isAsciiAlphanumeric)

    private fun isAlphabetic(key: String) =
        key.isNotEmpty() && Chars.all(key) { it in 'a'.code..'z'.code || it in 'A'.code..'Z'.code }

    /** Leading and trailing non-word characters of [word] (all of it is prefix when it has no letters). */
    private fun punctuation(word: String): Pair<String, String> {
        val isWordChar = { cp: Int -> Chars.isLetter(cp) || Chars.isNumber(cp) }
        val first = indexOf(word, 0, isWordChar)
        if (first < 0) return word to ""
        var end = word.length
        while (end > 0 && !isWordChar(word.codePointBefore(end))) end -= Character.charCount(word.codePointBefore(end))
        // Combining marks belong to the last letter ("café").
        while (end < word.length && isMark(word.codePointAt(end))) end += Character.charCount(word.codePointAt(end))
        return word.substring(0, first) to word.substring(end)
    }

    private fun isMark(cp: Int) = when (Character.getType(cp).toByte()) {
        Character.NON_SPACING_MARK, Character.COMBINING_SPACING_MARK, Character.ENCLOSING_MARK -> true
        else -> false
    }

    private fun preserveCase(original: String, replacement: String): String {
        val letters = original.codePoints().filter { Chars.isLetter(it) }.toArray()
        if (letters.size > 1 && letters.all { Chars.isUppercase(it) }) return replacement.uppercase(Locale.ROOT)
        // Only capitalize (never lowercase) the user's spelling: "iPhone" stays "iPhone".
        if (letters.isNotEmpty() && Chars.isUppercase(letters[0]) &&
            replacement.isNotEmpty() && Chars.isLowercase(replacement.codePointAt(0))
        ) {
            return Chars.capitalizeFirst(replacement)
        }
        return replacement
    }

    /** Edit distance, or null as soon as it must exceed [limit]. */
    private fun levenshtein(a: IntArray, b: IntArray, limit: Int): Int? {
        if (a.isEmpty()) return if (b.size <= limit) b.size else null
        if (b.isEmpty()) return if (a.size <= limit) a.size else null
        var previous = IntArray(b.size + 1) { it }
        var current = IntArray(b.size + 1)
        for (i in 1..a.size) {
            current[0] = i
            var rowMin = i
            for (j in 1..b.size) {
                val cost = if (a[i - 1] == b[j - 1]) 0 else 1
                current[j] = min(min(previous[j] + 1, current[j - 1] + 1), previous[j - 1] + cost)
                rowMin = min(rowMin, current[j])
            }
            if (rowMin > limit) return null
            val swap = previous
            previous = current
            current = swap
        }
        return if (previous[b.size] <= limit) previous[b.size] else null
    }

    /** American Soundex (letter + 3 digits). */
    fun soundex(word: String): String {
        val letters = word.uppercase(Locale.ROOT).filter { it in 'A'..'Z' }
        if (letters.isEmpty()) return ""
        fun code(c: Char): Char? = when (c) {
            'B', 'F', 'P', 'V' -> '1'
            'C', 'G', 'J', 'K', 'Q', 'S', 'X', 'Z' -> '2'
            'D', 'T' -> '3'
            'L' -> '4'
            'M', 'N' -> '5'
            'R' -> '6'
            else -> null // vowels, H, W, Y
        }
        val result = StringBuilder().append(letters[0])
        var last = code(letters[0])
        for (c in letters.drop(1)) {
            val digit = code(c)
            if (digit != null && digit != last) result.append(digit)
            // H and W don't separate equal codes; vowels do.
            if (c != 'H' && c != 'W') last = digit
            if (result.length == 4) break
        }
        while (result.length < 4) result.append('0')
        return result.toString()
    }

    private fun codePoints(text: String): IntArray = text.codePoints().toArray()

    /** Swift compares strings by canonical equivalence. */
    private fun sameText(a: String, b: String) = a == b || Chars.nfc(a) == Chars.nfc(b)

    /** UTF-16 index of the first code point at or after [from] matching [predicate], or -1. */
    private fun indexOf(text: String, from: Int, predicate: (Int) -> Boolean): Int {
        var i = from
        while (i < text.length) {
            val cp = text.codePointAt(i)
            if (predicate(cp)) return i
            i += Character.charCount(cp)
        }
        return -1
    }
}

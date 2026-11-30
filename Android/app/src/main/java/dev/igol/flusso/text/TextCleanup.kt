package dev.igol.flusso.text

import java.text.Normalizer
import java.util.Locale
import java.util.regex.Pattern

/** Light post-processing of the raw transcript. */
object TextCleanup {
    /**
     * Hesitation sounds that are not words in any supported language
     * (same universal list Handy uses).
     */
    private val fillers = listOf("uh", "uhm", "umm", "uhh", "uhhh", "ehh", "ehm", "ahm", "hmm", "hm", "mmm", "mm")

    /** The filler, optional trailing punctuation, and following spaces. */
    private val fillerRegex: Pattern = Pattern.compile(
        "(?<![\\p{L}\\p{N}])(" + fillers.joinToString("|") + ")(?![\\p{L}\\p{N}])[,.…]*[${Chars.SPACE}]*",
        Chars.REGEX_FLAGS,
    )

    fun clean(text: String, removeFillers: Boolean): String {
        var out = Chars.trim(text)
        if (out.isEmpty()) return ""

        if (removeFillers) {
            val startsUpper = Chars.isUppercase(out.codePointAt(0))
            out = fillerRegex.matcher(out).replaceAll("")
            out = Chars.trim(out.replace(" ,", ",").replace("  ", " "))
            // Removing a leading filler leaves a lowercase start.
            if (startsUpper && out.isNotEmpty() && Chars.isLowercase(out.codePointAt(0))) {
                out = Chars.capitalizeFirst(out)
            }
        }

        // A lone punctuation mark (e.g. ".") is not worth pasting.
        if (Chars.isFiller(out)) return ""
        return out
    }
}

/**
 * Swift `Character` properties and Foundation string folding, on Unicode
 * code points, so the text code behaves like the macOS app.
 */
internal object Chars {
    /**
     * Case-insensitive like NSRegularExpression. (Android's ICU-based regex
     * rejects UNICODE_CHARACTER_CLASS, so whitespace is spelled out as [SPACE].)
     */
    const val REGEX_FLAGS = Pattern.CASE_INSENSITIVE or Pattern.UNICODE_CASE

    /** ICU's `\s` (as on the Mac), for use inside a regex character class; same on the JVM and Android. */
    const val SPACE = "\\t\\n\\f\\r\\p{Z}"

    private val punctuationTypes = setOf(
        Character.CONNECTOR_PUNCTUATION, Character.DASH_PUNCTUATION, Character.START_PUNCTUATION,
        Character.END_PUNCTUATION, Character.INITIAL_QUOTE_PUNCTUATION, Character.FINAL_QUOTE_PUNCTUATION,
        Character.OTHER_PUNCTUATION,
    ).map { it.toInt() }.toSet()

    private val numberTypes = setOf(
        Character.DECIMAL_DIGIT_NUMBER, Character.LETTER_NUMBER, Character.OTHER_NUMBER,
    ).map { it.toInt() }.toSet()

    private val nonSpacingMarks = Regex("\\p{Mn}+")

    /** Unicode White_Space (`Character.isWhitespace`, `.whitespacesAndNewlines`). */
    fun isWhitespace(cp: Int) = Character.isSpaceChar(cp) || cp in 0x09..0x0D || cp == 0x85

    /** General category P* (`Character.isPunctuation`, `.punctuationCharacters`). */
    fun isPunctuation(cp: Int) = Character.getType(cp) in punctuationTypes

    /** Unicode Alphabetic, like Swift's `Character.isLetter`. */
    fun isLetter(cp: Int) = Character.isAlphabetic(cp)

    /** General category N*, like Swift's `Character.isNumber`. */
    fun isNumber(cp: Int) = Character.getType(cp) in numberTypes

    fun isUppercase(cp: Int) = Character.isUpperCase(cp)

    fun isLowercase(cp: Int) = Character.isLowerCase(cp)

    fun all(text: String, predicate: (Int) -> Boolean): Boolean = text.codePoints().allMatch { predicate(it) }

    /** Nothing but spaces and punctuation (true for ""). */
    fun isFiller(text: String) = all(text) { isWhitespace(it) || isPunctuation(it) }

    /** `trimmingCharacters(in: .whitespacesAndNewlines)`. */
    fun trim(text: String): String {
        var start = 0
        var end = text.length
        while (start < end && isWhitespace(text.codePointAt(start))) start += Character.charCount(text.codePointAt(start))
        while (end > start && isWhitespace(text.codePointBefore(end))) end -= Character.charCount(text.codePointBefore(end))
        return text.substring(start, end)
    }

    /** Splits on whitespace, omitting empty pieces (`split(whereSeparator: \.isWhitespace)`). */
    fun splitOnWhitespace(text: String): List<String> {
        val parts = ArrayList<String>()
        var start = -1
        var i = 0
        while (i < text.length) {
            val cp = text.codePointAt(i)
            if (isWhitespace(cp)) {
                if (start >= 0) parts += text.substring(start, i)
                start = -1
            } else if (start < 0) {
                start = i
            }
            i += Character.charCount(cp)
        }
        if (start >= 0) parts += text.substring(start)
        return parts
    }

    /** The first character uppercased (non-empty [text]). */
    fun capitalizeFirst(text: String): String {
        val n = Character.charCount(text.codePointAt(0))
        return text.substring(0, n).uppercase(Locale.ROOT) + text.substring(n)
    }

    /** `precomposedStringWithCanonicalMapping`. */
    fun nfc(text: String): String = Normalizer.normalize(text, Normalizer.Form.NFC)

    /** Full case folding, like Foundation's `.caseInsensitive` ("Straße" → "strasse"). */
    fun foldCase(text: String): String =
        text.lowercase(Locale.ROOT).uppercase(Locale.ROOT).lowercase(Locale.ROOT)

    /** Case and diacritic folding ("Perché" → "perche"). */
    fun fold(text: String): String {
        val decomposed = Normalizer.normalize(foldCase(text), Normalizer.Form.NFD)
        return nfc(decomposed.replace(nonSpacingMarks, ""))
    }

    /**
     * A regex literal for [word]. ICU matches case-insensitively with full
     * case folding, so "ß" also matches "ss" and vice versa; java.util.regex
     * compares single characters, so spell that alternative out.
     */
    fun regexLiteral(word: String): String =
        word.split(sharpS).joinToString("(?:ss|ß)") { if (it.isEmpty()) "" else Pattern.quote(it) }

    private val sharpS = Regex("ss|ß|ẞ", RegexOption.IGNORE_CASE)
}

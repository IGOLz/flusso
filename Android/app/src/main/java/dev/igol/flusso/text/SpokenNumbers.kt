package dev.igol.flusso.text

import java.util.regex.Pattern

/**
 * Always-on number formatting, independent of the optional language models.
 * Cardinal numbers in Italian and English; articles and ordinal words stay words.
 */
object SpokenNumbers {
    /** A word of the transcript (folded) and its UTF-16 range in the original. */
    private class Token(val word: String, val start: Int, val end: Int)

    private enum class Language(val decimal: String, val point: String, val minus: String, val and: String) {
        ITALIAN(",", "virgola", "meno", "e"),
        ENGLISH(".", "point", "minus", "and"),
    }

    private val tokenRegex = Pattern.compile("[\\p{L}\\p{N}_]+")

    /**
     * Links, e-mail addresses and bare domains, whose words are never numbers
     * (stands in for macOS's NSDataDetector).
     */
    private val links: Pattern = run {
        val tlds = listOf(
            "com", "net", "org", "info", "biz", "edu", "gov", "eu", "it", "uk", "de", "fr", "es", "ch", "nl",
            "ru", "cn", "jp", "br", "ca", "au", "io", "ai", "app", "dev", "co", "me", "tv", "xyz", "ly", "gg",
            "sh", "site", "online", "store", "tech", "cloud", "page", "blog", "shop", "live", "news", "pro",
        ).joinToString("|")
        Pattern.compile(
            "(?<![\\p{L}\\p{N}])[a-z][a-z0-9+.-]*://[^${Chars.SPACE}<>\"]+" +
                "|[\\p{L}\\p{N}._%+-]+@[\\p{L}\\p{N}-]+(?:\\.[\\p{L}\\p{N}-]+)+" +
                "|(?<![\\p{L}\\p{N}@.-])(?:www\\.[\\p{L}\\p{N}-]+(?:\\.[\\p{L}\\p{N}-]+)+" +
                "|(?:[\\p{L}\\p{N}-]+\\.)+(?:$tlds)(?![\\p{L}\\p{N}-]))(?:[/:?#][^${Chars.SPACE}<>\"]*)?",
            Pattern.CASE_INSENSITIVE,
        )
    }

    private val italianUnits = listOf(
        "zero", "uno", "due", "tre", "quattro", "cinque", "sei", "sette", "otto", "nove",
        "dieci", "undici", "dodici", "tredici", "quattordici", "quindici", "sedici", "diciassette", "diciotto", "diciannove",
    )
    private val italianTens = listOf("venti", "trenta", "quaranta", "cinquanta", "sessanta", "settanta", "ottanta", "novanta")

    /**
     * Italian 0–999 the way ICU spells them (folded: "ventitré" → "ventitre"),
     * as joined words such as speech models write them.
     */
    private val italian: Map<String, Long> = (0L..999L).associateBy { spellItalian(it.toInt()) }

    private val english: Map<String, Long> = run {
        val units = listOf(
            "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine",
            "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen",
        )
        val words = HashMap<String, Long>()
        units.forEachIndexed { i, word -> words[word] = i.toLong() }
        listOf("twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety")
            .forEachIndexed { i, word -> words[word] = (i + 2) * 10L }
        words
    }

    /**
     * @param useGrammar also treats "sei" as the verb ("you are") in contexts
     *   recognized by a small built-in heuristic, standing in for the Mac's
     *   part-of-speech tagger. Without it only the explicit word lists apply.
     */
    fun normalize(text: String, useGrammar: Boolean = true): String {
        val all = ArrayList<Token>()
        val tokenMatcher = tokenRegex.matcher(text)
        while (tokenMatcher.find()) all += Token(key(tokenMatcher.group()), tokenMatcher.start(), tokenMatcher.end())
        val linkRanges = ArrayList<IntRange>()
        val linkMatcher = links.matcher(text)
        while (linkMatcher.find()) linkRanges += linkMatcher.start() until linkMatcher.end()
        fun isProtected(start: Int, end: Int) = linkRanges.any { it.first < end && start <= it.last }

        val output = StringBuilder()
        var cursor = 0
        var i = 0
        while (i < all.size) {
            val token = all[i]
            if (isProtected(token.start, token.end)) {
                i += 1
                continue
            }
            var best: Pair<Int, String>? = null
            for (language in Language.entries) {
                if (language == Language.ITALIAN && token.word == "sei" && isVerb(i, all, text, useGrammar)) continue
                if (language == Language.ITALIAN && token.word == "uno" && i + 1 < all.size &&
                    value(all[i + 1].word, Language.ITALIAN) == null && isArticle(all[i + 1].word)
                ) continue
                val number = parse(all, i, text, language)
                if (number != null && (best == null || number.first > best.first)) best = number
            }
            if (best == null || isProtected(token.start, all[best.first - 1].end)) {
                i += 1
                continue
            }
            output.append(text, cursor, token.start).append(best.second)
            cursor = all[best.first - 1].end
            i = best.first
        }
        return output.append(text, cursor, text.length).toString()
    }

    private fun key(text: String): String = Chars.fold(text).replace("­", "")

    private fun value(word: String, language: Language): Long? {
        if (word.all { it in '0'..'9' }) return word.toLongOrNull()
        if (language == Language.ENGLISH) return english[word]
        italian[word]?.let { return it }
        if (word.startsWith("mille")) {
            val rest = italian[word.substring(5)]
            if (rest != null && rest > 0) return 1000 + rest
        }
        val mila = word.indexOf("mila")
        if (mila >= 0) {
            val head = word.substring(0, mila)
            val count = italian[head] ?: italian[head + "o"]
            if (count != null && count >= 2) {
                val restWord = word.substring(mila + 4)
                if (restWord.isEmpty()) return count * 1000
                val rest = italian[restWord]
                if (rest != null && rest > 0) return count * 1000 + rest
            }
        }
        return null
    }

    private fun scale(word: String, language: Language): Long? = when (language) {
        Language.ITALIAN -> when (word) {
            "mille", "mila" -> 1000L
            "milione", "milioni" -> 1_000_000L
            "miliardo", "miliardi" -> 1_000_000_000L
            else -> null
        }
        Language.ENGLISH -> when (word) {
            "thousand" -> 1000L
            "million" -> 1_000_000L
            "billion" -> 1_000_000_000L
            else -> null
        }
    }

    /** The number starting at token [start]: the index after it and its digits. */
    private fun parse(
        tokens: List<Token>, start: Int, text: String, language: Language, allowDecimal: Boolean = true,
    ): Pair<Int, String>? {
        var i = start
        var total = 0L
        var group = 0L
        var lastScale = Long.MAX_VALUE
        var hasNumber = false
        var negative = false
        fun connected(index: Int): Boolean {
            if (index <= start) return true
            val gap = text.substring(tokens[index - 1].end, tokens[index].start)
            return gap.isNotEmpty() && (gap.all { it == ' ' || it == '\t' } || (language == Language.ENGLISH && gap == "-"))
        }
        if (tokens[i].word == language.minus) {
            negative = true
            i += 1
        }
        while (i < tokens.size && connected(i)) {
            val word = tokens[i].word
            if (word == language.and && (group >= 100 && group % 100 == 0L || total > 0 && group == 0L) &&
                i + 1 < tokens.size && connected(i + 1)
            ) {
                val next = value(tokens[i + 1].word, language)
                if (next != null && next > 0 && next < 100) {
                    i += 1
                    continue
                }
            }
            val multiplier = scale(word, language)
            val next = value(word, language)
            if (language == Language.ENGLISH && word == "hundred" && group < 10 && (group > 0 || !hasNumber)) {
                group = maxOf(1L, group) * 100
            } else if (multiplier != null && multiplier < lastScale && group < multiplier) {
                total = multiplyAdd(maxOf(1L, group), multiplier, total) ?: break
                group = 0
                lastScale = multiplier
            } else if (language == Language.ITALIAN && word == "un" && !hasNumber && i + 1 < tokens.size &&
                scale(tokens[i + 1].word, language) != null
            ) {
                group = 1
            } else if (language == Language.ENGLISH && word == "a" && !hasNumber && i + 1 < tokens.size &&
                (tokens[i + 1].word == "hundred" || scale(tokens[i + 1].word, language) != null)
            ) {
                group = 1
            } else if (next != null) {
                if (hasNumber && Chars.all(word, Chars::isNumber) && Chars.all(tokens[i - 1].word, Chars::isNumber)) break
                if (!hasNumber || (group == 0L && total > 0 && next < lastScale)) {
                    group = next
                } else if (group >= 1000 && group % 1000 == 0L && next > 0 && next < 1000) {
                    group += next
                } else if (group >= 100 && group % 100 == 0L && next > 0 && next < 100) {
                    group += next
                } else if (group >= 20 && group % 10 == 0L && next > 0 && next < 10) {
                    group += next
                } else {
                    break
                }
            } else {
                break
            }
            hasNumber = true
            i += 1
        }
        if (!hasNumber) return null
        val sum = multiplyAdd(1, group, total) ?: return null
        var result = sum.toString()
        // Keep existing digit strings such as phone numbers with leading zeros.
        if (i == start + 1 && Chars.all(tokens[start].word, Chars::isNumber)) result = tokens[start].word
        if (allowDecimal && i < tokens.size && connected(i) && tokens[i].word == language.point) {
            var j = i + 1
            val fraction = StringBuilder()
            while (j < tokens.size && connected(j) && value(tokens[j].word, language) != null) {
                val part = parse(tokens, j, text, language, allowDecimal = false) ?: break
                fraction.append(part.second)
                j = part.first
            }
            if (fraction.isNotEmpty()) {
                result += language.decimal + fraction
                i = j
            }
        }
        return i to (if (negative) "-" else "") + result
    }

    /** `a * b + c`, or null on overflow. */
    private fun multiplyAdd(a: Long, b: Long, c: Long): Long? = try {
        Math.addExact(Math.multiplyExact(a, b), c)
    } catch (_: ArithmeticException) {
        null
    }

    private fun isVerb(i: Int, tokens: List<Token>, text: String, useGrammar: Boolean): Boolean {
        // shortcut: "sei" is ambiguous in Italian. Use explicit numeric and verb
        // contexts; richer ambiguity needs semantic analysis.
        if (tokens.size == 1) return false
        val previous = if (i > 0) tokens[i - 1].word else ""
        val next = if (i + 1 < tokens.size) tokens[i + 1].word else ""
        if (previous in setOf("e", "o") && i >= 2 && value(tokens[i - 2].word, Language.ITALIAN) != null) return false
        if (previous in numberBefore) return false
        if (next in numberAfter) return false
        if (previous == "tu") return true
        if (next in verbAfter) return true
        return useGrammar && looksLikeVerb(i, tokens, text)
    }

    private val numberBefore = setOf("numero", "numeri", "le", "alle", "dalle", "ai", "dai", "voglio", "sono", "erano")

    private val numberAfter = setOf(
        "euro", "dollari", "centesimi", "chilometri", "metri", "centimetri", "millimetri", "chili", "grammi",
        "litri", "ore", "minuti", "secondi", "giorni", "settimane", "mesi", "anni", "percento", "virgola",
    )

    private val verbAfter = setOf(
        "un", "uno", "una", "il", "lo", "la", "l", "di", "da", "in", "con", "per", "a",
        "molto", "davvero", "troppo", "sempre", "ancora", "gia", "mai", "anche", "qui", "qua", "li",
        "pronto", "pronta", "sicuro", "sicura", "bravo", "brava", "stato", "stata", "arrivato", "arrivata",
        "gentile", "felice", "stanco", "stanca", "riuscito", "riuscita", "daccordo",
    )

    /** Words before "sei" that make it the verb: "non sei", "dove sei", "ti sei". */
    private val verbBefore = setOf("non", "ci", "ti", "mi", "se", "dove", "chi", "come", "quanto", "quando", "perche", "cosa")

    /** Plural or invariable nouns ending in -o/-a that may follow the number six. */
    private val pluralNouns = setOf(
        "auto", "moto", "foto", "radio", "video", "demo", "metro", "uova", "paia", "dita", "braccia", "ossa",
        "labbra", "lenzuola", "ginocchia", "centinaia", "migliaia", "mega", "giga", "tera", "extra", "cinema",
        "gorilla", "panda", "koala",
    )

    /**
     * Stands in for the Mac's tagger: "sei" is the verb after a typical verb
     * context, or right before a singular adjective or participle ("sei
     * bello", "sei andata"), since the number six takes a plural noun.
     */
    private fun looksLikeVerb(i: Int, tokens: List<Token>, text: String): Boolean {
        if (i > 0 && tokens[i - 1].word in verbBefore) return true
        if (i + 1 >= tokens.size) return false
        val next = tokens[i + 1].word
        val gap = text.substring(tokens[i].end, tokens[i + 1].start)
        return gap.isNotEmpty() && gap.all { it == ' ' || it == '\t' } &&
            next.length > 1 && (next.endsWith("o") || next.endsWith("a")) && next !in pluralNouns &&
            value(next, Language.ITALIAN) == null && scale(next, Language.ITALIAN) == null
    }

    private fun isArticle(word: String): Boolean {
        // Italian "uno" precedes z, gn, ps, pn, x, y and s + consonant.
        if (listOf("z", "gn", "ps", "pn", "x", "y").any { word.startsWith(it) }) return true
        return word.startsWith("s") && word.codePointCount(0, word.length) > 1 &&
            word.codePointAt(1) !in "aeiou".map { it.code }
    }

    /** ICU's Italian spell-out of 0–999, without accents. */
    private fun spellItalian(n: Int): String {
        if (n < 20) return italianUnits[n]
        if (n < 100) {
            val tens = italianTens[n / 10 - 2]
            val unit = n % 10
            if (unit == 0) return tens
            // ventuno, ventotto: the vowel drops before uno and otto.
            return (if (unit == 1 || unit == 8) tens.dropLast(1) else tens) + italianUnits[unit]
        }
        val hundreds = if (n / 100 == 1) "cento" else italianUnits[n / 100] + "cento"
        if (n % 100 == 0) return hundreds
        val rest = spellItalian(n % 100)
        // centotto, centottanta.
        return (if (rest.startsWith("ott")) hundreds.dropLast(1) else hundreds) + rest
    }
}

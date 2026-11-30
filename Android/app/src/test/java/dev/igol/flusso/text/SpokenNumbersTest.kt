package dev.igol.flusso.text

import org.junit.Assert.assertEquals
import org.junit.Test

/** Port of Tests/SpokenNumbersChecks.swift, plus Android-only checks. */
class SpokenNumbersTest {
    private val cases = listOf(
        "Il numero tre, il numero dieci e il numero cinquanta." to "Il numero 3, il numero 10 e il numero 50.",
        "Tre dieci cinquanta" to "3 10 50",
        "Ho ventitré gatti e duecentottanta libri." to "Ho 23 gatti e 280 libri.",
        "Ventuno, ventotto, trentatré, centotto, centottanta, novecentonovantanove." to "21, 28, 33, 108, 180, 999.",
        "Duemilaventisei e mille duecento trenta quattro." to "2026 e 1234.",
        "Due milioni trecentomila quattro euro." to "2300004 euro.",
        "Un milione e cinquanta euro." to "1000050 euro.",
        "Meno tre virgola zero cinque." to "-3,05.",
        "Due virgola venticinque" to "2,25",
        "Tre virgola centoventicinque" to "3,125",
        "Three point twenty five" to "3.25",
        "tre, cinque; dieci\ncinquanta" to "3, 5; 10\n50",
        "Sei pronto? Tu sei molto gentile." to "Sei pronto? Tu sei molto gentile.",
        "Ho sei gatti. Sono le sei. Sei euro. Il numero sei. Ne voglio sei." to "Ho 6 gatti. Sono le 6. 6 euro. Il numero 6. Ne voglio 6.",
        "sei" to "6",
        "Un amico e una casa, nessuno e qualcuno." to "Un amico e una casa, nessuno e qualcuno.",
        "Sei uno sviluppatore. Ho uno zaino. Ne voglio uno." to "Sei uno sviluppatore. Ho uno zaino. Ne voglio 1.",
        "Uno due tre" to "1 2 3",
        "Tre e sei" to "3 e 6",
        "Prima il primo, poi il secondo punto." to "Prima il primo, poi il secondo punto.",
        "Il trecentenario, stage3, tre_foo e cinquantesimo." to "Il trecentenario, stage3, tre_foo e cinquantesimo.",
        "Apri https://example.com/tre e scrivi a tre@example.com." to "Apri https://example.com/tre e scrivi a tre@example.com.",
        "Pago 3,50 euro, versione 1.2.3, codice 007 e +39 0123." to "Pago 3,50 euro, versione 1.2.3, codice 007 e +39 0123.",
        "20 3 100 5 007" to "20 3 100 5 007",
        "Cento venti e cinque" to "120 e 5",
        "Punto uno: compra tre mele. Punto due: compra dieci pere." to "Punto 1: compra 3 mele. Punto 2: compra 10 pere.",
        "Three, ten and fifty." to "3, 10 and 50.",
        "One hundred and twenty three tickets." to "123 tickets.",
        "A hundred and fifty, a thousand, hundred." to "150, 1000, 100.",
        "A cat and an apple." to "A cat and an apple.",
        "Two thousand twenty-six euros." to "2026 euros.",
        "Minus three point zero five." to "-3.05.",
        "One two three" to "1 2 3",
        "Three million two hundred thousand five." to "3200005.",
        "" to "",
    )

    @Test
    fun sentences() {
        for ((input, expected) in cases) {
            val result = SpokenNumbers.normalize(input)
            assertEquals(input, expected, result)
            assertEquals("Not idempotent: $result", result, SpokenNumbers.normalize(result))
            assertEquals("Without grammar: $input", expected, SpokenNumbers.normalize(input, useGrammar = false))
        }
    }

    /** Canonical spellings cover elisions, accents, hyphens and compound numbers. */
    @Test
    fun canonicalSpellings() {
        val numbers = (0L until 1000L) + (1000L..999_999L step 997) + listOf(1_000_000L, 1_000_000_000L)
        for (n in numbers) {
            assertEquals("Italian ${italian(n)}", n.toString(), SpokenNumbers.normalize(italian(n)))
            assertEquals("English ${english(n)}", n.toString(), SpokenNumbers.normalize(english(n)))
        }
    }

    /** Heuristics standing in for the Mac's part-of-speech tagger. */
    @Test
    fun seiAsVerb() {
        val verb = listOf("Sei andato via", "Non sei bello", "Dove sei", "Ci sei?", "Sei Marco?")
        for (text in verb) assertEquals(text, text, SpokenNumbers.normalize(text))
        // Without grammar only the explicit lists apply, as on the Mac.
        assertEquals("6 andato via", SpokenNumbers.normalize("Sei andato via", useGrammar = false))
        assertEquals("Ho visto 6 foto e 6 auto", SpokenNumbers.normalize("Ho visto sei foto e sei auto"))
        assertEquals("6000 euro", SpokenNumbers.normalize("Sei mila euro"))
        assertEquals("6 e 7", SpokenNumbers.normalize("sei e sette"))
        assertEquals("6 6 6", SpokenNumbers.normalize("sei sei sei"))
        // A singular word after a sentence break doesn't make it a verb.
        assertEquals("Ne ho 6. Basta", SpokenNumbers.normalize("Ne ho sei. Basta"))
    }

    @Test
    fun linksAndCodesStayAsWritten() {
        val unchanged = listOf(
            "Vai su example.com/tre e poi www.tre.it", "mail mario.rossi@gmail.com", "ftp://x.y/tre", "tre.xyz",
        )
        for (text in unchanged) assertEquals(text, text, SpokenNumbers.normalize(text))
        assertEquals("file.txt 3", SpokenNumbers.normalize("file.txt tre"))
        assertEquals("Il codice è 0 0 7", SpokenNumbers.normalize("Il codice è zero zero sette"))
        assertEquals("Uno studente e uno psicologo, 1 6", SpokenNumbers.normalize("Uno studente e uno psicologo, uno sei"))
    }

    companion object {
        private val itUnits = listOf(
            "zero", "uno", "due", "tre", "quattro", "cinque", "sei", "sette", "otto", "nove",
            "dieci", "undici", "dodici", "tredici", "quattordici", "quindici", "sedici", "diciassette", "diciotto", "diciannove",
        )
        private val itTens = listOf("venti", "trenta", "quaranta", "cinquanta", "sessanta", "settanta", "ottanta", "novanta")
        private val enUnits = listOf(
            "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine",
            "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen",
        )
        private val enTens = listOf("twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety")

        /** ICU's Italian spell-out (it_IT), soft hyphens removed. */
        fun italian(n: Long): String = when {
            n == 1_000_000L -> "un milione"
            n == 1_000_000_000L -> "un miliardo"
            n >= 1000 -> {
                val thousands = n / 1000
                val count = italianBelow1000(thousands.toInt())
                val head = when {
                    thousands == 1L -> "mille"
                    // Over a hundred the count is spelled in full (centoventunomila,
                    // centoventitrémila) except for centotremila.
                    thousands >= 100 -> (if (thousands % 100 == 3L) count.replace("tré", "tre") else count) + "mila"
                    // ventunmila, ventitremila.
                    thousands % 10 == 1L && thousands > 20 -> count.dropLast(1) + "mila"
                    else -> count.replace("tré", "tre") + "mila"
                }
                head + if (n % 1000 == 0L) "" else italianBelow1000((n % 1000).toInt())
            }
            else -> italianBelow1000(n.toInt())
        }

        private fun italianBelow1000(n: Int): String {
            val plain = when {
                n < 20 -> itUnits[n]
                n < 100 -> {
                    val tens = itTens[n / 10 - 2]
                    val unit = n % 10
                    if (unit == 0) tens else (if (unit == 1 || unit == 8) tens.dropLast(1) else tens) + itUnits[unit]
                }
                else -> {
                    val hundreds = if (n / 100 == 1) "cento" else itUnits[n / 100] + "cento"
                    if (n % 100 == 0) hundreds else {
                        val rest = italianBelow1000(n % 100).let { if (it == "tré") "tre" else it }
                        (if (rest.startsWith("ott")) hundreds.dropLast(1) else hundreds) + rest
                    }
                }
            }
            // A final "tre" is accented in compounds: ventitré, centotré.
            return if (n > 3 && plain.endsWith("tre")) plain.dropLast(1) + "é" else plain
        }

        /** ICU's English spell-out (en_US). */
        fun english(n: Long): String = when {
            n == 1_000_000L -> "one million"
            n == 1_000_000_000L -> "one billion"
            n >= 1000 -> englishBelow1000((n / 1000).toInt()) + " thousand" +
                if (n % 1000 == 0L) "" else " " + englishBelow1000((n % 1000).toInt())
            else -> englishBelow1000(n.toInt())
        }

        private fun englishBelow1000(n: Int): String = when {
            n < 20 -> enUnits[n]
            n < 100 -> enTens[n / 10 - 2] + if (n % 10 == 0) "" else "-" + enUnits[n % 10]
            else -> enUnits[n / 100] + " hundred" + if (n % 100 == 0) "" else " " + englishBelow1000(n % 100)
        }
    }
}

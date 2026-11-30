package dev.igol.flusso.text

import org.junit.Assert.assertEquals
import org.junit.Test

class CustomDictionaryTest {
    private val entries = listOf(
        DictionaryEntry(term = "Flusso"), DictionaryEntry(term = "SwiftUI", spokenAs = "suift ui"), DictionaryEntry(term = "ChatGPT"),
        DictionaryEntry(term = "Craciun"), DictionaryEntry(term = "C++"), DictionaryEntry(term = ".NET"),
        DictionaryEntry(term = "OpenAI API", spokenAs = "open ai api"), DictionaryEntry(term = "OpenAI", spokenAs = "open ai"),
        DictionaryEntry(term = "iPhone"), DictionaryEntry(term = "Pino"), DictionaryEntry(term = "AT&T"), DictionaryEntry(term = "Perché"),
        DictionaryEntry(term = "Kubernetes"), DictionaryEntry(term = "Müller"), DictionaryEntry(term = "\$HOME", spokenAs = "dollaro home"),
        DictionaryEntry(term = "Straße", spokenAs = "strasse"), DictionaryEntry(term = "PostgreSQL"), DictionaryEntry(term = "GitHub"),
    )

    private fun apply(text: String) = CustomDictionary.apply(text, entries)

    @Test
    fun spokenAsIsReplacedExactly() {
        assertEquals("Usa SwiftUI per l'app", apply("Usa suift ui per l'app"))
        // Words may be separated by light punctuation; case doesn't matter.
        assertEquals("Usa SwiftUI per l'app", apply("Usa Suift, UI per l'app"))
        assertEquals("la Straße", apply("la STRASSE"))
        // The term is inserted literally ("$" is not a group reference).
        assertEquals("\$HOME", apply("Dollaro Home"))
    }

    @Test
    fun longestSpokenAsFirst() {
        assertEquals("OpenAI API e OpenAI", apply("open ai api e open ai"))
        assertEquals("OpenAI API!", apply("OPEN AI API!"))
    }

    @Test
    fun fuzzyMatchesOneToThreeWords() {
        assertEquals("Ho usato Flusso oggi.", apply("Ho usato flusso oggi."))
        assertEquals("Flusso", apply("Fluso"))
        assertEquals("Kubernetes", apply("kubernetis"))
        assertEquals("Kubernetes", apply("Kuber netes"))
        assertEquals("Chiedi a ChatGPT", apply("Chiedi a chat gpt"))
        assertEquals("PostgreSQL", apply("post gres sql"))
        assertEquals("AT&T", apply("at and t"))
        assertEquals("Flusso Flusso Flusso", apply("Flusso Flusso flusso"))
        assertEquals("Ciao  Flusso\n", apply("Ciao  flusso\n"))
    }

    @Test
    fun diacriticsAreFolded() {
        assertEquals("Perché no", apply("perche no"))
        assertEquals("Müller", apply("muller"))
        assertEquals("Müller", apply("mueller"))
        assertEquals("Craciun", apply("Crăciun"))
    }

    @Test
    fun keepsSurroundingPunctuation() {
        assertEquals("Flusso!", apply("flussso!"))
        assertEquals("(Flusso)", apply("(flusso)"))
        assertEquals("\"Flusso\"", apply("\"flusso\""))
        assertEquals("...Flusso", apply("...flusso"))
        assertEquals("GitHub,", apply("Git Hub,"))
        // Punctuation belonging to the term is not duplicated.
        assertEquals("Programmo in C++ e .NET", apply("Programmo in c++ e .net"))
        assertEquals("Programmo in C++, .NET.", apply("Programmo in C++, .NET."))
    }

    @Test
    fun capitalization() {
        // Only capitalizes the user's spelling, never lowercases it.
        assertEquals("il mio iPhone", apply("il mio iphone"))
        assertEquals("Craciun", apply("craciun"))
        // An all-caps word stays all caps.
        assertEquals("CRACIUN", apply("CRACIUN"))
        assertEquals("Il mio IPHONE", apply("Il mio IPHONE"))
        assertEquals("CRACIUN!", apply("CRĂCIUN!"))
    }

    @Test
    fun doesNotOvermatch() {
        // An extra leading word is not swallowed.
        assertEquals("a ChatGPT", apply("a ChatGPT"))
        // No windows across punctuation.
        assertEquals("Charge B, che", apply("Charge B, che"))
        assertEquals("chat, gpt", apply("chat, gpt"))
        // Sounding alike only rescues near misses ("pane" vs "Pino").
        assertEquals("pane e Pino", apply("pane e pino"))
        assertEquals("flux", apply("flux"))
        val long = "x".repeat(60)
        assertEquals(long, apply(long))
    }

    @Test
    fun emptyInputs() {
        assertEquals("", apply(""))
        assertEquals("   ", apply("   "))
        assertEquals("flusso", CustomDictionary.apply("flusso", emptyList()))
    }

    @Test
    fun soundex() {
        val expected = mapOf(
            "Robert" to "R163", "Rupert" to "R163", "Rubin" to "R150", "Ashcraft" to "A261", "Tymczak" to "T522",
            "Pfister" to "P236", "Honeyman" to "H555", "Pino" to "P500", "pane" to "P500", "A" to "A000", "" to "",
            "123" to "", "Straße" to "S362",
        )
        for ((word, code) in expected) assertEquals(word, code, CustomDictionary.soundex(word))
    }

    @Test
    fun handyDefaults() {
        assertEquals(0.18, CustomDictionary.THRESHOLD, 0.0)
        assertEquals(0.34, CustomDictionary.MAX_PHONETIC_RATIO, 0.0)
    }
}

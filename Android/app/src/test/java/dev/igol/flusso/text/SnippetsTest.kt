package dev.igol.flusso.text

import org.junit.Assert.assertEquals
import org.junit.Test

class SnippetsTest {
    private val snippets = listOf(
        Snippet(trigger = "my calendly link", text = "https://calendly.com/x"), Snippet(trigger = "my work email", text = "work@example.com"),
        Snippet(trigger = "my work", text = "Work Inc."), Snippet(trigger = "indirizzo di casa", text = "Via Roma 1\n00100 Roma"),
        Snippet(trigger = "Straße", text = "Street"), Snippet(trigger = "café", text = "Coffee"), Snippet(trigger = "  ...  ", text = "never"),
        Snippet(trigger = "empty text", text = ""), Snippet(trigger = "firma!", text = "-- \nAle"), Snippet(trigger = "c++ tips", text = "TIPS"),
    )
    private val dictionary = listOf(
        DictionaryEntry(term = "Flusso"), DictionaryEntry(term = "ChatGPT"), DictionaryEntry(term = "C++"),
    )

    private fun expand(text: String) = Snippets.expand(text, snippets)

    private fun expandWithDictionary(text: String) = Snippets.expand(text, snippets) { CustomDictionary.apply(it, dictionary) }

    @Test
    fun triggerOnlyGivesExactlyTheSnippet() {
        assertEquals("https://calendly.com/x", expand("my calendly link"))
        assertEquals("https://calendly.com/x", expand("My calendly, link."))
        assertEquals("Work Inc.", expand("My work."))
        assertEquals("Work Inc.", expand("  my work  "))
        assertEquals("Work Inc.", expand("... my work!"))
        assertEquals("Via Roma 1\n00100 Roma", expand("indirizzo, di casa?"))
        assertEquals("-- \nAle", expand("Firma."))
    }

    @Test
    fun expandsInsideText() {
        assertEquals("Send me https://calendly.com/x please", expand("Send me my calendly link please"))
        assertEquals("write to work@example.com and https://calendly.com/x.", expand("write to my work email and my calendly link."))
        assertEquals("Il mio Via Roma 1\n00100 Roma è qui", expand("Il mio indirizzo di casa è qui"))
        assertEquals("Work Inc.'s", expand("my work's"))
        assertEquals("Work Inc.... Work Inc.", expand("my work... my work"))
    }

    @Test
    fun longestTriggerFirst() {
        assertEquals("work@example.com", expand("my work email"))
        assertEquals("work@example.com", expand("MY WORK EMAIL"))
        assertEquals("Work Inc.", expand("my work"))
    }

    @Test
    fun punctuationAndSpacesBetweenTriggerWords() {
        assertEquals("Work Inc.", expand("my  work"))
        assertEquals("Work Inc.", expand("my\nwork"))
        assertEquals("Work Inc.", expand("my - work"))
        assertEquals("Work Inc.", expand("my…work"))
        assertEquals("work@example.com", expand("my;work:email"))
    }

    @Test
    fun wholeWordsOnly() {
        assertEquals("my calendly linked", expand("my calendly linked"))
        assertEquals("my workflow", expand("my workflow"))
        assertEquals("xmy work", expand("xmy work"))
        assertEquals("mywork", expand("mywork"))
        assertEquals("di casa indirizzo", expand("di casa indirizzo"))
    }

    @Test
    fun unicodeTriggers() {
        assertEquals("Street", expand("STRASSE"))
        assertEquals("Street", expand("straße."))
        // Decomposed accents match the precomposed trigger.
        assertEquals("Coffee", expand("café"))
        assertEquals("Un Coffee Flusso", expandWithDictionary("Un café flusso"))
    }

    @Test
    fun unusableSnippetsAreIgnored() {
        assertEquals("empty text", expand("empty text"))
        assertEquals("never", expand("never"))
        assertEquals("...", expand("..."))
        assertEquals("", expand(""))
    }

    @Test
    fun transformOnlyAroundSnippets() {
        assertEquals("Flusso e Work Inc. e ChatGPT", expandWithDictionary("flusso e my work e chat gpt"))
        assertEquals("ChatGPT, https://calendly.com/x.", expandWithDictionary("Chat gpt, my calendly link."))
        assertEquals("TIPS", expandWithDictionary("c++ tips"))
        assertEquals("C++ tips", expandWithDictionary("c tips"))
        val verbatim = listOf(Snippet(trigger = "la mia firma", text = "flusso team"))
        assertEquals("Flusso, flusso team", Snippets.expand("flusso, la mia firma", verbatim) { CustomDictionary.apply(it, dictionary) })
        assertEquals("Flusso", Snippets.expand("flusso", emptyList()) { CustomDictionary.apply(it, dictionary) })
    }

    @Test
    fun triggers() {
        assertEquals(listOf("my", "work"), Snippets.normalizedTrigger("My Work!"))
        assertEquals(listOf("c++", "tips"), Snippets.normalizedTrigger("c++ tips"))
        assertEquals(listOf("a", "b"), Snippets.normalizedTrigger("a,  b"))
        assertEquals(emptyList<String>(), Snippets.normalizedTrigger("..."))
        assertEquals("my work", Snippets.triggerKey("My Work!"))
        assertEquals("strasse", Snippets.triggerKey("  Straße "))
        assertEquals(Snippets.triggerKey("STRASSE"), Snippets.triggerKey("straße"))
        assertEquals(Snippets.triggerKey("café"), Snippets.triggerKey("café"))
    }
}

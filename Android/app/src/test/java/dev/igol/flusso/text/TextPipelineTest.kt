package dev.igol.flusso.text

import org.junit.Assert.assertEquals
import org.junit.Test

class TextPipelineTest {
    private val dictionary = listOf(DictionaryEntry(term = "Flusso"), DictionaryEntry(term = "ChatGPT"))
    private val snippets = listOf(
        Snippet(trigger = "la mia firma", text = "flusso team, tre volte"), Snippet(trigger = "my work", text = "Work Inc."),
    )

    private fun process(raw: String, removeFillers: Boolean = true, numbersAsDigits: Boolean = true) =
        TextPipeline.process(raw, removeFillers, numbersAsDigits, dictionary, snippets)

    @Test
    fun cleanupThenNumbers() {
        assertEquals("Ho 3 gatti.", process("Uhm, ho tre gatti."))
        assertEquals("Uhm, ho 3 gatti.", process("Uhm, ho tre gatti.", removeFillers = false))
        assertEquals("Ho tre gatti.", process("Uhm, ho tre gatti.", numbersAsDigits = false))
        assertEquals("Ho 6 gatti e uno zaino", process("Ho sei gatti e uno zaino"))
        assertEquals("Work Inc. e -3,5", process("my work e meno tre virgola cinque"))
    }

    @Test
    fun dictionaryAroundVerbatimSnippets() {
        assertEquals("Scrivi a Flusso, flusso team, tre volte.", process("Ehm... scrivi a flusso, la mia firma."))
        assertEquals(
            "Chiedi a ChatGPT 3 volte e poi flusso team, tre volte, grazie",
            process("Hmm, chiedi a chat gpt tre volte e poi la mia firma, grazie"),
        )
        assertEquals("23 euro per Work Inc.", process("  ventitré euro per my work  "))
        assertEquals("ventitré euro per Work Inc.", process("  ventitré euro per my work  ", numbersAsDigits = false))
        assertEquals("Sei pronto, Flusso?", process("Sei pronto, flusso?"))
    }

    @Test
    fun triggerOnlyDictation() {
        assertEquals("flusso team, tre volte", process("La mia firma"))
        assertEquals("Work Inc.", process("Uh, my work."))
        // As on the Mac, the kept filler leaves the model's period after the snippet.
        assertEquals("Uh, Work Inc..", process("Uh, my work.", removeFillers = false))
    }

    @Test
    fun emptyResults() {
        assertEquals("", process(""))
        assertEquals("", process("uh"))
        assertEquals("", process("Uhm."))
        assertEquals("Uhm.", process("Uhm.", removeFillers = false))
    }

    @Test
    fun withoutDictionaryOrSnippets() {
        assertEquals("Ho 3 gatti, flusso.", TextPipeline.process("Ehm, ho tre gatti, flusso.", true, true, emptyList(), emptyList()))
    }
}

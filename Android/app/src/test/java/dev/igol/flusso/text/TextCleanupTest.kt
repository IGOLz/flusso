package dev.igol.flusso.text

import org.junit.Assert.assertEquals
import org.junit.Test

class TextCleanupTest {
    private fun fillers(text: String) = TextCleanup.clean(text, removeFillers = true)

    private fun keep(text: String) = TextCleanup.clean(text, removeFillers = false)

    @Test
    fun removesFillersAndTheirPunctuation() {
        assertEquals("Ciao a tutti.", fillers("Uh, ciao a tutti."))
        assertEquals("Allora, vediamo.", fillers("Ehm... allora, hmm, vediamo."))
        assertEquals("I think, yes.", fillers("Umm, I think, uh, yes."))
        assertEquals("ok", fillers("uhh… ok"))
        assertEquals("Ciao", fillers("Ciao uh"))
        assertEquals("la casa, bella", fillers("ahm la casa , bella"))
        assertEquals("x, y", fillers("x uh, , y"))
        assertEquals("Ciao mondo", fillers("Ciao  mondo"))
        assertEquals("3 euro", fillers("Uh 3 euro"))
    }

    @Test
    fun keepsCapitalizationOfTheStart() {
        // Removing a leading filler leaves a lowercase start.
        assertEquals("Ciao a tutti.", fillers("Uh, ciao a tutti."))
        assertEquals("Buono", fillers("Mmm buono"))
        assertEquals("É vero", fillers("Uh é vero"))
        assertEquals("É vero", fillers("É uh vero"))
        // A lowercase dictation stays lowercase.
        assertEquals("ciao", fillers("uhm ciao"))
        assertEquals("é vero", fillers("uh é vero"))
        assertEquals("Ciao", fillers("UH, Ciao"))
        assertEquals("SStraße", fillers("Uh, ßtraße"))
    }

    @Test
    fun onlyWholeFillerWords() {
        assertEquals("Ummm no", fillers("Ummm no"))
        assertEquals("mmmm", fillers("mmmm"))
        assertEquals("Hum no", fillers("Hum no"))
        assertEquals("huh", fillers("huh"))
        assertEquals("-huh", fillers("uh-huh"))
    }

    @Test
    fun nothingLeftGivesEmptyText() {
        assertEquals("", fillers("Hmm."))
        assertEquals("", fillers("mm hmm"))
        assertEquals("", fillers("hm, Hm. hM"))
        assertEquals("", fillers("\tuhm\n"))
        // A lone punctuation mark is not worth pasting.
        assertEquals("", keep("."))
        assertEquals("", keep(" . "))
        assertEquals("", keep("?!"))
        assertEquals("", keep("— …"))
        assertEquals("", keep("   "))
        assertEquals("", keep(""))
    }

    @Test
    fun withoutFillerRemovalOnlyTrims() {
        assertEquals("Uh, ciao a tutti.", keep("Uh, ciao a tutti."))
        assertEquals("Ciao  mondo", keep("Ciao  mondo"))
        assertEquals("Ciao", keep("  Ciao  "))
        assertEquals("uhm", keep("\tuhm\n"))
        assertEquals("Hmm.", keep("Hmm."))
    }
}

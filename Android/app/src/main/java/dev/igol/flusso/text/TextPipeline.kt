package dev.igol.flusso.text

/**
 * Raw transcript → inserted text, in the same order as the Mac app:
 * cleanup, spoken numbers, then snippets with the dictionary applied
 * around them (so expansions keep their exact spelling).
 */
object TextPipeline {
    fun process(
        raw: String,
        removeFillers: Boolean,
        numbersAsDigits: Boolean,
        dictionary: List<DictionaryEntry>,
        snippets: List<Snippet>,
    ): String {
        val cleaned = TextCleanup.clean(raw, removeFillers)
        val text = if (numbersAsDigits) SpokenNumbers.normalize(cleaned) else cleaned
        if (dictionary.isEmpty() && snippets.isEmpty()) return text
        return Snippets.expand(text, snippets) { CustomDictionary.apply(it, dictionary) }
    }
}

package dev.igol.flusso

/**
 * Debug builds only (`--ez demo true`): realistic sample history and
 * statistics, for store screenshots.
 */
object DemoData {
    /** Shows the app fully set up (store screenshots), whatever the system state. */
    var active = false
        private set

    private val samples = listOf(
        Pair("Running about ten minutes late, grab a table and I'll be there by 8.", 5_200L),
        Pair("Hi Laura, thanks for the quick reply. Tuesday at 3 pm works for me, I'll send the agenda tomorrow morning.", 9_800L),
        Pair("Buy oat milk, 2 lemons, basil and the good coffee.", 4_100L),
        Pair("Ciao Marco, arrivo tra 20 minuti. Porto anche 3 bottiglie di vino.", 5_000L),
        Pair("Idea for the newsletter: a short story about how we moved the whole team to remote work in two weeks.", 8_600L),
        Pair("best pizza near Piazza Navona open late", 2_900L),
        Pair("Happy birthday! Have a wonderful day and see you on Saturday.", 3_700L),
    )

    fun load() {
        active = true
        HistoryStore.replaceForDemo(samples.mapIndexed { i, (text, ms) ->
            val time = System.currentTimeMillis() - i * 47 * 60_000L - (if (i > 3) 86_400_000L else 0L)
            HistoryItem(id = time, text = text, time = time, audioMs = ms)
        })
        Prefs.setStatsForDemo(dictations = 248, words = 9_314, spokenMs = 68L * 60_000)
        Prefs.dictionary = listOf(
            dev.igol.flusso.text.DictionaryEntry(term = "Hugging Face"),
            dev.igol.flusso.text.DictionaryEntry(term = "Kubernetes", spokenAs = "cuber netis"),
            dev.igol.flusso.text.DictionaryEntry(term = "SwiftUI"),
            dev.igol.flusso.text.DictionaryEntry(term = "Ottavia"),
        )
        Prefs.snippets = listOf(
            dev.igol.flusso.text.Snippet(trigger = "my address", text = "Via Roma 12, 00184 Rome, Italy"),
            dev.igol.flusso.text.Snippet(trigger = "my calendar link", text = "https://cal.example.com/alex/30min"),
            dev.igol.flusso.text.Snippet(trigger = "sign off", text = "Talk soon,\nAlex"),
        )
        Prefs.onboardingDone = true
        Prefs.accessibilityConsent = true
    }
}

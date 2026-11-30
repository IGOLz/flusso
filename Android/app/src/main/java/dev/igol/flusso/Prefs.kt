package dev.igol.flusso

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import dev.igol.flusso.text.DictionaryEntry
import dev.igol.flusso.text.Snippet
import dev.igol.flusso.text.TextJson

/**
 * User settings, persisted in SharedPreferences and observable by Compose.
 * The app and the accessibility service share one process, so both see
 * the same values. Write from the main thread.
 */
object Prefs {
    private lateinit var sp: SharedPreferences

    fun init(context: Context) {
        if (::sp.isInitialized) return
        sp = context.getSharedPreferences("settings", Context.MODE_PRIVATE)
        onboardingDone = sp.getBoolean(K_ONBOARDING, false)
        accessibilityConsent = sp.getBoolean(K_CONSENT, false)
        keepHistory = sp.getBoolean(K_HISTORY, true)
        removeFillers = sp.getBoolean(K_FILLERS, true)
        numbersAsDigits = sp.getBoolean(K_NUMBERS, true)
        haptics = sp.getBoolean(K_HAPTICS, true)
        dictionary = runCatching { TextJson.decodeDictionary(sp.getString(K_DICTIONARY, null)) }.getOrDefault(emptyList())
        snippets = runCatching { TextJson.decodeSnippets(sp.getString(K_SNIPPETS, null)) }.getOrDefault(emptyList())
        dictations = sp.getLong(K_DICTATIONS, 0)
        words = sp.getLong(K_WORDS, 0)
        spokenMs = sp.getLong(K_SPOKEN_MS, 0)
    }

    var onboardingDone by persisted(false) { sp.edit().putBoolean(K_ONBOARDING, it).apply() }
    /** The user accepted the accessibility disclosure (Google Play requirement). */
    var accessibilityConsent by persisted(false) { sp.edit().putBoolean(K_CONSENT, it).apply() }
    var keepHistory by persisted(true) { sp.edit().putBoolean(K_HISTORY, it).apply() }
    var removeFillers by persisted(true) { sp.edit().putBoolean(K_FILLERS, it).apply() }
    var numbersAsDigits by persisted(true) { sp.edit().putBoolean(K_NUMBERS, it).apply() }
    var haptics by persisted(true) { sp.edit().putBoolean(K_HAPTICS, it).apply() }
    var dictionary by persisted(emptyList<DictionaryEntry>()) {
        sp.edit().putString(K_DICTIONARY, TextJson.encodeDictionary(it)).apply()
    }
    var snippets by persisted(emptyList<Snippet>()) {
        sp.edit().putString(K_SNIPPETS, TextJson.encodeSnippets(it)).apply()
    }

    // Lifetime statistics.
    var dictations by persisted(0L) { sp.edit().putLong(K_DICTATIONS, it).apply() }
        private set
    var words by persisted(0L) { sp.edit().putLong(K_WORDS, it).apply() }
        private set
    var spokenMs by persisted(0L) { sp.edit().putLong(K_SPOKEN_MS, it).apply() }
        private set

    fun countDictation(text: String, audioMs: Long) {
        dictations += 1
        words += wordCount(text)
        spokenMs += audioMs
    }

    /** Debug builds: sample statistics (see DemoData). */
    fun setStatsForDemo(dictations: Long, words: Long, spokenMs: Long) {
        this.dictations = dictations
        this.words = words
        this.spokenMs = spokenMs
    }

    /** Minutes saved compared with typing on a phone (about 36 words per minute). */
    val minutesSaved: Long
        get() = ((words / 36.0) - spokenMs / 60_000.0).toLong().coerceAtLeast(0)

    fun wordCount(text: String) = text.split(Regex("\\s+")).count { w -> w.any { it.isLetterOrDigit() } }

    /** The service opened the disclosure once after being turned on without consent. */
    var disclosurePromptedFromService: Boolean
        get() = sp.getBoolean("disclosurePrompted", false)
        set(value) = sp.edit().putBoolean("disclosurePrompted", value).apply()

    // Bubble position (the accessibility service owns these).
    var bubbleLeft: Boolean
        get() = sp.getBoolean(K_LEFT, false)
        set(value) = sp.edit().putBoolean(K_LEFT, value).apply()
    var bubbleGapPx: Int
        get() = sp.getInt(K_GAP, -1)
        set(value) = sp.edit().putInt(K_GAP, value).apply()

    fun resetBubblePosition() = sp.edit().remove(K_LEFT).remove(K_GAP).apply()

    /** A Compose-observable property that runs [save] when set. */
    private fun <T> persisted(initial: T, save: (T) -> Unit) = Persisted(initial, save)

    class Persisted<T>(initial: T, private val save: (T) -> Unit) {
        private val state = mutableStateOf(initial)
        private var loaded = false
        operator fun getValue(thisRef: Any?, property: kotlin.reflect.KProperty<*>): T = state.value
        operator fun setValue(thisRef: Any?, property: kotlin.reflect.KProperty<*>, value: T) {
            state.value = value
            // The first assignment comes from init(): already on disk.
            if (loaded) save(value) else loaded = true
        }
    }

    private const val K_ONBOARDING = "onboardingDone"
    private const val K_CONSENT = "accessibilityConsent"
    private const val K_HISTORY = "keepHistory"
    private const val K_FILLERS = "removeFillers"
    private const val K_NUMBERS = "numbersAsDigits"
    private const val K_HAPTICS = "haptics"
    private const val K_DICTIONARY = "dictionary"
    private const val K_SNIPPETS = "snippets"
    private const val K_DICTATIONS = "statDictations"
    private const val K_WORDS = "statWords"
    private const val K_SPOKEN_MS = "statSpokenMs"
    private const val K_LEFT = "bubbleLeft"
    private const val K_GAP = "bubbleGap"
}

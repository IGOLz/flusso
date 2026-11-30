package dev.igol.flusso

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import dev.igol.flusso.text.DictionaryEntry
import dev.igol.flusso.text.Snippet
import dev.igol.flusso.text.TextPipeline
import java.io.File
import java.util.concurrent.Executors

/**
 * transcribe.cpp (Handy's engine) with Parakeet, the same model as the Mac
 * app, running on the phone's CPU. Loads and runs happen on one thread, in
 * order: a transcription asked for while the model loads waits for it.
 */
object Engine {
    enum class State { NoModel, Loading, Ready, Failed }

    /** How the raw transcript is cleaned up; read on the main thread. */
    data class TextOptions(
        val removeFillers: Boolean,
        val numbersAsDigits: Boolean,
        val dictionary: List<DictionaryEntry>,
        val snippets: List<Snippet>,
    ) {
        companion object {
            fun current() = TextOptions(Prefs.removeFillers, Prefs.numbersAsDigits, Prefs.dictionary, Prefs.snippets)
        }
    }

    @Volatile var state = State.NoModel
        private set
    @Volatile var lastError: String? = null
        private set

    private val executor = Executors.newSingleThreadExecutor { r ->
        Thread(r, "flusso-engine").apply { priority = Thread.MAX_PRIORITY }
    }
    private val main = Handler(Looper.getMainLooper())
    private var handle = 0L // engine thread only
    /** Bumped by unload(): a load that started before it is discarded. */
    @Volatile private var generation = 0
    private var vad = 0L // engine thread only
    @Volatile private var vadRequested = false

    init {
        System.loadLibrary("flusso")
    }

    /** The phone's processor can run the engine (ARMv8.2 with dot product and FP16). */
    val cpuSupported: Boolean by lazy { runCatching { nativeCpuSupported() }.getOrDefault(false) }

    const val UNSUPPORTED_CPU =
        "This phone's processor is too old for Flusso's speech engine (it needs an ARMv8.2 processor, found in most phones from 2018 on)."

    /**
     * Loads the model in the background if it's downloaded and not loaded yet.
     * After a failed load it tries again only when [retry] is set (a tap on
     * the bubble), not on every screen refresh.
     */
    @Synchronized
    fun ensureLoaded(context: Context, retry: Boolean = false) {
        if (!cpuSupported) {
            lastError = UNSUPPORTED_CPU
            state = State.Failed
            return
        }
        loadVad(context.applicationContext)
        val file = ModelStore.modelFile(context)
        if (!file.exists()) {
            if (state != State.Loading) state = State.NoModel
            return
        }
        if (state == State.Loading || state == State.Ready) return
        if (state == State.Failed && !retry) return
        state = State.Loading
        val threads = threadCount()
        val mine = generation
        executor.execute { load(file, threads, mine) }
    }

    private fun load(file: File, threads: Int, mine: Int) {
        var opened = 0L
        try {
            if (mine != generation) return // unloaded meanwhile
            if (!file.exists()) {
                synchronized(this) { if (mine == generation) state = State.NoModel }
                return
            }
            val start = SystemClock.elapsedRealtime()
            opened = nativeOpen(file.path, threads)
            // The first run sizes buffers; do it now so the first dictation is fast.
            val noise = FloatArray(16_000) { (Math.random().toFloat() - 0.5f) * 0.002f }
            nativeTranscribe(opened, noise)
            // Published under the lock unload() takes: a model unloaded
            // meanwhile is closed, never reported Ready.
            val current = synchronized(this) {
                if (mine == generation) {
                    handle = opened
                    lastError = null
                    state = State.Ready
                    true
                } else {
                    false
                }
            }
            if (!current) {
                nativeClose(opened)
                return
            }
            Log.i(TAG, "Model ready in ${SystemClock.elapsedRealtime() - start} ms ($threads threads)")
        } catch (t: Throwable) {
            if (opened != 0L && handle != opened) nativeClose(opened)
            Log.e(TAG, "Model load failed", t)
            synchronized(this) {
                if (mine == generation) {
                    lastError = t.message
                    state = State.Failed
                }
            }
        }
    }

    /** Silero VAD, bundled in the app (1 MB): copied to a file once, then loaded. */
    private fun loadVad(context: Context) {
        if (vadRequested) return
        vadRequested = true
        executor.execute {
            runCatching {
                val file = File(context.noBackupFilesDir, VAD_ASSET)
                if (!file.exists() || file.length() == 0L) {
                    val tmp = File(file.parentFile, "$VAD_ASSET.tmp")
                    context.assets.open(VAD_ASSET).use { input -> tmp.outputStream().use { input.copyTo(it) } }
                    tmp.renameTo(file)
                }
                vad = nativeVadOpen(file.path)
            }.onFailure { Log.w(TAG, "VAD unavailable", it) }
        }
    }

    /**
     * Transcribes 16 kHz mono PCM and cleans the text up with [options];
     * [done] runs on the main thread with the final text ("" when nobody
     * spoke).
     */
    fun transcribe(samples: FloatArray, options: TextOptions, done: (Result<String>) -> Unit) {
        executor.execute {
            val result = runCatching {
                check(handle != 0L) { lastError ?: "The speech model isn't loaded yet." }
                val start = SystemClock.elapsedRealtime()
                val speech = if (vad != 0L) nativeSpeechOnly(vad, samples) else samples
                if (speech.isEmpty()) return@runCatching ""
                val raw = String(nativeTranscribe(handle, speech), Charsets.UTF_8).trim()
                Log.i(TAG, "Transcribed ${samples.size / 16} ms of audio in ${SystemClock.elapsedRealtime() - start} ms")
                val text = TextPipeline.process(raw, options.removeFillers, options.numbersAsDigits, options.dictionary, options.snippets)
                if (BuildConfig.DEBUG) Log.d(TAG, "Raw: \"$raw\" → \"$text\"")
                text
            }
            main.post { done(result) }
        }
    }

    /** Frees the model (before deleting it). */
    @Synchronized
    fun unload() {
        generation++
        state = State.NoModel
        executor.execute {
            if (handle != 0L) nativeClose(handle)
            handle = 0L
        }
    }

    /**
     * ggml is fastest on the big cores only: count the cores faster than the
     * slowest cluster (the "little" ones), between 2 and 6.
     */
    private fun threadCount(): Int {
        val cpus = Runtime.getRuntime().availableProcessors()
        val freqs = (0 until cpus).mapNotNull {
            runCatching {
                File("/sys/devices/system/cpu/cpu$it/cpufreq/cpuinfo_max_freq").readText().trim().toLong()
            }.getOrNull()
        }
        val big = if (freqs.size == cpus && freqs.distinct().size > 1) {
            val slowest = freqs.min()
            freqs.count { it > slowest }
        } else {
            cpus / 2
        }
        return big.coerceIn(2, 6)
    }

    private const val TAG = "Flusso"
    private const val VAD_ASSET = "silero-vad-v6.2-F32.gguf"

    @JvmStatic private external fun nativeCpuSupported(): Boolean
    @JvmStatic private external fun nativeOpen(path: String, threads: Int): Long
    @JvmStatic private external fun nativeTranscribe(handle: Long, samples: FloatArray): ByteArray
    @JvmStatic private external fun nativeClose(handle: Long)
    @JvmStatic private external fun nativeVadOpen(path: String): Long
    @JvmStatic private external fun nativeVadClose(handle: Long)
    @JvmStatic private external fun nativeSpeechOnly(handle: Long, samples: FloatArray): FloatArray
}

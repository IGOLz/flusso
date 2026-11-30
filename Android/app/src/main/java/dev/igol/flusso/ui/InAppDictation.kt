package dev.igol.flusso.ui

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import dev.igol.flusso.Engine
import dev.igol.flusso.HistoryStore
import dev.igol.flusso.ModelStore
import dev.igol.flusso.Prefs
import dev.igol.flusso.Recorder

/**
 * Dictation inside the app (Home screen): record, transcribe, show the text
 * with Copy and Share. Works without the bubble, e.g. for notes, or where
 * the accessibility service isn't allowed. The activity is in the
 * foreground while recording, so no foreground service is needed.
 */
class InAppDictation(private val context: Context) {
    enum class Mode { Idle, Recording, Transcribing }

    var mode by mutableStateOf(Mode.Idle)
        private set
    var level by mutableFloatStateOf(0f)
        private set
    var startedAt by mutableLongStateOf(0L)
        private set
    var result by mutableStateOf<String?>(null)
    var error by mutableStateOf<String?>(null)

    private val main = Handler(Looper.getMainLooper())
    private var recorder: Recorder? = null
    private var session = 0

    /** Why dictation can't start right now, or null. */
    fun blocker(): String? {
        if (context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            return "Allow the microphone first."
        }
        return when (ModelStore.status(context)) {
            ModelStore.Status.Ready -> when (Engine.state) {
                Engine.State.Failed -> "The speech model couldn't load: ${Engine.lastError}"
                else -> null
            }
            is ModelStore.Status.Downloading -> "The speech model is still downloading."
            ModelStore.Status.Verifying -> "Checking the speech model…"
            else -> "Download the speech model first."
        }
    }

    fun toggle() {
        when (mode) {
            Mode.Idle -> start()
            Mode.Recording -> finish()
            Mode.Transcribing -> {}
        }
    }

    private fun start() {
        error = blocker()
        if (error != null) return
        Engine.ensureLoaded(context, retry = true)
        val r = Recorder(
            onLimit = { main.post { finish() } },
            onFailure = {
                main.post {
                    if (recorder != null) {
                        cancel()
                        error = "The microphone stopped. Another app may be using it."
                    }
                }
            },
        ) { value -> main.post { level = value } }
        if (!r.start()) {
            error = "Couldn't start the microphone. Another app may be using it."
            return
        }
        recorder = r
        result = null
        startedAt = SystemClock.elapsedRealtime()
        mode = Mode.Recording
    }

    fun finish() {
        val r = recorder ?: return
        recorder = null
        val audioMs = r.durationMs
        val samples = r.stop()
        level = 0f
        if (samples.size < Recorder.RATE / 4) {
            mode = Mode.Idle
            return
        }
        mode = Mode.Transcribing
        val mine = session
        Engine.transcribe(samples, Engine.TextOptions.current()) { outcome ->
            if (mine != session) return@transcribe
            mode = Mode.Idle
            outcome.onSuccess { text ->
                if (text.isEmpty()) {
                    error = "No speech heard. Try again a little closer to the microphone."
                } else {
                    Prefs.countDictation(text, audioMs)
                    HistoryStore.add(text, audioMs, null)
                    result = text
                }
            }.onFailure { error = it.message ?: "Transcription failed." }
        }
    }

    fun cancel() {
        session++
        recorder?.cancel()
        recorder = null
        level = 0f
        mode = Mode.Idle
    }

    /** Debug hook: transcribe samples as if they were just recorded. */
    fun transcribeForTest(samples: FloatArray) {
        mode = Mode.Transcribing
        Engine.ensureLoaded(context, retry = true)
        Engine.transcribe(samples, Engine.TextOptions.current()) { outcome ->
            mode = Mode.Idle
            outcome.onSuccess { text ->
                if (text.isNotEmpty()) {
                    HistoryStore.add(text, samples.size * 1000L / Recorder.RATE, null)
                    Prefs.countDictation(text, samples.size * 1000L / Recorder.RATE)
                }
                result = text
            }.onFailure { error = it.message }
        }
    }
}

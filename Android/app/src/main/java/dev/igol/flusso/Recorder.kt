package dev.igol.flusso

import android.annotation.SuppressLint
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.util.Log
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.sqrt

/**
 * Records 16 kHz mono audio (the model's format) and reports the level, 0…1.
 * Stops collecting after [maxSeconds] and calls [onLimit] (on the recording
 * thread) so the caller can finish the dictation.
 */
class Recorder(
    private val maxSeconds: Int = 600,
    private val onLimit: () -> Unit = {},
    /** The microphone stopped delivering audio (read error), on the recording thread. */
    private val onFailure: () -> Unit = {},
    private val onLevel: (Float) -> Unit,
) {
    private var record: AudioRecord? = null
    private var thread: Thread? = null
    @Volatile private var running = false
    private val chunks = ArrayList<ShortArray>()

    @SuppressLint("MissingPermission") // checked by the caller
    fun start(): Boolean {
        val minBuffer = AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
        if (minBuffer <= 0) return false
        val r = try {
            AudioRecord(
                MediaRecorder.AudioSource.VOICE_RECOGNITION, RATE, AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT, max(minBuffer, RATE) // ≥ 0.5 s of slack
            )
        } catch (t: Throwable) {
            Log.e("Flusso", "AudioRecord failed", t)
            return false
        }
        if (r.state != AudioRecord.STATE_INITIALIZED) {
            r.release()
            return false
        }
        r.startRecording()
        if (r.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
            r.release()
            return false
        }
        synchronized(chunks) { chunks.clear() }
        record = r
        running = true
        thread = Thread({
            val buffer = ShortArray(RATE / 20) // 50 ms
            var total = 0L
            val limit = maxSeconds.toLong() * RATE
            while (running) {
                val n = r.read(buffer, 0, buffer.size)
                if (n < 0) {
                    if (running) onFailure()
                    break
                }
                if (n == 0) continue
                val chunk = buffer.copyOf(n)
                synchronized(chunks) { chunks.add(chunk) }
                onLevel(level(chunk))
                total += n
                if (total >= limit) {
                    onLimit()
                    break
                }
            }
        }, "flusso-recorder").apply {
            priority = Thread.MAX_PRIORITY
            start()
        }
        return true
    }

    /** Recorded length so far, in milliseconds. */
    val durationMs: Long get() = synchronized(chunks) { chunks.sumOf { it.size.toLong() } } * 1000 / RATE

    /** Stops and returns the recording as float PCM. */
    fun stop(): FloatArray {
        finish()
        val all = synchronized(chunks) { chunks.toList().also { chunks.clear() } }
        val out = FloatArray(all.sumOf { it.size })
        var i = 0
        for (chunk in all) for (s in chunk) out[i++] = s / 32768f
        return out
    }

    fun cancel() {
        finish()
        synchronized(chunks) { chunks.clear() }
    }

    private fun finish() {
        running = false
        // Stopping the capture unblocks a pending read, so the join is short.
        record?.let { runCatching { it.stop() } }
        thread?.join(300)
        thread = null
        record?.release()
        record = null
    }

    private fun level(chunk: ShortArray): Float {
        var sum = 0.0
        for (s in chunk) sum += (s / 32768.0) * (s / 32768.0)
        val rms = sqrt(sum / chunk.size)
        val db = 20 * log10(rms.coerceAtLeast(1e-6))
        return ((db + 55) / 40).toFloat().coerceIn(0f, 1f) // -55 dB → 0, -15 dB → 1
    }

    companion object {
        const val RATE = 16_000
    }
}

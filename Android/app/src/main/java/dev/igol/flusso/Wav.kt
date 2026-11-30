package dev.igol.flusso

import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** Reads a 16 kHz mono 16-bit WAV (test hooks only). */
object Wav {
    fun read(file: File): FloatArray {
        require(file.length() in 44..(20L shl 20)) { "Not a short WAV file" }
        val bytes = file.readBytes()
        val buf = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
        var pos = 12
        while (pos + 8 <= bytes.size) {
            val id = String(bytes, pos, 4, Charsets.US_ASCII)
            val size = buf.getInt(pos + 4)
            require(size >= 0) { "Bad chunk size" }
            if (id == "data") {
                val count = minOf(size, bytes.size - pos - 8) / 2
                return FloatArray(count) { buf.getShort(pos + 8 + it * 2) / 32768f }
            }
            pos += 8 + size + (size and 1)
        }
        error("No data chunk")
    }
}

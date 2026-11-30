package dev.igol.flusso

import android.app.DownloadManager
import android.content.Context
import android.net.Uri
import android.os.StatFs
import java.io.File
import java.security.MessageDigest

/** Parakeet Ultra (Handy's recommended model, the Mac app's default). */
object ModelStore {
    private const val FILENAME = "parakeet-ultra-Q8_0.gguf"
    private const val URL =
        "https://huggingface.co/handy-computer/parakeet-ultra-gguf/resolve/39eeb55181f0d354fd934f06e92fd8d5037fed8e/$FILENAME"
    private const val SHA256 = "007a59761e9258779f189df396b50d12b83bb5b79e66df4b955c230d2f2a0a59"
    const val SIZE_BYTES = 740_363_168L

    private const val PREFS = "model"
    private const val KEY_DOWNLOAD = "downloadId"

    private fun dir(context: Context): File =
        File(context.getExternalFilesDir(null) ?: context.filesDir, "models").apply { mkdirs() }

    fun modelFile(context: Context) = File(dir(context), FILENAME)
    private fun partFile(context: Context) = File(dir(context), "$FILENAME.part")

    sealed interface Status {
        data object Missing : Status
        data class Downloading(val bytes: Long, val total: Long) : Status
        data object Verifying : Status
        data class Failed(val reason: String) : Status
        data object Ready : Status
    }

    @Volatile private var verifying = false
    @Volatile private var failure: String? = null

    fun status(context: Context): Status {
        if (modelFile(context).exists()) return Status.Ready
        if (verifying) return Status.Verifying
        val id = downloadId(context)
        if (id >= 0) {
            val dm = context.getSystemService(DownloadManager::class.java)
            dm.query(DownloadManager.Query().setFilterById(id))?.use { c ->
                if (c.moveToFirst()) {
                    val st = c.getInt(c.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS))
                    val bytes = c.getLong(c.getColumnIndexOrThrow(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR))
                    val total = c.getLong(c.getColumnIndexOrThrow(DownloadManager.COLUMN_TOTAL_SIZE_BYTES))
                    when (st) {
                        DownloadManager.STATUS_SUCCESSFUL -> {
                            verifyInBackground(context.applicationContext)
                            return Status.Verifying
                        }
                        DownloadManager.STATUS_FAILED -> {
                            val reason = c.getInt(c.getColumnIndexOrThrow(DownloadManager.COLUMN_REASON))
                            clearDownload(context)
                            failure = "Download failed (error $reason)."
                        }
                        else -> return Status.Downloading(bytes, if (total > 0) total else SIZE_BYTES)
                    }
                } else {
                    clearDownload(context) // removed from the system's downloads
                }
            }
        }
        failure?.let { return Status.Failed(it) }
        return Status.Missing
    }

    /** Free space needed: the model plus a little room. */
    private const val SPACE_NEEDED = SIZE_BYTES + 60_000_000L

    fun startDownload(context: Context) {
        failure = null
        if (!Engine.cpuSupported) {
            failure = Engine.UNSUPPORTED_CPU
            return
        }
        partFile(context).delete()
        val free = runCatching { StatFs(dir(context).path).availableBytes }.getOrDefault(Long.MAX_VALUE)
        if (free < SPACE_NEEDED) {
            failure = "Not enough free space: the model needs ${SIZE_BYTES / 1_000_000} MB."
            return
        }
        val request = DownloadManager.Request(Uri.parse(URL))
            .setTitle("Flusso speech model")
            .setDescription("Parakeet Ultra · 740 MB")
            .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE)
            .setDestinationUri(Uri.fromFile(partFile(context)))
            .setAllowedOverMetered(true)
            .setAllowedOverRoaming(false)
        val id = context.getSystemService(DownloadManager::class.java).enqueue(request)
        context.getSharedPreferences(PREFS, 0).edit().putLong(KEY_DOWNLOAD, id).apply()
    }

    fun cancelDownload(context: Context) {
        val id = downloadId(context)
        if (id >= 0) context.getSystemService(DownloadManager::class.java).remove(id)
        clearDownload(context)
        partFile(context).delete()
    }

    /** Removes the downloaded model (it can be downloaded again). */
    fun delete(context: Context) {
        Engine.unload()
        cancelDownload(context)
        modelFile(context).delete()
        failure = null
    }

    private fun downloadId(context: Context) = context.getSharedPreferences(PREFS, 0).getLong(KEY_DOWNLOAD, -1)

    private fun clearDownload(context: Context) =
        context.getSharedPreferences(PREFS, 0).edit().remove(KEY_DOWNLOAD).apply()

    @Synchronized
    private fun verifyInBackground(context: Context) {
        if (verifying) return
        verifying = true
        Thread {
            val part = partFile(context)
            try {
                val ok = part.exists() && part.length() == SIZE_BYTES && sha256(part) == SHA256
                if (ok && part.renameTo(modelFile(context))) {
                    Engine.ensureLoaded(context, retry = true)
                } else {
                    part.delete()
                    failure = "The downloaded file was damaged. Try again."
                }
            } catch (t: Throwable) {
                failure = "Couldn't check the download: ${t.message}"
            } finally {
                clearDownload(context)
                verifying = false
            }
        }.start()
    }

    private fun sha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(1 shl 20)
            while (true) {
                val n = input.read(buffer)
                if (n < 0) break
                digest.update(buffer, 0, n)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }
}

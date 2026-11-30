package dev.igol.flusso

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.AtomicFile
import android.util.Log
import androidx.compose.runtime.mutableStateListOf
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.concurrent.Executors

data class HistoryItem(
    val id: Long,
    val text: String,
    /** Epoch milliseconds. */
    val time: Long,
    /** Length of the recording. */
    val audioMs: Long,
    /** Package of the app dictated into, if any. */
    val app: String? = null,
)

/**
 * Past dictations, newest first, kept only on this phone (a JSON file in
 * the app's private storage, never backed up). Mutate from the main thread.
 */
object HistoryStore {
    const val LIMIT = 1000

    val items = mutableStateListOf<HistoryItem>()
    private lateinit var file: AtomicFile
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    // Main thread only: changes made before the file is read are merged with it.
    private var loaded = false
    private var clearedBeforeLoad = false
    private var saveAfterLoad = false
    /** Older versions stored the app dictated into: rewritten without it. */
    @Volatile private var hadAppNames = false

    fun init(context: Context) {
        if (::file.isInitialized) return
        file = AtomicFile(File(context.noBackupFilesDir, "history.json"))
        io.execute {
            val stored = runCatching { read() }.onFailure { Log.w("Flusso", "History unreadable", it) }.getOrDefault(emptyList())
            main.post {
                if (!clearedBeforeLoad) {
                    // Dictations added before the file was read come first; give
                    // them new ids if they clash with stored ones (clock changes).
                    val storedIds = stored.mapTo(HashSet()) { it.id }
                    var maxId = maxOf(stored.maxOfOrNull { it.id } ?: 0, items.maxOfOrNull { it.id } ?: 0)
                    val pending = items.map { if (it.id in storedIds) it.copy(id = ++maxId) else it }
                    items.clear()
                    items.addAll(pending)
                    items.addAll(stored)
                    while (items.size > LIMIT) items.removeAt(items.lastIndex)
                }
                loaded = true
                if (saveAfterLoad || hadAppNames) save()
            }
        }
    }

    fun add(text: String, audioMs: Long, app: String?) {
        if (!Prefs.keepHistory || text.isBlank()) return
        val now = System.currentTimeMillis()
        val id = maxOf(now, (items.maxOfOrNull { it.id } ?: 0) + 1)
        items.add(0, HistoryItem(id, text, now, audioMs, app))
        while (items.size > LIMIT) items.removeAt(items.lastIndex)
        save()
    }

    fun delete(id: Long) {
        items.removeAll { it.id == id }
        save()
    }

    fun clear() {
        items.clear()
        if (!loaded) clearedBeforeLoad = true
        save()
    }

    val latest: HistoryItem? get() = items.firstOrNull()

    /** Debug builds: replaces the history with sample items (see DemoData). */
    fun replaceForDemo(sample: List<HistoryItem>) {
        items.clear()
        items.addAll(sample)
        save()
    }

    private fun save() {
        if (!loaded) {
            saveAfterLoad = true
            return
        }
        val snapshot = items.toList()
        io.execute {
            var stream: java.io.FileOutputStream? = null
            runCatching {
                val array = JSONArray()
                snapshot.forEach {
                    array.put(JSONObject().apply {
                        put("id", it.id)
                        put("text", it.text)
                        put("time", it.time)
                        put("audioMs", it.audioMs)
                    })
                }
                stream = file.startWrite()
                stream!!.write(array.toString().toByteArray())
                file.finishWrite(stream)
            }.onFailure {
                stream?.let { s -> file.failWrite(s) }
                Log.w("Flusso", "History not saved", it)
            }
        }
    }

    private fun read(): List<HistoryItem> {
        if (!file.baseFile.exists()) return emptyList()
        val array = JSONArray(String(file.readFully(), Charsets.UTF_8))
        return (0 until array.length()).map { i ->
            val o = array.getJSONObject(i)
            if (o.has("app")) hadAppNames = true
            HistoryItem(
                id = o.getLong("id"),
                text = o.getString("text"),
                time = o.getLong("time"),
                audioMs = o.optLong("audioMs"),
                app = null,
            )
        }
    }
}

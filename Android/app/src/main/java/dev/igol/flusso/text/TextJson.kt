package dev.igol.flusso.text

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.util.UUID

/**
 * JSON for the dictionary and the snippets, with the Mac app's keys
 * (`id`, `term`, `spokenAs`; `id`, `trigger`, `text`). Decoding is lenient:
 * invalid items are skipped and malformed JSON gives an empty list.
 */
object TextJson {
    fun encodeDictionary(entries: List<DictionaryEntry>): String = JSONArray().apply {
        for (entry in entries) {
            put(JSONObject().apply {
                put("id", entry.id)
                put("term", entry.term)
                entry.spokenAs?.let { put("spokenAs", it) }
            })
        }
    }.toString()

    fun decodeDictionary(json: String?): List<DictionaryEntry> = decode(json) { item ->
        val term = item.optString("term", "")
        if (term.isEmpty()) return@decode null
        val spokenAs = if (item.isNull("spokenAs")) null else item.optString("spokenAs")
        DictionaryEntry(id = id(item), term = term, spokenAs = spokenAs?.takeIf { it.isNotEmpty() })
    }

    fun encodeSnippets(snippets: List<Snippet>): String = JSONArray().apply {
        for (snippet in snippets) {
            put(JSONObject().apply {
                put("id", snippet.id)
                put("trigger", snippet.trigger)
                put("text", snippet.text)
            })
        }
    }.toString()

    fun decodeSnippets(json: String?): List<Snippet> = decode(json) { item ->
        val trigger = item.optString("trigger", "")
        val text = item.optString("text", "")
        if (trigger.isEmpty() || text.isEmpty()) null else Snippet(id = id(item), trigger = trigger, text = text)
    }

    private fun id(item: JSONObject): String =
        item.optString("id", "").ifEmpty { UUID.randomUUID().toString() }

    private fun <T> decode(json: String?, item: (JSONObject) -> T?): List<T> {
        if (json.isNullOrBlank()) return emptyList()
        return try {
            val array = JSONArray(json)
            (0 until array.length()).mapNotNull { index -> array.optJSONObject(index)?.let(item) }
        } catch (_: JSONException) {
            emptyList()
        }
    }
}

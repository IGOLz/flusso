package dev.igol.flusso.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.ArrowForward
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import dev.igol.flusso.Prefs
import dev.igol.flusso.text.DictionaryEntry
import dev.igol.flusso.text.Snippet

/** A secondary page: title bar with Back, scrollable content, optional button. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SubPage(
    title: String,
    onBack: () -> Unit,
    fab: (@Composable () -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        topBar = {
            TopAppBar(
                title = { Text(title) },
                navigationIcon = { IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Rounded.ArrowBack, "Back") } },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = MaterialTheme.colorScheme.background),
            )
        },
        floatingActionButton = { fab?.invoke() },
    ) { padding ->
        Column(
            Modifier.fillMaxSize().padding(padding).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Column(Modifier.widthIn(max = 640.dp).fillMaxWidth(), content = content)
            Spacer(Modifier.height(96.dp))
        }
    }
}

@Composable
private fun Intro(text: String) = Text(
    text,
    style = MaterialTheme.typography.bodyMedium,
    color = MaterialTheme.colorScheme.onSurfaceVariant,
    modifier = Modifier.padding(start = 4.dp, end = 4.dp, bottom = 14.dp),
)

@Composable
private fun EmptyNote(text: String) = Text(
    text,
    style = MaterialTheme.typography.bodyLarge,
    color = MaterialTheme.colorScheme.onSurfaceVariant,
    textAlign = TextAlign.Center,
    modifier = Modifier.fillMaxWidth().padding(top = 40.dp),
)

// MARK: - Dictionary

@Composable
fun DictionaryScreen(onBack: () -> Unit) {
    var editing by remember { mutableStateOf<DictionaryEntry?>(null) }
    var adding by remember { mutableStateOf(false) }
    if (adding || editing != null) {
        val entry = editing
        TwoFieldDialog(
            title = if (entry == null) "Add a word" else "Edit word",
            firstLabel = "Word, as it must be written",
            firstPlaceholder = "e.g. Craciun, SwiftUI",
            first = entry?.term.orEmpty(),
            secondLabel = "Heard as (optional)",
            secondPlaceholder = "What Flusso writes instead",
            second = entry?.spokenAs.orEmpty(),
            onDismiss = { adding = false; editing = null },
            onSave = { term, spoken ->
                val updated = DictionaryEntry(
                    id = entry?.id ?: java.util.UUID.randomUUID().toString(),
                    term = term,
                    spokenAs = spoken.ifBlank { null },
                )
                Prefs.dictionary = if (entry == null) Prefs.dictionary + updated else Prefs.dictionary.map { if (it.id == entry.id) updated else it }
                adding = false
                editing = null
            },
        )
    }
    SubPage("Dictionary", onBack, fab = { AddButton("Add word") { adding = true } }) {
        Intro("Names, brands and terms Flusso should always spell your way. Words that sound or look similar are corrected after each dictation. If Flusso writes something very different, add it as “Heard as”.")
        if (Prefs.dictionary.isEmpty()) EmptyNote("No words yet.")
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Prefs.dictionary.forEach { entry ->
                ItemCard(
                    title = entry.term,
                    subtitle = entry.spokenAs?.let { "Heard as “$it”" },
                    onClick = { editing = entry },
                    onDelete = { Prefs.dictionary = Prefs.dictionary.filterNot { it.id == entry.id } },
                )
            }
        }
    }
}

// MARK: - Snippets

@Composable
fun SnippetsScreen(onBack: () -> Unit) {
    var editing by remember { mutableStateOf<Snippet?>(null) }
    var adding by remember { mutableStateOf(false) }
    if (adding || editing != null) {
        val snippet = editing
        TwoFieldDialog(
            title = if (snippet == null) "Add a snippet" else "Edit snippet",
            firstLabel = "When you say",
            firstPlaceholder = "e.g. my address",
            first = snippet?.trigger.orEmpty(),
            secondLabel = "Insert",
            secondPlaceholder = "The text to insert",
            second = snippet?.text.orEmpty(),
            secondLines = 4,
            requireSecond = true,
            onDismiss = { adding = false; editing = null },
            onSave = { trigger, text ->
                val updated = Snippet(id = snippet?.id ?: java.util.UUID.randomUUID().toString(), trigger = trigger, text = text)
                Prefs.snippets = if (snippet == null) Prefs.snippets + updated else Prefs.snippets.map { if (it.id == snippet.id) updated else it }
                adding = false
                editing = null
            },
        )
    }
    SubPage("Snippets", onBack, fab = { AddButton("Add snippet") { adding = true } }) {
        Intro("Say a short phrase and Flusso inserts a longer text: an address, a link, a signature. Dictate only the phrase to insert just the snippet, or use it inside a sentence.")
        if (Prefs.snippets.isEmpty()) EmptyNote("No snippets yet.")
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Prefs.snippets.forEach { snippet ->
                ItemCard(
                    title = "“${snippet.trigger}”",
                    subtitle = snippet.text,
                    onClick = { editing = snippet },
                    onDelete = { Prefs.snippets = Prefs.snippets.filterNot { it.id == snippet.id } },
                )
            }
        }
    }
}

@Composable
private fun AddButton(text: String, onClick: () -> Unit) = ExtendedFloatingActionButton(
    onClick = onClick,
    icon = { Icon(Icons.Rounded.Add, null) },
    text = { Text(text) },
    containerColor = MaterialTheme.colorScheme.primary,
    contentColor = MaterialTheme.colorScheme.onPrimary,
)

@Composable
private fun ItemCard(title: String, subtitle: String?, onClick: () -> Unit, onDelete: () -> Unit) {
    Card(onClick = onClick, padding = PaddingValues(start = 16.dp, end = 4.dp, top = 10.dp, bottom = 10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(title, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurface)
                if (subtitle != null) {
                    Text(subtitle, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 3)
                }
            }
            IconButton(onClick = onDelete) { Icon(Icons.Rounded.Delete, "Delete", tint = MaterialTheme.colorScheme.onSurfaceVariant) }
        }
    }
}

@Composable
private fun TwoFieldDialog(
    title: String,
    firstLabel: String,
    firstPlaceholder: String,
    first: String,
    secondLabel: String,
    secondPlaceholder: String,
    second: String,
    secondLines: Int = 1,
    requireSecond: Boolean = false,
    onDismiss: () -> Unit,
    onSave: (String, String) -> Unit,
) {
    var a by remember { mutableStateOf(first) }
    var b by remember { mutableStateOf(second) }
    val valid = a.isNotBlank() && (!requireSecond || b.isNotBlank())
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                OutlinedTextField(a, { a = it }, label = { Text(firstLabel) }, placeholder = { Text(firstPlaceholder) }, singleLine = true)
                OutlinedTextField(
                    b, { b = it },
                    label = { Text(secondLabel) },
                    placeholder = { Text(secondPlaceholder) },
                    singleLine = secondLines == 1,
                    minLines = secondLines,
                )
            }
        },
        confirmButton = { TextButton(onClick = { onSave(a.trim(), b.trim()) }, enabled = valid) { Text("Save") } },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}

// MARK: - How it works

@Composable
fun HowItWorksScreen(onBack: () -> Unit) = SubPage("How Flusso works", onBack) {
    HowItWorksContent(Modifier.fillMaxWidth().padding(top = 8.dp))
    SectionTitle("Gestures and tips")
    Card {
        Tips.ALL.forEach { tip ->
            Row(Modifier.padding(vertical = 5.dp), verticalAlignment = Alignment.Top) {
                Icon(Icons.AutoMirrored.Rounded.ArrowForward, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.padding(top = 2.dp))
                Spacer(Modifier.padding(start = 10.dp))
                Text(tip, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurface)
            }
        }
    }
    SectionTitle("Questions")
    Card {
        Faq.ALL.forEachIndexed { i, (q, a) ->
            if (i > 0) Spacer(Modifier.height(14.dp))
            Text(q, style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.onSurface)
            Text(a, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 4.dp))
        }
    }
}

object Faq {
    val ALL = listOf(
        "Does Flusso send my voice anywhere?" to
            "No. Flusso records only while the bubble is listening and transcribes on your phone. The audio is discarded right after. Flusso has no servers, accounts, ads or analytics.",
        "Which languages does it understand?" to
            "25 European languages, detected automatically: English, Italian, Spanish, French, German, Portuguese, Dutch, Polish, Romanian, Russian, Ukrainian, Greek, Swedish, Danish, Finnish, Czech, Slovak, Slovenian, Croatian, Hungarian, Bulgarian, Estonian, Latvian, Lithuanian and Maltese.",
        "The bubble doesn't appear." to
            "Check that the bubble is on in Settings. It shows up only when a text field is selected and the keyboard is open, and never on password fields. Some phones stop background services: if it disappears, open Flusso once.",
        "The text didn't go into the field." to
            "Some apps don't accept text from other apps. Flusso then shows a card to copy it, and it's always in History.",
        "Why does Flusso need Accessibility?" to
            "Android doesn't let an app show a button above other apps' keyboards or type into their fields any other way. Flusso uses it only for that.",
        "My phone says the Accessibility setting is restricted." to
            "On phones with Advanced Protection on, Android allows Accessibility only for assistive apps. You can still dictate from Flusso's Home screen and copy the text.",
    )
}

// MARK: - Licenses

@Composable
fun LicensesScreen(onBack: () -> Unit) = SubPage("Open-source licenses", onBack) {
    Intro("Flusso is free and open source, built on the work of these projects.")
    Licenses.ALL.forEach { license ->
        Card(Modifier.padding(bottom = 10.dp)) {
            Text(license.name, style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.onSurface)
            Text(license.detail, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 4.dp))
            val context = androidx.compose.ui.platform.LocalContext.current
            val body = license.text ?: license.asset?.let { path ->
                remember(path) { runCatching { context.assets.open(path).bufferedReader().use { it.readText() } }.getOrNull() }
            }
            if (body != null) {
                Text(body, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 10.dp))
            }
        }
    }
}

object Licenses {
    /** [asset]: a full license text bundled in assets/licenses. */
    data class Entry(val name: String, val detail: String, val text: String? = null, val asset: String? = null)

    private fun mit(copyright: String) = """
        MIT License

        $copyright

        Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

        The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

        THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
    """.trimIndent()

    val ALL = listOf(
        Entry(
            "Parakeet Ultra speech model",
            "Flusso downloads the Q8_0 GGUF of Parakeet Ultra, unmodified, from huggingface.co/handy-computer/parakeet-ultra-gguf (revision 39eeb55). " +
                "Converted to GGUF and quantized to Q8_0 by handy-computer. Post-trained by Moondream (huggingface.co/moondream/parakeet-ultra) " +
                "from NVIDIA's Parakeet TDT 0.6B v3 (huggingface.co/nvidia/parakeet-tdt-0.6b-v3). " +
                "Licensed under Creative Commons Attribution 4.0 International (CC BY 4.0): creativecommons.org/licenses/by/4.0/",
        ),
        Entry("transcribe.cpp", "Speech recognition engine (github.com/handy-computer/transcribe.cpp).", mit("Copyright (c) 2026 The transcribe.cpp authors")),
        Entry("ggml", "Machine learning library (github.com/ggml-org/ggml).", mit("Copyright (c) 2023-2026 The ggml authors")),
        Entry("llamafile sgemm", "Matrix multiplication kernels in ggml (github.com/Mozilla-Ocho/llamafile).", mit("Copyright 2024 Mozilla Foundation")),
        Entry("YaRN", "Rotary embedding scaling in ggml (github.com/jquesnelle/yarn).", mit("Copyright (c) 2023 Jeffrey Quesnelle and Bowen Peng")),
        Entry("Silero VAD", "Voice activity detection model and code (github.com/snakers4/silero-vad), bundled in the app.", mit("Copyright (c) 2020-present Silero Team")),
        Entry(
            "miniz", "Compression library (github.com/richgel999/miniz).",
            mit("Copyright 2013-2014 RAD Game Tools and Valve Software\nCopyright 2010-2014 Rich Geldreich and Tenacious Software LLC\nAll Rights Reserved."),
        ),
        Entry("Jetpack Compose and AndroidX", "By Google (developer.android.com/jetpack). Apache License 2.0, full text below."),
        Entry("LLVM libc++", "C++ standard library from the Android NDK (llvm.org). Apache License 2.0 with LLVM Exceptions, below.", asset = "licenses/llvm-exceptions.txt"),
        Entry("Apache License 2.0", "Full text.", asset = "licenses/apache-2.0.txt"),
        Entry("Flusso", "github.com/IGOLz/flusso", mit("Copyright (c) 2026 Alessandro Craciun")),
    )
}

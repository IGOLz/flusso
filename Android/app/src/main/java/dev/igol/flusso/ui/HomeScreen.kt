package dev.igol.flusso.ui

import android.os.SystemClock
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.Lightbulb
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import dev.igol.flusso.Actions
import dev.igol.flusso.Engine
import dev.igol.flusso.HistoryItem
import dev.igol.flusso.HistoryStore
import dev.igol.flusso.ModelStore
import dev.igol.flusso.Prefs
import dev.igol.flusso.SetupState
import kotlinx.coroutines.delay

@Composable
fun HomeScreen(
    setup: SetupState,
    dictation: InAppDictation,
    actions: Actions,
    enableBubble: () -> Unit,
    onShowHistory: () -> Unit,
    modifier: Modifier = Modifier,
) {
    var detail by remember { mutableStateOf<HistoryItem?>(null) }
    detail?.let { item -> HistoryDetailSheet(item, actions, onDismiss = { detail = null }) }

    Column(
        modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .statusBarsPadding()
            .padding(horizontal = 18.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Column(Modifier.widthIn(max = 640.dp)) {
            Header(setup)
            if (!setup.ready) SetupCard(setup, actions, enableBubble)
            DictateCard(dictation, actions)
            StatsCard()
            TipCard()
            Recent(onShowHistory) { detail = it }
            Spacer(Modifier.height(24.dp))
        }
    }
}

@Composable
private fun Header(setup: SetupState) {
    Row(Modifier.fillMaxWidth().padding(top = 18.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        AppIcon(40.dp)
        Spacer(Modifier.width(12.dp))
        Text("Flusso", style = MaterialTheme.typography.headlineMedium, color = MaterialTheme.colorScheme.onBackground, modifier = Modifier.weight(1f))
        when {
            setup.ready && setup.engine == Engine.State.Ready -> StatusPill("Ready", Brand.green)
            setup.ready -> StatusPill("Loading", MaterialTheme.colorScheme.secondary)
            else -> StatusPill("Setup", MaterialTheme.colorScheme.primary)
        }
    }
}

@Composable
private fun SetupCard(setup: SetupState, actions: Actions, enableBubble: () -> Unit) {
    Card(Modifier.padding(top = 12.dp)) {
        Text("Finish setting up", style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.onSurface)
        Spacer(Modifier.height(4.dp))
        if (!setup.mic) SetupItem("Allow the microphone", "Flusso listens only while you dictate.", "Allow", actions::requestMic)
        when (val model = setup.model) {
            ModelStore.Status.Missing, is ModelStore.Status.Failed -> SetupItem(
                "Download the speech model",
                (model as? ModelStore.Status.Failed)?.reason ?: "740 MB, once. Use Wi-Fi if you can.",
                "Download",
                actions::startDownload,
            )
            is ModelStore.Status.Downloading, ModelStore.Status.Verifying -> Column(Modifier.padding(vertical = 8.dp)) {
                Text("Downloading the speech model", style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurface)
                ModelProgress(setup)
            }
            ModelStore.Status.Ready -> {}
        }
        if (!setup.bubble) SetupItem("Turn on the bubble", "To dictate in other apps, above the keyboard.", "Turn on", enableBubble)
        else if (!setup.consent) SetupItem("Allow the bubble", "Read how Flusso uses Accessibility and agree.", "Review", enableBubble)
    }
}

@Composable
private fun SetupItem(title: String, subtitle: String, action: String, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurface)
            Text(subtitle, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        Spacer(Modifier.width(12.dp))
        FilledTonalButton(onClick = onClick) { Text(action) }
    }
}

@Composable
private fun DictateCard(dictation: InAppDictation, actions: Actions) {
    Card(Modifier.padding(top = 12.dp)) {
        Text("Dictate here", style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.onSurface)
        Text(
            "Speak, then copy or share the text. Handy for notes, or where the bubble can't appear.",
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        Column(Modifier.fillMaxWidth().padding(top = 6.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            MicButton(dictation.mode, dictation.level, onClick = dictation::toggle, size = 96.dp)
            when (dictation.mode) {
                InAppDictation.Mode.Idle -> Text("Tap to start", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                InAppDictation.Mode.Recording -> {
                    var now by remember { mutableLongStateOf(SystemClock.elapsedRealtime()) }
                    LaunchedEffect(Unit) {
                        while (true) {
                            now = SystemClock.elapsedRealtime()
                            delay(250)
                        }
                    }
                    val seconds = ((now - dictation.startedAt) / 1000).coerceAtLeast(0)
                    Waveform(dictation.level, Modifier.fillMaxWidth(0.7f).height(34.dp))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            "Listening · %d:%02d".format(seconds / 60, seconds % 60),
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.primary,
                        )
                        TextButton(onClick = dictation::cancel) { Text("Cancel") }
                    }
                }
                InAppDictation.Mode.Transcribing -> Text("Transcribing on your phone…", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            dictation.error?.let {
                Text(
                    it,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.error,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.padding(top = 8.dp),
                )
            }
        }
        AnimatedVisibility(dictation.result != null) {
            val text = dictation.result.orEmpty()
            Column(Modifier.padding(top = 14.dp)) {
                Column(
                    Modifier
                        .fillMaxWidth()
                        .clip(MaterialTheme.shapes.medium)
                        .background(MaterialTheme.colorScheme.surfaceContainer)
                        .padding(14.dp)
                ) {
                    SelectionContainer {
                        Text(text, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurface)
                    }
                }
                Row(Modifier.fillMaxWidth().padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    FilledTonalButton(onClick = { actions.copy(text) }) {
                        Icon(Icons.Rounded.ContentCopy, null, Modifier.size(18.dp))
                        Spacer(Modifier.width(6.dp))
                        Text("Copy")
                    }
                    OutlinedButton(onClick = { actions.share(text) }) {
                        Icon(Icons.Rounded.Share, null, Modifier.size(18.dp))
                        Spacer(Modifier.width(6.dp))
                        Text("Share")
                    }
                    Spacer(Modifier.weight(1f))
                    IconButton(onClick = { dictation.result = null }) { Icon(Icons.Rounded.Close, "Clear") }
                }
            }
        }
    }
}

@Composable
private fun StatsCard() {
    Card(Modifier.padding(top = 12.dp)) {
        Row(Modifier.fillMaxWidth()) {
            val format = java.text.NumberFormat.getIntegerInstance()
            Stat(format.format(Prefs.dictations), "Dictations", Modifier.weight(1f))
            Stat(format.format(Prefs.words), "Words", Modifier.weight(1f))
            Stat(format.format(Prefs.minutesSaved), "Minutes saved", Modifier.weight(1f))
        }
    }
}

@Composable
private fun Stat(value: String, label: String, modifier: Modifier) {
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, style = MaterialTheme.typography.headlineSmall, color = MaterialTheme.colorScheme.onSurface, maxLines = 1)
        Text(label, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun TipCard() {
    val index = rememberSaveable { (Tips.ALL.indices).random() }
    Card(Modifier.padding(top = 12.dp)) {
        Row(verticalAlignment = Alignment.Top) {
            Icon(Icons.Rounded.Lightbulb, null, tint = MaterialTheme.colorScheme.tertiary, modifier = Modifier.size(22.dp))
            Spacer(Modifier.width(12.dp))
            Text(Tips.ALL[index], style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurface)
        }
    }
}

@Composable
private fun Recent(onShowHistory: () -> Unit, onOpen: (HistoryItem) -> Unit) {
    val recent = HistoryStore.items.take(3)
    if (recent.isEmpty()) return
    Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        SectionTitle("Recent", Modifier.weight(1f))
        TextButton(onClick = onShowHistory, modifier = Modifier.padding(top = 12.dp)) { Text("See all") }
    }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        recent.forEach { item -> HistoryRow(item, appLabel = null, onClick = { onOpen(item) }) }
    }
}

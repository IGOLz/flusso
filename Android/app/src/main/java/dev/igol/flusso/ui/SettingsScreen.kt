package dev.igol.flusso.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.HelpOutline
import androidx.compose.material.icons.automirrored.rounded.ShortText
import androidx.compose.material.icons.rounded.Book
import androidx.compose.material.icons.rounded.Code
import androidx.compose.material.icons.rounded.CleaningServices
import androidx.compose.material.icons.rounded.Description
import androidx.compose.material.icons.rounded.History
import androidx.compose.material.icons.rounded.Memory
import androidx.compose.material.icons.rounded.Numbers
import androidx.compose.material.icons.rounded.PrivacyTip
import androidx.compose.material.icons.rounded.RestartAlt
import androidx.compose.material.icons.rounded.SupportAgent
import androidx.compose.material.icons.rounded.TouchApp
import androidx.compose.material.icons.rounded.Vibration
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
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
import androidx.compose.ui.unit.dp
import dev.igol.flusso.Actions
import dev.igol.flusso.BuildConfig
import dev.igol.flusso.Engine
import dev.igol.flusso.HistoryStore
import dev.igol.flusso.ModelStore
import dev.igol.flusso.Prefs
import dev.igol.flusso.SetupState

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(
    setup: SetupState,
    actions: Actions,
    enableBubble: () -> Unit,
    onOpen: (Page) -> Unit,
    modifier: Modifier = Modifier,
) {
    var confirmDelete by remember { mutableStateOf(false) }
    var confirmClear by remember { mutableStateOf(false) }
    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text("Delete the speech model?") },
            text = { Text("Flusso can't transcribe until you download it again (740 MB).") },
            confirmButton = { TextButton(onClick = { actions.deleteModel(); confirmDelete = false }) { Text("Delete", color = MaterialTheme.colorScheme.error) } },
            dismissButton = { TextButton(onClick = { confirmDelete = false }) { Text("Cancel") } },
        )
    }
    if (confirmClear) {
        AlertDialog(
            onDismissRequest = { confirmClear = false },
            title = { Text("Clear history?") },
            text = { Text("All saved dictations will be deleted from this phone.") },
            confirmButton = { TextButton(onClick = { HistoryStore.clear(); confirmClear = false }) { Text("Clear", color = MaterialTheme.colorScheme.error) } },
            dismissButton = { TextButton(onClick = { confirmClear = false }) { Text("Cancel") } },
        )
    }

    Column(modifier.fillMaxSize()) {
        TopAppBar(
            title = { Text("Settings") },
            colors = TopAppBarDefaults.topAppBarColors(containerColor = MaterialTheme.colorScheme.background),
        )
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Column(Modifier.widthIn(max = 640.dp)) {
                SectionTitle("Bubble")
                RowGroup {
                    SettingsRow(
                        "Flusso bubble",
                        when {
                            setup.bubbleReady -> "On. It appears above the keyboard in other apps."
                            setup.bubble -> "Waiting for your consent: tap to review."
                            else -> "Off. Turn it on to dictate in other apps."
                        },
                        Icons.Rounded.TouchApp,
                        onClick = if (setup.bubbleReady) actions::openAccessibilitySettings else enableBubble,
                        trailing = { StatusPill(if (setup.bubbleReady) "On" else "Off", if (setup.bubbleReady) Brand.green else MaterialTheme.colorScheme.outline) },
                    )
                    Divider()
                    SwitchRow("Vibration", "A short buzz when the bubble starts and stops.", Prefs.haptics, Icons.Rounded.Vibration) { Prefs.haptics = it }
                    Divider()
                    SettingsRow("Reset bubble position", "Back above the keyboard, on the right.", Icons.Rounded.RestartAlt, onClick = { Prefs.resetBubblePosition() }, trailing = null)
                }

                SectionTitle("Text")
                RowGroup {
                    SwitchRow("Remove filler words", "Drops “uh”, “uhm”, “ehm” and similar.", Prefs.removeFillers, Icons.Rounded.CleaningServices) { Prefs.removeFillers = it }
                    Divider()
                    SwitchRow("Numbers as digits", "“Twenty five” becomes 25 (English and Italian).", Prefs.numbersAsDigits, Icons.Rounded.Numbers) { Prefs.numbersAsDigits = it }
                    Divider()
                    SettingsRow("Dictionary", countLabel(Prefs.dictionary.size, "word", "Names and terms to always spell right."), Icons.Rounded.Book, onClick = { onOpen(Page.Dictionary) })
                    Divider()
                    SettingsRow("Snippets", countLabel(Prefs.snippets.size, "snippet", "Say a phrase, insert a longer text."), Icons.AutoMirrored.Rounded.ShortText, onClick = { onOpen(Page.Snippets) })
                }

                SectionTitle("History")
                RowGroup {
                    SwitchRow("Keep history", "Saved only on this phone.", Prefs.keepHistory, Icons.Rounded.History) { Prefs.keepHistory = it }
                    Divider()
                    SettingsRow("Clear history", "${HistoryStore.items.size} saved", null, onClick = { confirmClear = true }, trailing = null)
                }

                SectionTitle("Speech model")
                RowGroup {
                    val model = setup.model
                    SettingsRow(
                        "Parakeet Ultra",
                        when (model) {
                            ModelStore.Status.Ready -> when (setup.engine) {
                                Engine.State.Ready -> "Ready · 740 MB · 25 languages"
                                Engine.State.Loading -> "Loading…"
                                Engine.State.Failed -> "Couldn't load: ${setup.engineError}"
                                Engine.State.NoModel -> "Downloaded"
                            }
                            is ModelStore.Status.Downloading -> "Downloading… ${model.bytes / 1_000_000} of ${model.total / 1_000_000} MB"
                            ModelStore.Status.Verifying -> "Checking the download…"
                            is ModelStore.Status.Failed -> model.reason
                            ModelStore.Status.Missing -> "Not downloaded · 740 MB"
                        },
                        Icons.Rounded.Memory,
                        trailing = null,
                    )
                    Divider()
                    when (model) {
                        ModelStore.Status.Ready -> if (setup.engine == Engine.State.Failed) {
                            SettingsRow("Try loading again", null, null, onClick = actions::retryEngine, trailing = null)
                        } else {
                            SettingsRow("Delete model", "Frees 740 MB. You can download it again.", null, onClick = { confirmDelete = true }, trailing = null)
                        }
                        is ModelStore.Status.Downloading -> SettingsRow("Cancel download", null, null, onClick = actions::cancelDownload, trailing = null)
                        ModelStore.Status.Verifying -> {}
                        else -> SettingsRow("Download", "740 MB. Use Wi-Fi if you can.", null, onClick = actions::startDownload, trailing = null)
                    }
                }

                SectionTitle("About")
                RowGroup {
                    SettingsRow("How Flusso works", null, Icons.AutoMirrored.Rounded.HelpOutline, onClick = { onOpen(Page.HowItWorks) })
                    Divider()
                    SettingsRow("Privacy policy", "Nothing you say leaves your phone.", Icons.Rounded.PrivacyTip, onClick = { actions.openUrl(PRIVACY_URL) })
                    Divider()
                    SettingsRow("Help and feedback", null, Icons.Rounded.SupportAgent, onClick = { actions.openUrl(SUPPORT_URL) })
                    Divider()
                    SettingsRow("Source code", "Flusso is open source (MIT).", Icons.Rounded.Code, onClick = { actions.openUrl(SOURCE_URL) })
                    Divider()
                    SettingsRow("Open-source licenses", null, Icons.Rounded.Description, onClick = { onOpen(Page.Licenses) })
                }
                Text(
                    "Flusso ${BuildConfig.VERSION_NAME}",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.align(Alignment.CenterHorizontally).padding(top = 20.dp),
                )
                Spacer(Modifier.height(28.dp))
            }
        }
    }
}

@Composable
private fun Divider() = HorizontalDivider(Modifier.padding(start = 64.dp), color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.6f))

private fun countLabel(count: Int, noun: String, empty: String) = when (count) {
    0 -> empty
    1 -> "1 $noun"
    else -> "$count ${noun}s"
}

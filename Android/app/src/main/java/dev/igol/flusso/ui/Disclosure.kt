package dev.igol.flusso.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AccessibilityNew
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp

/**
 * The prominent disclosure Google Play requires before an app that is not
 * an accessibility tool asks for the Accessibility service: what it reads,
 * why, and that nothing is collected or shared. Shown on its own, followed
 * by an explicit choice.
 */
object DisclosureText {
    const val TITLE = "Flusso uses Accessibility"
    const val INTRO = "To put your words in any app, the Flusso bubble uses Android's Accessibility service. With your permission, Flusso will:"
    val USES = listOf(
        "Detect when a text field is selected and the keyboard is open, to show the bubble above the keyboard.",
        "Read the selected field's text and cursor position, only to insert what you dictate in the right place.",
        "Write your dictated text into that field, only after you tap the bubble.",
    )
    const val PROMISE = "Flusso does not collect, store or share anything it reads through Accessibility, and it sends nothing off your phone. It never reads password fields, and it doesn't control your device or act on its own."
}

@Composable
fun DisclosureContent(modifier: Modifier = Modifier) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(DisclosureText.INTRO, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurface)
        DisclosureText.USES.forEach { use ->
            Row(verticalAlignment = Alignment.Top) {
                Text("•", style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.primary, fontWeight = FontWeight.Bold)
                Spacer(Modifier.width(10.dp))
                Text(use, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurface)
            }
        }
        Text(DisclosureText.PROMISE, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
fun AccessibilityDisclosureDialog(onAgree: () -> Unit, onDecline: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDecline,
        icon = { Icon(Icons.Rounded.AccessibilityNew, null, modifier = Modifier.size(28.dp)) },
        title = { Text(DisclosureText.TITLE) },
        text = { DisclosureContent(Modifier.verticalScroll(rememberScrollState()).padding(top = 2.dp)) },
        confirmButton = { TextButton(onClick = onAgree) { Text("Agree") } },
        dismissButton = { TextButton(onClick = onDecline) { Text("No thanks") } },
    )
}

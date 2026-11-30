package dev.igol.flusso.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.CloudDownload
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.TouchApp
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import dev.igol.flusso.Actions
import dev.igol.flusso.Engine
import dev.igol.flusso.ModelStore
import dev.igol.flusso.Prefs
import dev.igol.flusso.SetupState
import kotlinx.coroutines.delay

private const val PAGES = 6

/** First run: welcome, how it works, microphone, model, bubble (with the disclosure), try it. */
@Composable
fun OnboardingScreen(setup: SetupState, actions: Actions, onFinish: () -> Unit) {
    var page by rememberSaveable { mutableIntStateOf(0) }
    BackHandler(enabled = page > 0) { page-- }
    val next: () -> Unit = { if (page < PAGES - 1) page += 1 else onFinish() }

    Column(
        Modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background)
            .safeDrawingPadding()
    ) {
        ProgressDots(page, Modifier.align(Alignment.CenterHorizontally).padding(top = 14.dp))
        AnimatedContent(
            page,
            transitionSpec = {
                val forward = targetState > initialState
                slideInHorizontally { if (forward) it / 4 else -it / 4 } + fadeIn() togetherWith
                    slideOutHorizontally { if (forward) -it / 4 else it / 4 } + fadeOut()
            },
            modifier = Modifier.weight(1f),
            label = "onboarding",
        ) { current ->
            when (current) {
                0 -> WelcomePage(next)
                1 -> HowItWorksPage(next)
                2 -> MicPage(setup, actions, next)
                3 -> ModelPage(setup, actions, next)
                4 -> BubblePage(setup, actions, next)
                else -> TryPage(setup, onFinish)
            }
        }
    }
}

@Composable
private fun ProgressDots(page: Int, modifier: Modifier = Modifier) {
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        repeat(PAGES) { i ->
            val width by animateDpAsState(if (i == page) 22.dp else 7.dp, tween(250), label = "dot")
            Box(
                Modifier
                    .size(width = width, height = 7.dp)
                    .clip(CircleShape)
                    .background(if (i <= page) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outlineVariant)
            )
        }
    }
}

/** A page: scrollable content, then the buttons at the bottom. */
@Composable
private fun PageLayout(
    primary: String,
    onPrimary: () -> Unit,
    primaryEnabled: Boolean = true,
    secondary: String? = null,
    onSecondary: () -> Unit = {},
    content: @Composable ColumnScope.() -> Unit,
) {
    Column(Modifier.fillMaxSize().imePadding()) {
        // Centred vertically when it fits, scrollable when it doesn't.
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
            val height = maxHeight
            Column(
                Modifier
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .heightIn(min = height)
                    .padding(horizontal = 24.dp, vertical = 12.dp),
                verticalArrangement = Arrangement.Center,
                horizontalAlignment = Alignment.CenterHorizontally,
                content = content,
            )
        }
        Column(
            Modifier.fillMaxWidth().widthIn(max = 520.dp).padding(horizontal = 24.dp, vertical = 12.dp).align(Alignment.CenterHorizontally),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            GradientButton(primary, onPrimary, enabled = primaryEnabled)
            if (secondary != null) {
                TextButton(onClick = onSecondary, modifier = Modifier.padding(top = 4.dp).heightIn(min = 48.dp)) { Text(secondary) }
            } else {
                Spacer(Modifier.height(52.dp))
            }
        }
    }
}

@Composable
private fun PageHeader(icon: ImageVector?, title: String, body: String) {
    if (icon != null) {
        Box(
            Modifier.padding(top = 28.dp).size(72.dp).clip(RoundedCornerShape(22.dp)).background(Brand.gradient),
            contentAlignment = Alignment.Center,
        ) { Icon(icon, null, tint = Color.White, modifier = Modifier.size(36.dp)) }
    }
    Text(
        title,
        style = MaterialTheme.typography.headlineMedium,
        color = MaterialTheme.colorScheme.onBackground,
        textAlign = TextAlign.Center,
        modifier = Modifier.padding(top = 22.dp),
    )
    Text(
        body,
        style = MaterialTheme.typography.bodyLarge,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        textAlign = TextAlign.Center,
        modifier = Modifier.padding(top = 10.dp).widthIn(max = 460.dp),
    )
}

@Composable
private fun Done(text: String) {
    Row(
        Modifier.padding(top = 24.dp).clip(RoundedCornerShape(50)).background(Brand.green.copy(alpha = 0.13f)).padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Icons.Rounded.CheckCircle, null, tint = Brand.green, modifier = Modifier.size(20.dp))
        Spacer(Modifier.width(8.dp))
        Text(text, color = Brand.green, style = MaterialTheme.typography.labelLarge)
    }
}

@Composable
private fun WelcomePage(next: () -> Unit) = PageLayout("Get started", next) {
    AppIcon(112.dp)
    Text(
        "Flusso",
        style = MaterialTheme.typography.displaySmall,
        color = MaterialTheme.colorScheme.onBackground,
        modifier = Modifier.padding(top = 24.dp),
    )
    Text(
        "Voice typing for every app",
        style = MaterialTheme.typography.titleLarge,
        color = MaterialTheme.colorScheme.primary,
        modifier = Modifier.padding(top = 6.dp),
    )
    Text(
        "Speak naturally and Flusso writes it for you, with punctuation, in 25 languages. It works in any app, right above your keyboard.",
        style = MaterialTheme.typography.bodyLarge,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        textAlign = TextAlign.Center,
        modifier = Modifier.padding(top = 18.dp).widthIn(max = 440.dp),
    )
    Row(
        Modifier.padding(top = 28.dp).clip(RoundedCornerShape(18.dp)).background(MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.6f)).padding(14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Icons.Rounded.Lock, null, tint = MaterialTheme.colorScheme.primary)
        Spacer(Modifier.width(12.dp))
        Text(
            "Private by design: everything runs on your phone. Flusso never uploads your voice or your text.",
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onPrimaryContainer,
            modifier = Modifier.widthIn(max = 380.dp),
        )
    }
}

/** The three steps, with the drawn phone cycling through them. */
@Composable
fun HowItWorksContent(modifier: Modifier = Modifier) {
    var step by rememberSaveable { mutableIntStateOf(0) }
    LaunchedEffect(Unit) {
        while (true) {
            delay(if (step == 2) 2600 else 1900)
            step = (step + 1) % 3
        }
    }
    val steps = listOf(
        "Tap any text field. The Flusso bubble appears above your keyboard.",
        "Tap the bubble and speak naturally.",
        "Tap it again: your words appear, with punctuation.",
    )
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
        PhoneIllustration(step)
        Column(Modifier.padding(top = 22.dp).widthIn(max = 460.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            steps.forEachIndexed { i, text ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    StepBadge(i + 1)
                    Spacer(Modifier.width(14.dp))
                    Text(
                        text,
                        style = MaterialTheme.typography.bodyLarge,
                        fontWeight = if (i == step) FontWeight.SemiBold else FontWeight.Normal,
                        color = if (i == step) MaterialTheme.colorScheme.onBackground else MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        }
    }
}

@Composable
private fun HowItWorksPage(next: () -> Unit) = PageLayout("Continue", next) {
    Text(
        "How it works",
        style = MaterialTheme.typography.headlineMedium,
        color = MaterialTheme.colorScheme.onBackground,
        modifier = Modifier.padding(top = 20.dp, bottom = 20.dp),
    )
    HowItWorksContent()
}

@Composable
private fun MicPage(setup: SetupState, actions: Actions, next: () -> Unit) = PageLayout(
    primary = when {
        setup.mic -> "Continue"
        setup.micDeniedForever -> "Open settings"
        else -> "Allow microphone"
    },
    onPrimary = { if (setup.mic) next() else actions.requestMic() },
    secondary = if (setup.mic) null else "Not now",
    onSecondary = next,
) {
    PageHeader(
        Icons.Rounded.Mic,
        "Your microphone",
        "Flusso listens only while you dictate: from your tap on the bubble to the next one. The audio is transcribed on your phone and then discarded.",
    )
    if (setup.mic) Done("Microphone allowed")
    if (setup.micDeniedForever) {
        Text(
            "The microphone was turned off for Flusso. Open settings, tap Permissions, then Microphone.",
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.error,
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = 18.dp),
        )
    }
}

@Composable
private fun ModelPage(setup: SetupState, actions: Actions, next: () -> Unit) {
    if (!Engine.cpuSupported) {
        PageLayout("Continue", next) {
            PageHeader(Icons.Rounded.CloudDownload, "The speech model", Engine.UNSUPPORTED_CPU)
        }
        return
    }
    val status = setup.model
    val (primary, onPrimary) = when (status) {
        ModelStore.Status.Missing, is ModelStore.Status.Failed -> "Download (740 MB)" to actions::startDownload
        else -> "Continue" to next
    }
    PageLayout(
        primary = primary,
        onPrimary = onPrimary,
        secondary = when (status) {
            is ModelStore.Status.Downloading -> "Cancel download"
            ModelStore.Status.Ready, ModelStore.Status.Verifying -> null
            else -> "Later"
        },
        onSecondary = if (status is ModelStore.Status.Downloading) actions::cancelDownload else next,
    ) {
        PageHeader(
            Icons.Rounded.CloudDownload,
            "The speech model",
            "Flusso transcribes with Parakeet Ultra, an open speech model that runs entirely on your phone and understands 25 languages. It's a one-time download of 740 MB: use Wi-Fi if you can.",
        )
        ModelProgress(setup)
    }
}

/** Download progress, check, or error, for the model. */
@Composable
fun ModelProgress(setup: SetupState) {
    when (val status = setup.model) {
        is ModelStore.Status.Downloading -> Column(Modifier.padding(top = 26.dp).fillMaxWidth().widthIn(max = 420.dp)) {
            LinearProgressIndicator(
                progress = { (status.bytes.toFloat() / status.total).coerceIn(0f, 1f) },
                modifier = Modifier.fillMaxWidth().height(8.dp).clip(CircleShape),
            )
            Text(
                "${status.bytes / 1_000_000} of ${status.total / 1_000_000} MB. You can continue: it keeps downloading in the background.",
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(top = 10.dp),
            )
        }
        ModelStore.Status.Verifying -> Column(Modifier.padding(top = 26.dp).fillMaxWidth().widthIn(max = 420.dp)) {
            LinearProgressIndicator(Modifier.fillMaxWidth().height(8.dp).clip(CircleShape))
            Text("Checking the download…", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 10.dp))
        }
        is ModelStore.Status.Failed -> Text(
            status.reason,
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.error,
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = 18.dp),
        )
        ModelStore.Status.Ready -> Done("Speech model ready")
        ModelStore.Status.Missing -> {}
    }
}

@Composable
private fun BubblePage(setup: SetupState, actions: Actions, next: () -> Unit) {
    var declined by rememberSaveable { mutableStateOf(false) }
    when {
        // The disclosure comes first, even if Android already enabled the service.
        !Prefs.accessibilityConsent || declined -> PageLayout(
            primary = "Agree",
            onPrimary = {
                Prefs.accessibilityConsent = true
                declined = false
                if (!setup.bubble) actions.openAccessibilitySettings()
            },
            secondary = "No thanks",
            onSecondary = {
                declined = true
                next()
            },
        ) {
            PageHeader(null, DisclosureText.TITLE, "Read this before turning on the bubble.")
            Card(Modifier.padding(top = 20.dp).widthIn(max = 520.dp)) { DisclosureContent() }
            Text(
                "Without it, you can still dictate inside the Flusso app and copy the text.",
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 14.dp),
            )
        }
        setup.bubble -> PageLayout("Continue", next) {
            PageHeader(Icons.Rounded.TouchApp, "The bubble is on", "Tap a text field in another app: the Flusso bubble appears above the keyboard.")
            Done("Flusso bubble on")
        }
        else -> PageLayout("Open settings", actions::openAccessibilitySettings, secondary = "Skip for now", onSecondary = next) {
            PageHeader(Icons.Rounded.TouchApp, "Turn on the bubble", "Android asks you to turn on Flusso in its Accessibility settings.")
            Card(Modifier.padding(top = 22.dp).widthIn(max = 520.dp)) {
                listOf(
                    "Tap Open settings.",
                    "Find Flusso, under Installed apps or Downloaded apps.",
                    "Turn on Use Flusso and confirm.",
                    "Come back here.",
                ).forEachIndexed { i, text ->
                    Row(Modifier.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                        StepBadge(i + 1)
                        Spacer(Modifier.width(14.dp))
                        Text(text, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurface)
                    }
                }
            }
            TextButton(onClick = actions::openAppInfo, modifier = Modifier.padding(top = 8.dp)) {
                Text("Is the switch greyed out?")
            }
            Text(
                "If Android says the setting is restricted, open App info, tap ⋮ and choose Allow restricted settings, then try again.",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                textAlign = TextAlign.Center,
                modifier = Modifier.widthIn(max = 420.dp),
            )
        }
    }
}

@Composable
private fun TryPage(setup: SetupState, onFinish: () -> Unit) {
    var text by rememberSaveable { mutableStateOf("") }
    PageLayout("Start using Flusso", onFinish) {
        Text(
            "Try it",
            style = MaterialTheme.typography.headlineMedium,
            color = MaterialTheme.colorScheme.onBackground,
            modifier = Modifier.padding(top = 20.dp),
        )
        Text(
            if (setup.bubble && setup.modelReady) "Tap the field, then the bubble above the keyboard. Say something, then tap the bubble again."
            else "Once the model is downloaded and the bubble is on, you can practise here. You can also dictate from the Home screen.",
            style = MaterialTheme.typography.bodyLarge,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = 10.dp).widthIn(max = 460.dp),
        )
        OutlinedTextField(
            value = text,
            onValueChange = { text = it },
            placeholder = { Text("Dictate here…") },
            minLines = 4,
            shape = MaterialTheme.shapes.medium,
            modifier = Modifier.padding(top = 20.dp).fillMaxWidth().widthIn(max = 520.dp),
        )
        Card(Modifier.padding(top = 18.dp).widthIn(max = 520.dp)) {
            Text("Good to know", style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.onSurface)
            Spacer(Modifier.height(6.dp))
            Tips.ALL.forEach { tip ->
                Text("• $tip", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(vertical = 3.dp))
            }
        }
    }
}

object Tips {
    val ALL = listOf(
        "Long-press the bubble while it listens to cancel.",
        "Long-press the bubble when idle to insert your last dictation again.",
        "Drag the bubble to move it. Flusso remembers where you put it.",
        "No text field selected? Flusso offers to copy the text instead.",
        "Add names and brands to the Dictionary so they're always spelled right.",
    )
}

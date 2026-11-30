package dev.igol.flusso.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.History
import androidx.compose.material.icons.rounded.Home
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import dev.igol.flusso.Actions
import dev.igol.flusso.Prefs
import dev.igol.flusso.SetupState

const val PRIVACY_URL = "https://igolz.github.io/flusso/privacy.html"
const val SUPPORT_URL = "https://github.com/IGOLz/flusso/issues"
const val SOURCE_URL = "https://github.com/IGOLz/flusso"

enum class Tab { Home, History, Settings }
enum class Page { Dictionary, Snippets, Licenses, HowItWorks }

@Composable
fun FlussoApp(setup: SetupState, dictation: InAppDictation, disclosureRequest: Int, actions: Actions) {
    var showDisclosure by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(disclosureRequest) { if (disclosureRequest > 0) showDisclosure = true }

    /** Turning the bubble on always goes through the disclosure (Google Play policy). */
    val enableBubble: () -> Unit = { showDisclosure = true }
    if (showDisclosure) {
        AccessibilityDisclosureDialog(
            onAgree = {
                Prefs.accessibilityConsent = true
                showDisclosure = false
                if (!setup.bubble) actions.openAccessibilitySettings()
            },
            onDecline = { showDisclosure = false },
        )
    }

    if (!Prefs.onboardingDone) {
        OnboardingScreen(setup, actions, onFinish = { Prefs.onboardingDone = true })
        return
    }

    var tab by rememberSaveable { mutableStateOf(Tab.Home) }
    var page by rememberSaveable { mutableStateOf<Page?>(null) }
    BackHandler(enabled = page != null) { page = null }
    BackHandler(enabled = page == null && tab != Tab.Home) { tab = Tab.Home }

    AnimatedContent(
        page,
        transitionSpec = {
            if (targetState != null) slideInHorizontally { it / 3 } + fadeIn() togetherWith fadeOut()
            else fadeIn() togetherWith slideOutHorizontally { it / 3 } + fadeOut()
        },
        label = "page",
    ) { current ->
        when (current) {
            Page.Dictionary -> DictionaryScreen(onBack = { page = null })
            Page.Snippets -> SnippetsScreen(onBack = { page = null })
            Page.Licenses -> LicensesScreen(onBack = { page = null })
            Page.HowItWorks -> HowItWorksScreen(onBack = { page = null })
            null -> Scaffold(
                containerColor = MaterialTheme.colorScheme.background,
                // Each tab handles the status bar itself (title bars, Home's header).
                contentWindowInsets = WindowInsets(0),
                bottomBar = {
                    NavigationBar(containerColor = MaterialTheme.colorScheme.surfaceContainer) {
                        NavigationBarItem(tab == Tab.Home, { tab = Tab.Home }, { Icon(Icons.Rounded.Home, null) }, label = { Text("Home") })
                        NavigationBarItem(tab == Tab.History, { tab = Tab.History }, { Icon(Icons.Rounded.History, null) }, label = { Text("History") })
                        NavigationBarItem(tab == Tab.Settings, { tab = Tab.Settings }, { Icon(Icons.Rounded.Settings, null) }, label = { Text("Settings") })
                    }
                },
            ) { padding ->
                val modifier = Modifier.padding(padding)
                when (tab) {
                    Tab.Home -> HomeScreen(setup, dictation, actions, enableBubble, onShowHistory = { tab = Tab.History }, modifier = modifier)
                    Tab.History -> HistoryScreen(actions, modifier)
                    Tab.Settings -> SettingsScreen(setup, actions, enableBubble, onOpen = { page = it }, modifier = modifier)
                }
            }
        }
    }
}

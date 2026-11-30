package dev.igol.flusso

import android.Manifest
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import dev.igol.flusso.ui.FlussoApp
import dev.igol.flusso.ui.FlussoTheme
import dev.igol.flusso.ui.InAppDictation
import java.io.File

/** What the app still needs, refreshed while it is on screen. */
data class SetupState(
    val mic: Boolean = false,
    val micDeniedForever: Boolean = false,
    val model: ModelStore.Status = ModelStore.Status.Missing,
    val engine: Engine.State = Engine.State.NoModel,
    val engineError: String? = null,
    val bubble: Boolean = false,
    /** The user agreed to the Accessibility disclosure in the app. */
    val consent: Boolean = false,
) {
    val modelReady get() = model == ModelStore.Status.Ready
    /** The bubble works only when Android enabled it and the user agreed. */
    val bubbleReady get() = bubble && consent
    val ready get() = mic && modelReady && bubbleReady
}

class MainActivity : ComponentActivity() {
    private val handler = Handler(Looper.getMainLooper())
    private val refresher = object : Runnable {
        override fun run() {
            refresh()
            handler.postDelayed(this, 700)
        }
    }

    private var setup by mutableStateOf(SetupState())
    /** Opened from the bubble before the user agreed to the disclosure. */
    private var disclosureRequest by mutableStateOf(0)
    private var micAsked = false
    lateinit var dictation: InAppDictation
        private set

    private val micPermission = registerForActivityResult(ActivityResultContracts.RequestPermission()) {
        micAsked = true
        refresh()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        dictation = InAppDictation(this)
        refresh()
        setContent {
            FlussoTheme {
                FlussoApp(
                    setup = setup,
                    dictation = dictation,
                    disclosureRequest = disclosureRequest,
                    actions = actions,
                )
            }
        }
        handleIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleIntent(intent)
    }

    override fun onResume() {
        super.onResume()
        handler.post(refresher)
    }

    override fun onPause() {
        handler.removeCallbacks(refresher)
        super.onPause()
    }

    override fun onStop() {
        // Leaving the app ends an in-app recording (keeps what was said).
        if (dictation.mode == InAppDictation.Mode.Recording) dictation.finish()
        super.onStop()
    }

    private fun refresh() {
        val mic = checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED
        val model = ModelStore.status(this)
        if (model == ModelStore.Status.Ready) Engine.ensureLoaded(this)
        setup = SetupState(
            mic = mic,
            micDeniedForever = !mic && micAsked && !shouldShowRequestPermissionRationale(Manifest.permission.RECORD_AUDIO),
            model = model,
            engine = Engine.state,
            engineError = Engine.lastError,
            bubble = isServiceEnabled() || DemoData.active,
            consent = Prefs.accessibilityConsent,
        )
    }

    private fun isServiceEnabled(): Boolean {
        val enabled = Settings.Secure.getString(contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: return false
        val me = ComponentName(this, FlussoAccessibilityService::class.java)
        return enabled.split(':').any { ComponentName.unflattenFromString(it) == me }
    }

    /** Everything the screens can ask the activity to do. */
    private val actions = object : Actions {
        override fun requestMic() {
            if (setup.micDeniedForever) openAppInfo() else micPermission.launch(Manifest.permission.RECORD_AUDIO)
        }

        override fun startDownload() {
            ModelStore.startDownload(this@MainActivity)
            refresh()
        }

        override fun cancelDownload() {
            ModelStore.cancelDownload(this@MainActivity)
            refresh()
        }

        override fun deleteModel() {
            ModelStore.delete(this@MainActivity)
            refresh()
        }

        override fun retryEngine() {
            Engine.ensureLoaded(this@MainActivity, retry = true)
            refresh()
        }

        override fun openAccessibilitySettings() {
            // Straight to Flusso's page when the system allows it, else the list.
            val details = Intent("android.settings.ACCESSIBILITY_DETAILS_SETTINGS")
                .putExtra(Intent.EXTRA_COMPONENT_NAME, ComponentName(this@MainActivity, FlussoAccessibilityService::class.java).flattenToString())
            val opened = runCatching { startActivity(details) }.isSuccess
            if (!opened) runCatching { startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)) }
        }

        override fun openAppInfo() {
            runCatching {
                startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
            }
        }

        override fun openUrl(url: String) {
            runCatching { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }
        }

        override fun share(text: String) {
            val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
            runCatching { startActivity(Intent.createChooser(send, null)) }
        }

        override fun copy(text: String) {
            val clipboard = getSystemService(android.content.ClipboardManager::class.java)
            clipboard.setPrimaryClip(android.content.ClipData.newPlainText("Flusso", text))
            // Android 13+ confirms copies itself.
            if (android.os.Build.VERSION.SDK_INT < 33) {
                android.widget.Toast.makeText(this@MainActivity, "Copied", android.widget.Toast.LENGTH_SHORT).show()
            }
        }

        override fun appLabel(pkg: String): String? = runCatching {
            packageManager.getApplicationLabel(packageManager.getApplicationInfo(pkg, 0)).toString()
        }.getOrNull()
    }

    private fun handleIntent(intent: Intent?) {
        if (intent?.getBooleanExtra(EXTRA_DISCLOSURE, false) == true) disclosureRequest++
        handleDebugIntent(intent)
    }

    /**
     * Debug builds only. `adb shell am start -n dev.igol.flusso/.MainActivity --es wav <file>`
     * transcribes a 16 kHz mono 16-bit WAV as an in-app dictation, for
     * checking the engine without a microphone.
     */
    private fun handleDebugIntent(intent: Intent?) {
        if (!BuildConfig.DEBUG) return
        if (intent?.getBooleanExtra("demo", false) == true) DemoData.load()
        if (intent?.getBooleanExtra("onboarding", false) == true) Prefs.onboardingDone = false
        val path = intent?.getStringExtra("wav") ?: return
        val samples = runCatching { Wav.read(File(path)) }.getOrElse {
            Log.e("Flusso", "Couldn't read $path", it)
            return
        }
        dictation.transcribeForTest(samples)
    }

    companion object {
        const val EXTRA_DISCLOSURE = "showDisclosure"
    }
}

interface Actions {
    fun requestMic()
    fun startDownload()
    fun cancelDownload()
    fun deleteModel()
    fun retryEngine()
    fun openAccessibilitySettings()
    fun openAppInfo()
    fun openUrl(url: String)
    fun share(text: String)
    fun copy(text: String)
    fun appLabel(pkg: String): String?
}

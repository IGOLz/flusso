package dev.igol.flusso

import android.Manifest
import android.accessibilityservice.AccessibilityService
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.PixelFormat
import android.graphics.Rect
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityWindowInfo
import android.widget.Toast
import kotlin.math.abs

/**
 * No keyboard to switch to: when a keyboard is open on a text field, a
 * bubble floats just above it. Tap it to start listening, tap again to
 * transcribe on the phone and insert the text into that field. Long-press
 * while listening to cancel; long-press while idle to insert the last
 * dictation again. Drag it to move it.
 *
 * What the service reads (see the in-app disclosure): which field has the
 * input focus, whether it is a password field, and its text and cursor, only
 * to place the dictated words. Nothing is stored or sent anywhere.
 */
class FlussoAccessibilityService : AccessibilityService() {
    private lateinit var windowManager: WindowManager
    private lateinit var bubble: BubbleView
    private lateinit var params: WindowManager.LayoutParams
    private val handler = Handler(Looper.getMainLooper())
    private var bubbleAdded = false

    private var recorder: Recorder? = null
    /** Bumped on cancel and teardown: late transcriptions of older sessions are dropped. */
    private var session = 0
    private var keyboardTop = -1
    /** The field dictated into: the text goes only there (else the Copy card). */
    private var target: AccessibilityNodeInfo? = null
    /** Only for "insert the last dictation": into whichever field has the focus. */
    private var insertAnywhere = false
    /** Waiting for Android to accept the microphone foreground service. */
    private var micStarting = false

    private var card: View? = null
    private val hideCard = Runnable { dismissCard() }
    private val update = Runnable { updateBubble() }

    override fun onServiceConnected() {
        Prefs.init(this)
        HistoryStore.init(this)
        windowManager = getSystemService(WindowManager::class.java)
        bubble = BubbleView(this)
        params = WindowManager.LayoutParams(
            bubble.totalSize, bubble.totalSize,
            WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            fitInsetsTypes = 0
            layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
        }
        bubble.setOnTouchListener(TouchHandler())
        // Taps and TalkBack activation go through the same actions.
        bubble.setOnClickListener { toggle() }
        bubble.setOnLongClickListener { onLongPress(); true }
        if (BuildConfig.DEBUG) registerTestHook()
        if (!Prefs.accessibilityConsent) {
            // Turned on straight from Android's settings, before the in-app
            // disclosure: stay dormant (read nothing) and show the disclosure once.
            if (!Prefs.disclosurePromptedFromService && openApp(MainActivity.EXTRA_DISCLOSURE)) {
                Prefs.disclosurePromptedFromService = true
            }
            return
        }
        Engine.ensureLoaded(this)
        scheduleUpdate()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent) {
        // Nothing is inspected until the user agrees to the disclosure in the app.
        if (Prefs.accessibilityConsent) scheduleUpdate() else hideBubble()
    }

    private fun hideBubble() {
        if (::bubble.isInitialized && bubbleAdded && bubble.mode == BubbleView.Mode.Idle) {
            runCatching { windowManager.removeView(bubble) }
            bubbleAdded = false
        }
    }

    override fun onInterrupt() {}

    override fun onDestroy() {
        session++
        handler.removeCallbacksAndMessages(null)
        recorder?.cancel()
        recorder = null
        stopMicService()
        dismissCard()
        if (bubbleAdded) runCatching { windowManager.removeView(bubble) }
        bubbleAdded = false
        super.onDestroy()
    }

    // MARK: - Showing the bubble

    private fun scheduleUpdate() {
        handler.removeCallbacks(update)
        handler.postDelayed(update, 60)
        // The keyboard slides in: check again once it has settled.
        handler.postDelayed({ updateBubble() }, 400)
    }

    private fun updateBubble() {
        if (!::bubble.isInitialized) return
        if (!Prefs.accessibilityConsent) return hideBubble()
        val keyboard = runCatching { windows }.getOrNull()
            ?.firstOrNull { it.type == AccessibilityWindowInfo.TYPE_INPUT_METHOD }
        val field = editableFocus()
        val busy = bubble.mode != BubbleView.Mode.Idle
        val wanted = busy || (keyboard != null && field != null && !field.isPassword)
        if (!wanted) {
            if (bubbleAdded) {
                runCatching { windowManager.removeView(bubble) }
                bubbleAdded = false
            }
            return
        }
        if (keyboard != null) {
            val bounds = Rect()
            keyboard.getBoundsInScreen(bounds)
            keyboardTop = bounds.top
        }
        place()
        if (!bubbleAdded) {
            runCatching { windowManager.addView(bubble, params) }
                .onSuccess { bubbleAdded = true }
                .onFailure { Log.e(TAG, "Couldn't show the bubble", it) }
        } else {
            runCatching { windowManager.updateViewLayout(bubble, params) }
        }
    }

    private val keyboardBottom: Int
        get() = if (keyboardTop > 0) keyboardTop else windowManager.currentWindowMetrics.bounds.height() * 2 / 3

    /** Above the keyboard, on the side and at the height the user chose. */
    private fun place() {
        val screen = windowManager.currentWindowMetrics.bounds
        val margin = (6 * resources.displayMetrics.density).toInt()
        val defaultGap = (56 * resources.displayMetrics.density).toInt()
        val gap = Prefs.bubbleGapPx.takeIf { it >= 0 } ?: defaultGap
        params.x = if (Prefs.bubbleLeft) margin else screen.width() - bubble.totalSize - margin
        params.y = (keyboardBottom - gap - bubble.totalSize).coerceIn(0, screen.height() - bubble.totalSize)
    }

    private fun editableFocus(): AccessibilityNodeInfo? {
        val focused = runCatching { findFocus(AccessibilityNodeInfo.FOCUS_INPUT) }.getOrNull()
        if (focused != null && focused.isEditable) return focused
        return null
    }

    // MARK: - Dictation

    private fun toggle() {
        when (bubble.mode) {
            BubbleView.Mode.Idle -> startDictation()
            BubbleView.Mode.Recording -> finishDictation()
            BubbleView.Mode.Transcribing -> {}
        }
    }

    private fun startDictation() {
        if (!Prefs.accessibilityConsent) {
            // Turned on straight from Android's settings: show the disclosure first.
            openApp(MainActivity.EXTRA_DISCLOSURE)
            return
        }
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            toast("Flusso needs the microphone: allow it in the app.")
            openApp()
            return
        }
        when (ModelStore.status(this)) { // also finishes a download completed in the background
            ModelStore.Status.Ready -> {}
            is ModelStore.Status.Downloading -> return toast("The speech model is still downloading.")
            ModelStore.Status.Verifying -> return toast("Checking the speech model, try again in a moment.")
            else -> {
                toast("Download the speech model in Flusso first.")
                openApp()
                return
            }
        }
        dismissCard()
        Engine.ensureLoaded(this, retry = true)
        if (!Engine.cpuSupported) return toast(Engine.UNSUPPORTED_CPU)
        if (micStarting) return
        target = editableFocus()
        insertAnywhere = false
        // Record only once Android has accepted the microphone foreground
        // service: without it, the recording could be cut off or silent.
        val mine = session
        micStarting = true
        MicService.onStarted = { ok ->
            micStarting = false
            when {
                mine != session -> if (ok) stopMicService() // cancelled meanwhile
                ok -> beginRecording()
                else -> micBlocked()
            }
        }
        runCatching { startForegroundService(Intent(this, MicService::class.java)) }.onFailure {
            Log.w(TAG, "Microphone service not started", it)
            MicService.onStarted = null
            micStarting = false
            micBlocked()
        }
    }

    private fun beginRecording() {
        val r = Recorder(
            onLimit = { handler.post { finishDictation() } },
            onFailure = { handler.post { microphoneFailed() } },
        ) { level -> bubble.setLevel(level) }
        if (!r.start()) {
            stopMicService()
            toast("Couldn't start the microphone. Another app may be using it.")
            return
        }
        recorder = r
        bubble.mode = BubbleView.Mode.Recording
        updateBubble()
        haptic(HapticFeedbackConstants.CONFIRM)
    }

    /** The microphone stopped mid-dictation (another app took it, or an audio error). */
    private fun microphoneFailed() {
        if (recorder == null) return
        session++
        recorder?.cancel()
        recorder = null
        stopMicService()
        bubble.mode = BubbleView.Mode.Idle
        updateBubble()
        toast("The microphone stopped. Another app may be using it.")
    }

    private fun micBlocked() {
        toast("Android didn't let Flusso use the microphone here. Try again, or dictate from Flusso's Home screen.")
    }

    private fun finishDictation() {
        val r = recorder ?: return
        recorder = null
        val audioMs = r.durationMs
        val samples = r.stop()
        stopMicService()
        haptic(HapticFeedbackConstants.CLOCK_TICK)
        if (samples.size < Recorder.RATE / 4) { // under 0.25 s: a mis-tap
            bubble.mode = BubbleView.Mode.Idle
            updateBubble()
            return
        }
        if (samples.all { it == 0f }) { // digital silence: the system muted the microphone
            bubble.mode = BubbleView.Mode.Idle
            updateBubble()
            toast("The microphone recorded only silence. Another app may be using it.")
            return
        }
        transcribeAndInsert(samples, audioMs)
    }

    private fun transcribeAndInsert(samples: FloatArray, audioMs: Long) {
        bubble.mode = BubbleView.Mode.Transcribing
        val mine = session
        Engine.transcribe(samples, Engine.TextOptions.current()) { result ->
            if (mine != session) return@transcribe // cancelled, or the service stopped
            bubble.mode = BubbleView.Mode.Idle
            result.onSuccess { text ->
                if (text.isEmpty()) {
                    toast("No speech heard.")
                } else {
                    Prefs.countDictation(text, audioMs)
                    HistoryStore.add(text, audioMs, null)
                    insert(text)
                }
            }.onFailure {
                toast(it.message ?: "Transcription failed.")
            }
            updateBubble()
        }
    }

    private fun cancelDictation() {
        if (bubble.mode == BubbleView.Mode.Idle) return
        session++
        recorder?.cancel()
        recorder = null
        if (!micStarting) stopMicService() // else stopped as soon as it has started
        bubble.mode = BubbleView.Mode.Idle
        haptic(HapticFeedbackConstants.REJECT)
        toast("Cancelled")
        updateBubble()
    }

    /** Long-press while idle: the last dictation again, in the current field. */
    private fun insertLast() {
        target = null
        insertAnywhere = true
        val last = HistoryStore.latest?.text
        if (last == null) {
            toast("Nothing dictated yet.")
            return
        }
        haptic(HapticFeedbackConstants.LONG_PRESS)
        insert(last)
    }

    /** Long-press: cancel while listening, insert the last dictation when idle. */
    private fun onLongPress() {
        when (bubble.mode) {
            BubbleView.Mode.Recording -> cancelDictation()
            BubbleView.Mode.Idle -> insertLast()
            BubbleView.Mode.Transcribing -> {}
        }
    }

    // MARK: - Inserting the text

    /**
     * Native text fields: the text goes in at the cursor through the
     * accessibility API, without touching the clipboard. Anything else
     * (web editors, fields that don't report their text): paste. When
     * neither works, or no field has the focus, a card offers to copy it.
     */
    private fun insert(text: String) {
        // The field focused now: the one dictated into, or the one the user
        // moved to. Never a password field, never one that lost focus.
        val node = editableFocus()
        if (node == null || node.isPassword) {
            showCard("No text field selected", text)
            return
        }
        // Only into the field dictated into: never another chat, app or field.
        if (!insertAnywhere) {
            val expected = target
            if (expected == null || !expected.refresh() || expected != node) {
                showCard("The text field changed, so the text wasn't inserted", text)
                return
            }
        }
        if (setTextAtCursor(node, text)) return
        // Fields that don't take text directly (web pages, custom editors):
        // paste it, if the field says it can paste.
        val canPaste = node.actionList.any { it.id == AccessibilityNodeInfo.ACTION_PASTE }
        if (!canPaste) {
            showCard("This app didn't accept the text", text)
            return
        }
        val clip = ClipData.newPlainText("Flusso", text).apply {
            // No clipboard preview popup for an automatic paste.
            description.extras = android.os.PersistableBundle().apply {
                putBoolean("android.content.extra.IS_SENSITIVE", true) // ClipDescription.EXTRA_IS_SENSITIVE (API 33)
            }
        }
        getSystemService(ClipboardManager::class.java).setPrimaryClip(clip)
        if (!node.performAction(AccessibilityNodeInfo.ACTION_PASTE)) {
            showCard("This app didn't accept the text", text)
        }
    }

    private fun setTextAtCursor(node: AccessibilityNodeInfo, text: String): Boolean {
        if (node.className?.toString()?.endsWith("EditText") != true) return false
        val current = if (node.isShowingHintText) "" else node.text?.toString() ?: ""
        var start = node.textSelectionStart
        var end = node.textSelectionEnd
        if (start < 0 || end < 0) {
            if (current.isNotEmpty()) return false // unknown cursor: let the app paste
            start = 0
            end = 0
        }
        if (start > end) start = end.also { end = start }
        if (end > current.length) return false
        val before = current.substring(0, start)
        val after = current.substring(end)
        val piece = buildString {
            if (before.isNotEmpty() && !before.last().isWhitespace()) append(' ')
            append(text)
            if (after.isNotEmpty() && !after.first().isWhitespace()) append(' ')
        }
        val args = Bundle().apply {
            putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, before + piece + after)
        }
        if (!node.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)) return false
        val cursor = start + piece.length
        node.performAction(AccessibilityNodeInfo.ACTION_SET_SELECTION, Bundle().apply {
            putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_START_INT, cursor)
            putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_END_INT, cursor)
        })
        return true
    }

    // MARK: - Result card

    private fun showCard(title: String, text: String) {
        dismissCard()
        val view = ResultCardView(
            this, title, text,
            onCopy = {
                getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("Flusso", text))
                toast("Copied")
                dismissCard()
            },
            onClose = { dismissCard() },
        )
        val metrics = windowManager.currentWindowMetrics
        val screen = metrics.bounds
        val margin = (12 * resources.displayMetrics.density).toInt()
        // Just above the bubble while it is shown (so above the keyboard),
        // otherwise above the navigation bar.
        val navBar = metrics.windowInsets.getInsets(android.view.WindowInsets.Type.navigationBars()).bottom
        val keyboardOpen = runCatching { windows }.getOrNull()
            ?.any { it.type == AccessibilityWindowInfo.TYPE_INPUT_METHOD } == true
        val lift = if (keyboardOpen && bubbleAdded) screen.height() - params.y else navBar + margin
        val lp = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL
            y = lift
            horizontalMargin = 0f
            windowAnimations = android.R.style.Animation_Toast
        }
        val container = android.widget.FrameLayout(this).apply {
            // Room around the card for its shadow.
            setPadding(margin, margin, margin, margin)
            clipToPadding = false
            addView(view, android.widget.FrameLayout.LayoutParams(
                android.widget.FrameLayout.LayoutParams.WRAP_CONTENT,
                android.widget.FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.CENTER_HORIZONTAL,
            ))
        }
        container.setOnTouchListener { _, e ->
            if (e.actionMasked == MotionEvent.ACTION_OUTSIDE) dismissCard()
            false
        }
        runCatching { windowManager.addView(container, lp) }
            .onSuccess {
                card = container
                haptic(HapticFeedbackConstants.REJECT)
                handler.postDelayed(hideCard, 15_000)
            }
            .onFailure {
                Log.e(TAG, "Couldn't show the card", it)
                toast("Couldn't insert the text. It's in Flusso's history.")
            }
    }

    private fun dismissCard() {
        handler.removeCallbacks(hideCard)
        card?.let { runCatching { windowManager.removeView(it) } }
        card = null
    }

    /**
     * Debug builds only: `adb shell am broadcast -a dev.igol.flusso.TEST_WAV
     * --es wav <file>` dictates a 16 kHz mono WAV into the focused field, as
     * if spoken (emulators have no usable microphone).
     */
    private fun registerTestHook() {
        val receiver = object : android.content.BroadcastReceiver() {
            override fun onReceive(context: android.content.Context, intent: Intent) {
                val path = intent.getStringExtra("wav") ?: return
                val samples = runCatching { Wav.read(java.io.File(path)) }.getOrElse {
                    Log.e(TAG, "Couldn't read $path", it)
                    return
                }
                if (!Prefs.accessibilityConsent) return
                target = editableFocus()
                insertAnywhere = false
                bubble.mode = BubbleView.Mode.Recording
                updateBubble()
                handler.postDelayed({ transcribeAndInsert(samples, samples.size * 1000L / Recorder.RATE) }, 600)
            }
        }
        registerReceiver(receiver, android.content.IntentFilter("dev.igol.flusso.TEST_WAV"), RECEIVER_EXPORTED)
    }

    // MARK: - Helpers

    private fun stopMicService() {
        runCatching { stopService(Intent(this, MicService::class.java)) }
    }

    private fun openApp(extra: String? = null): Boolean = runCatching {
        startActivity(Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            if (extra != null) putExtra(extra, true)
        })
    }.isSuccess

    private fun haptic(type: Int) {
        if (Prefs.haptics) bubble.performHapticFeedback(type)
    }

    private fun toast(message: String) = Toast.makeText(this, message, Toast.LENGTH_SHORT).show()

    /** Tap: start/stop. Long-press: cancel (listening) or insert the last dictation (idle). Drag: move. */
    private inner class TouchHandler : View.OnTouchListener {
        private val slop = ViewConfiguration.get(this@FlussoAccessibilityService).scaledTouchSlop
        private var downX = 0f
        private var downY = 0f
        private var startX = 0
        private var startY = 0
        private var dragging = false
        private var longPressed = false
        private val longPress = Runnable {
            longPressed = true
            bubble.performLongClick()
        }

        override fun onTouch(v: View, e: MotionEvent): Boolean {
            when (e.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    downX = e.rawX; downY = e.rawY
                    startX = params.x; startY = params.y
                    dragging = false; longPressed = false
                    handler.postDelayed(longPress, ViewConfiguration.getLongPressTimeout().toLong())
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = e.rawX - downX
                    val dy = e.rawY - downY
                    if (!dragging && (abs(dx) > slop || abs(dy) > slop)) {
                        dragging = true
                        handler.removeCallbacks(longPress)
                    }
                    if (dragging) {
                        params.x = startX + dx.toInt()
                        params.y = startY + dy.toInt()
                        runCatching { windowManager.updateViewLayout(bubble, params) }
                    }
                }
                MotionEvent.ACTION_UP -> {
                    handler.removeCallbacks(longPress)
                    if (dragging) {
                        saveDrop()
                    } else if (!longPressed) {
                        v.performClick()
                    }
                }
                MotionEvent.ACTION_CANCEL -> handler.removeCallbacks(longPress)
            }
            return true
        }

        /** Snap to the nearer edge; remember the height above the keyboard. */
        private fun saveDrop() {
            val screen = windowManager.currentWindowMetrics.bounds
            Prefs.bubbleLeft = params.x + bubble.totalSize / 2 < screen.width() / 2
            val bottom = keyboardBottom
            Prefs.bubbleGapPx = (bottom - params.y - bubble.totalSize).coerceIn(0, (bottom - bubble.totalSize).coerceAtLeast(0))
            place()
            runCatching { windowManager.updateViewLayout(bubble, params) }
        }
    }

    companion object {
        private const val TAG = "Flusso"
    }
}

# App Review notes (paste into App Store Connect → App Review Information → Notes)

```
Flusso is a free, open-source voice typing app. Speech is transcribed entirely on the device (an open speech model runs on the CPU, also in the background). There is no account, server, analytics or tracking.

FIRST LAUNCH
The onboarding asks for the microphone and offers to download the speech model (740 MB, from Hugging Face, only after the user taps Download; please use Wi-Fi). Everything else works offline.

QUICK TEST (no keyboard needed)
Home screen → tap the large microphone, speak, tap again. The text appears with Copy and Share, and is saved in History (on the device only).

KEYBOARD FLOW
1. Settings → General → Keyboard → Keyboards → Add New Keyboard → Flusso. Then tap Flusso and turn on Allow Full Access.
2. In any app (e.g. Notes), switch to the Flusso Keyboard. It is a full keyboard and types normally, also without Full Access.
3. Tap the microphone on the keyboard. iOS doesn't allow keyboards to use the microphone, so the keyboard opens the Flusso app (its own container app, with a one-time link only the keyboard can create) to start a dictation session. Flusso starts listening and shows "Go back to your app": tap "◀ Notes" at the top left, or swipe back.
4. Speak, then tap the stop button on the keyboard. The Flusso app transcribes on the device and the keyboard inserts the text into the field where you tapped stop.
5. While the session is active, the keyboard microphone dictates directly, without opening the app again. A single dictation is limited to 10 minutes; when the limit stops it, the text waits behind the keyboard's paste button instead of being inserted automatically.

WHY FULL ACCESS
Full Access is used only so the keyboard and the Flusso app can exchange the dictation through their shared App Group container on the device. Nothing is sent over the network. Typing works without Full Access.

WHY BACKGROUND AUDIO
The session keeps the microphone input running in the background so the user can dictate repeatedly from the keyboard without reopening the app each time. This is the purpose described in the microphone permission text. Audio is used only between the user's taps on the keyboard microphone; everything else is discarded immediately and never transcribed or saved. The orange microphone indicator is always visible, if Live Activities are enabled a Live Activity shows the session with an End button, and the session ends automatically after the idle time the user chooses (1, 5, 15 or 60 minutes; 5 by default).
```

## If App Review objects

- **To opening the container app from the keyboard (2.5.1 / 4.4.1):** reply that the keyboard opens only its own container app, never other apps, and only when the user taps the microphone to start a session. If they still reject it, set `KeyboardLaunch.opensContainerApp = false` in `iOS/Shared/SessionChannel.swift`, rebuild and resubmit: the keyboard then shows "Open Flusso to start dictating", and the user starts the session with the **Start Keyboard Session** button on Flusso's Home screen. Replace step 3 above with: "Open Flusso and tap Start Keyboard Session. Return to Notes and tap the microphone on the Flusso Keyboard to start dictating."
- **To the background microphone session (2.5.4):** reply with the paragraph "Why background audio" above. If they still reject it, switch the session timeout to "after each dictation" (no idle microphone) and resubmit; every dictation then reopens the app.

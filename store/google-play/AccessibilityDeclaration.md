# Google Play: AccessibilityService declaration

Form: **Play Console → Policy and programs → App content → Sensitive permissions and APIs → Accessibility API**.

Flusso does **not** set `isAccessibilityTool="true"`: Google's policy says a general voice assistant for a broad audience isn't an accessibility tool, even if it helps people with motor impairments. So the app shows its own prominent disclosure and asks for consent, and this declaration is required.

## Form answers

**1. Why does your app need to use the AccessibilityService API?**
Select: **App functionality**.

Description (paste):
```
Flusso is a voice typing app. Its core feature is a floating "bubble" shown above the keyboard in other apps: the user taps it, speaks, taps it again, and Flusso transcribes the speech on the device and inserts the text into the text field the user selected.

The AccessibilityService is the only Android API that lets an app (1) know that a text field in another app is focused and the keyboard is open, so the bubble can be shown above the keyboard, and (2) insert text into that field (ACTION_SET_TEXT, or ACTION_PASTE as a fallback).

The service checks whether an on-screen keyboard is open and which editable field has the input focus, and whether that field is a password field (the bubble never appears on password fields). It reads that field's text and selection only to insert the dictation at the cursor, using Set Text and Set Selection, or the clipboard and Paste when direct insertion is unavailable. It never performs other actions, always acts after an explicit tap on the bubble, and does not navigate, click, or act on its own.

Before the user is sent to the Accessibility settings, the app shows a dedicated full-screen disclosure explaining this and requires the user to tap "Agree". If the user declines, the disclosure is shown again the next time they try to turn the bubble on. If the service is turned on directly from Android's settings before the user agreed, it stays dormant (it inspects no windows or fields and shows no bubble) and opens the disclosure in the app.

Text is inserted only into the field the user dictated into: if the focus moved to another field or app meanwhile, nothing is inserted and the app offers a Copy button instead.

A narrower API does not cover this use case: an input method (keyboard) would force users to replace the keyboard they already use, while Flusso adds voice input on top of it. Users who don't enable the service can still dictate inside the Flusso app and copy the text.
```

**2. Does your app collect or share any personal or sensitive user data via the AccessibilityService API?**
**No.**
(The text of the focused field is read only in memory, on the device, to compute where to insert the dictation. It is not stored, logged, or transmitted. Dictations are saved in the app's on-device history when History is on, which is the default; that history is the user's own dictated text with its date and length, not data read through the API.)

**3. Video link**
An unlisted YouTube video following the script below.

## In-app disclosure (what the video must show)

Shown on the onboarding step "Flusso uses Accessibility" (and as a dialog from Home/Settings when the user turns the bubble on later). Source: `Android/app/src/main/java/dev/igol/flusso/ui/Disclosure.kt`.

> **Flusso uses Accessibility**
> To put your words in any app, the Flusso bubble uses Android's Accessibility service. With your permission, Flusso will:
> • Detect when a text field is selected and the keyboard is open, to show the bubble above the keyboard.
> • Read the selected field's text and cursor position, only to insert what you dictate in the right place.
> • Write your dictated text into that field, only after you tap the bubble.
> Flusso does not collect, store or share anything it reads through Accessibility, and nothing leaves your phone. It never reads password fields, and it doesn't control your device or act on its own.
> [Agree] [No thanks]

## Video script (about 90 seconds, real phone, screen recording)

Record with Android's built-in screen recorder **without microphone audio** (the recorder would compete with Flusso for the microphone), on a phone with a fresh install from the internal testing track. Add narration or captions afterwards if needed.

1. **App launch (0:00–0:05).** From the home screen, tap the Flusso icon. The Welcome screen appears. Tap *Get started*, *Continue*.
2. **Microphone (0:05–0:12).** Tap *Allow microphone* → *While using the app* → *Continue*.
3. **Model (0:12–0:20).** Tap *Download (740 MB)*. (Cut while it downloads, or have it already downloaded and show "Speech model ready".) Tap *Continue*.
4. **Disclosure, decline path (0:20–0:35).** The "Flusso uses Accessibility" screen. Scroll slowly through the whole text (hold 5 seconds). Tap *No thanks*: the app moves on; go back (system Back), or finish onboarding and tap *Turn on* on the Home screen, to show that the disclosure appears again.
5. **Disclosure, consent path (0:35–0:50).** Tap *Agree*. Android's Accessibility settings open. Tap *Flusso* → turn on *Use Flusso* → *Allow*. Go back: Flusso shows "Flusso bubble on". Tap *Continue*, then *Start using Flusso*.
6. **Core feature (0:50–1:25).** Open Messages (or another app), tap the message field: the bubble appears above the keyboard. Tap the bubble (it shows live bars and Android shows its microphone indicator in the status bar: this also covers the foreground service declaration), say "Running ten minutes late, see you at eight", tap the bubble again: the text appears in the field. Optional caption: *"Flusso reads only the selected text field to insert the dictated text."*
7. **Password field (1:25–1:30).** Open a login screen and tap a password field: no bubble appears.

Upload as **Unlisted** on YouTube and paste the link in both the Accessibility and the Foreground service declarations.

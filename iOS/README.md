# Flusso for iPhone

Native iOS version of Flusso: free, open source (MIT), fully on-device dictation.
"Speak. It types. Privately, on your phone."

- iPhone only, iOS 26.0+, Swift 6, SwiftUI app + UIKit keyboard extension + Live Activity widget.
- Bundle IDs: `dev.igol.flusso` (app), `dev.igol.flusso.keyboard` (keyboard),
  `dev.igol.flusso.widgets` (Live Activity). App Group `group.dev.igol.flusso`.
  Team `884UZN5CH3`, automatic signing.

## Build

```sh
brew install xcodegen cmake ninja
git submodule update --init --recursive
./scripts/build-ios-engine.sh      # -> build/ios-engine/CTranscribe.xcframework (device: arm64 + Metal, simulator: arm64)
cd iOS && xcodegen                 # -> iOS/Flusso.xcodeproj
xcodebuild -project Flusso.xcodeproj -scheme Flusso -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' build
xcodebuild -project Flusso.xcodeproj -scheme Flusso -sdk iphoneos -configuration Release \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

Archive for App Store Connect from Xcode (Product › Archive) or with
`xcodebuild archive -scheme Flusso -destination 'generic/platform=iOS' -allowProvisioningUpdates`.

The app icon is generated from the Android adaptive-icon layers:
`swift iOS/scripts/make-icon.swift` (writes `AppIcon-1024.png` and the in-app `Logo.png`).

## How it works

Keyboards can't use the microphone, so Flusso Keyboard asks the app to listen:

1. With Full Access and no session, the keyboard mic writes a one-time launch token
   (nonce, recording id) to the App Group as `Channel/Launch/<nonce>.json` and opens
   `flusso://dictate?nonce=…`. The app starts recording only if it consumed that file (an
   atomic rename that only one caller can win) and the token is less than 30 s old; any
   other `flusso://dictate` shows a "Start dictating?" screen instead. This launch is the
   only start that may finish in the background: a start made inside the app (Dictate,
   Start Dictating, Start Keyboard Session) is dropped if the user leaves before the
   microphone is up. The app activates its audio session (play and
   record, mixing with other audio, Bluetooth HFP headsets allowed), starts recording,
   and shows "Go back to your app". `KeyboardLaunch.opensContainerApp`
   (`iOS/Shared/SessionChannel.swift`) switches this off: the keyboard then says
   "Open Flusso to start dictating" and Home shows a "Start Keyboard Session" button.
2. While the session is alive (UIBackgroundModes `audio`), the keyboard mic starts and
   stops dictations directly. Everything goes through `Channel/` in the App Group
   container (excluded from backups) plus Darwin notifications: one JSON file per
   keyboard command (`Channel/Commands`), acknowledged by the app in `state.json`. The app
   acts on a command only if it names the current session (and, for Stop and Cancel, the
   current recording) and is less than 4.5 s old, which covers its 3 s poll for a missed
   notification; the keyboard waits 5 s for the answer, then takes the command file back
   and falls back (a Start opens the app). The app refreshes a heartbeat every 3 s and
   the keyboard, which re-reads the state every second while visible, resets with an
   error after 10 s without one.
3. The app transcribes (Silero VAD skip-silence → transcribe.cpp, Parakeet Ultra, automatic
   language detection → the Mac app's text pipeline) and writes the result with its
   recording id and the `documentIdentifier` of the field where the keyboard's Stop was
   tapped (iOS gives a field a new identifier after a trip to the app). Only a keyboard
   showing that field inserts it, after atomically creating `Channel/Claims/<recording id>`,
   so it is inserted once; the transcript stays for "paste last dictation". A dictation that
   ends without that Stop (length limit, interruption, stopped in the app) has no field: the
   keyboard says "Dictation ready: tap the paste button" instead of inserting it.
4. A dictation stops and transcribes by itself at 10 minutes. After the idle timeout
   (1/5/15/60 min, default 5) the engine stops, the session ends, and the microphone
   indicator turns off. A Live Activity shows the session with an End button; its stale
   date follows the timeout, so it reads "session ended" if the app was killed.

Audio outside a dictation is dropped in the tap callback, never stored. History and
statistics are one JSON snapshot in `Application Support/History/`, excluded from backups
like the model and the App Group `Channel/` folder. The keyboard
works as a plain keyboard without Full Access.

The engine runs on the CPU on iOS: the app transcribes in the background, where iOS
doesn't allow GPU work.

Shared with the macOS app (referenced, not copied): `App/Sources/Core/{TextCleanup,
SpokenNumbers,Snippets,CustomDictionary,Languages,Log}.swift`,
`App/Sources/Engine/TranscriptionEngine.swift` and the bundled Silero VAD model.

## Launch arguments

| Argument | Build | Effect |
| --- | --- | --- |
| `-FlussoDemo YES` | all | Finished, ready state with sample history, stats, dictionary and snippets; skips onboarding; writes nothing to disk. For App Store screenshots, no model needed. |
| `-FlussoOnboardingPage <n>` | all | Opens onboarding at page n (0 Welcome, 1 How it works, 2 Microphone, 3 Speech model, 4 Keyboard, 5 Try it, 6 Done). |
| `-FlussoTranscribeWAV <path>` | DEBUG | After the model loads, transcribes a 16 kHz mono 16-bit WAV through the full pipeline and prints `FLUSSO_TRANSCRIPT: …` and `FLUSSO_TRANSCRIPT_STATS: …` to stdout. Relative paths resolve against the app's Documents folder. |
| `-FlussoFakeMicWAV <path>` | DEBUG | Dictations (in-app and from the keyboard) use this WAV instead of the microphone; no input device is opened (the simulator's audio input can hang). For keyboard cold starts (the app launched by the URL) set it as a persistent default in the app's preferences. |
| `-FlussoMaxRecordingSeconds <s>` | DEBUG | Shortens the 10-minute dictation limit, to test the automatic stop. |
| `-FlussoAudioStartDelay <s>` | DEBUG | Slows every microphone start, to test leaving the app while it starts. |
| `-sessionTimeout <minutes>` | all | Overrides the session timeout setting for this launch (UserDefaults argument domain). |

Example (simulator):

```sh
U=<simulator udid>
D=$(xcrun simctl get_app_container $U dev.igol.flusso data)
mkdir -p "$D/Library/Application Support/Models" "$D/Documents"
cp -c parakeet-ultra-Q8_0.gguf "$D/Library/Application Support/Models/"
cp test.wav "$D/Documents/"
xcrun simctl launch --console $U dev.igol.flusso -FlussoTranscribeWAV test.wav
```

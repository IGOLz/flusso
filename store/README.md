# Flusso: store submission kit

Everything needed to publish **Flusso for Android** (Google Play) and **Flusso for iOS** (App Store). The upload itself is done by whoever has the store accounts; this folder has the texts, the graphics, the form answers and the build steps.

## Folder map

| Path | What |
|---|---|
| `legal/LegalReview.md` | Legal and policy review (Italian), with the remaining risks |
| `google-play/listing.md` | Play listing texts, en-US + it-IT, with character counts checked |
| `google-play/AppContent.md` | Every Play Console "App content" form, the foreground service declaration, release plan |
| `google-play/AccessibilityDeclaration.md` | Accessibility API declaration answers + video script (required) |
| `graphics/google-play/feature-graphic-en.png`, `-it.png` | Play feature graphic (1024×500), one per language |
| `graphics/play-icon-512.png` | Play icon (512×512, 32-bit PNG with alpha) |
| `graphics/google-play/phone-en/`, `phone-it/` | 6 phone screenshots each, 1080×1920 |
| `app-store/listing.md` | App Store texts, English + Italian |
| `app-store/AppStoreConnect.md` | App record, privacy label, age rating, export compliance, build steps |
| `app-store/ReviewNotes.md` | Notes for App Review + fallback plan |
| `graphics/app-store/6.9-en/`, `6.9-it/` (required), `6.5-en/`, `6.5-it/` (optional) | iPhone screenshots (1320×2868 and 1284×2778) |
| `graphics/icon-1024.png` | Master icon (1024×1024, no alpha) |
| `graphics/src/` | Generators: `build.py` (HTML pages) + `render.swift` (WebKit → PNG) |

Public pages (GitHub Pages, from `docs/`): privacy policy `https://igolz.github.io/flusso/privacy.html`, site `https://igolz.github.io/flusso/`, support `https://igolz.github.io/flusso/#support` (links to GitHub issues). When the store accounts' support email is known, add it to the Support section of `docs/index.html` and to the contact paragraph of `docs/privacy.html` (both languages), then push.

## Google Play

1. **Build** (on this Mac): `cd Android && ./gradlew :app:bundleRelease` → `app/build/outputs/bundle/release/app-release.aab`. Check: `scripts/check-16kb.sh app/build/outputs/bundle/release/app-release.aab`.
2. **Signing:** the AAB is signed with the **upload key** in `~/.flusso-signing/flusso-upload.jks` (passwords in `~/.flusso-signing/keystore.properties`, never committed; back both up somewhere safe: losing them means asking Google to reset the upload key). Upload certificate SHA-256: `9E:A1:B1:C4:D8:FE:49:0B:BA:F1:E8:12:C9:95:65:55:35:8C:BB:18:E1:20:F2:1F:CE:7A:F1:0B:F6:AE:11:9D`. Enrol in **Play App Signing** (default).
3. **Create the app:** name "Flusso: Private Voice Typing", default language en-US, App, Free.
4. **Store listing:** texts from `google-play/listing.md` (add the it-IT translation), graphics from `graphics/`. Category Productivity.
5. **App content:** follow `google-play/AppContent.md` (privacy policy, ads, rating, audience, data safety, foreground service, trader status) and `google-play/AccessibilityDeclaration.md`. Record the video on a real phone and upload it to YouTube as Unlisted.
6. **Testing:** internal testing first (install from Play on a real phone, run through the video script, check the bubble in a few apps: Messages, WhatsApp, Gmail, Chrome). For a personal account created after 13 Nov 2023, a **closed test with ≥12 testers for 14 days** is required before production.
7. **Production:** when allowed, promote the release; countries: all.

What still needs a **real Android phone** (it can't be tested on the emulator, where the automation tools replace the keyboard and suppress other accessibility services): the bubble appearing above the keyboard, insertion into other apps, the paste fallback in web fields, the microphone foreground service from the bubble on Android 14–17, speed of transcription on mid-range phones.

## App Store

1. **Build:** see `app-store/AppStoreConnect.md` (engine script, XcodeGen, archive). Team `884UZN5CH3`, automatic signing.
2. **Identifiers:** app, keyboard and widget bundle IDs with the App Group `group.dev.igol.flusso`.
3. **App record + forms:** `app-store/AppStoreConnect.md`. Texts: `app-store/listing.md`. Screenshots: `graphics/app-store/`.
4. **TestFlight:** upload, test the keyboard flow on a real iPhone (add keyboard, Full Access, session, dictation, idle timeout, Live Activity End).
5. **Submit** with the notes in `app-store/ReviewNotes.md`, manual release.

## Regenerating the graphics

Every screenshot shows a real screen of the app (no drawn mock-ups); only the caption and the frame are added. The current set was captured on the Android emulator and the iOS simulator with demo data. Recapturing on the release candidate, on real devices, is better (it also allows a screenshot of the bubble over another app, which the emulator can't show): use fictional sample text.

```
# 1. Screens: Android debug build (demo data: launch args --ez demo true; onboarding: --ez onboarding true),
#    iOS debug build with the launch argument -FlussoDemo YES. Save them in build/android-shots and build/ios-shots
#    (file names in store/graphics/src/build.py).
python3 store/graphics/src/build.py                      # HTML pages in build/store-html
swiftc -O store/graphics/src/render.swift -o build/bin/render-html
build/bin/render-html 1080 1920 build/store-html/android/en/01-bubble.html store/graphics/google-play/phone-en/01-bubble.png  # etc.
build/bin/render-html 1024 500 build/store-html/feature-graphic-en.html store/graphics/google-play/feature-graphic-en.png  # and -it
```
Icon: `FLUSSO_ICON_OUT=build/icon-hires FLUSSO_ICON_PX=1536 swift Android/scripts/make-android-icon.swift`, then `swift iOS/scripts/make-icon.swift build/icon-hires/ic_launcher_bg.png build/icon-hires/ic_launcher_fg.png store/graphics/icon-1024.png`.

## Before submitting: checklist

- [ ] TMview search for "FLUSSO" (classes 9 and 42) — see `legal/LegalReview.md` §2
- [ ] The source of the submitted versions (Android/, iOS/, scripts) is pushed to the public repo, and the links in the listings and the privacy policy open without signing in
- [ ] Support email added to the site and the privacy policy
- [ ] Trader status decided (EU DSA), same answer on both stores
- [ ] Privacy policy URL opens without login
- [ ] Android: internal test on a real phone, video recorded, declarations sent
- [ ] iOS: TestFlight test on a real iPhone, archive validated (privacy manifests present)
- [ ] Upload key and keystore passwords backed up

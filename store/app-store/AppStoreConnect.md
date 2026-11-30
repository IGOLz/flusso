# App Store Connect: app information and forms

## New app record
- Platform: **iOS** · Name: **Flusso: Voice Typing** (if taken, `Flusso – Voice Typing` or `Flusso: Dictation Keyboard`)
- Primary language: **English (U.S.)** · Bundle ID: **dev.igol.flusso** · SKU: **flusso-ios**
- User access: Full access

The Apple Developer account needs these identifiers (Certificates, Identifiers & Profiles); automatic signing in Xcode creates them on the first archive if the account allows it:
- `dev.igol.flusso` (app) and `dev.igol.flusso.keyboard` (keyboard extension), both with the **App Groups** capability and the group `group.dev.igol.flusso`
- `dev.igol.flusso.widgets` (Live Activity extension)

## App Information
- Subtitle, description, keywords, promotional text: `listing.md` (EN + IT).
- Category: **Productivity** (primary), **Utilities** (secondary).
- Content rights: **Yes, it contains, shows or accesses third-party content, and I have the necessary rights** (the speech model is downloaded from Hugging Face under CC BY 4.0; attribution in Settings → Licenses).
- Age rating questionnaire: **None/No** for every content item (violence, sexual content, profanity, drugs, gambling, horror, medical information, contests). No parental controls, age assurance, in-app messaging, unrestricted web access, ads or broadly distributed user-generated content: transcripts stay on the device unless the user exports them through the system share sheet. Expected result: **4+**.

## Pricing and Availability
Free · all countries and regions · available on Apple silicon Macs: **No** (the keyboard flow needs an iPhone; uncheck "Make this app available" for Mac and Vision Pro).

## App Privacy
- Privacy Policy URL: `https://igolz.github.io/flusso/privacy.html`
- Data collection: **"No, we do not collect data from this app"** → label **Data Not Collected**.
  Basis: audio and text are processed on the device; history and settings stay in the app container; the keyboard and the app exchange data only through the on-device App Group; no analytics, crash reporting or third-party SDKs. The only network request is the user-initiated model download from Hugging Face: it sends no audio, transcripts or settings; Hugging Face and its CDN receive the IP address and request metadata as the file host, and no Hugging Face code is integrated in the app.
- Tracking: **No**.

## Accessibility Nutrition Labels (optional, recommended)
Declare only what was verified on a device: **Dark Interface** (yes), **Larger Text** (yes if the app passes a check at the largest Dynamic Type size), **VoiceOver** (yes if the main flows — onboarding, Home dictation, History, Settings — work with VoiceOver), **Sufficient Contrast**, **Reduced Motion** as verified.

## Export compliance
`ITSAppUsesNonExemptEncryption = NO` is set in Info.plist: the app uses only Apple's HTTPS. No questions are asked at upload.

## EU Digital Services Act
Business → Trader status: the account holder decides, see `store/legal/LegalReview.md` §4.4. Use the same answer on both stores.

## Version 1.0.0
- What's New: not shown for the first version.
- Screenshots: `store/graphics/app-store/6.9-en/` and `6.9-it/` (1320×2868, required); `6.5-en/` and `6.5-it/` (1284×2778, optional when the 6.9" set is supplied). No iPad set (iPhone-only build).
- App icon: from the build (1024 px asset in the app).
- Sign-in required: **No**.
- App Review contact: the account holder's name, phone and email.
- Notes: paste `ReviewNotes.md`.
- Release: **Manually release this version** (so the owner chooses the day).

## Build
```
./scripts/build-ios-engine.sh          # transcribe.cpp xcframework (device Metal + simulator)
cd iOS && xcodegen generate
xcodebuild -project Flusso.xcodeproj -scheme Flusso -configuration Release \
  -destination 'generic/platform=iOS' -archivePath ../build/Flusso.xcarchive archive
```
Then upload from Xcode Organizer (Distribute App → App Store Connect) or with `xcrun altool`/Transporter. Validate the archive first: it must include `PrivacyInfo.xcprivacy` in the app, the keyboard, the widget extension and `CTranscribe.framework`.

# Google Play Console: App content and policy forms

Answers for every form under **Policy and programs → App content**, plus the permission declarations. The app's merged release manifest requests only `RECORD_AUDIO`, `INTERNET`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MICROPHONE` (plus the AndroidX-internal `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`), and binds an AccessibilityService.

## Privacy policy
`https://igolz.github.io/flusso/privacy.html`

## App access
**All functionality is available without any special access.** (No login. The speech model is a public download; the reviewer only needs Wi-Fi.)

Optional instructions, if Play asks for them anyway:
> 1. Open Flusso and follow the setup: allow the microphone, tap Download (740 MB), then Agree on the Accessibility screen and turn on Flusso in Android's Accessibility settings.
> 2. Open any app with a text field (e.g. Messages), tap the field: the Flusso bubble appears above the keyboard. Tap it, speak, tap it again: the text is inserted.
> 3. Without Accessibility, use the Dictate button on Flusso's Home screen.

## Ads
**No, my app does not contain ads.**

## Content rating (IARC questionnaire)
- Category: **All Other App Types** (utility / productivity).
- Violence, fear, sexuality, nudity, language, controlled substances, crude humor, gambling: **No** to every question.
- Does the app allow users to interact or exchange content with other users? **No**. (Transcripts stay on the device; the user can paste them into other apps or share them through Android's share sheet, but Flusso has no messaging or user-generated content of its own.)
- Does the app share the user's current physical location with other users? **No**.
- Does the app allow users to purchase digital goods? **No**.
- Is the app a web browser or search engine? **No**.
- Expected rating: **Everyone / PEGI 3 / USK 0**.

## Target audience and content
- Target age groups: **13–15, 16–17, 18 and over**. (Not designed for children; not in the Families program.)
- Could the store listing unintentionally appeal to children? **No**.

## News app
**No.**

## Data safety
- Does your app collect or share any of the required user data types? **No.**
  - Why this is accurate, flow by flow (Google: "collection" means transmitting data off the device; user-initiated transfers the user reasonably expects are not "sharing"):
    - Audio: recorded and transcribed on the device, then discarded. Never transmitted.
    - Transcripts: inserted into the field the user chose (or pasted, or shared/copied with the user's own tap). These are user-initiated, expected transfers.
    - Text read through the AccessibilityService: used in memory to place the dictation; never stored or transmitted.
    - History, dictionary, snippets, settings: app-private storage, excluded from backup and device transfer.
    - Model download: a plain HTTPS GET of a public file from Hugging Face. The download sends no audio, transcripts or settings. Hugging Face and its delivery infrastructure (CDN) receive the IP address and request metadata, under Hugging Face's privacy policy; the developer receives nothing, and no Hugging Face code is integrated in the app. Google counts data sent to third parties by the app; an IP address seen by a file host is generally not one of the Data safety data types unless used to derive location or identify users — the account holder confirms this reading before submitting.
- Is all of the user data collected by your app encrypted in transit? (Not asked when no data is collected.)
- Do you provide a way for users to request that their data be deleted? (Not asked.) Users can clear history in the app or uninstall.
- Result shown on the listing: **No data collected · No data shared**.

## Advertising ID
Does your app use advertising ID? **No.** (No `AD_ID` permission; no ads or analytics SDKs.)

## Government apps
**No.**

## Financial features
**My app doesn't provide any financial features.**

## Health apps
**My app does not have any health features.**

## Accessibility API declaration (Sensitive permissions)
See `AccessibilityDeclaration.md` (form answers + video script). **Required before the app can be reviewed.**

## Foreground service permissions
Form: **App content → Foreground service permissions**.
- Foreground service type: **Microphone** (`FOREGROUND_SERVICE_MICROPHONE`).
- Task: *"Recording the user's dictation. When the user taps the Flusso bubble, the app records the microphone until the user taps the bubble again, then transcribes on the device and inserts the text. The foreground service runs only during that recording and shows the 'Flusso is listening' notification."*
- Impact if the task were interrupted or deferred: *"The dictation would be cut off or recorded as silence, because Android limits microphone access for apps without a visible activity. The user would lose what they said."*
- Is it started by the user? **Yes**, by a tap on the bubble.
- Video: the same recording as the Accessibility declaration, from the tap on the bubble to the "Flusso is listening" notification and the inserted text (pull down the notification shade while recording).

## Store settings
- App category: **Productivity**. Tags: Productivity, Tools.
- Contact: website `https://igolz.github.io/flusso/`, the account's support email.
- External marketing: allowed.

## Countries and pricing
Free, all countries. No in-app products.

## Trader status (EU Digital Services Act)
Required from November 2026. The account holder must confirm the status based on whether distributing Flusso relates to their trade, business or profession. Facts to weigh: the app is free, with no ads or purchases, published by a private individual; the GitHub repository has sponsorship links (GitHub Sponsors, PayPal) for the Mac app. If declared a trader, name, address, phone and email are shown publicly to EU users.

## Release plan
- **Personal developer accounts created after 13 Nov 2023** must run a **closed test with at least 12 testers opted in for 14 consecutive days** before applying for production access. Create a closed testing track, upload `app-release.aab`, invite 12+ testers (Google Group or email list), keep them opted in for 14 days, then apply under Dashboard → Apply for production. Organization accounts are exempt.
- Play App Signing: **on** (default). Upload the AAB signed with the upload key in `~/.flusso-signing/` (see `store/README.md`).
- Native debug symbols: included in the AAB (`SYMBOL_TABLE`), so no extra upload is needed.

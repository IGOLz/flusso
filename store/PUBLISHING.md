# Flusso: stato della pubblicazione (30 novembre 2026)

## App Store (Flusso: Voice Typing, Apple ID 6841122686)

Fatto via API/fastlane:
- Build **1.0.0 (1)** caricata, elaborata (VALID) e collegata alla versione **1.0.0**, rilascio **manuale**.
- Metadati EN + IT (nome, sottotitolo, descrizione, parole chiave, testo promozionale, URL di supporto, marketing e privacy), copyright, categorie Productivity / Utilities.
- 24 screenshot (6.9" e 6.5", EN + IT).
- Classificazione per età (tutte le voci "nessuna"), dichiarazione dei contenuti di terze parti (modello CC BY 4.0), prezzo **gratuito**, disponibile in **175 paesi**.

Da fare sul web (App Store Connect, account goshinyapp@gmail.com), poi l'invio lo fa l'agente con `fastlane submit` (o tu con "Add for Review"):
1. **App Privacy** → Get Started → "No, we do not collect data from this app" → Save → **Publish**.
2. **App Review Information** (nella pagina della versione 1.0.0): numero di telefono di contatto. Nome, email e note sono già pronti in `iOS/fastlane/metadata/review_information/` e vengono caricati insieme al telefono (file `phone_number.txt`, non va su git).
3. **Business → stato di trader (DSA)**, se non è già dichiarato per l'account: vedi `store/legal/LegalReview.md` §4.4.
4. Facoltativo: Pricing and Availability → togli "Apple silicon Mac" e "Apple Vision Pro" (la tastiera serve su iPhone).

## Google Play (Flusso: Private Voice Typing, app ID 4972494696586002387)

Fatto via API/fastlane:
- Build **1.0.0 (1)** su Internal testing (caricata dall'utente) e **release di produzione 1.0.0 (1) in bozza** con le note di rilascio EN + IT.
- Scheda EN + IT: titolo, descrizione breve e completa, icona, feature graphic, 6 screenshot per lingua.
- Contatti: email goshinyapp@gmail.com, sito https://igolz.github.io/flusso/.

Da fare sul web (Play Console, GoShinyApp), risposte pronte in `store/google-play/AppContent.md` e `AccessibilityDeclaration.md`:
1. **Policy → App content**: privacy policy, annunci (No), accesso all'app, classificazione dei contenuti, pubblico di destinazione, app di notizie, Data safety, app governative, funzioni finanziarie, salute.
2. **Dichiarazione del servizio in primo piano (microfono)** e **dichiarazione dell'API Accessibilità**, con il video: installa la build dalla traccia Internal (Testing → Internal testing → Testers: aggiungi la tua email e apri il link di partecipazione), registra seguendo il copione, caricalo su YouTube come non in elenco.
3. **Store settings**: categoria Productivity, tag Productivity e Tools.
4. **Production → Countries / regions**: aggiungi tutti i paesi.
5. **Stato di trader (DSA)**.
6. **Publishing overview → Send for review**: la release di produzione 1.0.0 (1) è già pronta in bozza.

## Rifare una build in futuro
- iOS: `. ~/.store-publishing/env.sh && scripts/ios-upload.sh` (alza prima `CURRENT_PROJECT_VERSION` in `iOS/project.yml`), poi `cd iOS && fastlane metadata` / `fastlane submit`.
- Android: alza `versionCode` in `Android/app/build.gradle.kts` (il prossimo è 2), poi `cd Android && fastlane release track:internal` e `fastlane production`.
- Firma iOS: portachiavi dedicato `flusso-build` creato da `scripts/ios-signing-setup.sh` (password casuale nel portachiavi di login, voce "Flusso – build keychain password"; non è la password del Mac).

# Flusso mobile: verifica legale e di conformità agli store

Data: 30 novembre 2026. Ambito: Flusso per Android (Google Play) e iOS (App Store).
Questa è una verifica tecnica di conformità, non una consulenza legale. È stata rivista da Codex (GPT 6.2 Sol, high); i rilievi validi sono stati applicati al codice e a questo documento.

## Esito

**Non sono emersi ostacoli legali.** Trascrivere la voce dell'utente sul suo dispositivo, con software e modelli open source usati secondo le loro licenze, non pone problemi noti. La pubblicazione resta soggetta alle verifiche di conformità qui sotto e alla revisione dei due store, **a queste condizioni** (tutte già soddisfatte nel codice, tranne quelle marcate *da fare*):

1. Attribuzioni complete delle licenze open source e del modello (CC BY 4.0) dentro le app.
2. Android: informativa sull'Accessibilità separata, con consenso esplicito; servizio inattivo finché l'utente non ha accettato; dichiarazione in Play Console con video (*da fare*, al caricamento).
3. Nessun link di pagamento o donazione nelle app mobili.
4. Nessun riferimento a Wispr Flow o ad altri marchi nei metadati.
5. Privacy policy pubblica e accurata, raggiungibile senza login (*da fare*: pubblicare GitHub Pages, vedi `store/README.md`).
6. Rischi residui da conoscere prima dell'invio, descritti sotto: il nome "Flusso" (§2), la revisione Apple della tastiera (§5.1) e della sessione microfono (§5.2), il comportamento del microfono in background su Android 14+ da verificare su telefoni veri (§4.2).

## 1. Licenze dei componenti

| Componente | Dove | Licenza | Obblighi |
|---|---|---|---|
| transcribe.cpp | Android, iOS | MIT | Copyright e testo della licenza |
| ggml (in transcribe.cpp) | Android, iOS | MIT | Come sopra |
| llamafile sgemm (Mozilla, dentro ggml, sempre attivo) | Android, iOS | MIT | Come sopra |
| YaRN (codice RoPE dentro ggml) | Android, iOS | MIT | Come sopra |
| miniz (in transcribe.cpp) | Android, iOS | MIT | Come sopra, con la nota originale |
| Silero VAD (codice in transcribe.cpp + modello GGUF incluso nelle app) | Android, iOS | MIT | Come sopra |
| Jetpack Compose / AndroidX | Android | Apache 2.0 | Testo della licenza e NOTICE pertinenti |
| LLVM libc++ (`libc++_shared.so` del NDK) | Android | Apache 2.0 con LLVM Exceptions | Testo della licenza |
| Modello Parakeet Ultra GGUF Q8_0 (`handy-computer/parakeet-ultra-gguf`, revisione `39eeb55`; da `moondream/parakeet-ultra`, a sua volta da `nvidia/parakeet-tdt-0.6b-v3`) | scaricato a runtime | CC BY 4.0 | Attribuzione: autori, link alla licenza, indicazione delle modifiche (post-training di Moondream, conversione GGUF e quantizzazione Q8_0 di handy-computer) |
| Codice Flusso | tutto | MIT | Nessuno per l'autore |

Tutte le licenze permettono l'uso commerciale e la ridistribuzione. Il modello non è incluso nel pacchetto: l'app lo scarica da Hugging Face, fissato a una revisione precisa e verificato con SHA-256; CC BY 4.0 permette di ridistribuirlo e usarlo con l'attribuzione. llama.cpp e Gemma esistono solo nell'app Mac.

**Implementato:** Android → Settings → Open-source licenses, con i testi MIT, il testo Apache 2.0, le LLVM Exceptions e l'attribuzione completa del modello (tre schede + licenza). iOS → schermata Licenses equivalente.

## 2. Nome, marchi e riferimenti a terzi

- **Esiste già un'app chiamata "Flusso"** sull'App Store italiano, categoria Produttività: un'app di focus e pianificazione (Pomodoro, obiettivi), venditore "Chakib Belghait", © 2026 Flusso Group (https://apps.apple.com/it/app/flusso/id6759956350). Non riguarda la dettatura. Su App Store il nome deve essere unico: per questo le schede usano **"Flusso: Voice Typing"** e **"Flusso: Private Voice Typing"** (Play).
- Una ricerca web non ha trovato marchi "FLUSSO" registrati per software (classi 9/42) in UE o USA; l'unico deposito trovato (USPTO 86225630, gioielli/abbigliamento) è abbandonato. Una ricerca web non sostituisce una ricerca di anteriorità. **Consigliato prima del lancio:** cercare "FLUSSO" su TMview (https://www.tmdn.org/tmview/) nelle classi 9 e 42, compresi i registri nazionali italiani. Se esistesse un marchio anteriore in quelle classi, valutare un nome diverso prima di investire sulla promozione.
- Wispr Flow non è nominato nelle schede né nell'app. Il README su GitHub può restare com'è ("inspired by… not affiliated"): è un uso descrittivo, fuori dagli store.
- "Parakeet" compare solo come attribuzione del modello, non nel titolo né come promessa di marketing.
- Icona e grafica sono originali (generate dagli script del repo).

## 3. Privacy e GDPR

Cosa succede ai dati, flusso per flusso:

| Flusso | Dove resta | Note |
|---|---|---|
| Audio del microfono | Memoria, solo durante la dettatura | Trascritto sul dispositivo e scartato. iOS: durante una sessione attiva l'audio fuori dalla dettatura viene scartato subito |
| Testo trascritto | Campo di testo scelto dall'utente | Inserimento avviato dall'utente |
| Cronologia | Spazio privato dell'app, esclusa dai backup | Attiva per impostazione predefinita, disattivabile e cancellabile; contiene solo il testo dettato, data e durata (nessun nome di app) |
| Testo del campo letto dall'Accessibilità (Android) | Memoria, per un istante | Serve solo a calcolare dove inserire; non viene salvato né trasmesso |
| Appunti (Android, solo per i campi che non accettano testo diretto) | Appunti di sistema | Marcati "sensibili" per nascondere l'anteprima; la privacy policy lo spiega |
| Risultato per la tastiera (iOS) | Container App Group sul dispositivo | Serve alla tastiera per inserire il testo |
| Download del modello | Richiesta HTTPS a Hugging Face (CDN) | Hugging Face riceve IP e dati tecnici della richiesta, secondo la sua privacy policy; lo sviluppatore non riceve nulla |

- Nessun server, account, analitica, crash reporter o SDK di terze parti.
- **GDPR:** lo sviluppatore non riceve né conserva dati personali degli utenti, quindi non c'è un trattamento da parte sua da dichiarare. Il trattamento sul dispositivo avviene sotto il controllo dell'utente. Se un utente scrive allo sviluppatore (email o issue GitHub), quei dati sono trattati solo per rispondere: la privacy policy lo dice e indica come contattare lo sviluppatore anche in privato (l'email mostrata nella scheda dello store).
- **European Accessibility Act:** un'app di dettatura gratuita e autonoma non rientra nelle categorie di prodotti e servizi dell'EAA (Art. 2). Va rivalutato solo se Flusso diventasse parte di un servizio coperto (es. e-commerce, banca).

**Implementato:** `docs/privacy.html` (inglese + italiano) descrive tutti i flussi della tabella, inclusi cronologia, appunti, container App Group e download.

## 4. Google Play

### 4.1 Accessibility API

Google non considera "accessibility tool" un assistente vocale generico rivolto a tutti, anche se aiuta chi ha disabilità motorie. Quindi:

- `isAccessibilityTool="false"` (dichiarato esplicitamente nel manifest del servizio).
- **Informativa in-app separata** (schermata "Flusso uses Accessibility" nell'onboarding, e dialogo quando la bolla viene attivata in seguito): cosa legge il servizio, perché, cosa non fa. Non è solo nella privacy policy né mescolata ad altre informative.
- **Consenso esplicito** con il pulsante "Agree". Se l'utente rifiuta, l'informativa ricompare al tentativo successivo.
- **Il servizio resta inattivo finché l'utente non ha accettato:** se viene attivato direttamente dalle impostazioni di Android, non legge finestre né campi, non mostra la bolla, e apre una volta l'app sull'informativa.
- **Il testo va solo nel campo in cui si è dettato:** se nel frattempo il campo è cambiato (altra chat, altra app), Flusso non inserisce e mostra la card "Copy".
- Perché non una tastiera (IME): l'IME sostituirebbe la tastiera dell'utente, mentre Flusso aggiunge la voce sopra la tastiera che già usa. Senza Accessibilità resta disponibile la dettatura dentro l'app. La giustificazione è nella dichiarazione (`store/google-play/AccessibilityDeclaration.md`).
- Il servizio non agisce mai da solo: inserisce testo solo dopo un tocco dell'utente sulla bolla.
- Con la Advanced Protection Mode, Android nega il permesso alle app che non sono accessibility tool: su quei telefoni resta la dettatura nell'app (spiegato nelle FAQ).

### 4.2 Permessi

- `RECORD_AUDIO`: permesso runtime, chiesto nell'onboarding dopo una spiegazione.
- `FOREGROUND_SERVICE_MICROPHONE`: da dichiarare in Play Console (testo e video in `AppContent.md`). Il servizio si avvia con `startForegroundService` solo al tocco sulla bolla; **la registrazione parte solo dopo che Android ha accettato il servizio in primo piano**, altrimenti l'utente vede un messaggio e può dettare dall'app. Android concede l'avvio perché il servizio di accessibilità è collegato dal sistema; **va comunque verificato su telefoni reali Android 14–17** durante il test chiuso (l'emulatore non permette di provare la bolla, vedi `store/README.md`). Un audio interamente silenzioso (microfono bloccato) viene riconosciuto e segnalato.
- `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`: **rimosso** (permesso limitato da Google Play e non necessario).
- `INTERNET`: solo per il download del modello.
- `POST_NOTIFICATIONS`: **non richiesto**. La notifica di download è del DownloadManager di sistema; quella del servizio microfono compare comunque nel Task Manager dei servizi in primo piano.
- Nessun `<queries>` e nessun ID pubblicitario.

### 4.3 Requisiti tecnici

- Target API 36 (requisito attuale), compileSdk 37.
- **Pagine di memoria da 16 KB**: le tre librerie native hanno segmenti allineati a 16 KB e l'AAB dichiara l'allineamento; `Android/scripts/check-16kb.sh` lo verifica. Da confermare sull'APK generato da Play su un dispositivo a 16 KB durante il test chiuso.
- **CPU:** il motore è compilato per ARMv8.2 con dot product e FP16 (quasi tutti i telefoni dal 2018 in poi). I processori più vecchi (solo Cortex-A53/A73) andrebbero in crash: l'app lo controlla all'avvio e mostra un messaggio invece di scaricare il modello. Le schede lo indicano nei requisiti.
- AAB firmato con la chiave di upload; firma finale con Play App Signing.

### 4.4 Account e moduli della Console

- **Account personale creato dopo il 13/11/2023:** serve un test chiuso con almeno 12 tester per 14 giorni consecutivi prima di chiedere l'accesso alla produzione (gli account organizzazione con D-U-N-S ne sono esenti).
- **Data safety:** "Nessun dato raccolto, nessun dato condiviso". Motivazione per ogni flusso in `AppContent.md`: l'elaborazione sul dispositivo non è "raccolta"; inserimento, incolla e condivisione sono trasferimenti avviati dall'utente e attesi (esclusi dalla definizione); il download del modello non contiene dati dell'utente (l'IP lo riceve Hugging Face come host, non lo sviluppatore).
- **Stato di trader (DSA, UE):** da dichiarare (obbligatorio da novembre 2026). Il titolare dell'account deve valutare se la distribuzione di Flusso rientra nella sua attività commerciale, imprenditoriale o professionale. Elementi da considerare: app gratuita, senza pubblicità né acquisti, pubblicata da un privato; il repository GitHub ha link di sponsorizzazione (GitHub Sponsors, PayPal) per l'app Mac. Se si dichiara trader, nome, indirizzo, email e telefono diventano pubblici nell'UE.
- **Classificazione dei contenuti:** risultato atteso del questionario PEGI 3 / Everyone. **Pubblico:** 13+. **Pubblicità e acquisti:** no.

### 4.5 Pagamenti

Le app mobili non contengono link di donazione o pagamento: è la scelta più semplice e sicura. Google permette eccezioni per le mance (quando il 100% va al creatore senza contropartite digitali) e Apple consente le mance solo con acquisti in-app o in casi molto specifici; se in futuro si volessero aggiungere, vanno valutate caso per caso. Il file `.github/FUNDING.yml` riguarda solo il repository.

## 5. App Store (iOS)

### 5.1 Tastiera personalizzata (4.4.1) e apertura dell'app

- La tastiera Flusso è una vera tastiera (QWERTY, numeri e simboli, globo per cambiare tastiera) e **funziona senza Accesso completo**; solo la dettatura lo richiede, perché serve il container condiviso con l'app. Nessuna emoji Apple, nessuna pubblicità o acquisto nell'estensione.
- La regola vieta di aprire *altre* app tranne Impostazioni; aprire la propria app contenitore è il flusso usato dalle tastiere di dettatura già presenti nell'App Store.
- **Rischio di revisione:** le estensioni tastiera non hanno un'API documentata per aprire un URL. La tastiera usa la tecnica diffusa della catena dei responder (chiamata a `UIApplication.open` tramite runtime). È un'API pubblica usata fuori dal contesto previsto: Apple potrebbe contestarla (2.5.1). **Mitigazione:** se la chiamata fallisce, la tastiera dice di aprire Flusso a mano; se App Review la rifiuta, si disattiva la chiamata (vedi `store/app-store/ReviewNotes.md`) e l'utente apre Flusso dall'icona per avviare la sessione.

### 5.2 Sessione microfono in background (2.5.4, 5.1.1)

- La modalità `audio` in background è consentita per registrare. Il microfono resta attivo solo durante una sessione avviata dall'utente, che si chiude da sola dopo un'inattività scelta dall'utente (5 minuti predefiniti). iOS mostra sempre l'indicatore arancione; una Live Activity mostra la sessione e permette di chiuderla. Fuori dalla dettatura l'audio viene scartato subito.
- **Rischio di revisione:** tenere il microfono attivo tra una dettatura e l'altra può essere contestato. **Mitigazioni applicate:** la descrizione del permesso microfono spiega la sessione, la privacy policy e le note per App Review la descrivono (buffer scartati, timeout, controllo per terminare). Se Apple la rifiutasse, l'alternativa è chiudere il microfono dopo ogni dettatura (ogni dettatura riaprirebbe l'app).

### 5.3 Privacy manifest

- `PrivacyInfo.xcprivacy` per l'app, la tastiera, l'estensione widget e il framework `CTranscribe` (che usa `fstat`: motivo `C617.1`). Nessun tracciamento, nessun dato raccolto. Etichette privacy in App Store Connect: **"Data Not Collected"**.

### 5.4 Altro

- **Download del modello (4.2.3):** dimensione indicata ("740 MB, use Wi-Fi") e download solo su richiesta dell'utente.
- **Crittografia:** solo HTTPS di sistema → `ITSAppUsesNonExemptEncryption = NO`.
- **Stato di trader (DSA):** da dichiarare in App Store Connect per pubblicare nell'UE; stessa valutazione di §4.4.
- **Età:** risultato atteso del questionario 4+.
- **Note per App Review:** `store/app-store/ReviewNotes.md`.

## 6. Requisiti e implementazione

| Requisito | Dove |
|---|---|
| Attribuzioni MIT, Apache 2.0, LLVM, CC BY 4.0 | Android `ui/Pages.kt` (Licenses) + `assets/licenses/`; iOS schermata Licenses |
| Informativa Accessibilità + consenso | Android `ui/Disclosure.kt`, `ui/OnboardingScreen.kt`, `ui/App.kt` |
| Servizio inattivo senza consenso | Android `FlussoAccessibilityService.kt` |
| Inserimento solo nel campo dettato | Android `FlussoAccessibilityService.insert` |
| Microfono solo dopo conferma del servizio in primo piano | Android `FlussoAccessibilityService.startDictation`, `MicService.kt` |
| Controllo CPU ARMv8.2 | Android `Engine.cpuSupported`, `flusso_jni.cpp` |
| Permesso batteria rimosso, nessun `<queries>` | Android manifest |
| 16 KB page size | Android CMake + `scripts/check-16kb.sh` |
| Nessun link di donazione nelle app | Entrambe |
| Privacy policy pubblica | `docs/privacy.html` (GitHub Pages) |
| Tastiera funzionante senza Accesso completo | iOS `Keyboard/` |
| Timeout sessione microfono + Live Activity | iOS `Session/`, `Widgets/` |
| Privacy manifest (app, estensioni, framework) | iOS |
| Dimensione del download dichiarata | Entrambe |
| Nessun riferimento a Wispr Flow nei metadati/UI | Schede store + testi app |

## Fonti

- Google Play, Use of the AccessibilityService API: https://support.google.com/googleplay/android-developer/answer/10964491
- Google Play, annuncio policy 29/10/2026: https://support.google.com/googleplay/android-developer/answer/18100766
- Google Play, Data safety: https://support.google.com/googleplay/android-developer/answer/10787469
- Android, restrizioni sui servizi in primo piano: https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start
- Android, 16 KB page sizes: https://developer.android.com/guide/practices/page-sizes
- Apple App Review Guidelines (2.5.1, 2.5.4, 3.1.1, 4.2.3, 4.4.1, 5.1.1): https://developer.apple.com/app-store/review/guidelines/
- Apple, required reason APIs: https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api
- App "Flusso" esistente: https://apps.apple.com/it/app/flusso/id6759956350
- Licenza del modello: https://huggingface.co/handy-computer/parakeet-ultra-gguf (cc-by-4.0), https://huggingface.co/moondream/parakeet-ultra, https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3
- transcribe.cpp THIRD-PARTY-LICENSES.md; ggml `llamafile/sgemm.cpp` (Mozilla, MIT); ggml `ops.cpp` (YaRN, MIT)

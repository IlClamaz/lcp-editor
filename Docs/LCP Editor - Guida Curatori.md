# Guida d’uso per curatori — Living Culture Platform (LCP) Editor v0.97

_Vittorio Murtas / Fabrizio Nunnari (vittorio.murtas@unito.it / fabrizio.nunnari@dfki.de) — Aggiornata a Dicembre 2026_

Lo **LCP Editor** è lo strumento con cui i curatori preparano e rifiniscono gli ambienti espositivi di **Living Culture Platform** in **Godot 4.7.2**.
Permette di sincronizzare contenuti dal database Omeka S, organizzare opere e media nella scena 3D, configurare la messa in scena (*Mise-en-scène*), verificare gli eventi e controllare rapidamente che tutto sia pronto per l'esplorazione in Desktop, Web o VR.

Lo LCP Editor si scarica dalla pagina delle **Releases** su GitHub: [github.com/IlClamaz/lcp-editor/releases/latest](https://github.com/IlClamaz/lcp-editor/releases/latest), scaricando **`Source code (zip)`** (che contiene l'intero progetto Godot già pronto con `living_platform_plugin`, `ffmpeg` e `godot-xr-tools`) e decomprimendo la cartella. *(L'archivio `living_platform_plugin-<versione>.zip` contiene invece solo il plugin per aggiornamenti o integrazioni in progetti esistenti; chi usa Git può anche clonare `https://github.com/IlClamaz/lcp-editor.git`.)*

L’eseguibile di **Godot Engine 4.7.2** (versione **Standard**, *non* .NET) va invece scaricato dal sito ufficiale: [godotengine.org/download](https://godotengine.org/download/).

**Prima di iniziare:** dato l’uso elevato della rete dell’LCP Editor e le necessità computazionali di Godot, si consiglia:

- di essere connessi a una **rete stabile e veloce**
- di essere connessi a una **fonte di alimentazione** (su portatili Windows, lavorare a batteria può rendere molto più lenti e variabili i tempi di import/reimport e di I/O su disco e rete).

**⚠️ Solo per macOS (al primo download dello ZIP):**
Quando scarichi lo `.zip` del progetto/plugin dal browser su Mac la prima volta, macOS applica dei controlli di sicurezza (quarantena) che bloccano le librerie del plugin **FFmpeg** (`addons/ffmpeg/`, necessario per i video). Prima di decomprimere lo ZIP (oppure subito dopo sull'intera cartella estratta), apri il **Terminale** ed esegui:

```bash
xattr -cr ~/Downloads/lcp-editor-*.zip
```
*(Sostituisci con il nome effettivo del file scaricato; se hai già estratto l'archivio, esegui `xattr -cr /percorso/della/cartella/lcp-editor`.)*

**Aggiornamenti successivi:** Una volta configurato il progetto la prima volta, **non dovrai più riscaricare lo ZIP da GitHub**: gli aggiornamenti del plugin avvengono direttamente dall'interno di Godot tramite il banner arancione (**Update**) in cima al pannello *Curator* oppure da **Project → Tools → Living Culture Platform → Check / Pull Plugin Update (GitHub)...**.

**Per avviare Godot:**

- **macOS:** Scarica **Godot 4.7.2 (Standard)** da [godotengine.org/download](https://godotengine.org/download/), decomprimi l'archivio e apri `Godot.app`. Se macOS blocca l’app (“sviluppatore non identificato”), fai *Tasto destro → Apri → Apri* (solo la prima volta).
- **Windows:** Scarica **Godot 4.7.2 (Standard)** da [godotengine.org/download](https://godotengine.org/download/), decomprimi l'archivio e fai doppio click su `Godot_v4.7.2-stable_win64.exe`.

All'avvio, premi **Importa**, seleziona la cartella `lcp-editor/godot-main-project`, fai un solo click (o seleziona il file `project.godot`), quindi premi **Seleziona cartella attuale** (o **Apri** se selezioni il file). Conferma con **Importa**.

Una volta aperto Godot avrai davanti principalmente due elementi:

1. **La Scena/Viewport (al centro):** L'ambiente 3D in cui visualizzerai e sposterai gli oggetti.
2. **Il Pannello "Curator" (a destra):** Il centro di comando ("dock") da cui gestirai tutto il lavoro.

![Panoramica dell'LCP Editor in Godot 4.7.2](images/editor_overview.png)

**Le volte successive alla prima**, riapri l’eseguibile di Godot e seleziona il progetto dalla lista (**LCP Editor - Main Project**). Fai doppio click oppure **Modifica** nel pannello laterale.

All’apertura di Godot vedrai le ultime scene su cui hai lavorato aprirsi in automatico. Se vuoi tornare allo stato iniziale ti basta chiuderle (con la **X** vicino al tab che contiene il nome della scena) o aprire una scena nuova con il tasto **`+`**.

![Tab delle scene aperte e pulsante +](images/scene_tabs_new.png)

### Strumenti utili (`Project → Tools → Living Culture Platform`)

Dal menu superiore **Project → Tools → Living Culture Platform** (in italiano: *Progetto → Strumenti → Living Culture Platform*) sono disponibili tre funzioni molto utili per il curatore:

- **Set Nextcloud Password...**: Permette di impostare o aggiornare la password di accesso a Nextcloud (per il download e il salvataggio online delle scene). La password viene salvata **solo localmente** nelle impostazioni dell'editor del tuo computer e non viene mai inclusa nei file di scena. Se non la imposti prima, verrà comunque chiesta automaticamente al primo download o salvataggio protetto.
- **Editor Feature Profile**: Consente di attivare **`Apply Curator Profile`**, che semplifica l'interfaccia di Godot nascondendo i pannelli tecnici per sviluppatori (*Scene*, *Inspector*, *Script*, ecc.) e lasciando visibili solo la Viewport 3D, il FileSystem e il pannello *Curator*. Dallo stesso menu puoi tornare in qualsiasi momento a **`Apply Developer Profile`** o **`Restore Default Profile`**.
- **Check / Pull Plugin Update (GitHub)...**: Controlla se esiste una nuova versione del plugin su GitHub e la installa automaticamente. Quando è disponibile un aggiornamento, compare anche un **banner arancione** (*Update*) direttamente in cima al pannello *Curator*.

---

### 0) Navigazione base della scena 3D (per iniziare)

Se non sei abituato ai programmi 3D, usa questi comandi base nella scena (finestra centrale):

- **Zoom:** Gira la rotellina del mouse avanti e indietro.

**Se hai un mouse collegato al PC:**
- **Ruota la vista (orbita):** Tieni premuta la **Rotellina del mouse** (Tasto centrale) e trascina.
- **Sposta la vista (panning):** Tieni premuto **Shift (Maiusc) + Rotellina del mouse** e trascina.

**Se stai usando un touchpad (o preferisci muoverti come in un videogioco):**
- Tieni premuto il **Tasto Destro** del touchpad (o del mouse).
- Mentre lo tieni premuto, muoviti nello spazio usando i tasti **W, A, S, D** per spostarti avanti, sinistra, indietro e destra.
- *(Bonus: usa **E** per volare verso l'alto e **Q** per scendere).*

**Focus su un oggetto:** seleziona l'oggetto tra i *components* (vedi sezione ENVIRONMENT) o nella viewport e premi **`F`** per centrare subito la camera su quell'elemento.
Se "ti perdi" nella scena, il comando **`F`** è il modo più rapido per ritrovare l'oggetto su cui stai lavorando.

---

### 1) Sezione DATABASE

La prima volta che avvii il progetto con nessuna scena aperta, troverai la sezione **DATABASE** aperta nel pannello *Curator*. Prima di scaricare gli oggetti, indichiamo all’editor dove cercarli e quale ambiente allestire:

- **Database URL:** Inserisci l'indirizzo del server Omeka S (di default è già impostato su `omekadev.livingculture.it`; per la produzione usa `omekas.livingculture.it`).
- **Item-Set (Filtro per raccolta):** Accanto all'URL trovi il menu a tendina **Item-Set**, che permette di filtrare gli ambienti mostrati in base alla raccolta tematica di Omeka S (`None` mostra tutti gli ambienti). Il plugin aggiorna la lista all'avvio; se necessario premi **Update List**.
- **Environment:** Apri il menu a tendina (che inizialmente mostra *"Select an Environment..."*) e scegli l'ambiente su cui lavorare (es. *Zootropio Gigantismo*). Se non dovesse contenere gli ultimi ambienti aggiunti, premi **Update List**.
- **Scenes:** Quando selezioni un ambiente, il sistema interroga automaticamente il database e riempie la tendina *Scenes*. Da lì puoi scegliere:
  - **Una scena già presente online:** selezionala dalla tendina e premi **DOWNLOAD**. Il sistema scaricherà la scena, la aprirà e la popolerà automaticamente aggiornando i media.

![Selezione scena esistente e pulsante DOWNLOAD](images/scenes_download.png)

  - **Creare una nuova scena da zero:** seleziona l'opzione **`+`** dalla tendina e premi **CREATE**. Il sistema creerà e popolerà una nuova scena a partire dal template.

![Selezione + e pulsante CREATE](images/scenes_create.png)

La prima esecuzione può richiedere del tempo in base alla velocità della rete e alla dimensione dei file multimediali. La **barra di stato** in cima al pannello *Curator* mostrerà in tempo reale l'avanzamento di download e importazione (es. `Download: XX%`, `Elaborating...`, `Scene Successfully Loaded`, oppure eventuali errori di connessione).

Quando apri o passi a una scena già popolata, la sezione **DATABASE** viene collassata automaticamente per lasciare più spazio alla sezione **ENVIRONMENT** (puoi comunque espanderla o collassarla in qualsiasi momento cliccando sulla barra **`▶ DATABASE`**). Per iniziare una nuova scena o scaricarne un'altra, il flusso consigliato è aprire un nuovo tab vuoto con **`+`** accanto ai tab delle scene in alto.

---

### 2) Sezione ENVIRONMENT

La sezione **ENVIRONMENT** è divisa in due tab principali sotto l'intestazione **COMPONENTS**:

1. **Areas + Objects** (albero gerarchico a sinistra + pannello **MISE-EN-SCÈNE** a destra).
2. **Events** (elenco in sola lettura degli eventi Omeka S associati all'ambiente, con Trigger, Azione, Precondizioni ed Effetti).

![Pannello Curator nella sezione ENVIRONMENT](images/curator_dock_environment.png)

Nella colonna di sinistra (**Areas + Objects**) trovi la gerarchia di tutte le **Aree** (`A`) e gli **Oggetti** (`O` o thumbnail) presenti nella scena. *(Nota: gli elementi sorgente delle Slideshow e i Container Model non vengono elencati nella lista per mantenerla pulita).*

Cliccando su una riga della lista si popolerà la colonna di destra, **MISE-EN-SCÈNE**, mostrando in alto il **nome**, la **miniatura (thumbnail)** e il **tipo** dell'elemento selezionato (*Area*, *Image*, *Video*, *3D Model*, *3D Animated*, *Target*, *Audio*, *Crowd*, *Stargate*, *Slideshow*, *Video 360°*). Le icone di Occhio e Lucchetto visibili sulle righe della lista sono indicatori di stato; per modificarle usa i pulsanti nella sezione **State** a destra.

> ⚠️ **Nota:** Ogni operazione di messa in scena (visibilità, posizione, rotazione, scala, parametri di *Appearance* e *Behavior*) è **ANNULLABILE**. Premi `⌘Z` (Mac) o `CTRL+Z` (Windows) per tornare indietro se commetti un errore.

#### Stato (`State`)

Sotto la miniatura dell'elemento selezionato trovi due pulsanti:

- **Occhietto (Visibilità):** Mostra o nasconde temporaneamente l'oggetto nella scena. Quando crei un ambiente da zero (`CREATE`), gli elementi partono con l'occhio chiuso (nascosti), mentre restano visibili il container dell'ambiente e le aree. Se nascondi un'area, vengono nascosti anche tutti i suoi figli.
- **Lucchetto (Blocco):** Blocca l'oggetto. Un oggetto bloccato **non può essere selezionato o spostato per sbaglio** cliccandoci sopra nella viewport 3D (e le sottosezioni di *Layout* vengono nascoste fino allo sblocco).

#### Layout (Posizionamento, Rotazione, Scala e Punto di Visita)

Quando un elemento è visibile e sbloccato, puoi espandere la sezione **Layout** per modificarlo in due modi:

**A. Manualmente dalla scena 3D (Gizmo)**

Seleziona l'oggetto dalla lista o direttamente nella viewport 3D. Al centro dell'oggetto appariranno le frecce e le curve colorate (i *Gizmo*). Nella barra in alto della viewport 3D puoi scegliere lo strumento desiderato:

![Barra degli strumenti 3D con i comandi Q, W, E, R](images/toolbar_gizmos.png)

- **Q** *(prima icona, attiva di default)*: mostra **posizionamento e rotazione** contemporaneamente.
- **W**: solo posizionamento (frecce lungo gli assi X, Y, Z).
- **E**: solo rotazione (curve colorate).
- **R**: solo scala (maniglie con cubetti). **Nota:** per tutti gli oggetti (esclusi i *Target*), l'editor mantiene automaticamente la **scala uniforme** per evitare deformazioni. Per immagini, video e slideshow la dimensione si controlla tramite **Diagonal** nella sezione *Appearance*.

**B. Tramite il Pannello Curator (`Layout`)**

Espandendo **Layout** nella colonna *MISE-EN-SCÈNE*, trovi le coordinate numeriche (colorate come gli assi X rosso, Y verde, Z blu) e il pulsante di reset (freccia circolare) accanto a ciascun gruppo:

- **Position (W Key):** Coordinate `X`, `Y`, `Z` nel mondo in metri.
- **Rotation (E Key):** Angoli `X`, `Y`, `Z` in gradi.
- **Scale (R Key):** Dimensioni `Width (X)`, `Height (Y)`, `Depth (Z)` in metri *(disponibile per i tipi scalabili come Modelli 3D, Target, Stargate; non appare per media piani come Immagini/Video/Slideshow, Audio, Crowd, Video 360° o Aree)*.
- **Visit Location** e **Visit Rotation** *(per tutti gli oggetti visitabili e per i Target)*: Permettono di spostare o orientare il **punto di visita** (`LivingVisitPoint`, il marker bianco direzionale sul pavimento) da cui il visitatore osserverà l'opera durante la visita guidata.

![Target con bordi a gessetto sul pavimento e Visit Point direzionali nella Viewport 3D](images/viewport_targets_visitpoints.png)

#### Appearance (Aspetto visivo)

Espandendo **Appearance** trovi proprietà specifiche per il tipo di elemento selezionato:

- **Immagini, Video e Slideshow:**
  - **Curvature:** Slider e valore in gradi (da `-360°` a `+360°`) per curvare in modo concavo o convesso la superficie di proiezione (`0°` = piatto).
  - **Diagonal:** Dimensione diagonale dell'opera in metri.
  - *(Solo Slideshow)* `Controls Offset Y`, `Frame Opening Ref`, `Frame Surface Offset`.
- **Modelli 3D (`3D Model`):**
  - **Face Visible:** Mostra o nasconde temporaneamente la faccia/ingombro frontale (`Face`) di un modello 3D (utile durante la lavorazione di modelli ancora provvisori).

![Modello 3D con Face nascosta (sinistra) e Face visibile (destra)](images/face_hidden.png)
![Modello 3D con Face visibile](images/face_visible.png)

- **Target (Aree e Ambiente):**
  - Controlli completi per il bordo a gessetto disegnato sul pavimento: `Border Visible`, `Border Color`, `Border Thickness H/V`, `Border Corner Radius` (`0` = rettangolo vivo, valori alti = ellisse), `Border Y`, `Border Text`, `Border Text Visible`, `Border Font Size`, `Chalk Wear` (effetto usura del gesso).
- **Stargate:** `Stargate Text` (etichetta del portale).
- **Modelli 3D Animati (`3D Animated`):** Strumenti di anteprima animazione direttamente nell'editor (`Preview Clip`, `Preview Anchor`, `Preview Time`, `▶ Play Clip`, `▶ Preview Behavior`, `⏹ Stop & Reset Preview`).

#### Behavior (Comportamento e Didascalie)

Espandendo **Behavior** trovi i parametri interattivi dell'elemento:

- **Tutti gli oggetti visitabili (inclusi i Target):**
  - **Show Text:** Attiva o disattiva la visualizzazione automatica della didascalia breve in sovrimpressione durante la visita.
  - **Show Visit Point:** Mostra o nasconde il marker grafico sul pavimento (il punto di visita resta comunque attivo per la navigazione guidata).
  - **Preview Text** *(pulsante)*: Mostra o nasconde direttamente nella viewport 3D l'anteprima delle didascalie breve e lunga per verificarne il posizionamento senza avviare il gioco.
- **Video:** `Trigger Area Distance` (estensione in metri dell'area frontale che fa apparire i controlli di riproduzione all'ingresso e mette in pausa il video all'uscita).
- **Slideshow:** `Loop Slides`.
- **Audio:** Controlli audio 3D (`Autoplay`, `Loop`, `Volume`, `Max dB`, `Pitch`, `Unit Size`, `Max Distance`, `Attenuation Model`, `Max Polyphony`, `Panning Strength`, `Bus`, filtri di attenuazione).
- **Modelli 3D Animati (`3D Animated`):** Scelta di `Mode` (`Autonomous`, `Single Clip`, `Choreography`), `Move Speed`, opzioni di movimento/percorso e gestione degli `Anchor Marker`.
- **Crowd:** `Density` (numero di agenti nella folla, da `1` a `40`).

#### Ripristino delle componenti e Salvataggio (`RESTORE SAVED COMPONENTS` / `SAVE...`)

Questi due pulsanti restano sempre fissi al fondo della sezione **ENVIRONMENT** (visibili da entrambi i tab *Areas + Objects* ed *Events*):

- **RESTORE SAVED COMPONENTS:** Se un modellatore 3D aggiorna un asset o su Omeka S vengono modificati testi, gerarchie o eventi, premi **RESTORE SAVED COMPONENTS** per riallineare la scena allo stato attuale del database. Il tuo layout (visibilità, blocco, posizione, rotazione, scala, parametri di *Mise-en-scène*) **non verrà perso**, salvo per eventuali elementi eliminati dal database. Eventuali nuovi oggetti aggiunti appariranno in lista come non visibili, sbloccati e posizionati all'origine `(0, 0, 0)`.
- **SAVE...:** Quando vuoi salvare il lavoro:
  - *Solo localmente (sconsigliato):* con `⌘S` (Mac) o `CTRL+S` (Windows) salvi la scena sul tuo computer, ma **non** la carichi online. L'asterisco `(*)` sul tab indica modifiche non salvate.

![Indicatore di modifiche non salvate (*)](images/unsaved_asterisk.png)

  - *Online su Nextcloud con **`SAVE...`** (consigliato):* alla pressione ti verrà proposto il nome del file. **⚠️ Attenzione ⚠️: se mantieni lo stesso nome di una scena già esistente su database o localmente, questa verrà sovrascritta.** Per sicurezza, la prima volta rinomina la scena con il formato `"Nome Ambiente - Data - Tue Iniziali"` (es. `"Zootropio Gigantismo - 2026-12-18 - VM"`). Se cambi nome, il sistema rinomina il file locale, ripulisce eventuali metadati temporanei o sensibili e carica la scena su Nextcloud, rendendola disponibile a tutti i curatori nella tendina *Scenes*. Se non hai ancora salvato la password Nextcloud, ti verrà chiesta in questa fase.

---

### 3) Esplorare l'ambiente (Play)

In alto a destra nell'editor è presente l'icona del **"ciak" con il simbolo Play** (*Run Current Scene*, scorciatoia `F6` / `⌘R`).

![Pulsanti Play in alto a destra nell'editor](images/toolbar_play.png)

Premendo questo pulsante si avvierà la simulazione della scena corrente (in modalità **Desktop**, oppure automaticamente in **VR OpenXR** se è attivo un visore collegato):

- **Movimento Desktop:** Usa **W, A, S, D** (o le Frecce) per camminare e il **mouse** per guardarti attorno. Premi **ESC** per liberare il cursore del mouse e **Tasto Destro** per catturarlo/liberarlo nuovamente.
- **Visita Guidata (`VisitNavigator`):** Premi **`N`** (Avanti) e **`P`** (Indietro) su Desktop — oppure i tasti **`B/Y`** e **`A/X`** sul controller destro in VR — per spostarti automaticamente lungo i `LivingVisitPoint` dell'ambiente.

---

### 4) Esportare la scena (creare un eseguibile)

Se vuoi creare un'applicazione autonoma della scena su cui hai lavorato, puoi esportarla per **macOS**, **Windows Desktop**, **Android (VR)** o **Web**.

1. Prima di esportare, imposta la **Scena Principale**: apri **Project → Project Settings…** (*Progetto → Impostazioni del progetto…*), vai su **Application → Run** (*Applicazione → Esecuzione*), premi l'icona cartella al fondo del campo **Main Scene** (*Scena Principale*), seleziona la scena desiderata dentro `curated_scenes/` e chiudi la finestra.

![Impostazione della Scena Principale nelle Impostazioni del progetto](images/project_settings_main_scene.png)

2. Poi apri **Project → Export…** (*Progetto → Esporta…*), seleziona la piattaforma desiderata dalla colonna di sinistra (**macOS**, **Windows Desktop**, **Android** o **Web**) e premi **Export Project…** (*Esporta il progetto…*) in basso per scegliere percorso e nome del file finale.

---

### 5) Workflow di Lavoro Consigliato

1. Verifica l'URL di Omeka S in **DATABASE** (ed eventualmente filtra per **Item-Set**).
2. Seleziona il tuo **Environment** dal menu a tendina (o premi **Update List**).
3. Seleziona una scena esistente (e premi **DOWNLOAD**) oppure scegli **`+`** (e premi **CREATE**).
4. Attendi il completamento sulla barra di stato in cima al pannello *Curator*.
5. Lavora nella tab **Areas + Objects** (o direttamente nella viewport 3D):
   - Rendi visibili gli oggetti dalla sezione **State** e posizionali con i gizmo (`Q`/`W`/`E`/`R`) o con **Layout** (`Position`, `Rotation`, `Scale`).
   - Blocca con il lucchetto gli elementi già posizionati definitivamente.
   - Rifinisci **Visit Location** / **Visit Rotation** e verifica **Appearance** (es. *Curvature*, *Diagonal*, *Face Visible*, bordi a gessetto dei *Target*, anteprima animazioni) e **Behavior** (es. *Show Text*, *Show Visit Point*, **Preview Text**).
6. Controlla eventuali eventi nella tab **Events**.
7. Salva online con **SAVE...** (rinominando la scena al primo salvataggio).
8. Premi **Run Current Scene** (icona ciak in alto a destra) per esplorare e testare l'ambiente (`WASD` + `N`/`P`).
9. Esporta l'eseguibile da **Project → Export…** dopo aver impostato la Scena Principale.

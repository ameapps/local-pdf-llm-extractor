# 🧾 Estrattore Bollette Offline (Node.js + LM Studio)

Sistema automatizzato **100% locale e offline** per l'estrazione strutturata di dati da bollette in formato PDF (fornitore, totale da pagare e scadenza) tramite un LLM eseguito localmente su **LM Studio**.

---

## 🏗️ Architettura e Filosofia del Progetto

Invece di delegare all'LLM la navigazione del filesystem (es. tramite server MCP) o di allegare più PDF contemporaneamente in chat (rischiando troncamenti della *Context Window* o frammentazione da RAG automatico), questo progetto adotta un'architettura **ibrida deterministica**:

1. **Orchestrazione deterministica (Node.js):** Uno script Node.js scandisce la cartella locale, legge un file PDF alla volta dal disco, estrae il testo grezzo tramite `pdf-parse` e limita il payload ai primi 8.000 caratteri.
2. **Estrazione semantica isolata (LLM Locale):** Per ogni singolo documento, Node.js invia una richiesta HTTP locale (`http://localhost:1234/v1/chat/completions`) al server di LM Studio. A ogni iterazione la finestra di contesto riparte pulita da zero.
3. **Privacy totale:** Nessun dato lascia la macchina. Il parsing avviene in memoria su Node.js e l'inferenza gira esclusivamente su CPU/RAM locale tramite loopback (`localhost`).

---

## 📂 Struttura generata dall'Installer

Eseguendo `win-install-v1.bat`, viene generata automaticamente la seguente alberatura (con controllo idempotente sui passaggi già completati):

```text
estrai-bollette/
├── bollette/          # Cartella di input: inserire qui i file .pdf da analizzare
├── output/            # Cartella di output (creata al primo avvio): file JSON con timestamp
├── node_modules/      # Dipendenze locali (pdf-parse)
├── package.json       # Configurato con "type": "module" (ES Modules)
├── estrai.js          # Script principale di estrazione e chiamata API
└── avvia.bat          # Launcher rapido per eseguire estrai.js con doppio clic
```

---

## ⚙️ Prerequisiti

1. **Node.js** (v18+ consigliata; testato su v24) installato e presente nel `PATH` di sistema.
2. **LM Studio** installato con un modello GGUF scaricato (consigliato: `google/gemma-4-e2b` o equivalente generalista da 2B–8B parametri).

---

## 🚀 Guida all'uso

### 1. Setup dell'ambiente
Salva `win-install-v1.bat` in una cartella dedicata ed eseguilo con un doppio clic.
* L'installer è **idempotente**: se rieseguito, salta la creazione delle cartelle, di `avvia.bat` e l'installazione dei pacchetti già presenti, limitandosi ad aggiornare `estrai.js`.

### 2. Caricamento dei documenti
Copia tutti i file `.pdf` delle bollette all'interno della sottocartella:
```text
estrai-bollette/bollette/
```

### 3. Avvio del server locale su LM Studio
1. Apri **LM Studio** e vai nella scheda **Developer** (icona `<->` / *Local Server* nella barra laterale sinistra).
2. Seleziona e carica in memoria il modello (es. `Gemma 4 E2B`), assicurandoti nelle impostazioni di caricamento (*Load Settings*) che **Context Length** sia impostato almeno a `8192`.
   * *Nota:* Verifica che non ci siano altri modelli caricati contemporaneamente in memoria (usa il tasto **Eject** su eventuali modelli extra per liberare RAM).
3. Clicca su **Start Server** e verifica che lo stato risulti **Running** su `http://127.0.0.1:1234`.

### 4. Esecuzione dell'estrazione
Fai doppio clic su `avvia.bat` (oppure lancia `node estrai.js` da terminale dentro `estrai-bollette/`).
Al termine dell'elaborazione verrà stampato a video il riepilogo con tutti i dati estratti e salvato automaticamente un file JSON con timestamp in `estrai-bollette/output/risultati-<timestamp>.json`.

---

## 🔍 Note Tecniche per lo Studio del Codice

### Anatomia di `win-install-v1.bat` (Windows Batch)
* `cd /d "%~dp0"`: Forza la directory di lavoro nella cartella esatta in cui risiede il file `.bat`, evitando errori di percorso quando eseguito con privilegi elevati.
* `call npm ...`: Il comando `call` è obbligatorio quando si invocano file `.cmd` (come `npm`) dentro un batch, altrimenti l'esecuzione si interrompe al termine del primo comando.
* **Idempotenza (`if not exist` / `findstr`):** Verifica l'esistenza di cartelle, `package.json`, moduli e `avvia.bat` prima di eseguire comandi costosi o sovrascrivere file.
* **Escape nei blocchi `(...)`:** Quando si scrive un file multi-riga tramite `> "estrai.js" ( ... )`, caratteri come `(`, `)`, `{`, `}`, `>` e `^` devono essere preceduti dall'escape `^` affinché l'interprete `cmd.exe` non li valuti come sintassi Batch.

### Anatomia di `estrai.js` (Node.js ES Modules)
* **`pdf-parse` v2 API:** Utilizza la nuova interfaccia a istanza (`new PDFParse({ data: dataBuffer })` seguito da `await parser.getText()` e `await parser.destroy()`) compatibile con il resolver ESM di Node.js v24.
* **Chiamata API locale (`analizzaTestoConGemma`):** Invia il prompt di sistema e i primi 8.000 caratteri del PDF via `POST` a `http://localhost:1234/v1/chat/completions`, utilizzando direttamente il modello attivo su LM Studio (senza specificare il campo `model`, motivo per cui è consigliato tenere un solo modello caricato).
* **Determinismo (`temperature: 0.0`):** Azzera la casualità del campionamento dei token per massimizzare la fedeltà nell'estrazione numerica e nella formattazione JSON (`fornitore`, `totale_da_pagare`, `scadenza`).
* **Sanitizzazione output:** Rimuove eventuali delimitatori Markdown (` ```json ... ``` `) prima di eseguire `JSON.parse()`.
* **Esportazione automatica su file:** Crea la cartella `./output` (se non esiste) e salva i risultati estratti in formato JSON leggibile con timestamp nel nome file (`risultati-<timestamp>.json`).

---

## 🛠️ Possibili Estensioni Future

* **Esportazione CSV / storico cumulativo:** Affiancare al file JSON per singola esecuzione un `riepilogo.csv` o uno `storico.json` incrementale.
* **Auto-discovery del modello (`GET /v1/models`):** Interrogare preventivamente l'endpoint dei modelli caricati in LM Studio per passare esplicitamente l'ID del modello nella richiesta, evitando errori `HTTP 400` in presenza di più modelli in memoria.
* **Supporto scansioni / immagini (OCR):** Integrare una libreria OCR (es. `tesseract.js`) o sfruttare le capacità multimodali (*Vision*) di Gemma 4 per bollette scansionate prive di testo selezionabile.
* **Estrazione estesa e classificazione semantica:** Estendere il prompt di sistema per estrarre anche il periodo di riferimento e dedurre automaticamente la tipologia di utenza (`Luce` vs `Gas`) dalla presenza di unità di misura (`kWh`/`POD` vs `Smc`/`PDR`) indipendentemente dal nome del file.
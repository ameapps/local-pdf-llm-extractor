@echo off
cd /d "%~dp0"

echo ============================================================
echo   INSTALLER ESTRATTORE BOLLETTE (NODE.JS + LM STUDIO)
echo ============================================================
echo.

echo [1/6] Verifica presenza di Node.js...
where node >nul 2>nul
if %errorlevel% neq 0 (
    echo ERRORE: Node.js non trovato nel PATH di sistema.
    echo Installalo da https://nodejs.org prima di continuare.
    pause
    exit /b 1
)
echo   -^> Node.js trovato.

echo [2/6] Verifica struttura cartelle...
if not exist "estrai-bollette" (
    mkdir "estrai-bollette"
    echo   -^> Creata cartella estrai-bollette\
) else (
    echo   -^> Cartella estrai-bollette\ gia' presente, salto.
)
cd /d "estrai-bollette"

if not exist "bollette" (
    mkdir "bollette"
    echo   -^> Creata cartella bollette\
) else (
    echo   -^> Cartella bollette\ gia' presente, salto.
)

echo [3/6] Verifica package.json...
if not exist "package.json" (
    call npm init -y >nul
    echo   -^> Inizializzato package.json
) else (
    echo   -^> package.json gia' presente, salto.
)

echo [4/6] Verifica configurazione ES Modules...
findstr /C:"\"type\": \"module\"" package.json >nul 2>nul
if %errorlevel% neq 0 (
    call npm pkg set type=module >nul
    echo   -^> Impostato "type": "module"
) else (
    echo   -^> ES Modules gia' configurato, salto.
)

echo [5/6] Verifica dipendenza pdf-parse...
if not exist "node_modules\pdf-parse" (
    echo   -^> Installazione pdf-parse in corso...
    call npm install pdf-parse --silent
    echo   -^> pdf-parse installato.
) else (
    echo   -^> pdf-parse gia' installato, salto.
)

echo [6/6] Aggiornamento di estrai.js e avvia.bat...

> "estrai.js" (
echo import fs from 'node:fs';
echo import path from 'node:path';
echo import ^{ PDFParse ^} from 'pdf-parse';
echo.
echo const CARTELLA_BOLLETTE = './bollette';
echo const CARTELLA_OUTPUT = './output';
echo const LM_STUDIO_URL = 'http://localhost:1234/v1/chat/completions';
echo.
echo async function analizzaTestoConGemma^(nomeFile, testoPdf^) ^{
echo   const promptSistema = `Sei un estrattore dati preciso. Analizza il testo di questa bolletta italiana e rispondi ESCLUSIVAMENTE con un oggetto JSON valido ^(senza markdown ne' testo extra^) con queste esatte chiavi:
echo ^{"fornitore": "nome azienda", "totale_da_pagare": 0.00, "scadenza": "GG/MM/AAAA oppure N/D"^}`;
echo.
echo   const testoRidotto = testoPdf.slice^(0, 8000^);
echo.
echo   const response = await fetch^(LM_STUDIO_URL, ^{
echo     method: 'POST',
echo     headers: ^{ 'Content-Type': 'application/json' ^},
echo     body: JSON.stringify^(^{
echo       temperature: 0.0,
echo       messages: [
echo         ^{ role: 'system', content: promptSistema ^},
echo         ^{ role: 'user', content: `File: ${nomeFile}\n\nTesto bolletta:\n${testoRidotto}` ^}
echo       ]
echo     ^}^)
echo   ^}^);
echo.
echo   if ^(!response.ok^) ^{
echo     const dettaglio = await response.text^(^);
echo     throw new Error^(`HTTP ${response.status} - ${dettaglio}`^);
echo   ^}
echo.
echo   const data = await response.json^(^);
echo   let contenuto = data.choices[0].message.content.trim^(^);
echo   contenuto = contenuto.replace^(/^```json\s*/i, ''^).replace^(/```\s*$/, ''^);
echo   return JSON.parse^(contenuto^);
echo ^}
echo.
echo async function main^(^) ^{
echo   const tuttiIFile = fs.readdirSync^(CARTELLA_BOLLETTE^);
echo   const filePdf = tuttiIFile.filter^(file =^> file.toLowerCase^(^).endsWith^('.pdf'^)^);
echo.
echo   if ^(filePdf.length === 0^) ^{
echo     console.log^('Nessun file PDF trovato nella cartella ./bollette.'^);
echo     return;
echo   ^}
echo.
echo   console.log^(`Trovati ${filePdf.length} PDF. Avvio analisi uno alla volta...\n`^);
echo   const risultati = [];
echo.
echo   for ^(const file of filePdf^) ^{
echo     const percorsoCompleto = path.join^(CARTELLA_BOLLETTE, file^);
echo     process.stdout.write^(`Elaborazione: ${file} ... `^);
echo.
echo     try ^{
echo       const dataBuffer = fs.readFileSync^(percorsoCompleto^);
echo       const parser = new PDFParse^(^{ data: dataBuffer ^}^);
echo       const pdfData = await parser.getText^(^);
echo       await parser.destroy^(^);
echo.
echo       const estratto = await analizzaTestoConGemma^(file, pdfData.text^);
echo.
echo       risultati.push^(^{
echo         File: file,
echo         Fornitore: estratto.fornitore,
echo         'Totale ^(EUR^)': Number^(estratto.totale_da_pagare^).toFixed^(2^),
echo         Scadenza: estratto.scadenza
echo       ^}^);
echo.
echo       console.log^('OK'^);
echo     ^} catch ^(errore^) ^{
echo       console.log^('ERRORE'^);
echo       console.error^(`  -^> Dettaglio su ${file}:`, errore.message^);
echo     ^}
echo   ^}
echo.
echo   console.log^('\n--- RIEPILOGO BOLLETTE ---'^);
echo   console.log^(risultati^);
echo.
echo   fs.mkdirSync^(CARTELLA_OUTPUT, ^{ recursive: true ^}^);
echo   const timestamp = new Date^(^).toISOString^(^).replace^(/[:.]/g, '-'^);
echo   const percorsoOutput = path.join^(CARTELLA_OUTPUT, `risultati-${timestamp}.json`^);
echo   fs.writeFileSync^(percorsoOutput, JSON.stringify^(risultati, null, 2^), 'utf8'^);
echo   console.log^(`\nRisultati salvati in: ${percorsoOutput}`^);
echo ^}
echo.
echo main^(^);
)

if not exist "avvia.bat" (
    > "avvia.bat" (
    echo @echo off
    echo cd /d "%%~dp0"
    echo node estrai.js
    echo echo.
    echo pause
    )
    echo   -^> Creato avvia.bat
) else (
    echo   -^> avvia.bat gia' presente, salto.
)

echo.
echo ============================================================
echo   OPERAZIONE COMPLETATA CON SUCCESSO!
echo ============================================================
echo.
echo CARTELLA PROGETTO:
echo   %cd%
echo   ^|-- bollette\     ^<-- 1. METTI QUI DENTRO TUTTI I FILE .PDF
echo   ^|-- estrai.js     ^<-- Script aggiornato
echo   ^|-- avvia.bat     ^<-- 3. DOPPIO CLIC QUI PER ESEGUIRE
echo.
echo COME PROSEGUIRE CON LM STUDIO:
echo   1. Verifica che i PDF siano dentro: %cd%\bollette
echo   2. Apri LM Studio -^> scheda "Developer" (icona ^<^> a sinistra)
echo   3. Carica in memoria "Gemma 4 E2B" (Context Length almeno a 8192)
echo   4. Clicca su "Start Server" (deve risultare Running su porta 1234)
echo   5. Fai doppio clic su "avvia.bat" dentro %cd%
echo ============================================================
echo.
pause
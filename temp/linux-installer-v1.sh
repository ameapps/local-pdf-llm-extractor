#!/usr/bin/env bash
set -euo pipefail

# Spostati nella directory in cui si trova questo script
cd "$(dirname "${BASH_SOURCE[0]}")"

echo "============================================================"
echo "  INSTALLER ESTRATTORE BOLLETTE (NODE.JS + LM STUDIO)"
echo "============================================================"
echo

echo "[1/6] Verifica presenza di Node.js..."
if ! command -v node >/dev/null 2>&1; then
    echo "ERRORE: Node.js non trovato nel PATH."
    echo "Installalo (es. via nvm o apt) prima di continuare."
    exit 1
fi
echo "  -> Node.js trovato ($(node -v))."

echo "[2/6] Verifica struttura cartelle..."
if [[ ! -d "estrai-bollette" ]]; then
    mkdir -p "estrai-bollette"
    echo "  -> Creata cartella estrai-bollette/"
else
    echo "  -> Cartella estrai-bollette/ gia' presente, salto."
fi
cd "estrai-bollette"

if [[ ! -d "bollette" ]]; then
    mkdir -p "bollette"
    echo "  -> Creata cartella bollette/"
else
    echo "  -> Cartella bollette/ gia' presente, salto."
fi

echo "[3/6] Verifica package.json..."
if [[ ! -f "package.json" ]]; then
    npm init -y >/dev/null
    echo "  -> Inizializzato package.json"
else
    echo "  -> package.json gia' presente, salto."
fi

echo "[4/6] Verifica configurazione ES Modules..."
if ! grep -q '"type": "module"' package.json; then
    npm pkg set type=module >/dev/null
    echo "  -> Impostato \"type\": \"module\""
else
    echo "  -> ES Modules gia' configurato, salto."
fi

echo "[5/6] Verifica dipendenza pdf-parse..."
if [[ ! -d "node_modules/pdf-parse" ]]; then
    echo "  -> Installazione pdf-parse in corso..."
    npm install pdf-parse --silent
    echo "  -> pdf-parse installato."
else
    echo "  -> pdf-parse gia' installato, salto."
fi

echo "[6/6] Aggiornamento di estrai.js e avvia.sh..."

cat << 'EOF' > "estrai.js"
import fs from 'node:fs';
import path from 'node:path';
import { PDFParse } from 'pdf-parse';

const CARTELLA_BOLLETTE = './bollette';
const LM_STUDIO_BASE = 'http://localhost:1234/v1';

async function trovaModelloGemma() {
  const res = await fetch(`${LM_STUDIO_BASE}/models`);
  if (!res.ok) throw new Error('Impossibile contattare LM Studio su localhost:1234');
  const json = await res.json();
  const modelli = json.data || [];
  if (modelli.length === 0) throw new Error('Nessun modello caricato in LM Studio.');
  const gemma = modelli.find(m => m.id.toLowerCase().includes('gemma'));
  return gemma ? gemma.id : modelli[0].id;
}

async function analizzaTestoConGemma(modelloId, testoPdf) {
  const promptSistema = `Sei un estrattore dati preciso. Analizza il testo di questa bolletta italiana ed estrai ESCLUSIVAMENTE un oggetto JSON valido (senza markdown ne' testo extra) con queste esatte chiavi:
{
  "fornitore": "nome azienda fornitrice",
  "utenza": "Luce (se nel testo compaiono kWh o POD) oppure Gas (se compaiono Smc o PDR)",
  "periodo": "MM/AAAA (mese e anno di riferimento della bolletta)",
  "totale_da_pagare": 0.00,
  "scadenza": "GG/MM/AAAA oppure N/D"
}`;

  const testoRidotto = testoPdf.slice(0, 8000);

  const response = await fetch(`${LM_STUDIO_BASE}/chat/completions`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      model: modelloId,
      temperature: 0.0,
      messages: [
        { role: 'system', content: promptSistema },
        { role: 'user', content: testoRidotto }
      ]
    })
  });

  if (!response.ok) {
    const dettaglio = await response.text();
    throw new Error(`HTTP ${response.status} - ${dettaglio}`);
  }

  const data = await response.json();
  let contenuto = data.choices[0].message.content.trim();
  contenuto = contenuto.replace(/^```json\s*/i, '').replace(/```\s*$/, '');
  return JSON.parse(contenuto);
}

async function main() {
  const modelloId = await trovaModelloGemma();
  console.log(`Modello selezionato: ${modelloId}\n`);

  const tuttiIFile = fs.readdirSync(CARTELLA_BOLLETTE);
  const filePdf = tuttiIFile.filter(file => file.toLowerCase().endsWith('.pdf'));

  if (filePdf.length === 0) {
    console.log('Nessun file PDF trovato nella cartella ./bollette.');
    return;
  }

  console.log(`Trovati ${filePdf.length} PDF. Avvio analisi uno alla volta...\n`);
  const risultati = [];

  for (const file of filePdf) {
    const percorsoCompleto = path.join(CARTELLA_BOLLETTE, file);
    process.stdout.write(`Elaborazione: ${file} ... `);

    try {
      const dataBuffer = fs.readFileSync(percorsoCompleto);
      const parser = new PDFParse({ data: dataBuffer });
      const pdfData = await parser.getText();
      await parser.destroy();

      const estratto = await analizzaTestoConGemma(modelloId, pdfData.text);

      risultati.push({
        File: file,
        Utenza: estratto.utenza,
        'Mese/Anno': estratto.periodo,
        Fornitore: estratto.fornitore,
        'Totale (EUR)': Number(estratto.totale_da_pagare).toFixed(2),
        Scadenza: estratto.scadenza
      });

      console.log('OK');
    } catch (errore) {
      console.log('ERRORE');
      console.error(`  -> Dettaglio su ${file}:`, errore.message);
    }
  }

  console.log('\n--- RIEPILOGO BOLLETTE ---');
  console.table(risultati);
}

main();
EOF

if [[ ! -f "avvia.sh" ]]; then
    cat << 'EOF' > "avvia.sh"
#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
node estrai.js
EOF
    chmod +x "avvia.sh"
    echo "  -> Creato avvia.sh"
else
    echo "  -> avvia.sh gia' presente, salto."
fi

echo
echo "============================================================"
echo "  INSTALLAZIONE COMPLETATA CON SUCCESSO!"
echo "============================================================"
echo
echo "STRUTTURA CREATA IN: $(pwd)"
echo "  |-- bollette/     <-- 1. Metti qui dentro tutti i file .pdf"
echo "  |-- estrai.js     <-- Script Node.js generato"
echo "  |-- avvia.sh      <-- 2. Lancia ./avvia.sh per eseguire"
echo
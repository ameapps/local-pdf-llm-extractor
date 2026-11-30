import fs from 'node:fs';
import path from 'node:path';
import { PDFParse } from 'pdf-parse';

const CARTELLA_BOLLETTE = './bollette';
const CARTELLA_OUTPUT = './output';
const LM_STUDIO_URL = 'http://localhost:1234/v1/chat/completions';

async function analizzaTestoConGemma(nomeFile, testoPdf) {
  const promptSistema = `Sei un estrattore dati preciso. Analizza il testo di questa bolletta italiana e rispondi ESCLUSIVAMENTE con un oggetto JSON valido (senza markdown ne' testo extra) con queste esatte chiavi:
{"fornitore": "nome azienda", "totale_da_pagare": 0.00, "scadenza": "GG/MM/AAAA oppure N/D"}`;

  const testoRidotto = testoPdf.slice(0, 8000);

  const response = await fetch(LM_STUDIO_URL, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      temperature: 0.0,
      messages: [
        { role: 'system', content: promptSistema },
        { role: 'user', content: `File: ${nomeFile}\n\nTesto bolletta:\n${testoRidotto}` }
      ]
    })
  });

  if (!response.ok) {
    const dettaglio = await response.text();
    throw new Error(`HTTP ${response.status} - ${dettaglio}`);
  }

  const data = await response.json();
  let contenuto = data.choices[0].message.content.trim();
  contenuto = contenuto.replace(/```json\s*/i, '').replace(/```\s*$/, '');
  return JSON.parse(contenuto);
}

async function main() {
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

      const estratto = await analizzaTestoConGemma(file, pdfData.text);

      risultati.push({
        File: file,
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
  console.log(risultati);

  fs.mkdirSync(CARTELLA_OUTPUT, { recursive: true });
  const timestamp = new Date().toISOString().replace(/[:.]/g, '-');
  const percorsoOutput = path.join(CARTELLA_OUTPUT, `risultati-${timestamp}.json`);
  fs.writeFileSync(percorsoOutput, JSON.stringify(risultati, null, 2), 'utf8');
  console.log(`\nRisultati salvati in: ${percorsoOutput}`);
}

main();

# Copertura archivio Lavoro.numbers

Verifica finale del 21 giugno 2026.

| Area dell’archivio | Copertura GardenOps |
|---|---|
| Clienti e contatti | Completa |
| Interventi datati e note | Completa |
| Ore, costi e tariffe collaboratori | Completa |
| Materiali, vivaio, servizi esterni e ricarichi | Completa |
| Prezzo concordato e calcolo dell’utile | Completa |
| Uso e addebito attrezzature | Completa |
| Fatture annuali, invio, scadenze e pagamenti | Completa |
| Crediti da riscuotere e fatture scadute | Completa |
| Note di credito e PDF fattura | Completa |
| Preventivi/progetti, costi reali e stati | Completa |
| Acconti e residuo dei progetti | Completa |
| Proiezioni fiscali 12,75%, 14% e 30% | Completa |
| Fatture fornitori e uscite | Completa |
| Lavori ricorrenti | Completa |
| Compensi collaboratori maturati/pagati | Completa |
| Modifica ed eliminazione dei record | Completa |
| Backup e ripristino | Completa, formato JSON versione 6 |
| Trasferimento iPhone/iPad senza CloudKit | Bidirezionale, automatico e cifrato sulla stessa Wi‑Fi; backup automatico e AirDrop/File come fallback |
| Importazione storica | CSV su tutte le piattaforme; `.numbers` diretto su Mac |
| Sincronizzazione | CloudKit automatico quando consentito dalla firma; fallback locale |

## QA manuale: tariffe ore/giornate e snapshot

Da eseguire su iPhone, iPad e macOS dopo una build locale.

| Caso | Passi | Risultato atteso |
|---|---|---|
| Attrezzatura a ore | Crea attrezzatura `Motosega`, addebito `A ore`, tariffa 15. Aggiungi a un intervento con 3 ore. | Totale attrezzatura 45 e dettaglio conto `Motosega: 3 ore × 15€`. |
| Attrezzatura a giornata | Crea attrezzatura `Biotrituratore`, addebito `A giornata`, tariffa 80. Aggiungi a un intervento con 1 giornata. | Totale attrezzatura 80 e dettaglio conto `Biotrituratore: 1 giornata × 80€`. |
| Servizio a ore | In Servizi e tariffe crea `Taglio erba`, `A ore`, tariffa 25. Crea intervento, seleziona il servizio e registra 4 ore. | La form mostra `Tariffa suggerita` 25€/h e `Totale suggerito` 100€; il prezzo concordato suggerito e 100€. |
| Servizio a giornata | In Servizi e tariffe crea `Manutenzione`, `A giornata`, tariffa 250. Crea intervento e seleziona il servizio. | La form mostra `Tariffa suggerita` 250€/giorno e `Totale suggerito` 250€. |
| Ripristino sostitutivo | Esporta backup, modifica cataloghi e interventi, poi usa `Ripristina sostituendo tutto` e conferma. | Tutti i valori tornano esattamente al backup esportato, inclusi unita catalogo, tariffe e snapshot interventi. |
| Import additivo | Importa lo stesso backup con `Importa aggiungendo ai dati esistenti`. | I record gia presenti non vengono sovrascritti; vengono aggiunti solo record non presenti. |
| Snapshot nome attrezzatura | Crea conto con `Biotrituratore`, poi rinomina o elimina la voce catalogo. | Intervento, conto e PDF continuano a mostrare `Biotrituratore` per lo storico. |
| PDF multilinea attrezzature | Crea conto con `Biotrituratore` e `Motosega`, genera PDF. | Entrambe le righe attrezzatura appaiono su righe separate nel PDF. |

## Verifiche tecniche

- Build macOS: superata.
- Build iPhone/iPad Simulator: superata.
- Avvio macOS e migrazione dell’archivio SwiftData esistente: superati.
- Esportazione diretta del file `Lavoro .numbers`: superata, 36 tabelle CSV rilevate.

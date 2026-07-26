# GardenOps Manual Regression QA

Use this checklist after accounting or document-export changes. Record device, build date, and notes for each run.

## Collaboratori e titolare

- [ ] Hourly collaborator: worked hours x internal hourly cost = collaborator cost; worked hours x selling rate = client charge.
- [ ] Daily collaborator full day: collaborator cost equals daily rate even if hours are empty.
- [ ] Daily collaborator half day: collaborator cost equals daily rate / 2.
- [ ] Daily collaborator custom amount: collaborator cost equals custom amount, never selling rate.
- [ ] Daily collaborator, one intervention on a date: daily matured amount equals one daily rate.
- [ ] Daily collaborator, two interventions on the same date: daily matured amount still equals one daily rate, not two.
- [ ] Daily collaborator, three interventions on the same date: daily matured amount still equals one daily rate, not three.
- [ ] Daily collaborator on two different dates: total matured amount equals one daily rate per date.
- [ ] Daily collaborator custom amount: a manual daily override is preserved once for the date, not once per intervention.
- [ ] Daily collaborator allocation: intervention profitability splits the daily amount across same-day interventions and the rounded allocations sum exactly to the daily amount.
- [ ] Titolare: show Valore lavoro titolare, Costo interno titolare, and Margine titolare separately.
- [ ] Titolare: no collaborator saldo da pagare is generated.

## Spese, materiali, attrezzature

- [ ] Billable material with markup: client charge and profit match raw cost plus markup.
- [ ] Non-billable expense: client charge is 0 and internal cost remains visible.
- [ ] Hourly equipment: quantity x hourly rate appears in intervention, conto, fattura, and PDF.
- [ ] Daily equipment: quantity x daily rate appears in intervention, conto, fattura, and PDF.
- [ ] Equipment snapshot: renaming or deleting catalog item does not change old intervention/document text.
- [ ] Service snapshot: changing service catalog later does not change saved intervention pricing.

## Incassi, conto, fattura

- [ ] Partial client incasso: residual amount is correct in intervention and Da riscuotere.
- [ ] Multiple incassi on same intervention: totals and payment status update without duplication.
- [ ] Acconto superiore a una giornata: selezionando anche la giornata successiva, l'eccedenza viene applicata al suo costo e non viene persa.
- [ ] Conto unpaid: appears as real amount to collect.
- [ ] Conto paid: does not appear in Da riscuotere and appears in Da documentare if no fiscal document exists.
- [ ] Fattura generated from paid Conto: Fatturato increases, Incassato does not duplicate, Da documentare is cleared.
- [ ] Manual unpaid Fattura: appears under Crediti fatturati aperti.
- [ ] Manual paid Fattura: does not appear in Da riscuotere.
- [ ] Da riscuotere totals: Crediti fatturati aperti + Interventi non documentati da incassare = Totale da riscuotere.
- [ ] Da documentare totals: paid interventions/paid conti without fiscal invoice appear here only.

## Contabilità per cassa e note di credito

- [ ] Fattura emessa in 2025 and paid in 2026: appears in Report 2026 under "Incassato da fatture anni precedenti", grouped by 2025.
- [ ] Fattura emessa in 2026 and paid in 2026: appears in Report 2026 under "Incassato da fatture 2026".
- [ ] Fattura emessa in 2026 and unpaid: increases "Fatture emesse 2026" and "Crediti aperti fatture 2026", but not "Totale incassato fiscale 2026".
- [ ] Partial payments across two years: each payment is counted only in its own payment year and the residual stays correct.
- [ ] Paid Conto converted to Fattura: fiscal incasso appears once on the generated Fattura payment date; the original Conto does not duplicate "Incassato fiscale".
- [ ] Nota di credito linked to unpaid or partially paid Fattura: reduces fatturato netto and open credit / residuo.
- [ ] Nota di credito linked to paid Fattura: appears as a negative adjustment/refund row and does not duplicate incassi.
- [ ] Fatture list filters: Emesse nell’anno, Incassate nell’anno, anni precedenti incassate nell’anno, Non pagate, Parzialmente pagate, and Note di credito all return the expected rows.
- [ ] Client Detail "Contabilità per cassa" matches the same customer rows/totals shown in Report for the current year.

## Backup, restore, imports

- [ ] Backup export includes service catalog, equipment catalog, rates, billing units, and intervention snapshots.
- [ ] Restore replacing all returns catalog and snapshots exactly to backup state.
- [ ] Additive import does not duplicate existing services, equipment, jobs, invoices, payments, or snapshots.
- [ ] Annual plans backup/restore: plans, plan items, contract pricing rules, active state, and generated intervention links survive restore.
- [ ] Annual plans additive import: importing the same backup again does not duplicate plans, plan items, pricing rules, or generated links.
- [ ] Annual plan table import: pasted rows `client; date; service; notes; priceMode; amount` create editable clients/services/planned items.

## Piani annuali

- [ ] Create an annual plan for a client.
- [ ] Add Taglio on 1 March and 15 March.
- [ ] Matrix view shows client rows, 1st/15th date columns, and colored service labels.
- [ ] List view filters by month, client, and service.
- [ ] Generate March interventions and verify they appear in Calendar and Interventi as planned jobs.
- [ ] Generate March again and verify no duplicate intervention is created from the same plan item.
- [ ] Complete one generated intervention and verify Client Detail updates generated/completed/remaining counts.
- [ ] Delete a generated intervention and verify the plan item remains visible as "Intervento eliminato" or can be generated again.
- [ ] Verify annual plan items do not affect accounting until converted into real interventions.

## UI stress and exports

- [ ] iPad form stress test: create/edit long Nuovo intervento with collaborators, expenses, equipment, incassi, and notes.
- [ ] Nuovo intervento draft autosave: force-close during edit, reopen, recover draft, then save successfully.
- [ ] Client CSV export: sections are separated; incassi documento and incassi intervento do not double-count the same money.
- [ ] Client CSV export: includes a "Piano annuale" section with planned/generated/skipped/completed items.
- [ ] Conto PDF: visible "Documento non fiscale / Conto di cortesia" note.
- [ ] Conto/Fattura PDF: table shows Voce, Qta, Prezzo, Totale for customer charges.

## Final screen consistency

- [ ] Report
- [ ] Dashboard / Panoramica
- [ ] Client Detail
- [ ] Fatture list
- [ ] Da riscuotere
- [ ] Da documentare
- [ ] Collaboratori
- [ ] Backup export
- [ ] Restore
- [ ] Client CSV export
# Sincronizzazione record-level

## Merge incrociato iPad/iPhone

1. Sincronizzare due dispositivi con lo stesso archivio.
2. Su iPad creare almeno due fatture.
3. Su iPhone modificare un cliente diverso.
4. Attendere il collegamento Wi‑Fi e aprire l’anteprima su entrambi.
5. Verificare che compaia **Unisci dati — consigliato**.
6. Applicare l’unione su entrambi i dispositivi.
7. Verificare che entrambi contengano le nuove fatture e la modifica cliente.

## Conflitto concorrente

1. Dopo una sincronizzazione, modificare lo stesso cliente su entrambi i dispositivi senza collegarli.
2. Ricollegarli.
3. Verificare che il cliente sia indicato come conflitto e che **Unisci dati** resti disabilitato finché non si sceglie una versione.
4. Risolvere il conflitto, applicare e verificare la stessa versione su entrambi.

## Tombstone e backup

1. Dopo una sincronizzazione, eliminare un record su un dispositivo e modificarlo sull’altro.
2. Verificare che l’eliminazione non avvenga in silenzio e che il caso concorrente richieda risoluzione.
3. Applicare una sincronizzazione.
4. Verificare in Application Support `GardenOps/SyncBackups` la presenza di un JSON con `backupId`, `date`, `deviceId`, `deviceName` e reason `backup before sync`.

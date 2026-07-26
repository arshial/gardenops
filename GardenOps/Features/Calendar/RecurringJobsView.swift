import SwiftData
import SwiftUI

struct RecurringJobsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \RecurringJob.nextDate) private var recurringJobs: [RecurringJob]
    @State private var showingNew = false
    @State private var showingRecurringGuide = false
    @State private var deletionError: String?

    var body: some View {
        Group {
            if recurringJobs.isEmpty {
                EmptyState(
                    title: "Nessuna manutenzione ricorrente",
                    message: "Crea un programma periodico per non dimenticare i prossimi interventi.",
                    symbol: "arrow.triangle.2.circlepath",
                    actionTitle: "Nuova ricorrenza",
                    action: { showingNew = true }
                )
            } else {
                List {
                    ForEach(recurringJobs) { recurring in
                        NavigationLink {
                            RecurringJobDetailDestination(recurringID: recurring.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(recurring.title).fontWeight(.medium)
                                Text("\(recurring.client?.name ?? "Cliente") · \(recurring.frequency.title)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text("Prossima: \(AppFormat.date(recurring.nextDate))")
                                    .font(.caption)
                                    .foregroundStyle(recurring.isActive ? .blue : .secondary)
                            }
                        }
                    }
                    .onDelete { offsets in
                        deleteRecurringJobs(offsets.compactMap { recurringJobs[safe: $0]?.id })
                    }
                }
            }
        }
        .navigationTitle("Ricorrenze")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showingRecurringGuide = true
                } label: {
                    Label("Come funziona Ricorrenze", systemImage: "info.circle")
                }

                Button {
                    showingNew = true
                } label: {
                    Label("Nuova ricorrenza", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingNew) {
            NewRecurringJobView()
        }
        .sheet(isPresented: $showingRecurringGuide) {
            RecurringJobsGuideView()
        }
        .alert("Eliminazione non riuscita", isPresented: Binding(
            get: { deletionError != nil },
            set: { if !$0 { deletionError = nil } }
        )) {
            Button("OK") { deletionError = nil }
        } message: {
            Text(deletionError ?? "")
        }
    }

    private func deleteRecurringJobs(_ ids: [UUID]) {
        guard !ids.isEmpty else { return }
        do {
            try modelContext.save()
        } catch {
            deletionError = "Impossibile preparare l’eliminazione: \(error.localizedDescription)"
            return
        }
        let deletionActor = RecordDeletionActor(modelContainer: modelContext.container)
        Task {
            do {
                for id in ids {
                    _ = try await deletionActor.deleteRecurringJob(id: id)
                }
                modelContext.processPendingChanges()
            } catch {
                deletionError = "Le ricorrenze non sono state eliminate: \(error.localizedDescription)"
            }
        }
    }
}

private struct RecurringJobDetailDestination: View {
    @Query private var recurringJobs: [RecurringJob]

    init(recurringID: UUID) {
        _recurringJobs = Query(filter: #Predicate<RecurringJob> { $0.id == recurringID })
    }

    var body: some View {
        if let recurring = recurringJobs.first {
            RecurringJobDetailView(recurring: recurring)
        } else {
            ContentUnavailableView(
                "Ricorrenza non disponibile",
                systemImage: "arrow.triangle.2.circlepath",
                description: Text("La ricorrenza non è più presente nell’archivio locale.")
            )
        }
    }
}

private struct RecurringJobsGuideView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Guida Ricorrenze", systemImage: "arrow.triangle.2.circlepath")
                            .font(.headline)
                            .foregroundStyle(Color.accentColor)

                        Text("Le ricorrenze sono programmi periodici per manutenzioni e lavori ripetuti. Non sono ancora interventi veri: diventano interventi quando li converti dal Calendario nella data prevista.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                RecurringGuideSection(title: "Elenco", rows: [
                    RecurringGuideRow(
                        title: "Titolo",
                        explanation: "Nome del lavoro ricorrente, per esempio taglio prato, manutenzione siepi o controllo irrigazione."
                    ),
                    RecurringGuideRow(
                        title: "Cliente",
                        explanation: "Cliente collegato alla ricorrenza. Viene copiato anche nell'intervento creato dal calendario."
                    ),
                    RecurringGuideRow(
                        title: "Frequenza",
                        explanation: "Indica ogni quanto il lavoro deve tornare: settimanale, ogni due settimane, mensile, stagionale o personalizzata."
                    ),
                    RecurringGuideRow(
                        title: "Prossima",
                        explanation: "Data della prossima occorrenza. Le ricorrenze sono ordinate proprio da questa data."
                    ),
                    RecurringGuideRow(
                        title: "Colore della prossima data",
                        explanation: "La prossima data e blu quando la ricorrenza e attiva; diventa piu neutra quando e disattivata."
                    )
                ])

                RecurringGuideSection(title: "Nuova ricorrenza", rows: [
                    RecurringGuideRow(
                        title: "Cliente",
                        explanation: "E obbligatorio scegliere un cliente attivo. Senza cliente la ricorrenza non viene salvata."
                    ),
                    RecurringGuideRow(
                        title: "Servizio",
                        explanation: "E opzionale. Se scegli un servizio e il titolo e vuoto, l'app usa automaticamente il nome del servizio come titolo."
                    ),
                    RecurringGuideRow(
                        title: "Titolo",
                        explanation: "E obbligatorio. Deve descrivere in modo chiaro cosa andra fatto ogni volta."
                    ),
                    RecurringGuideRow(
                        title: "Prossima data",
                        explanation: "Prima data in cui la ricorrenza comparira nel Calendario."
                    ),
                    RecurringGuideRow(
                        title: "Note",
                        explanation: "Dettagli operativi da ricordare. Quando converti la ricorrenza in intervento, le note vengono copiate."
                    )
                ])

                RecurringGuideSection(title: "Frequenze", rows: [
                    RecurringGuideRow(
                        title: "Settimanale",
                        explanation: "Dopo la conversione in intervento, la prossima data avanza di 1 settimana."
                    ),
                    RecurringGuideRow(
                        title: "Ogni due settimane",
                        explanation: "Dopo la conversione, la prossima data avanza di 2 settimane."
                    ),
                    RecurringGuideRow(
                        title: "Mensile",
                        explanation: "Dopo la conversione, la prossima data avanza di 1 mese."
                    ),
                    RecurringGuideRow(
                        title: "Stagionale",
                        explanation: "Dopo la conversione, la prossima data avanza di 3 mesi."
                    ),
                    RecurringGuideRow(
                        title: "Personalizzata",
                        explanation: "Serve per un promemoria speciale. Dopo la conversione, la ricorrenza viene disattivata."
                    )
                ])

                RecurringGuideSection(title: "Dettaglio", rows: [
                    RecurringGuideRow(
                        title: "Modifica titolo",
                        explanation: "Aggiorna il nome della ricorrenza in qualsiasi momento."
                    ),
                    RecurringGuideRow(
                        title: "Cambia frequenza",
                        explanation: "Modifica il ritmo futuro della manutenzione. Il cambiamento viene usato alle prossime conversioni."
                    ),
                    RecurringGuideRow(
                        title: "Prossima data",
                        explanation: "Puoi correggerla manualmente se devi anticipare o rimandare il prossimo appuntamento."
                    ),
                    RecurringGuideRow(
                        title: "Attiva",
                        explanation: "Quando e disattivata, la ricorrenza resta nello storico ma non compare nel Calendario come prossima attivita."
                    ),
                    RecurringGuideRow(
                        title: "Note",
                        explanation: "Usale per istruzioni fisse, accessi, materiali o preferenze del cliente."
                    )
                ])

                RecurringGuideSection(title: "Calendario", rows: [
                    RecurringGuideRow(
                        title: "Comparsa nel calendario",
                        explanation: "Una ricorrenza attiva compare nel Calendario nel giorno della sua prossima data, evidenziata come ricorrenza."
                    ),
                    RecurringGuideRow(
                        title: "Crea intervento",
                        explanation: "Dal Calendario puoi premere Crea intervento: l'app genera un intervento pianificato con cliente, servizio, titolo e note della ricorrenza."
                    ),
                    RecurringGuideRow(
                        title: "Avanzamento automatico",
                        explanation: "Dopo la creazione dell'intervento, la prossima data viene spostata automaticamente in base alla frequenza."
                    ),
                    RecurringGuideRow(
                        title: "Intervento separato",
                        explanation: "L'intervento creato ha poi il suo dettaglio, stato, spese, collaboratori, attrezzature e flusso di fatturazione."
                    )
                ])

                RecurringGuideSection(title: "Azioni", rows: [
                    RecurringGuideRow(
                        title: "Nuova ricorrenza",
                        explanation: "Apre il modulo per creare un nuovo programma periodico."
                    ),
                    RecurringGuideRow(
                        title: "Apri una riga",
                        explanation: "Entra nel dettaglio per modificare frequenza, prossima data, stato attivo e note."
                    ),
                    RecurringGuideRow(
                        title: "Elimina",
                        explanation: "Scorri una ricorrenza per cancellarla. Gli interventi gia creati da quella ricorrenza restano separati."
                    )
                ])
            }
            .navigationTitle("Guida Ricorrenze")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fine") { dismiss() }
                }
            }
        }
    }
}

private struct RecurringGuideSection: View {
    let title: String
    let rows: [RecurringGuideRow]

    var body: some View {
        Section(title) {
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 4) {
                    Text(row.title)
                        .font(.subheadline.weight(.semibold))
                    Text(row.explanation)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 3)
            }
        }
    }
}

private struct RecurringGuideRow: Identifiable {
    let id = UUID()
    let title: String
    let explanation: String
}

private struct RecurringJobDetailView: View {
    @Bindable var recurring: RecurringJob

    var body: some View {
        Form {
            TextField("Titolo", text: $recurring.title)
            Picker("Frequenza", selection: Binding(
                get: { recurring.frequency },
                set: { recurring.frequency = $0 }
            )) {
                ForEach(RecurrenceFrequency.allCases) { frequency in
                    Text(frequency.title).tag(frequency)
                }
            }
            DatePicker("Prossima data", selection: $recurring.nextDate, displayedComponents: .date)
            Toggle("Attiva", isOn: $recurring.isActive)
            TextField("Note", text: $recurring.notes, axis: .vertical)
        }
        .navigationTitle(recurring.title)
    }
}

private struct NewRecurringJobView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Client.name) private var clients: [Client]
    @Query(sort: \ServiceType.name) private var services: [ServiceType]
    @State private var clientID: UUID?
    @State private var serviceID: UUID?
    @State private var title = ""
    @State private var frequency: RecurrenceFrequency = .monthly
    @State private var nextDate = Date.now
    @State private var notes = ""

    var body: some View {
        NavigationStack {
            Form {
                Picker("Cliente", selection: $clientID) {
                    Text("Seleziona").tag(nil as UUID?)
                    ForEach(clients.filter(\.isActive)) { client in
                        Text(client.name).tag(client.id as UUID?)
                    }
                }
                Picker("Servizio", selection: $serviceID) {
                    Text("Nessuno").tag(nil as UUID?)
                    ForEach(services.filter(\.isActive)) { service in
                        Text(service.name).tag(service.id as UUID?)
                    }
                }
                .onChange(of: serviceID) {
                    if title.isEmpty, let service = services.first(where: { $0.id == serviceID }) {
                        title = service.name
                    }
                }
                TextField("Titolo", text: $title)
                Picker("Frequenza", selection: $frequency) {
                    ForEach(RecurrenceFrequency.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                DatePicker("Prossima data", selection: $nextDate, displayedComponents: .date)
                TextField("Note", text: $notes, axis: .vertical)
            }
            .navigationTitle("Nuova ricorrenza")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        let cleanTitle = title.trimmingCharacters(in: .whitespaces)
                        guard !cleanTitle.isEmpty, let client = clients.first(where: { $0.id == clientID }) else { return }
                        modelContext.insert(RecurringJob(
                            client: client,
                            serviceType: services.first { $0.id == serviceID },
                            title: cleanTitle,
                            frequency: frequency,
                            nextDate: nextDate,
                            notes: notes
                        ))
                        dismiss()
                    }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 420, minHeight: 470)
    }
}

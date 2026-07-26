import SwiftData
import SwiftUI

struct ProjectsView: View {
    @Query(sort: \Project.startDate, order: .reverse) private var projects: [Project]
    @State private var showingNewProject = false
    @State private var showingProjectsGuide = false

    var body: some View {
        Group {
            if projects.isEmpty {
                EmptyState(
                    title: "Nessun progetto",
                    message: "Qui puoi gestire i lavori più grandi e articolati per i clienti.",
                    symbol: "hammer",
                    actionTitle: "Nuovo progetto",
                    action: { showingNewProject = true }
                )
            } else {
                List(projects) { project in
                    NavigationLink {
                        ProjectDetailDestination(projectID: project.id)
                    } label: {
                        ViewThatFits(in: .horizontal) {
                            HStack {
                                projectIdentity(project)
                                Spacer(minLength: 10)
                                StatusBadge(status: project.status)
                            }

                            VStack(alignment: .leading, spacing: 7) {
                                projectIdentity(project)
                                StatusBadge(status: project.status)
                            }
                        }
                        .padding(.vertical, 5)
                    }
                }
            }
        }
        .navigationTitle("Progetti")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showingProjectsGuide = true
                } label: {
                    Label("Come funziona Progetti", systemImage: "info.circle")
                }

                Button {
                    showingNewProject = true
                } label: {
                    Label("Nuovo progetto", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingNewProject) {
            NewProjectView()
        }
        .sheet(isPresented: $showingProjectsGuide) {
            ProjectsGuideView()
        }
    }

    private func projectIdentity(_ project: Project) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(project.title)
                .fontWeight(.medium)
                .lineLimit(2)
            Text(project.client?.name ?? "Nessun cliente")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ProjectsGuideView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Guida Progetti", systemImage: "hammer")
                            .font(.headline)
                            .foregroundStyle(Color.accentColor)

                        Text("I progetti servono per lavori grandi o articolati, divisi in piu voci, con costi, prezzi concordati, acconti e stato di avanzamento.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                ProjectsGuideSection(title: "Elenco", rows: [
                    ProjectsGuideRow(
                        title: "Titolo",
                        explanation: "Nome del progetto, per esempio rifacimento giardino, impianto irrigazione o manutenzione straordinaria."
                    ),
                    ProjectsGuideRow(
                        title: "Cliente",
                        explanation: "Cliente collegato al progetto. Se manca, il progetto resta comunque salvato ma senza riferimento cliente."
                    ),
                    ProjectsGuideRow(
                        title: "Stato",
                        explanation: "Mostra il punto del flusso: Pianificato, In corso, Completato, Fatturato, Pagato o Annullato."
                    ),
                    ProjectsGuideRow(
                        title: "Ordinamento",
                        explanation: "I progetti sono ordinati dalla data di inizio piu recente alla piu vecchia."
                    )
                ])

                ProjectsGuideSection(title: "Nuovo progetto", rows: [
                    ProjectsGuideRow(
                        title: "Cliente",
                        explanation: "Scegli un cliente attivo se il progetto e legato a una scheda cliente."
                    ),
                    ProjectsGuideRow(
                        title: "Titolo",
                        explanation: "Campo obbligatorio. Senza titolo il progetto non viene salvato."
                    ),
                    ProjectsGuideRow(
                        title: "Descrizione",
                        explanation: "Usala per descrivere l'obiettivo generale, i lavori inclusi o le condizioni concordate."
                    ),
                    ProjectsGuideRow(
                        title: "Data inizio",
                        explanation: "Data da cui parte il progetto. Incide sull'ordinamento della lista."
                    )
                ])

                ProjectsGuideSection(title: "Dettaglio", rows: [
                    ProjectsGuideRow(
                        title: "Titolo e descrizione",
                        explanation: "Puoi modificarli direttamente nel dettaglio per mantenere aggiornato il progetto."
                    ),
                    ProjectsGuideRow(
                        title: "Cliente",
                        explanation: "Puoi cambiare o rimuovere il cliente collegato anche dopo la creazione."
                    ),
                    ProjectsGuideRow(
                        title: "Data inizio",
                        explanation: "Serve come riferimento operativo e per l'ordinamento."
                    ),
                    ProjectsGuideRow(
                        title: "Stato progetto",
                        explanation: "Tiene traccia dell'avanzamento generale del progetto, separato dallo stato delle singole voci."
                    )
                ])

                ProjectsGuideSection(title: "Riepilogo economico", rows: [
                    ProjectsGuideRow(
                        title: "Costo",
                        explanation: "Somma dei costi reali inseriti nelle voci del progetto."
                    ),
                    ProjectsGuideRow(
                        title: "Prezzo",
                        explanation: "Somma dei prezzi concordati, cioe gli importi che vuoi addebitare al cliente per le voci."
                    ),
                    ProjectsGuideRow(
                        title: "Utile",
                        explanation: "Differenza tra prezzo concordato e costo reale. Se il costo supera il prezzo, il margine diventa negativo."
                    )
                ])

                ProjectsGuideSection(title: "Voci del progetto", rows: [
                    ProjectsGuideRow(
                        title: "Voce",
                        explanation: "Una parte del progetto: materiale, fase di lavoro, servizio esterno, area del giardino o attivita specifica."
                    ),
                    ProjectsGuideRow(
                        title: "Costo previsto",
                        explanation: "Stima iniziale del costo. Serve come confronto con il costo reale, ma non entra nel riepilogo economico principale."
                    ),
                    ProjectsGuideRow(
                        title: "Costo reale",
                        explanation: "Quanto quella voce e costata davvero. Entra nel totale costo del progetto."
                    ),
                    ProjectsGuideRow(
                        title: "Prezzo",
                        explanation: "Importo concordato con il cliente per quella voce. Entra nel totale prezzo del progetto."
                    ),
                    ProjectsGuideRow(
                        title: "Stato voce",
                        explanation: "Permette di seguire ogni voce separatamente: pianificata, in corso, completata, fatturata, pagata o annullata."
                    )
                ])

                ProjectsGuideSection(title: "Acconti", rows: [
                    ProjectsGuideRow(
                        title: "Incassato",
                        explanation: "Somma di tutti gli acconti registrati sul progetto."
                    ),
                    ProjectsGuideRow(
                        title: "Residuo progetto",
                        explanation: "Quanto resta da incassare: prezzo totale del progetto meno acconti registrati. Non scende sotto zero."
                    ),
                    ProjectsGuideRow(
                        title: "Registra acconto",
                        explanation: "Aggiunge data, importo e note dell'incasso parziale ricevuto dal cliente."
                    ),
                    ProjectsGuideRow(
                        title: "Note acconto",
                        explanation: "Usale per indicare metodo, causale o riferimento del pagamento ricevuto."
                    )
                ])

                ProjectsGuideSection(title: "Azioni", rows: [
                    ProjectsGuideRow(
                        title: "Aggiungi voce",
                        explanation: "Crea una nuova parte del progetto con costi e prezzo concordato."
                    ),
                    ProjectsGuideRow(
                        title: "Modifica rapida",
                        explanation: "Nel dettaglio puoi cambiare direttamente testi, importi, date, stati e acconti."
                    ),
                    ProjectsGuideRow(
                        title: "Elimina righe",
                        explanation: "Scorri una voce o un acconto per eliminarli dal progetto."
                    ),
                    ProjectsGuideRow(
                        title: "Elimina progetto",
                        explanation: "Il pulsante cestino cancella il progetto. Usalo solo quando non ti serve piu lo storico del lavoro."
                    )
                ])
            }
            .navigationTitle("Guida Progetti")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fine") { dismiss() }
                }
            }
        }
    }
}

private struct ProjectsGuideSection: View {
    let title: String
    let rows: [ProjectsGuideRow]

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

private struct ProjectsGuideRow: Identifiable {
    let id = UUID()
    let title: String
    let explanation: String
}

private struct ProjectDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Client.name) private var clients: [Client]
    @Bindable var project: Project
    @State private var showingNewItem = false
    @State private var showingDeposit = false
    @State private var showingDeleteConfirmation = false
    @State private var isDeleting = false
    @State private var cachedTitle = "Progetto"
    @State private var deletionError: String?

    private var financials: (cost: Decimal, charged: Decimal, profit: Decimal) {
        PricingService.projectFinancials(for: project)
    }

    var body: some View {
        Group {
            if isDeleting {
                ProgressView("Eliminazione in corso…")
            } else {
                detailContent
            }
        }
        .navigationTitle(isDeleting ? cachedTitle : project.title)
        .onAppear {
            cachedTitle = project.title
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

    private var detailContent: some View {
        List {
            Section {
                TextField("Titolo", text: $project.title)
                Picker("Cliente", selection: Binding(
                    get: { project.client?.id },
                    set: { id in project.client = clients.first { $0.id == id } }
                )) {
                    Text("Nessuno").tag(nil as UUID?)
                    ForEach(clients) { client in
                        Text(client.name).tag(client.id as UUID?)
                    }
                }
                TextField("Descrizione", text: $project.projectDescription, axis: .vertical)
                DatePicker("Data inizio", selection: $project.startDate, displayedComponents: .date)
                Picker("Stato", selection: Binding(
                    get: { project.status },
                    set: { project.status = $0 }
                )) {
                    ForEach(ProjectStatus.allCases) { status in
                        Text(status.title).tag(status)
                    }
                }
            }
            Section("Riepilogo economico") {
                FinancialSummaryView(
                    cost: financials.cost,
                    charged: financials.charged,
                    profit: financials.profit
                )
            }
            Section("Voci del progetto") {
                ForEach(project.items) { item in
                    @Bindable var item = item
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Voce", text: $item.title)
                            .fontWeight(.medium)
                        TextField("Descrizione", text: $item.itemDescription, axis: .vertical)
                        TextField("Costo previsto", value: $item.estimatedCost, format: .currency(code: AppFormat.currencyCode))
                            .decimalInputStyle()
                        TextField("Costo reale", value: $item.realCost, format: .currency(code: AppFormat.currencyCode))
                            .decimalInputStyle()
                        TextField("Prezzo", value: $item.chargedAmount, format: .currency(code: AppFormat.currencyCode))
                            .decimalInputStyle()
                        Picker("Stato voce", selection: Binding(
                            get: { item.status },
                            set: { item.status = $0 }
                        )) {
                            ForEach(ProjectStatus.allCases) { status in
                                Text(status.title).tag(status)
                            }
                        }
                    }
                }
                .onDelete { offsets in
                    let items = project.items
                    let itemsToDelete = offsets.compactMap { items[safe: $0] }
                    for item in itemsToDelete {
                        project.items.removeAll { $0.id == item.id }
                        modelContext.delete(item)
                    }
                }
                Button {
                    showingNewItem = true
                } label: {
                    Label("Aggiungi voce", systemImage: "plus.circle")
                }
            }
            Section("Acconti") {
                LabeledValue(
                    label: "Incassato",
                    value: AppFormat.currency(PricingService.projectDeposits(project)),
                    symbol: "banknote"
                )
                LabeledValue(
                    label: "Residuo progetto",
                    value: AppFormat.currency(max(0, financials.charged - PricingService.projectDeposits(project))),
                    symbol: "hourglass"
                )
                ForEach(project.deposits.sorted { $0.date > $1.date }) { deposit in
                    @Bindable var deposit = deposit
                    VStack(alignment: .leading) {
                        DatePicker("Data", selection: $deposit.date, displayedComponents: .date)
                        TextField("Importo", value: $deposit.amount, format: .currency(code: AppFormat.currencyCode))
                            .decimalInputStyle()
                        TextField("Note", text: $deposit.notes)
                    }
                }
                .onDelete { offsets in
                    let sorted = project.deposits.sorted { $0.date > $1.date }
                    let depositsToDelete = offsets.compactMap { sorted[safe: $0] }
                    for deposit in depositsToDelete {
                        project.deposits.removeAll { $0.id == deposit.id }
                        modelContext.delete(deposit)
                    }
                }
                Button {
                    showingDeposit = true
                } label: {
                    Label("Registra acconto", systemImage: "plus.circle")
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .destructiveAction) {
                Button(role: .destructive) {
                    showingDeleteConfirmation = true
                } label: {
                    Label("Elimina progetto", systemImage: "trash")
                }
            }
        }
        .sheet(isPresented: $showingNewItem) {
            NewProjectItemView(project: project)
        }
        .sheet(isPresented: $showingDeposit) {
            NewProjectDepositView(project: project)
        }
        .alert("Eliminare progetto?", isPresented: $showingDeleteConfirmation) {
            Button("Annulla", role: .cancel) {}
            Button("Elimina progetto", role: .destructive) {
                deleteProject()
            }
        } message: {
            Text("Il progetto “\(cachedTitle)” verrà eliminato.")
        }
    }

    @MainActor
    private func deleteProject() {
        let projectID = project.id
        cachedTitle = project.title
        do {
            try modelContext.save()
        } catch {
            deletionError = "Impossibile preparare l’eliminazione: \(error.localizedDescription)"
            return
        }
        isDeleting = true
        let deletionActor = RecordDeletionActor(modelContainer: modelContext.container)
        Task {
            do {
                _ = try await deletionActor.deleteProject(id: projectID)
                modelContext.processPendingChanges()
                dismiss()
            } catch {
                isDeleting = false
                deletionError = "Il progetto non è stato eliminato. I dati sono rimasti invariati: \(error.localizedDescription)"
            }
        }
    }
}

private struct ProjectDetailDestination: View {
    @Query private var projects: [Project]

    init(projectID: UUID) {
        _projects = Query(filter: #Predicate<Project> { $0.id == projectID })
    }

    var body: some View {
        if let project = projects.first {
            ProjectDetailView(project: project)
        } else {
            ContentUnavailableView(
                "Progetto non disponibile",
                systemImage: "hammer.circle",
                description: Text("Il progetto non è più presente nell’archivio locale.")
            )
        }
    }
}

private struct NewProjectDepositView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    let project: Project
    @State private var date = Date.now
    @State private var amount: Decimal?
    @State private var notes = ""

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Data", selection: $date, displayedComponents: .date)
                TextField("Importo", value: $amount, format: .currency(code: AppFormat.currencyCode))
                    .decimalInputStyle()
                TextField("Note", text: $notes)
            }
            .navigationTitle("Nuovo acconto")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        guard let amount, amount > 0 else { return }
                        let deposit = ProjectDeposit(project: project, date: date, amount: amount, notes: notes)
                        modelContext.insert(deposit)
                        project.deposits.append(deposit)
                        dismiss()
                    }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 390, minHeight: 300)
    }
}

private struct NewProjectView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Client.name) private var clients: [Client]
    @State private var clientID: UUID?
    @State private var title = ""
    @State private var description = ""
    @State private var startDate = Date.now

    var body: some View {
        NavigationStack {
            Form {
                Picker("Cliente", selection: $clientID) {
                    Text("Seleziona").tag(nil as UUID?)
                    ForEach(clients.filter(\.isActive)) { client in
                        Text(client.name).tag(client.id as UUID?)
                    }
                }
                TextField("Titolo", text: $title)
                TextField("Descrizione", text: $description, axis: .vertical)
                DatePicker("Data inizio", selection: $startDate, displayedComponents: .date)
            }
            .navigationTitle("Nuovo progetto")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        let cleanTitle = title.trimmingCharacters(in: .whitespaces)
                        guard !cleanTitle.isEmpty else { return }
                        modelContext.insert(Project(
                            client: clients.first { $0.id == clientID },
                            title: cleanTitle,
                            projectDescription: description,
                            startDate: startDate
                        ))
                        dismiss()
                    }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 420, minHeight: 380)
    }
}

private struct NewProjectItemView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    let project: Project
    @State private var title = ""
    @State private var description = ""
    @State private var estimatedCost: Decimal?
    @State private var realCost: Decimal?
    @State private var chargedAmount: Decimal?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Voce", text: $title)
                TextField("Descrizione", text: $description, axis: .vertical)
                TextField("Costo previsto", value: $estimatedCost, format: .currency(code: AppFormat.currencyCode))
                    .decimalInputStyle()
                TextField("Costo reale", value: $realCost, format: .currency(code: AppFormat.currencyCode))
                    .decimalInputStyle()
                TextField("Prezzo concordato", value: $chargedAmount, format: .currency(code: AppFormat.currencyCode))
                    .decimalInputStyle()
            }
            .navigationTitle("Voce progetto")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Aggiungi") {
                        let cleanTitle = title.trimmingCharacters(in: .whitespaces)
                        guard !cleanTitle.isEmpty else { return }
                        let item = ProjectItem(
                            title: cleanTitle,
                            itemDescription: description,
                            estimatedCost: estimatedCost ?? 0,
                            realCost: realCost ?? 0,
                            chargedAmount: chargedAmount ?? 0
                        )
                        modelContext.insert(item)
                        project.items.append(item)
                        dismiss()
                    }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 420, minHeight: 440)
    }
}

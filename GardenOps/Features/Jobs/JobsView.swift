import SwiftData
import SwiftUI

struct JobsView: View {
    @Query(sort: \Job.date, order: .reverse) private var jobs: [Job]
    @Query(sort: \ClientIncasso.date, order: .reverse) private var clientIncassi: [ClientIncasso]
    @Query private var invoices: [Invoice]
    @Binding var showingNewJob: Bool
    @State private var searchText = ""
    @State private var filter: JobFilter = .active
    @State private var showingJobsGuide = false
    @State private var showingGenerateInvoice = false

    private var filteredJobs: [Job] {
        jobs.filter { job in
            let matchesSearch = searchText.isEmpty
                || JobDisplay.title(for: job).localizedCaseInsensitiveContains(searchText)
                || (job.client?.name.localizedCaseInsensitiveContains(searchText) ?? false)
            let matchesFilter = switch filter {
            case .toInvoice:
                InvoiceService.isJobBillableByOwner(job, allInvoices: invoices)
            case .invoiced:
                InvoiceService.billingSnapshot(for: job, allInvoices: invoices).billingStatus == .fatturato
            default:
                filter.includes(job)
            }
            return matchesSearch && matchesFilter
        }
    }

    private var documentableTotal: Decimal {
        filteredJobs.reduce(Decimal(0)) {
            $0 + InvoiceService.billingSnapshot(for: $1, allInvoices: invoices).totalAmount
        }
    }

    private var documentedAmount: Decimal {
        filteredJobs.reduce(Decimal(0)) {
            $0 + InvoiceService.billingSnapshot(for: $1, allInvoices: invoices).invoicedAmount
        }
    }

    private var remainingBillableAmount: Decimal {
        filteredJobs.reduce(Decimal(0)) {
            $0 + InvoiceService.billingSnapshot(for: $1, allInvoices: invoices).remainingBillableAmount
        }
    }

    private var receivedPaymentsAmount: Decimal {
        filteredJobs.reduce(Decimal(0)) {
            $0 + InvoiceService.existingPaymentsTotal(
                for: $1,
                allInvoices: invoices,
                clientIncassi: clientIncassi
            )
        }
    }

    private var currentCustomerBalance: Decimal {
        max(0, documentableTotal - receivedPaymentsAmount)
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Filtro", selection: $filter) {
                ForEach(JobFilter.visibleCases) { option in
                    Text(option.shortTitle).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .padding([.horizontal, .top])

            Group {
                if filteredJobs.isEmpty {
                    EmptyState(
                        title: filter.emptyTitle,
                        message: emptyMessage,
                        symbol: filter.emptySymbol,
                        actionTitle: searchText.isEmpty ? "Nuovo intervento" : nil,
                        action: searchText.isEmpty ? { showingNewJob = true } : nil
                    )
                } else {
                    List {
                        if filter == .toInvoice {
                            Section("Da documentare") {
                                LabeledValue(label: "Valore interventi", value: AppFormat.currency(documentableTotal), symbol: "sum")
                                LabeledValue(label: "Già fatturato", value: AppFormat.currency(documentedAmount), symbol: "doc.text")
                                LabeledValue(label: "Da documentare", value: AppFormat.currency(remainingBillableAmount), symbol: "doc.badge.plus")
                                LabeledValue(label: "Pagamenti già ricevuti", value: AppFormat.currency(receivedPaymentsAmount), symbol: "checkmark.circle")
                                LabeledValue(label: "Saldo cliente attuale", value: AppFormat.currency(currentCustomerBalance), symbol: "banknote")
                                Button {
                                    showingGenerateInvoice = true
                                } label: {
                                    Label("Crea fattura o conto", systemImage: "doc.badge.plus")
                                }
                            }
                        }
                        ForEach(filteredJobs) { job in
                            NavigationLink {
                                JobDetailDestination(jobID: job.id)
                            } label: {
                                JobRow(job: job, clientIncassi: clientIncassi, allInvoices: invoices)
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
        }
        .navigationTitle("Interventi")
        .searchable(text: $searchText, prompt: "Cliente, intervento o servizio")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showingJobsGuide = true
                } label: {
                    Label("Come funziona Interventi", systemImage: "info.circle")
                }

                if filter == .toInvoice && !filteredJobs.isEmpty {
                    Button {
                        showingGenerateInvoice = true
                    } label: {
                        Label("Crea fattura", systemImage: "doc.badge.plus")
                    }
                }

                Button {
                    showingNewJob = true
                } label: {
                    Label("Nuovo intervento", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingJobsGuide) {
            JobsGuideView()
        }
        .sheet(isPresented: $showingGenerateInvoice) {
            GenerateInvoiceView()
        }
    }

    private var emptyMessage: String {
        if !searchText.isEmpty {
            return "Prova una ricerca o un filtro diverso."
        }
        switch filter {
        case .toInvoice:
            return "Qui trovi tutti gli interventi con un importo residuo da documentare."
        default:
            return "Crea un intervento per iniziare a registrare lavori, ore e spese."
        }
    }

}

private struct JobsGuideView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Il ciclo di ogni lavoro", systemImage: "leaf")
                            .font(.headline)
                            .foregroundStyle(Color.accentColor)

                        Text("In Interventi gestisci ogni lavoro fatto o pianificato: cliente, data, stato, ore, spese, attrezzature, prezzo e documentazione.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                JobsGuideSection(
                    title: "Filtri in alto",
                    rows: [
                        JobsGuideRow(
                            title: "Attivi",
                            explanation: "Mostra tutti gli interventi non chiusi e non annullati, quindi quelli ancora utili per il lavoro quotidiano."
                        ),
                        JobsGuideRow(
                            title: "Pianificati",
                            explanation: "Mostra gli interventi da fare o in corso."
                        ),
                        JobsGuideRow(
                            title: "Da documentare",
                            explanation: "Mostra tutti gli interventi con un importo residuo che puoi trasformare in fattura ufficiale oppure in Conto / da documentare."
                        ),
                        JobsGuideRow(
                            title: "Fatturati",
                            explanation: "Mostra gli interventi già collegati a un documento o già chiusi."
                        ),
                        JobsGuideRow(
                            title: "Tutti",
                            explanation: "Mostra anche interventi chiusi, annullati e storici."
                        )
                    ]
                )

                JobsGuideSection(
                    title: "Righe dell’elenco",
                    rows: [
                        JobsGuideRow(
                            title: "Cliente e titolo",
                            explanation: "Ogni riga mostra il lavoro, il cliente collegato, la data e lo stato corrente."
                        ),
                        JobsGuideRow(
                            title: "Ricerca",
                            explanation: "La barra di ricerca trova interventi per titolo o nome cliente."
                        ),
                        JobsGuideRow(
                            title: "Scorri la riga",
                            explanation: "Apri la riga per vedere importi, incassi e responsabilità di fatturazione."
                        )
                    ]
                )

                JobsGuideSection(
                    title: "Dettaglio intervento",
                    rows: [
                        JobsGuideRow(
                            title: "Manodopera",
                            explanation: "Le ore servono per tracciare il lavoro e calcolare l'addebito al cliente; per i collaboratori pagati a giornata il costo interno viene ripartito sugli interventi dello stesso giorno."
                        ),
                        JobsGuideRow(
                            title: "Spese e materiali",
                            explanation: "Le spese addebitabili entrano nel prezzo al cliente con il ricarico indicato."
                        ),
                        JobsGuideRow(
                            title: "Attrezzature",
                            explanation: "Le ore di utilizzo calcolano l’addebito usando la tariffa oraria salvata su quell’intervento."
                        ),
                        JobsGuideRow(
                            title: "Riepilogo economico",
                            explanation: "Mostra costo interno, prezzo al cliente e utile stimato dell’intervento."
                        ),
                        JobsGuideRow(
                            title: "Fatturazione",
                            explanation: "Distingue chi deve fatturare, quanto è già fatturato e il residuo disponibile."
                        )
                    ]
                )
            }
            .navigationTitle("Guida Interventi")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fine") {
                        dismiss()
                    }
                }
            }
        }
    }
}

private struct JobsGuideSection: View {
    let title: String
    let rows: [JobsGuideRow]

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

private struct JobsGuideRow: Identifiable {
    let id = UUID()
    let title: String
    let explanation: String
}

private enum JobFilter: String, CaseIterable, Identifiable {
    case active, scheduled, toInvoice, invoiced, all

    static var visibleCases: [JobFilter] {
        [.active, .scheduled, .toInvoice, .invoiced, .all]
    }

    var id: String { rawValue }
    var title: String {
        switch self {
        case .active: "Attivi"
        case .scheduled: "Pianificati"
        case .toInvoice: "Da documentare"
        case .invoiced: "Fatturati"
        case .all: "Tutti"
        }
    }

    var shortTitle: String {
        switch self {
        case .active: "Attivi"
        case .scheduled: "Pianificati"
        case .toInvoice: "Da documentare"
        case .invoiced: "Fatturati"
        case .all: "Tutti"
        }
    }

    var emptyTitle: String {
        switch self {
        case .toInvoice: "Niente da documentare"
        default: "Nessun intervento"
        }
    }

    var emptySymbol: String {
        switch self {
        case .toInvoice: "doc.badge.plus"
        default: "leaf"
        }
    }

    func includes(_ job: Job) -> Bool {
        switch self {
        case .active: ![.paid, .cancelled].contains(job.status)
        case .scheduled: [.scheduled, .inProgress].contains(job.status)
        case .toInvoice: job.status == .toInvoice && !InvoiceService.hasFiscalDocument(job)
        case .invoiced: [.invoiced, .paid].contains(job.status)
        case .all: true
        }
    }
}

private extension JobStatus {
    static let creationCases: [JobStatus] = [.scheduled, .inProgress, .completed, .toInvoice]

    var creationTitle: String {
        switch self {
        case .scheduled: "Da fare"
        case .inProgress: "In corso"
        case .completed: "Finito"
        case .toInvoice: "Incassato"
        default: title
        }
    }
}

struct JobDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Client.name) private var clients: [Client]
    @Query(sort: \ServiceType.name) private var services: [ServiceType]
    @Query(sort: \Job.date, order: .reverse) private var allJobs: [Job]
    @Query(sort: \ClientIncasso.date, order: .reverse) private var clientIncassi: [ClientIncasso]
    @Query private var invoices: [Invoice]
    @Query private var workDays: [CollaboratorWorkDay]
    @Bindable var job: Job
    @State private var showingLabor = false
    @State private var showingExpense = false
    @State private var showingEquipment = false
    @State private var showingClientIncasso = false
    @State private var showingDeleteConfirmation = false
    @State private var isDeleting = false
    @State private var cachedTitle = "Intervento"
    @State private var deletionError: String?
    @State private var fixedPriceText = ""
    @FocusState private var focusedField: Field?
    @Environment(\.dismiss) private var dismiss

    private var financials: JobFinancials {
        PricingService.financials(for: job, allJobs: allJobs, workDays: workDays)
    }

    private var billingSnapshot: JobBillingSnapshot {
        InvoiceService.billingSnapshot(for: job, allInvoices: invoices)
    }

    var body: some View {
        Group {
            if isDeleting {
                ProgressView("Eliminazione in corso…")
            } else {
                detailContent
            }
        }
        .navigationTitle(isDeleting ? cachedTitle : JobDisplay.title(for: job))
        .onAppear {
            JobDisplay.refreshStoredTitleIfNeeded(job)
            cachedTitle = JobDisplay.title(for: job)
            fixedPriceText = job.fixedPrice > 0 ? AppFormat.currencyInput(job.fixedPrice) : ""
            syncPaymentStatus()
            syncWorkDays()
            syncBillingSnapshot()
        }
        .onDisappear {
            guard !isDeleting else { return }
            syncBillingSnapshot()
        }
        .onChange(of: focusedField) {
            guard !isDeleting else { return }
            if focusedField != .fixedPrice {
                commitFixedPriceText()
            }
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
            Section("Intervento") {
                Picker("Cliente", selection: Binding(
                    get: { job.client?.id },
                    set: { id in
                        job.client = clients.first { $0.id == id }
                        JobDisplay.refreshStoredTitleIfNeeded(job)
                        job.updatedAt = .now
                    }
                )) {
                    Text("Seleziona").tag(nil as UUID?)
                    ForEach(clients.filter(\.isActive)) { client in
                        Text(client.name).tag(client.id as UUID?)
                    }
                }
                TextField("Titolo opzionale", text: $job.title)
                DatePicker("Data intervento", selection: $job.date, displayedComponents: .date)
                    .onChange(of: job.date) {
                        JobDisplay.refreshStoredTitleIfNeeded(job)
                        job.updatedAt = .now
                        syncWorkDays()
                    }
                Picker("Servizio/categoria", selection: Binding(
                    get: { job.serviceType?.id },
                    set: { id in
                        job.serviceType = services.first { $0.id == id }
                        JobDisplay.refreshStoredTitleIfNeeded(job)
                        job.updatedAt = .now
                    }
                )) {
                    Text("Nessun servizio").tag(nil as UUID?)
                    ForEach(services) { service in
                        Text(service.name).tag(service.id as UUID?)
                    }
                }
                Text("Campo opzionale: cliente, data e descrizione bastano per salvare l’intervento.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Picker("Prezzo", selection: Binding(
                    get: { job.pricingMode },
                    set: {
                        job.pricingMode = $0
                        if $0 == .fixed, fixedPriceText.isEmpty, job.fixedPrice > 0 {
                            fixedPriceText = AppFormat.currencyInput(job.fixedPrice)
                        }
                    }
                )) {
                    ForEach(JobPricingMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                if job.pricingMode == .fixed {
                    TextField("Prezzo concordato", text: $fixedPriceText)
                        .decimalInputStyle()
                        .focused($focusedField, equals: .fixedPrice)
                        .onSubmit { commitFixedPriceText() }
                    Text("Il formato valuta viene applicato dopo l’inserimento.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                TextField("Descrizione lavoro", text: $job.jobDescription, axis: .vertical)
                TextField("Note", text: $job.notes, axis: .vertical)
            }

            Section {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top) {
                        jobIdentity
                        Spacer(minLength: 12)
                        StatusBadge(status: billingSnapshot.billingStatus)
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        jobIdentity
                        StatusBadge(status: billingSnapshot.billingStatus)
                    }
                }
            }

            Section("Riepilogo economico") {
                LabeledValue(label: "Totale da chiedere al cliente", value: AppFormat.currency(financials.sellingPrice), symbol: "sum")
                LabeledValue(label: "Costo collaboratori", value: AppFormat.currency(financials.collaboratorLaborCost), symbol: "person.2")
                LabeledValue(label: "Valore lavoro titolare", value: AppFormat.currency(financials.ownerLaborValue), symbol: "person.crop.circle")
                if financials.ownerLaborValue > 0 || financials.ownerLaborCost > 0 {
                    LabeledValue(label: "Costo interno titolare", value: AppFormat.currency(financials.ownerLaborCost), symbol: "person.crop.circle.badge.minus")
                    LabeledValue(label: "Margine titolare", value: AppFormat.currency(financials.ownerLaborProfit), symbol: "chart.line.uptrend.xyaxis")
                }
                LabeledValue(label: "Utile ricarico collaboratori", value: AppFormat.currency(financials.collaboratorLaborProfit), symbol: "chart.line.uptrend.xyaxis")
                LabeledValue(label: "Utile materiali/spese", value: AppFormat.currency(financials.expenseProfit), symbol: "shippingbox")
                if financials.equipmentCost > 0 || financials.equipmentCharge > 0 {
                    LabeledValue(label: "Utile attrezzature", value: AppFormat.currency(financials.equipmentProfit), symbol: "wrench.and.screwdriver")
                }
                if isServiceTariffPrice {
                    LabeledValue(label: "Valore servizio", value: AppFormat.currency(financials.sellingPrice), symbol: "tag")
                } else if shouldShowFixedPriceAdjustment {
                    LabeledValue(label: fixedPriceAdjustmentLabel(financials.fixedPriceAdjustment), value: AppFormat.currency(financials.fixedPriceAdjustment), symbol: "equal")
                }
                LabeledValue(label: "Utile totale", value: AppFormat.currency(financials.profit), symbol: "chart.line.uptrend.xyaxis")
            }

            Section("Incasso cliente") {
                LabeledValue(
                    label: "Stato incasso",
                    value: automaticCollectionStatus.title,
                    symbol: automaticCollectionStatus.symbol
                )
                LabeledValue(label: collectionTotalLabel, value: AppFormat.currency(financials.sellingPrice), symbol: "sum")
                LabeledValue(label: "Totale incassato", value: AppFormat.currency(totalClientIncasso), symbol: "checkmark.circle")
                LabeledValue(label: remainingCollectionLabel, value: AppFormat.currency(remainingClientIncasso), symbol: "banknote")

                if jobClientIncassi.isEmpty {
                    Text("Nessun incasso registrato")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(jobClientIncassi) { incasso in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Label(AppFormat.currency(incasso.amount), systemImage: "banknote")
                                    .fontWeight(.medium)
                                Spacer()
                                Text(incasso.method.title)
                                    .foregroundStyle(.secondary)
                            }
                            Text(AppFormat.date(incasso.date))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if !incasso.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text(incasso.notes)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onDelete(perform: deleteClientIncassi)
                }

                Button {
                    showingClientIncasso = true
                } label: {
                    Label("Aggiungi incasso", systemImage: "plus.circle")
                }

                if totalClientIncasso > financials.sellingPrice {
                    ValidationMessage("L’importo incassato supera il totale intervento.")
                }
                if let invoice = job.invoice {
                    Text("Collegato al documento \(invoice.displayNumber). I dati di incasso dell’intervento restano visibili qui.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text("Questa sezione riguarda solo il denaro ricevuto dal cliente.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                if job.laborEntries.isEmpty {
                    Text("Nessuna ora registrata")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(job.laborEntries) { entry in
                        @Bindable var entry = entry
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(entry.worker?.name ?? "Ex collaboratore")
                                    .fontWeight(.medium)
                                Spacer()
                                TextField("Ore", value: $entry.hours, format: .number)
                                    .decimalInputStyle()
                                    .frame(maxWidth: 100)
                            }
                            if entry.worker?.isOwner == true {
                                let ownerValue = PricingService.laborCharge(entry)
                                let ownerCost = PricingService.laborCost(entry)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Valore lavoro titolare \(AppFormat.currency(ownerValue))")
                                    Text("Costo interno titolare \(AppFormat.currency(ownerCost)) · Margine \(AppFormat.currency(ownerValue - ownerCost))")
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            } else {
                                HStack {
                                    Text("Costo \(AppFormat.currency(PricingService.laborCost(entry, in: job, allJobs: allJobs, workDays: workDays)))")
                                    Spacer()
                                    Text("Addebito \(AppFormat.currency(PricingService.laborCharge(entry)))")
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                            TextField(entry.worker?.isOwner == true ? "Tariffa titolare" : "Tariffa vendita", value: $entry.sellingHourlyRateSnapshot, format: .currency(code: AppFormat.currencyCode))
                                .decimalInputStyle()
                                .onChange(of: entry.sellingHourlyRateSnapshot) {
                                    refreshLaborEntrySnapshots(for: entry)
                                    job.updatedAt = .now
                            }
                            if entry.worker?.isOwner == true {
                                TextField("Importo manuale titolare", value: ownerLaborValueBinding(for: entry), format: .currency(code: AppFormat.currencyCode))
                                    .decimalInputStyle()
                                Text("Lascia vuoto per usare ore × tariffa.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            if entry.paymentTypeSnapshot == .daily {
                                Picker("Tipo giornata", selection: workDayTypeBinding(for: entry)) {
                                    ForEach(WorkDayType.interventionSelectableCases) { type in
                                        Text(type.title).tag(type)
                                    }
                                }
                                if workDayType(for: entry) == .custom {
                                    TextField("Importo personalizzato", value: workDayAmountBinding(for: entry), format: .currency(code: AppFormat.currencyCode))
                                        .decimalInputStyle()
                                }
                                Text("Compenso giornata \(AppFormat.currency(workDayAmount(for: entry))) ripartito sui lavori del giorno.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .onChange(of: entry.hours) {
                            job.updatedAt = .now
                            syncWorkDays()
                            refreshLaborEntrySnapshots(for: entry)
                        }
                    }
                    .onDelete { offsets in
                        let entries = job.laborEntries
                        let entriesToDelete = offsets.compactMap { entries[safe: $0] }
                        for entry in entriesToDelete {
                            job.laborEntries.removeAll { $0.id == entry.id }
                            modelContext.delete(entry)
                        }
                        syncWorkDays()
                    }
                }
                Button {
                    showingLabor = true
                } label: {
                    Label("Aggiungi ore collaboratore", systemImage: "person.badge.plus")
                }
            } header: {
                Text("Manodopera")
            } footer: {
                Text("Le ore restano lo storico del lavoro. Se il collaboratore ha un compenso giornaliero, il costo interno del giorno viene distribuito sugli interventi in base alle ore registrate.")
            }

            Section("Spese e materiali") {
                if job.expenses.isEmpty {
                    Text("Nessuna spesa registrata")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(job.expenses) { expense in
                        @Bindable var expense = expense
                        VStack(alignment: .leading, spacing: 6) {
                            TextField("Descrizione", text: $expense.expenseDescription)
                            HStack {
                                TextField("Costo", value: $expense.rawCost, format: .currency(code: AppFormat.currencyCode))
                                    .decimalInputStyle()
                                TextField("Ricarico %", value: $expense.markupPercentage, format: .number)
                                    .decimalInputStyle()
                            }
                            Toggle("Addebitabile", isOn: $expense.isBillable)
                        }
                    }
                    .onDelete { offsets in
                        let expenses = job.expenses
                        let expensesToDelete = offsets.compactMap { expenses[safe: $0] }
                        for expense in expensesToDelete {
                            job.expenses.removeAll { $0.id == expense.id }
                            modelContext.delete(expense)
                        }
                    }
                }
                Button {
                    showingExpense = true
                } label: {
                    Label("Aggiungi spesa", systemImage: "plus.circle")
                }
            }

            Section("Attrezzature") {
                if job.equipmentUsages.isEmpty {
                    Text("Nessun utilizzo registrato")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(job.equipmentUsages) { usage in
                        @Bindable var usage = usage
                        VStack(alignment: .leading, spacing: 8) {
                            Label(usage.displayName, systemImage: "wrench.and.screwdriver")
                                .fontWeight(.medium)
                            Picker("Addebito", selection: Binding(
                                get: { usage.billingUnitSnapshot },
                                set: { usage.billingUnitSnapshot = $0 }
                            )) {
                                ForEach(BillingUnit.allCases) { unit in
                                    Text(unit.title).tag(unit)
                                }
                            }
                            HStack {
                                TextField(usage.billingUnitSnapshot.quantityLabel, value: $usage.hours, format: .number)
                                    .decimalInputStyle()
                                TextField(usage.billingUnitSnapshot.rateLabel, value: $usage.hourlyChargeSnapshot, format: .currency(code: AppFormat.currencyCode))
                                    .decimalInputStyle()
                            }
                            HStack {
                                TextField("Costo interno \(usage.billingUnitSnapshot.shortSuffix)", value: $usage.internalHourlyCostSnapshot, format: .currency(code: AppFormat.currencyCode))
                                    .decimalInputStyle()
                                Text("Totale \(AppFormat.currency(usage.hours * usage.hourlyChargeSnapshot))")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                            TextField("Note attrezzatura", text: $usage.notes)
                        }
                    }
                    .onDelete { offsets in
                        let usages = job.equipmentUsages
                        let usagesToDelete = offsets.compactMap { usages[safe: $0] }
                        for usage in usagesToDelete {
                            job.equipmentUsages.removeAll { $0.id == usage.id }
                            modelContext.delete(usage)
                        }
                    }
                }
                Button {
                    showingEquipment = true
                } label: {
                    Label("Aggiungi utilizzo", systemImage: "plus.circle")
                }
            }

            Section {
                Picker("Destinazione incasso", selection: Binding(
                    get: { job.billingOwner },
                    set: {
                        job.billingOwner = $0
                        job.updatedAt = .now
                    }
                )) {
                    ForEach(BillingOwner.allCases) { owner in
                        Text(owner.shortTitle).tag(owner)
                    }
                }
                .pickerStyle(.segmented)
                LabeledValue(label: "Stato", value: billingSnapshot.billingStatus.title, symbol: billingSnapshot.billingStatus.symbol)
                LabeledValue(label: "Totale lavori", value: AppFormat.currency(billingSnapshot.totalAmount), symbol: "sum")
                LabeledValue(label: "Già in fattura ufficiale", value: AppFormat.currency(billingSnapshot.invoicedAmount), symbol: "doc.text")
                LabeledValue(label: "Residuo da documentare", value: AppFormat.currency(billingSnapshot.remainingBillableAmount), symbol: "doc.badge.plus")
            } header: {
                Text("Destinazione incasso")
            } footer: {
                Text("Fattura ufficiale entra nel fatturato fiscale. Conto / da documentare resta separato: soldi non ancora fatturati o usati per pagare collaboratori.")
            }

            Section("Totale comunicato al cliente") {
                LabeledValue(label: "Totale lavori", value: AppFormat.currency(billingSnapshot.totalAmount), symbol: "sum")
                LabeledValue(label: "Già in fattura ufficiale", value: AppFormat.currency(billingSnapshot.invoicedAmount), symbol: "doc.text")
                LabeledValue(
                    label: "Nel Conto / da documentare",
                    value: AppFormat.currency(job.billingOwner == .collaboratore ? billingSnapshot.remainingBillableAmount : 0),
                    symbol: "person.2"
                )
                LabeledValue(label: "Pagamenti già ricevuti", value: AppFormat.currency(totalClientIncasso), symbol: "checkmark.circle")
                LabeledValue(label: "Residuo cliente", value: AppFormat.currency(max(billingSnapshot.totalAmount - totalClientIncasso, 0)), symbol: "banknote")
            }
        }
        .toolbar {
            ToolbarItem(placement: .destructiveAction) {
                Button(role: .destructive) {
                    showingDeleteConfirmation = true
                } label: {
                    Label("Elimina", systemImage: "trash")
                }
            }
        }
        .sheet(isPresented: $showingLabor) {
            AddLaborEntryView(job: job)
        }
        .sheet(isPresented: $showingExpense) {
            AddExpenseView(job: job)
        }
        .sheet(isPresented: $showingEquipment) {
            AddEquipmentUsageView(job: job)
        }
        .sheet(isPresented: $showingClientIncasso) {
            AddClientIncassoView(
                job: job,
                totalAmount: financials.sellingPrice,
                currentCollected: totalClientIncasso,
                existingIncassi: jobClientIncassi
            )
        }
        .alert("Eliminare intervento?", isPresented: $showingDeleteConfirmation) {
            Button("Annulla", role: .cancel) {}
            Button("Elimina intervento", role: .destructive) {
                deleteJob()
            }
        } message: {
            Text("L’intervento “\(cachedTitle)” verrà eliminato. Anche le ore e le spese collegate potrebbero essere eliminate.")
        }
    }

    @MainActor
    private func deleteJob() {
        let jobID = job.id
        cachedTitle = JobDisplay.title(for: job)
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
                _ = try await deletionActor.deleteJob(id: jobID)
            } catch {
                isDeleting = false
                deletionError = "L’intervento non è stato eliminato. I dati sono rimasti invariati: \(error.localizedDescription)"
                return
            }

            modelContext.processPendingChanges()
            do {
                let freshJobs = try modelContext.fetch(FetchDescriptor<Job>())
                let freshWorkDays = try modelContext.fetch(FetchDescriptor<CollaboratorWorkDay>())
                CollaboratorAccountingService.synchronize(
                    workDays: freshWorkDays,
                    jobs: freshJobs,
                    context: modelContext
                )
                try modelContext.save()
            } catch {
                GardenOpsLog.swiftData.error(
                    "Post-delete work-day refresh failed job=\(jobID.uuidString, privacy: .public) error=\(error.localizedDescription, privacy: .public)"
                )
            }
            dismiss()
        }
    }

    private func syncBillingSnapshot() {
        InvoiceService.reconcileBilling(for: job, allInvoices: invoices)
        try? modelContext.save()
    }

    private var collectionStateTitle: String {
        automaticCollectionStatus.title
    }

    private var automaticCollectionStatus: JobPaymentStatus {
        InvoiceService.jobCollectionStatus(job, incassi: clientIncassi)
    }

    private var jobClientIncassi: [ClientIncasso] {
        ClientIncassoService.incassi(for: job, in: clientIncassi)
    }

    private var totalClientIncasso: Decimal {
        if job.invoice?.documentType == .account {
            return InvoiceService.accountCollectedAmount(for: job, incassi: clientIncassi)
        }
        return ClientIncassoService.total(for: job, incassi: clientIncassi)
    }

    private var remainingClientIncasso: Decimal {
        max(0, financials.sellingPrice - totalClientIncasso)
    }

    private var isServiceTariffPrice: Bool {
        job.pricingMode == .fixed
            && job.fixedPrice > 0
            && financials.calculatedPrice == 0
            && (job.serviceType?.defaultRate ?? 0) > 0
    }

    private var shouldShowFixedPriceAdjustment: Bool {
        job.pricingMode == .fixed
            && financials.calculatedPrice > 0
            && financials.fixedPriceAdjustment != 0
    }

    private var usesProjectedCollectionLabels: Bool {
        switch job.status {
        case .draft, .scheduled, .inProgress:
            return true
        case .completed, .toInvoice, .invoiced, .paid, .cancelled:
            return false
        }
    }

    private var collectionTotalLabel: String {
        usesProjectedCollectionLabels ? "Valore previsto cliente" : "Totale da chiedere al cliente"
    }

    private var remainingCollectionLabel: String {
        usesProjectedCollectionLabels ? "Residuo previsto" : "Da riscuotere"
    }

    private var documentStateTitle: String {
        if InvoiceService.isJobReadyToDocument(job, incassi: clientIncassi) {
            return "Da documentare"
        }
        if let invoice = job.invoice {
            return "\(invoice.documentType.shortTitle) \(invoice.displayNumber)"
        }
        return "Non generato"
    }

    private var workflowFooterText: String {
        if InvoiceService.isJobReadyToDocument(job, incassi: clientIncassi) {
            return "L’incasso cliente è registrato: ora puoi creare direttamente la fattura dagli interventi."
        }
        if job.invoice != nil {
            return "Il documento è collegato. Eventuali incassi cliente restano visibili nella sezione Incasso cliente."
        }
        if job.status == .completed {
            return "Il lavoro è finito. Se hai già ricevuto l’incasso, usa il bottone sopra per preparare il documento."
        }
        return "Avanza il lavoro fino a Completato. L’incasso cliente e i pagamenti collaboratori restano contabilità separate."
    }

    private func markCollectedToDocument() {
        guard automaticCollectionStatus == .paid else { return }
        job.status = .toInvoice
        syncPaymentStatus()
        job.updatedAt = .now
    }

    private func syncPaymentStatus() {
        if InvoiceService.accountCollectedAmount(for: job, incassi: clientIncassi) > 0 {
            job.paymentStatus = InvoiceService.jobCollectionStatus(job, incassi: clientIncassi)
            return
        }
        let linkedIncassi = jobClientIncassi
        if linkedIncassi.isEmpty, job.paidAmount > 0 {
            job.paymentStatus = PricingService.paymentStatus(paidAmount: job.paidAmount, totalAmount: financials.sellingPrice)
            return
        }
        ClientIncassoService.syncLegacyFields(for: job, incassi: linkedIncassi, totalAmount: financials.sellingPrice)
    }

    private func deleteClientIncassi(at offsets: IndexSet) {
        let sorted = jobClientIncassi
        let incassiToDelete = offsets.compactMap { sorted[safe: $0] }
        let deletedIDs = Set(incassiToDelete.map(\.id))
        let remaining = sorted.filter { !deletedIDs.contains($0.id) }
        for incasso in incassiToDelete {
            modelContext.delete(incasso)
        }
        ClientIncassoService.syncLegacyFields(for: job, incassi: remaining, totalAmount: financials.sellingPrice)
    }

    private func syncWorkDays() {
        CollaboratorAccountingService.ensureWorkDays(
            for: job,
            allJobs: allJobs,
            workDays: workDays,
            context: modelContext
        )
    }

    private func refreshLaborEntrySnapshots(for entry: LaborEntry) {
        let values = PricingService.laborRowAccounting(
            isOwner: entry.worker?.isOwner == true,
            workedHours: entry.hours,
            paymentType: entry.paymentTypeSnapshot,
            dailyRate: entry.dailyRateSnapshot,
            internalHourlyCost: entry.internalHourlyCostSnapshot,
            sellingRate: entry.sellingHourlyRateSnapshot,
            dayType: workDayType(for: entry),
            customDailyAmount: workDayType(for: entry) == .custom ? workDayAmount(for: entry) : nil
        )
        entry.clientChargeSnapshot = values.clientCharge
        entry.hasClientChargeSnapshot = true
        entry.collaboratorCostSnapshot = values.collaboratorCost
        entry.hasCollaboratorCostSnapshot = true
    }

    private func ownerLaborValueBinding(for entry: LaborEntry) -> Binding<Decimal> {
        Binding(
            get: { max(0, PricingService.laborCharge(entry)) },
            set: { newValue in
                guard entry.hours > 0 else { return }
                entry.sellingHourlyRateSnapshot = max(0, newValue) / entry.hours
                refreshLaborEntrySnapshots(for: entry)
                job.updatedAt = .now
            }
        )
    }

    private func persistedWorkDay(for entry: LaborEntry) -> CollaboratorWorkDay? {
        guard let worker = entry.worker else { return nil }
        return workDays.first {
            $0.worker?.id == worker.id && Calendar.current.isDate($0.date, inSameDayAs: job.date)
        }
    }

    private func workDayType(for entry: LaborEntry) -> WorkDayType {
        persistedWorkDay(for: entry)?.dayType ?? .fullDay
    }

    private func workDayAmount(for entry: LaborEntry) -> Decimal {
        guard let worker = entry.worker else { return 0 }
        if let workDay = persistedWorkDay(for: entry) {
            if workDay.dayType == .custom {
                return max(0, workDay.dailyAmount)
            }
            if workDay.dailyAmount > 0 {
                return workDay.dailyAmount
            }
        }
        return CollaboratorAccountingService.standardDailyAmount(
            for: worker,
            dayType: workDayType(for: entry),
            dailyRateOverride: entry.dailyRateSnapshot > 0 ? entry.dailyRateSnapshot : nil
        )
    }

    private func workDayTypeBinding(for entry: LaborEntry) -> Binding<WorkDayType> {
        Binding(
            get: { workDayType(for: entry) },
            set: { newValue in
                applyWorkDaySelection(for: entry, dayType: newValue)
            }
        )
    }

    private func workDayAmountBinding(for entry: LaborEntry) -> Binding<Decimal> {
        Binding(
            get: { workDayAmount(for: entry) },
            set: { newValue in
                applyWorkDaySelection(for: entry, dayType: .custom, customAmount: max(0, newValue))
            }
        )
    }

    private func applyWorkDaySelection(
        for entry: LaborEntry,
        dayType: WorkDayType,
        customAmount: Decimal? = nil
    ) {
        guard let worker = entry.worker else { return }
        guard let workDay = CollaboratorAccountingService.ensureWorkDay(
            for: worker,
            on: job.date,
            jobs: allJobs,
            workDays: workDays,
            context: modelContext
        ) else { return }
        CollaboratorAccountingService.apply(
            dayType: dayType,
            to: workDay,
            worker: worker,
            dailyRateOverride: entry.dailyRateSnapshot > 0 ? entry.dailyRateSnapshot : nil,
            customAmount: customAmount
        )
        refreshLaborEntrySnapshots(for: entry)
        job.updatedAt = .now
    }

    private func commitFixedPriceText() {
        let trimmed = fixedPriceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            job.fixedPrice = 0
            job.pricingMode = .calculated
            syncPaymentStatus()
            return
        }
        guard let value = AppFormat.decimal(from: trimmed), value >= 0 else { return }
        job.fixedPrice = value
        fixedPriceText = AppFormat.currencyInput(value)
        syncPaymentStatus()
        job.updatedAt = .now
    }

    private var jobIdentity: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(JobDisplay.title(for: job))
                .font(.title2.bold())
                .lineLimit(2)
            Label(JobDisplay.subtitle(for: job), systemImage: "calendar")
                .foregroundStyle(.secondary)
            if let serviceName = supplementalServiceName {
                Label(serviceName, systemImage: "leaf")
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var supplementalServiceName: String? {
        guard let serviceName = job.serviceType?.name.trimmingCharacters(in: .whitespacesAndNewlines),
              !serviceName.isEmpty,
              serviceName.caseInsensitiveCompare(JobDisplay.title(for: job)) != .orderedSame
        else { return nil }
        return serviceName
    }

    private enum Field: Hashable {
        case fixedPrice
    }
}

struct JobDetailDestination: View {
    @Query private var jobs: [Job]

    init(jobID: UUID) {
        _jobs = Query(filter: #Predicate<Job> { $0.id == jobID })
    }

    var body: some View {
        if let job = jobs.first {
            JobDetailView(job: job)
        } else {
            ContentUnavailableView(
                "Intervento non disponibile",
                systemImage: "leaf.circle",
                description: Text("L’intervento non è più presente nell’archivio locale.")
            )
        }
    }
}

struct NewJobView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Client.name) private var clients: [Client]
    @Query(sort: \Worker.name) private var workers: [Worker]
    @Query(sort: \ServiceType.name) private var services: [ServiceType]
    @Query(sort: \Equipment.name) private var equipment: [Equipment]
    @Query(sort: \Job.date, order: .reverse) private var jobs: [Job]
    @Query private var workDays: [CollaboratorWorkDay]

    @State private var clientID: UUID?
    @State private var selectedServiceName: String?
    @State private var customServiceName = ""
    @State private var serviceQuantityText = ""
    @State private var date = Date.now
    @State private var title = ""
    @State private var jobDescription = ""
    @State private var status: JobStatus = .scheduled
    @State private var billingOwner = BillingOwner.titolare
    @State private var notes = ""
    @State private var clientSearchText = ""
    @State private var laborRows = [DraftLaborRow()]
    @State private var expenseRows: [DraftExpenseRow] = []
    @State private var equipmentRows: [DraftEquipmentRow] = []
    @State private var fixedPriceText = ""
    @State private var serviceSuggestionApplied = false
    @State private var lastSuggestedFixedPriceText = ""
    @State private var paymentMethod: PaymentMethod?
    @State private var paymentAmountText = ""
    @State private var paymentDate = Date.now
    @State private var paymentNotes = ""
    @State private var attemptedSave = false
    @State private var showingNewClient = false
    @State private var showingDraftRecovery = false
    @State private var showingDiscardConfirmation = false
    @State private var checkedForSavedDraft = false
    @State private var isSaving = false
    @State private var draftSaveTask: Task<Void, Never>?
    @FocusState private var focusedField: Field?

    private let initialDate: Date
    private let initialClientID: UUID?
    private let initialPaymentDate: Date

    init(initialDate: Date = .now, initialClientID: UUID? = nil) {
        self.initialDate = initialDate
        self.initialClientID = initialClientID
        let paymentDate = Date.now
        self.initialPaymentDate = paymentDate
        _date = State(initialValue: initialDate)
        _clientID = State(initialValue: initialClientID)
        _paymentDate = State(initialValue: paymentDate)
    }

    private var selectedClient: Client? { clients.first { $0.id == clientID } }
    private var calendar: Calendar { .current }
    private var activeClients: [Client] {
        clients.filter(\.isActive).sorted {
            if $0.updatedAt == $1.updatedAt { return $0.name < $1.name }
            return $0.updatedAt > $1.updatedAt
        }
    }
    private var filteredClients: [Client] {
        let query = clientSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return activeClients }

        return activeClients.filter { client in
            [client.name, client.phone, client.email, client.address]
                .contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }
    private var visibleClients: [Client] {
        guard
            let selectedClient,
            !filteredClients.contains(where: { $0.id == selectedClient.id })
        else { return filteredClients }

        return [selectedClient] + filteredClients
    }
    private var serviceOptions: [String] {
        let catalogNames = services
            .filter(\.isActive)
            .map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        return uniqueServiceNames(catalogNames) + [DefaultJobServices.other]
    }
    private var selectedService: ServiceType? {
        guard let selectedServiceName else { return nil }
        return services.first { $0.name.localizedCaseInsensitiveCompare(selectedServiceName) == .orderedSame }
    }
    private var resolvedServiceName: String {
        if selectedServiceName == DefaultJobServices.other {
            return customServiceName.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return selectedServiceName ?? ""
    }
    private var selectedServiceBillingUnit: BillingUnit? {
        selectedService?.billingUnit
    }
    private var shouldShowServiceQuantityInput: Bool {
        selectedServiceBillingUnit != nil
    }
    private var serviceQuantity: Decimal? {
        let trimmed = serviceQuantityText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return AppFormat.decimal(from: trimmed)
    }
    private var serviceSuggestionQuantity: Decimal {
        guard let serviceQuantity, serviceQuantity >= 0 else { return 0 }
        return serviceQuantity
    }
    private var serviceQuantityLabel: String {
        switch selectedServiceBillingUnit ?? .hourly {
        case .hourly:
            return "Ore servizio"
        case .daily:
            return "Giornate servizio"
        }
    }
    private var serviceQuantityValidationMessage: String? {
        guard shouldShowServiceQuantityInput else { return nil }
        let trimmed = serviceQuantityText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return selectedServiceBillingUnit == .daily ? "Inserisci le giornate servizio." : nil
        }
        guard let serviceQuantity, serviceQuantity >= 0 else {
            return selectedServiceBillingUnit == .daily
                ? "Le giornate servizio devono essere zero o positive."
                : "Le ore servizio devono essere zero o positive."
        }
        return nil
    }
    private var servicePriceSuggestion: ServicePriceSuggestion? {
        guard let selectedService, selectedService.defaultRate > 0 else { return nil }
        return ServicePriceSuggestion(
            rate: selectedService.defaultRate,
            billingUnit: selectedService.billingUnit,
            quantity: serviceSuggestionQuantity
        )
    }
    private var suggestedHourlyServiceRate: Decimal? {
        guard
            let selectedService,
            selectedService.billingUnit == .hourly,
            selectedService.defaultRate > 0
        else { return nil }
        return selectedService.defaultRate
    }
    private var serviceSuggestionFingerprint: String {
        guard let selectedService, let servicePriceSuggestion else { return "" }
        return [
            selectedService.id.uuidString,
            selectedService.billingUnit.rawValue,
            "\(servicePriceSuggestion.rate)",
            "\(servicePriceSuggestion.quantity)",
            "\(servicePriceSuggestion.total)"
        ].joined(separator: ":")
    }
    private var fixedPrice: Decimal? {
        let trimmed = fixedPriceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return AppFormat.decimal(from: trimmed)
    }
    private var paymentAmount: Decimal? {
        let trimmed = paymentAmountText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return AppFormat.decimal(from: trimmed)
    }
    private var draftPaymentStatus: JobPaymentStatus {
        PricingService.paymentStatus(
            paidAmount: paymentAmount ?? 0,
            totalAmount: draftFinancials.sellingPrice
        )
    }
    private var hasDraftPaymentDetails: Bool {
        paymentMethod != nil
            || !paymentAmountText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !paymentNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    private var draftFinancials: JobFinancials {
        let validLaborRows: [(row: DraftLaborRow, worker: Worker, hours: Decimal)] = laborRows.compactMap { row in
            guard let worker = workers.first(where: { $0.id == row.workerID }) else { return nil }
            let hours = max(0, AppFormat.decimal(from: row.hoursText) ?? 0)
            if !worker.isOwner, worker.paymentType == .daily {
                return (row, worker, hours)
            }
            guard hours > 0 else { return nil }
            return (row, worker, hours)
        }
        let draftHoursByWorker = Dictionary(grouping: validLaborRows, by: { $0.worker.id })
            .mapValues { rows in rows.reduce(Decimal(0)) { $0 + $1.hours } }
        let validEquipmentRows = draftEquipmentPricingRows

        return PricingService.financials(
            laborItems: validLaborRows.map { row in
                return LaborPricingItem(
                    isOwner: row.worker.isOwner,
                    hours: row.hours,
                    paymentType: row.worker.paymentType,
                    dailyRate: draftDailyAmount(for: row.row, worker: row.worker, on: date),
                    dailyAllocationHours: draftDailyAllocationHours(
                        for: row.worker,
                        draftHours: draftHoursByWorker[row.worker.id] ?? 0
                    ),
                    internalHourlyCost: row.worker.internalHourlyCost,
                    sellingHourlyRate: draftSellingRate(for: row.row, worker: row.worker, hours: row.hours),
                    internalCostOverride: draftInternalCost(for: row.row, worker: row.worker, hours: row.hours),
                    clientChargeOverride: draftClientCharge(for: row.row, worker: row.worker, hours: row.hours)
                )
            },
            expenseItems: expenseRows.compactMap { row in
                guard let rawCost = AppFormat.decimal(from: row.rawCostText), rawCost > 0 else { return nil }
                return ExpensePricingItem(
                    rawCost: rawCost,
                    markupPercentage: AppFormat.decimal(from: row.markupText) ?? 0,
                    isBillable: row.isBillable
                )
            },
            equipmentCost: validEquipmentRows.reduce(Decimal(0)) { $0 + $1.cost },
            equipmentCharge: validEquipmentRows.reduce(Decimal(0)) { $0 + $1.charge },
            fixedPrice: fixedPrice
        )
    }

    private var draftEquipmentPricingRows: [DraftEquipmentPricingRow] {
        equipmentRows.compactMap { row in
            guard
                let equipmentID = row.equipmentID,
                let item = equipment.first(where: { $0.id == equipmentID }),
                let quantity = AppFormat.decimal(from: row.quantityText),
                quantity > 0
            else { return nil }

            let billingUnit = row.billingUnit
            let chargeRate = AppFormat.decimal(from: row.chargeText) ?? item.hourlyCharge
            let internalRate = AppFormat.decimal(from: row.internalCostText) ?? item.internalHourlyCost
            guard chargeRate >= 0, internalRate >= 0 else { return nil }

            return DraftEquipmentPricingRow(
                row: row,
                item: item,
                quantity: quantity,
                billingUnit: billingUnit,
                chargeRate: chargeRate,
                internalRate: internalRate
            )
        }
    }

    private func defaultWorkDayType(for worker: Worker, on date: Date) -> WorkDayType {
        guard !worker.isOwner, worker.paymentType == .daily else { return .fullDay }
        let day = calendar.startOfDay(for: date)
        return workDays.first {
            $0.worker?.id == worker.id && calendar.isDate($0.date, inSameDayAs: day)
        }?.dayType ?? .fullDay
    }

    private func draftWorkDayType(for row: DraftLaborRow, worker: Worker, on date: Date) -> WorkDayType {
        if let raw = row.workDayTypeRaw, let type = WorkDayType(rawValue: raw) {
            return type
        }
        return row.workDayType
    }

    private func draftDailyAmount(for row: DraftLaborRow, worker: Worker, on date: Date) -> Decimal {
        guard !worker.isOwner, worker.paymentType == .daily else { return 0 }
        let hours = max(0, AppFormat.decimal(from: row.hoursText) ?? 0)
        return draftRowAccounting(for: row, worker: worker, hours: hours).collaboratorCost
    }

    private func draftDailyAllocationHours(for worker: Worker, draftHours: Decimal) -> Decimal? {
        guard !worker.isOwner, worker.paymentType == .daily else { return nil }
        let totalDayHours = existingHours(for: worker, on: date) + draftHours
        guard totalDayHours > 0 else { return nil }
        return totalDayHours
    }

    private func draftSellingRate(for row: DraftLaborRow, worker: Worker, hours: Decimal) -> Decimal {
        if worker.isOwner,
           let ownerAmount = AppFormat.decimal(from: row.ownerAmountText ?? ""),
           ownerAmount >= 0,
           hours > 0 {
            return ownerAmount / hours
        }
        if let rate = AppFormat.decimal(from: row.sellingRateText ?? ""), rate >= 0 {
            return rate
        }
        if let suggestedHourlyServiceRate, suggestedHourlyServiceRate >= 0 {
            return suggestedHourlyServiceRate
        }
        return worker.sellingHourlyRate
    }

    private func draftInternalCost(for row: DraftLaborRow, worker: Worker, hours: Decimal) -> Decimal? {
        guard !worker.isOwner else { return nil }
        return draftCollaboratorCost(for: row, worker: worker, hours: hours)
    }

    private func draftCollaboratorCost(for row: DraftLaborRow, worker: Worker, hours: Decimal) -> Decimal {
        draftRowAccounting(for: row, worker: worker, hours: hours).collaboratorCost
    }

    private func draftClientCharge(for row: DraftLaborRow, worker: Worker, hours: Decimal) -> Decimal {
        draftRowAccounting(for: row, worker: worker, hours: hours).clientCharge
    }

    private func draftRowAccounting(for row: DraftLaborRow, worker: Worker, hours: Decimal) -> LaborRowAccountingValues {
        PricingService.laborRowAccounting(
            isOwner: worker.isOwner,
            workedHours: hours,
            paymentType: worker.paymentType,
            dailyRate: worker.dailyRate,
            internalHourlyCost: worker.internalHourlyCost,
            sellingRate: draftSellingRate(for: row, worker: worker, hours: hours),
            dayType: draftWorkDayType(for: row, worker: worker, on: date),
            customDailyAmount: AppFormat.decimal(from: row.dailyAmountText ?? ""),
            ownerAmount: AppFormat.decimal(from: row.ownerAmountText ?? "")
        )
    }

    private func existingHours(for worker: Worker, on date: Date) -> Decimal {
        jobs
            .filter { $0.status != .cancelled && calendar.isDate($0.date, inSameDayAs: date) }
            .flatMap(\.laborEntries)
            .filter { $0.worker?.id == worker.id && $0.paymentTypeSnapshot == .daily }
            .reduce(Decimal(0)) { $0 + $1.hours }
    }
    private var validationMessages: [String] {
        var messages: [String] = []
        if selectedClient == nil {
            messages.append("Il cliente è obbligatorio.")
        }
        if let fixedPrice, fixedPrice < 0 {
            messages.append("Il prezzo concordato non può essere negativo.")
        } else if !fixedPriceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && fixedPrice == nil {
            messages.append("Il prezzo concordato non è valido. Usa un numero come 1234,50.")
        }
        for row in laborRows {
            let worker = row.workerID.flatMap { id in workers.first { $0.id == id } }
            let hasWorker = worker != nil
            let hasHours = !row.hoursText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let hasSellingRate = !(row.sellingRateText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let hasOwnerAmount = !(row.ownerAmountText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let hasDailyAmount = !(row.dailyAmountText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if hasWorker || hasHours || hasSellingRate || hasOwnerAmount || hasDailyAmount {
                if !hasWorker {
                    messages.append("Seleziona un collaboratore per ogni riga compilata.")
                } else if worker?.isOwner == false, worker?.paymentType == .daily {
                    if hasHours && AppFormat.decimal(from: row.hoursText).map({ $0 >= 0 }) != true {
                        messages.append("Le ore lavorate dei collaboratori devono essere zero o positive.")
                    }
                } else if AppFormat.decimal(from: row.hoursText).map({ $0 > 0 }) != true {
                    messages.append("Le ore dei collaboratori devono essere maggiori di zero.")
                }
                if hasSellingRate && AppFormat.decimal(from: row.sellingRateText ?? "").map({ $0 >= 0 }) != true {
                    messages.append("La tariffa della manodopera deve essere zero o positiva.")
                }
                if worker?.isOwner == true,
                   hasOwnerAmount,
                   AppFormat.decimal(from: row.ownerAmountText ?? "").map({ $0 >= 0 }) != true {
                    messages.append("Il valore lavoro titolare deve essere zero o positivo.")
                }
                if worker?.isOwner == false,
                   worker?.paymentType == .daily,
                   row.workDayType == .custom,
                   AppFormat.decimal(from: row.dailyAmountText ?? "").map({ $0 >= 0 }) != true {
                    messages.append("Inserisci un importo personalizzato zero o positivo per la giornata del collaboratore.")
                }
            }
        }
        for row in expenseRows {
            if row.category == nil {
                messages.append("Seleziona una categoria per ogni spesa o materiale.")
            }
            if row.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                messages.append("Scrivi una descrizione per ogni spesa o materiale.")
            }
            if AppFormat.decimal(from: row.rawCostText).map({ $0 > 0 }) != true {
                messages.append("Il costo di spese e materiali deve essere maggiore di zero.")
            }
            if row.isBillable && AppFormat.decimal(from: row.markupText).map({ $0 >= 0 }) != true {
                messages.append("Il ricarico di spese e materiali deve essere zero o positivo.")
            }
        }
        for row in equipmentRows where row.hasContent {
            let item = row.equipmentID.flatMap { id in equipment.first { $0.id == id } }
            if item == nil {
                messages.append("Seleziona un’attrezzatura per ogni riga compilata.")
            }
            if AppFormat.decimal(from: row.quantityText).map({ $0 > 0 }) != true {
                messages.append("La quantità dell’attrezzatura deve essere maggiore di zero.")
            }
            if !row.chargeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               AppFormat.decimal(from: row.chargeText).map({ $0 >= 0 }) != true {
                messages.append("L’addebito attrezzatura deve essere zero o positivo.")
            }
            if !row.internalCostText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               AppFormat.decimal(from: row.internalCostText).map({ $0 >= 0 }) != true {
                messages.append("Il costo interno attrezzatura deve essere zero o positivo.")
            }
        }
        if let serviceQuantityValidationMessage {
            messages.append(serviceQuantityValidationMessage)
        }
        if hasDraftPaymentDetails {
            if paymentMethod == nil {
                messages.append("Seleziona il metodo incasso cliente.")
            }
            if paymentAmount.map({ $0 > 0 }) != true {
                messages.append("L’importo incassato deve essere maggiore di zero.")
            } else if let paymentAmount, paymentAmount > draftFinancials.sellingPrice {
                messages.append("L’importo incassato non può superare il totale intervento.")
            }
        }
        return messages
    }
    private var isValid: Bool { validationMessages.isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section("Cliente") {
                    TextField("Cerca cliente", text: $clientSearchText)
                        .autocorrectionDisabled()

                    Picker("Cliente", selection: $clientID) {
                        Text("Seleziona un cliente").tag(nil as UUID?)
                        ForEach(visibleClients) { client in
                            Text(client.name).tag(client.id as UUID?)
                        }
                    }
                    .onChange(of: clientID) {
                        if clientID != nil {
                            clientSearchText = ""
                        }
                    }

                    if !clientSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && filteredClients.isEmpty {
                        Text("Nessun cliente trovato.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        showingNewClient = true
                    } label: {
                        Label("Crea nuovo cliente", systemImage: "person.badge.plus")
                    }
                    if attemptedSave && selectedClient == nil {
                        ValidationMessage("Il cliente è obbligatorio.")
                    }
                }

                Section("Dettagli intervento") {
                    DatePicker("Data intervento", selection: $date, displayedComponents: [.date])
                    TextField("Titolo opzionale", text: $title)
                    Picker("Servizio/categoria", selection: $selectedServiceName) {
                        Text("Nessun servizio").tag(nil as String?)
                        ForEach(serviceOptions, id: \.self) { service in
                            Text(service).tag(service as String?)
                        }
                    }
                    .onChange(of: selectedServiceName) {
                        configureServiceQuantityForSelectedService()
                        guard let service = selectedService else {
                            clearAppliedServiceSuggestionIfNeeded()
                            return
                        }
                        applyServiceSuggestion(force: service.defaultRate > 0)
                    }
                    if shouldShowServiceQuantityInput {
                        HStack {
                            Text(serviceQuantityLabel)
                            Spacer()
                            TextField(serviceQuantityLabel, text: $serviceQuantityText)
                                .multilineTextAlignment(.trailing)
                                .decimalInputStyle()
                                .focused($focusedField, equals: .serviceQuantity)
                                .onSubmit { formatServiceQuantityIfValid() }
                        }
                        if attemptedSave, let serviceQuantityValidationMessage {
                            ValidationMessage(serviceQuantityValidationMessage)
                        }
                    }
                    if let suggestion = servicePriceSuggestion {
                        LabeledValue(label: "Tipo tariffa", value: suggestion.billingUnit.title, symbol: "clock")
                        LabeledValue(label: "Tariffa suggerita", value: suggestion.rateText, symbol: "tag")
                        LabeledValue(label: "Totale suggerito", value: AppFormat.currency(suggestion.total), symbol: "sum")
                        Text(suggestion.calculationText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text("Campo opzionale: usa la descrizione se il servizio non serve.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if selectedServiceName == DefaultJobServices.other {
                        TextField("Servizio personalizzato", text: $customServiceName)
                    }
                    TextField("Descrizione lavoro", text: $jobDescription, axis: .vertical)
                        .lineLimit(2...5)
                    Text("La descrizione è facoltativa. Se manca, verrà mostrato il nome del cliente.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Destinazione incasso") {
                    Picker("Dove va questo lavoro?", selection: $billingOwner) {
                        ForEach(BillingOwner.allCases) { owner in
                            Text(owner.shortTitle).tag(owner)
                        }
                    }
                    .pickerStyle(.segmented)
                    Text("Fattura ufficiale entra nel fatturato fiscale. Conto / da documentare resta separato per contanti, somme da documentare o pagamenti collaboratori.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Collaboratori e ore") {
                    if workers.isEmpty {
                        Text("Crea prima i collaboratori in Collaboratori o Impostazioni.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(laborRows) { row in
                            DraftLaborRowView(
                                row: bindingForLaborRow(id: row.id, fallback: row),
                                workers: workers.filter(\.isActive),
                                suggestedSellingRate: suggestedHourlyServiceRate,
                                defaultWorkDayType: { defaultWorkDayType(for: $0, on: date) },
                                remove: { removeLaborRow(row.id) }
                            )
                        }
                    }
                    Button {
                        laborRows.append(DraftLaborRow())
                    } label: {
                        Label("+ Aggiungi collaboratore", systemImage: "person.badge.plus")
                    }
                    LabeledValue(label: "Ore totali", value: AppFormat.hours(laborRows.reduce(0) { $0 + max(0, AppFormat.decimal(from: $1.hoursText) ?? 0) }), symbol: "clock")
                    LabeledValue(label: "Addebitato al cliente", value: AppFormat.currency(draftFinancials.laborCharge), symbol: "tag")
                    LabeledValue(label: "Costo collaboratori", value: AppFormat.currency(draftFinancials.collaboratorLaborCost), symbol: "person.2")
                    LabeledValue(label: "Valore lavoro titolare", value: AppFormat.currency(draftFinancials.ownerLaborValue), symbol: "person.crop.circle")
                    if draftFinancials.ownerLaborValue > 0 || draftFinancials.ownerLaborCost > 0 {
                        LabeledValue(label: "Costo interno titolare", value: AppFormat.currency(draftFinancials.ownerLaborCost), symbol: "person.crop.circle.badge.minus")
                        LabeledValue(label: "Margine titolare", value: AppFormat.currency(draftFinancials.ownerLaborProfit), symbol: "chart.line.uptrend.xyaxis")
                    }
                    LabeledValue(label: "Totale da chiedere al cliente", value: AppFormat.currency(draftFinancials.sellingPrice), symbol: "sum")
                }

                Section("Spese e materiali") {
                    if expenseRows.isEmpty {
                        Text("Nessuna spesa o materiale inserito.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(expenseRows) { row in
                            DraftExpenseRowView(
                                row: bindingForExpenseRow(id: row.id, fallback: row),
                                remove: { removeExpenseRow(row.id) }
                            )
                        }
                    }
                    Button {
                        expenseRows.append(DraftExpenseRow())
                    } label: {
                        Label("+ Aggiungi spesa o materiale", systemImage: "plus.circle")
                    }
                }

                Section("Attrezzature") {
                    if equipment.isEmpty {
                        Text("Crea prima un’attrezzatura in Impostazioni > Attrezzature.")
                            .foregroundStyle(.secondary)
                    } else {
                        if equipmentRows.isEmpty {
                            Text("Nessuna attrezzatura inserita.")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(equipmentRows) { row in
                            DraftEquipmentRowView(
                                row: bindingForEquipmentRow(id: row.id, fallback: row),
                                equipment: equipment,
                                remove: { removeEquipmentRow(row.id) }
                            )
                        }
                        Button {
                            equipmentRows.append(DraftEquipmentRow())
                        } label: {
                            Label("+ Aggiungi attrezzatura", systemImage: "wrench.and.screwdriver")
                        }
                    }
                    if draftFinancials.equipmentCost > 0 || draftFinancials.equipmentCharge > 0 {
                        LabeledValue(label: "Costi attrezzature", value: AppFormat.currency(draftFinancials.equipmentCost), symbol: "wrench.and.screwdriver")
                        LabeledValue(label: "Addebitato al cliente", value: AppFormat.currency(draftFinancials.equipmentCharge), symbol: "tag")
                    }
                }

                Section("Totale cliente") {
                    TextField("Prezzo concordato", text: $fixedPriceText)
                        .decimalInputStyle()
                        .focused($focusedField, equals: .fixedPrice)
                        .onSubmit { formatFixedPriceIfValid() }
                    Text("Lascia vuoto per usare il totale calcolato in tempo reale da collaboratori, spese e attrezzature.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    LabeledValue(
                        label: "Totale calcolato in tempo reale",
                        value: AppFormat.currency(draftFinancials.calculatedPrice),
                        symbol: "function"
                    )
                    LabeledValue(
                        label: "Totale da chiedere al cliente",
                        value: AppFormat.currency(draftFinancials.sellingPrice),
                        symbol: "sum"
                    )
                }

                Section("Incasso cliente") {
                    LabeledValue(
                        label: "Stato incasso",
                        value: draftPaymentStatus.title,
                        symbol: draftPaymentStatus.symbol
                    )
                    Picker("Metodo incasso", selection: $paymentMethod) {
                        Text("Seleziona").tag(nil as PaymentMethod?)
                        ForEach(PaymentMethod.allCases) { method in
                            Text(method.title).tag(method as PaymentMethod?)
                        }
                    }
                    TextField("Importo incassato", text: $paymentAmountText)
                        .decimalInputStyle()
                        .focused($focusedField, equals: .paymentAmount)
                    DatePicker("Data incasso", selection: $paymentDate, displayedComponents: .date)
                    TextField("Note incasso", text: $paymentNotes, axis: .vertical)
                        .lineLimit(2...4)
                    Text("Questa sezione riguarda solo il denaro ricevuto dal cliente.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Riepilogo") {
                    LabeledValue(label: "Totale da chiedere al cliente", value: AppFormat.currency(draftFinancials.sellingPrice), symbol: "sum")
                    LabeledValue(label: "Costi collaboratori", value: AppFormat.currency(draftFinancials.collaboratorLaborCost), symbol: "person.2")
                    LabeledValue(label: "Costi materiali/spese", value: AppFormat.currency(draftFinancials.expenseCost), symbol: "creditcard")
                    LabeledValue(label: "Costi attrezzature", value: AppFormat.currency(draftFinancials.equipmentCost), symbol: "wrench.and.screwdriver")
                    LabeledValue(label: "Valore lavoro titolare", value: AppFormat.currency(draftFinancials.ownerLaborValue), symbol: "person.crop.circle")
                    if draftFinancials.ownerLaborValue > 0 || draftFinancials.ownerLaborCost > 0 {
                        LabeledValue(label: "Costo interno titolare", value: AppFormat.currency(draftFinancials.ownerLaborCost), symbol: "person.crop.circle.badge.minus")
                        LabeledValue(label: "Margine titolare", value: AppFormat.currency(draftFinancials.ownerLaborProfit), symbol: "chart.line.uptrend.xyaxis")
                    }
                    LabeledValue(label: "Utile ricarico collaboratori", value: AppFormat.currency(draftFinancials.collaboratorLaborProfit), symbol: "chart.line.uptrend.xyaxis")
                    LabeledValue(label: "Utile ricarico spese/materiali", value: AppFormat.currency(draftFinancials.expenseProfit), symbol: "shippingbox")
                    LabeledValue(label: "Utile attrezzature", value: AppFormat.currency(draftFinancials.equipmentProfit), symbol: "wrench.and.screwdriver")
                    if draftFinancials.fixedPriceAdjustment != 0 {
                        LabeledValue(label: fixedPriceAdjustmentLabel(draftFinancials.fixedPriceAdjustment), value: AppFormat.currency(draftFinancials.fixedPriceAdjustment), symbol: "equal")
                    }
                    LabeledValue(label: "Utile totale", value: AppFormat.currency(draftFinancials.profit), symbol: "chart.line.uptrend.xyaxis")

                    if attemptedSave {
                        ForEach(validationMessages, id: \.self) { message in
                            ValidationMessage(message)
                        }
                    }
                }

                Section("Note") {
                    TextField("Note", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                }
            }
            .navigationTitle("Nuovo intervento")
            .onChange(of: focusedField) {
                if focusedField != .fixedPrice {
                    formatFixedPriceIfValid()
                }
                if focusedField != .serviceQuantity {
                    formatServiceQuantityIfValid()
                }
                if focusedField != .paymentAmount {
                    formatPaymentAmountIfValid()
                }
            }
            .onChange(of: fixedPriceText) {
                let current = fixedPriceText.trimmingCharacters(in: .whitespacesAndNewlines)
                if serviceSuggestionApplied,
                   !lastSuggestedFixedPriceText.isEmpty,
                   current != lastSuggestedFixedPriceText {
                    serviceSuggestionApplied = false
                }
            }
            .onChange(of: serviceSuggestionFingerprint) {
                applyServiceSuggestion()
            }
            .onChange(of: draftFingerprint) {
                scheduleDraftSave()
            }
            .onChange(of: scenePhase) {
                if scenePhase != .active {
                    draftSaveTask?.cancel()
                    saveDraftIfNeeded()
                }
            }
            .onAppear {
                guard !checkedForSavedDraft else { return }
                checkedForSavedDraft = true
                if NewJobDraftStore.load() != nil {
                    showingDraftRecovery = true
                } else {
                    saveDraftIfNeeded()
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { requestCancel() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva intervento") { save() }
                        .fontWeight(.semibold)
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 520, minHeight: 720)
        .sheet(isPresented: $showingNewClient) {
            NewClientView { client in
                clientID = client.id
                clientSearchText = ""
            }
        }
        .alert("Bozza trovata", isPresented: $showingDraftRecovery) {
            Button("Riprendi bozza") {
                restoreDraft()
            }
            Button("Elimina bozza", role: .destructive) {
                draftSaveTask?.cancel()
                NewJobDraftStore.clear()
                saveDraftIfNeeded()
            }
        } message: {
            Text("Vuoi riprendere la bozza dell’intervento oppure eliminarla?")
        }
        .alert("Eliminare bozza?", isPresented: $showingDiscardConfirmation) {
            Button("Continua a modificare", role: .cancel) {}
            Button("Elimina bozza", role: .destructive) {
                draftSaveTask?.cancel()
                NewJobDraftStore.clear()
                dismiss()
            }
        } message: {
            Text("Le informazioni inserite nel nuovo intervento non verranno salvate.")
        }
        .interactiveDismissDisabled(hasUnsavedDraftContent)
    }

    private var currentDraft: NewJobDraft {
        NewJobDraft(
            clientID: clientID,
            selectedServiceName: selectedServiceName,
            customServiceName: customServiceName,
            serviceQuantityText: serviceQuantityText,
            date: date,
            title: title,
            jobDescription: jobDescription,
            status: status,
            billingOwnerRaw: billingOwner.rawValue,
            notes: notes,
            clientSearchText: clientSearchText,
            laborRows: laborRows,
            expenseRows: expenseRows,
            equipmentRows: equipmentRows,
            fixedPriceText: fixedPriceText,
            paymentMethod: paymentMethod,
            paymentAmountText: paymentAmountText,
            paymentDate: paymentDate,
            paymentNotes: paymentNotes
        )
    }

    private var draftFingerprint: String {
        currentDraft.fingerprint
    }

    private var hasUnsavedDraftContent: Bool {
        if clientID != initialClientID { return true }
        if abs(date.timeIntervalSince(initialDate)) > 1 { return true }
        if selectedServiceName != nil { return true }
        if !customServiceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if !serviceQuantityText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if !jobDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if billingOwner != .titolare { return true }
        if !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if !clientSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if laborRows.contains(where: { $0.hasContent }) { return true }
        if expenseRows.contains(where: { $0.hasContent }) { return true }
        if equipmentRows.contains(where: { $0.hasContent }) { return true }
        if !fixedPriceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if paymentMethod != nil { return true }
        if !paymentAmountText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if hasDraftPaymentDetails && abs(paymentDate.timeIntervalSince(initialPaymentDate)) > 1 { return true }
        if !paymentNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        return false
    }

    private func saveDraftIfNeeded() {
        guard checkedForSavedDraft, !showingDraftRecovery, !isSaving else { return }
        if hasUnsavedDraftContent {
            NewJobDraftStore.save(currentDraft)
        } else {
            NewJobDraftStore.clear()
        }
    }

    private func scheduleDraftSave() {
        guard checkedForSavedDraft, !showingDraftRecovery, !isSaving else { return }
        draftSaveTask?.cancel()
        draftSaveTask = Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                saveDraftIfNeeded()
            }
        }
    }

    private func restoreDraft() {
        guard let draft = NewJobDraftStore.load() else { return }
        clientID = draft.clientID
        selectedServiceName = draft.selectedServiceName
        customServiceName = draft.customServiceName
        serviceQuantityText = draft.serviceQuantityText ?? defaultServiceQuantityText(for: selectedService)
        date = draft.date
        title = draft.title
        jobDescription = draft.jobDescription
        status = draft.status
        billingOwner = BillingOwner(rawValue: draft.billingOwnerRaw ?? "") ?? .titolare
        notes = draft.notes
        clientSearchText = draft.clientSearchText
        laborRows = draft.laborRows.isEmpty ? [DraftLaborRow()] : draft.laborRows
        expenseRows = draft.expenseRows
        equipmentRows = draft.equipmentRows
        fixedPriceText = draft.fixedPriceText
        paymentMethod = draft.paymentMethod
        paymentAmountText = draft.paymentAmountText
        paymentDate = draft.paymentDate
        paymentNotes = draft.paymentNotes
    }

    private func requestCancel() {
        if hasUnsavedDraftContent {
            draftSaveTask?.cancel()
            saveDraftIfNeeded()
            showingDiscardConfirmation = true
        } else {
            draftSaveTask?.cancel()
            NewJobDraftStore.clear()
            dismiss()
        }
    }

    private func bindingForLaborRow(id: UUID, fallback: DraftLaborRow) -> Binding<DraftLaborRow> {
        Binding(
            get: {
                laborRows.first { $0.id == id } ?? fallback
            },
            set: { newValue in
                guard let index = laborRows.firstIndex(where: { $0.id == id }) else { return }
                laborRows[index] = newValue
            }
        )
    }

    private func bindingForExpenseRow(id: UUID, fallback: DraftExpenseRow) -> Binding<DraftExpenseRow> {
        Binding(
            get: {
                expenseRows.first { $0.id == id } ?? fallback
            },
            set: { newValue in
                guard let index = expenseRows.firstIndex(where: { $0.id == id }) else { return }
                expenseRows[index] = newValue
            }
        )
    }

    private func bindingForEquipmentRow(id: UUID, fallback: DraftEquipmentRow) -> Binding<DraftEquipmentRow> {
        Binding(
            get: {
                equipmentRows.first { $0.id == id } ?? fallback
            },
            set: { newValue in
                guard let index = equipmentRows.firstIndex(where: { $0.id == id }) else { return }
                equipmentRows[index] = newValue
            }
        )
    }

    private func formatFixedPriceIfValid() {
        guard let fixedPrice, fixedPrice >= 0 else { return }
        fixedPriceText = AppFormat.currencyInput(fixedPrice)
    }

    private func formatServiceQuantityIfValid() {
        guard
            !serviceQuantityText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            let serviceQuantity,
            serviceQuantity >= 0
        else { return }
        serviceQuantityText = AppFormat.inputNumber(serviceQuantity)
    }

    private func configureServiceQuantityForSelectedService() {
        serviceQuantityText = defaultServiceQuantityText(for: selectedService)
    }

    private func defaultServiceQuantityText(for service: ServiceType?) -> String {
        switch service?.billingUnit {
        case .hourly:
            return ""
        case .daily:
            return "1"
        case nil:
            return ""
        }
    }

    private func applyServiceSuggestion(force: Bool = false) {
        guard let suggestion = servicePriceSuggestion, suggestion.total > 0 else {
            clearAppliedServiceSuggestionIfNeeded()
            return
        }

        let formatted = AppFormat.currencyInput(suggestion.total)
        let current = fixedPriceText.trimmingCharacters(in: .whitespacesAndNewlines)
        let canApply = force
            || current.isEmpty
            || serviceSuggestionApplied
            || current == lastSuggestedFixedPriceText

        guard canApply else { return }
        lastSuggestedFixedPriceText = formatted
        serviceSuggestionApplied = true
        fixedPriceText = formatted
    }

    private func clearAppliedServiceSuggestionIfNeeded() {
        let current = fixedPriceText.trimmingCharacters(in: .whitespacesAndNewlines)
        if serviceSuggestionApplied,
           current == lastSuggestedFixedPriceText {
            fixedPriceText = ""
        }
        serviceSuggestionApplied = false
        lastSuggestedFixedPriceText = ""
    }

    private func formatPaymentAmountIfValid() {
        guard let paymentAmount, paymentAmount >= 0 else { return }
        paymentAmountText = AppFormat.currencyInput(paymentAmount)
    }

    private func removeLaborRow(_ id: UUID) {
        laborRows.removeAll { $0.id == id }
        if laborRows.isEmpty { laborRows.append(DraftLaborRow()) }
    }

    private func removeExpenseRow(_ id: UUID) {
        expenseRows.removeAll { $0.id == id }
    }

    private func removeEquipmentRow(_ id: UUID) {
        equipmentRows.removeAll { $0.id == id }
    }

    private func resolvedService() -> ServiceType? {
        if let selectedService {
            return selectedService
        }
        let serviceName = resolvedServiceName
        guard !serviceName.isEmpty else { return nil }
        if let existing = services.first(where: { $0.name.localizedCaseInsensitiveCompare(serviceName) == .orderedSame }) {
            return existing
        }
        let service = ServiceType(name: serviceName, category: selectedServiceName == DefaultJobServices.other ? "Altro" : "Manutenzione")
        modelContext.insert(service)
        return service
    }

    private func save() {
        attemptedSave = true
        formatFixedPriceIfValid()
        guard isValid, let selectedClient else { return }

        let service = resolvedService()
        let laborEntries: [LaborEntry] = laborRows.compactMap { row in
            guard let worker = workers.first(where: { $0.id == row.workerID }) else { return nil }
            let hours = max(0, AppFormat.decimal(from: row.hoursText) ?? 0)
            guard (!worker.isOwner && worker.paymentType == .daily) || hours > 0 else { return nil }
            return LaborEntry(
                worker: worker,
                hours: hours,
                paymentTypeSnapshot: worker.paymentType,
                dailyRateSnapshot: worker.dailyRate,
                internalHourlyCostSnapshot: worker.internalHourlyCost,
                sellingHourlyRateSnapshot: draftSellingRate(for: row, worker: worker, hours: hours),
                collaboratorCostSnapshot: draftCollaboratorCost(for: row, worker: worker, hours: hours),
                clientChargeSnapshot: draftClientCharge(for: row, worker: worker, hours: hours)
            )
        }
        let resolvedPaymentStatus = draftPaymentStatus
        let savedStatus: JobStatus = Calendar.current.startOfDay(for: date) > Calendar.current.startOfDay(for: .now)
            ? .scheduled
            : .completed
        let job = Job(
            client: selectedClient,
            date: date,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            jobDescription: jobDescription,
            serviceType: service,
            status: savedStatus,
            notes: notes,
            pricingMode: fixedPrice == nil ? .calculated : .fixed,
            fixedPrice: fixedPrice ?? 0,
            paymentStatus: resolvedPaymentStatus,
            paymentMethod: resolvedPaymentStatus == .unpaid ? nil : paymentMethod,
            paidAmount: resolvedPaymentStatus == .unpaid ? 0 : (paymentAmount ?? 0),
            paymentDate: resolvedPaymentStatus == .unpaid ? nil : paymentDate,
            paymentNotes: resolvedPaymentStatus == .unpaid ? "" : paymentNotes,
            totalAmount: draftFinancials.sellingPrice,
            billingOwner: billingOwner,
            laborEntries: laborEntries
        )
        modelContext.insert(job)
        if resolvedPaymentStatus != .unpaid,
           let paymentAmount,
           paymentAmount > 0,
           let paymentMethod {
            let incasso = ClientIncasso(
                job: job,
                client: selectedClient,
                linkedJobID: job.id,
                linkedClientID: selectedClient.id,
                date: paymentDate,
                amount: paymentAmount,
                method: paymentMethod,
                notes: paymentNotes.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            modelContext.insert(incasso)
            ClientIncassoService.syncLegacyFields(for: job, incassi: [incasso], totalAmount: draftFinancials.sellingPrice)
        }
        for row in expenseRows {
            guard
                let category = row.category,
                let rawCost = AppFormat.decimal(from: row.rawCostText),
                rawCost > 0
            else { continue }
            let expense = Expense(
                date: date,
                client: selectedClient,
                job: job,
                category: category,
                expenseDescription: row.description.trimmingCharacters(in: .whitespacesAndNewlines),
                rawCost: rawCost,
                markupPercentage: row.isBillable ? (AppFormat.decimal(from: row.markupText) ?? 0) : 0,
                isBillable: row.isBillable
            )
            modelContext.insert(expense)
            job.expenses.append(expense)
        }
        for row in draftEquipmentPricingRows {
            let usage = EquipmentUsage(
                job: job,
                equipment: row.item,
                equipmentNameSnapshot: row.item.name,
                hours: row.quantity,
                hourlyChargeSnapshot: row.chargeRate,
                internalHourlyCostSnapshot: row.internalRate,
                billingUnitSnapshot: row.billingUnit,
                notes: row.row.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            modelContext.insert(usage)
            job.equipmentUsages.append(usage)
        }
        applyDraftWorkDaySelections(for: job)
        isSaving = true
        draftSaveTask?.cancel()
        NewJobDraftStore.clear()
        dismiss()
    }

    private func applyDraftWorkDaySelections(for job: Job) {
        var synchronizedWorkDays = workDays
        for row in laborRows {
            guard
                let worker = workers.first(where: { $0.id == row.workerID }),
                !worker.isOwner,
                worker.paymentType == .daily,
                let workDay = CollaboratorAccountingService.ensureWorkDay(
                    for: worker,
                    on: job.date,
                    jobs: jobs + [job],
                    workDays: synchronizedWorkDays,
                    context: modelContext
                )
            else { continue }

            let dayType = draftWorkDayType(for: row, worker: worker, on: job.date)
            let customAmount = AppFormat.decimal(from: row.dailyAmountText ?? "")
            CollaboratorAccountingService.apply(
                dayType: dayType,
                to: workDay,
                worker: worker,
                dailyRateOverride: worker.dailyRate,
                customAmount: customAmount
            )
            if !synchronizedWorkDays.contains(where: { $0.id == workDay.id }) {
                synchronizedWorkDays.append(workDay)
            }
        }
    }

    private enum Field: Hashable {
        case fixedPrice, serviceQuantity, paymentAmount
    }

    private func uniqueServiceNames(_ names: [String]) -> [String] {
        names.reduce(into: [String]()) { result, name in
            if !result.contains(where: { $0.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
                result.append(name)
            }
        }
    }
}

private enum DefaultJobServices {
    static let other = "Altro"
}

private func fixedPriceAdjustmentLabel(_ value: Decimal) -> String {
    if value < 0 {
        return "Sconto/perdita rispetto al calcolato"
    }
    if value > 0 {
        return "Maggiorazione rispetto al calcolato"
    }
    return "Adeguamento prezzo concordato"
}

private struct ServicePriceSuggestion {
    let rate: Decimal
    let billingUnit: BillingUnit
    let quantity: Decimal

    var total: Decimal {
        rate * quantity
    }

    var rateText: String {
        "\(AppFormat.currency(rate))\(billingUnit.shortSuffix)"
    }

    var calculationText: String {
        "\(rateText) × \(quantityText) = \(AppFormat.currency(total))"
    }

    private var quantityText: String {
        switch billingUnit {
        case .hourly:
            return "\(AppFormat.number(quantity)) \(quantity == 1 ? "ora" : "ore")"
        case .daily:
            return "\(AppFormat.number(quantity)) \(quantity == 1 ? "giornata" : "giornate")"
        }
    }
}

private struct NewJobDraft: Codable, Equatable {
    var clientID: UUID?
    var selectedServiceName: String?
    var customServiceName: String
    var serviceQuantityText: String?
    var date: Date
    var title: String
    var jobDescription: String
    var status: JobStatus
    var billingOwnerRaw: String?
    var notes: String
    var clientSearchText: String
    var laborRows: [DraftLaborRow]
    var expenseRows: [DraftExpenseRow]
    var equipmentRows: [DraftEquipmentRow]
    var fixedPriceText: String
    var paymentMethod: PaymentMethod?
    var paymentAmountText: String
    var paymentDate: Date
    var paymentNotes: String

    var fingerprint: String {
        let laborFingerprint = laborRows.map(\.fingerprint).joined(separator: "|")
        let expenseFingerprint = expenseRows.map(\.fingerprint).joined(separator: "|")
        let equipmentFingerprint = equipmentRows.map(\.fingerprint).joined(separator: "|")
        let dateFingerprint = String(date.timeIntervalSinceReferenceDate)
        let paymentDateFingerprint = String(paymentDate.timeIntervalSinceReferenceDate)
        let parts: [String] = [
            clientID?.uuidString ?? "",
            selectedServiceName ?? "",
            customServiceName,
            serviceQuantityText ?? "",
            dateFingerprint,
            title,
            jobDescription,
            status.rawValue,
            billingOwnerRaw ?? BillingOwner.titolare.rawValue,
            notes,
            clientSearchText,
            laborFingerprint,
            expenseFingerprint,
            equipmentFingerprint,
            fixedPriceText,
            paymentMethod?.rawValue ?? "",
            paymentAmountText,
            paymentDateFingerprint,
            paymentNotes
        ]
        return parts.joined(separator: "#")
    }
}

private enum NewJobDraftStore {
    private static let key = "gardenops.newJobDraft.v2"

    static func load() -> NewJobDraft? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(NewJobDraft.self, from: data)
    }

    static func save(_ draft: NewJobDraft) {
        guard let data = try? JSONEncoder().encode(draft) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}

private struct DraftLaborRow: Identifiable, Codable, Equatable {
    var id = UUID()
    var workerID: UUID?
    var hoursText = ""
    var sellingRateText: String?
    var ownerAmountText: String?
    var workDayTypeRaw: String?
    var dailyAmountText: String?

    var workDayType: WorkDayType {
        get { WorkDayType(rawValue: workDayTypeRaw ?? "") ?? .fullDay }
        set { workDayTypeRaw = newValue.rawValue }
    }

    var hasContent: Bool {
        workerID != nil
            || !hoursText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !(sellingRateText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !(ownerAmountText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || workDayType != .fullDay
            || !(dailyAmountText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var fingerprint: String {
        [
            id.uuidString,
            workerID?.uuidString ?? "",
            hoursText,
            sellingRateText ?? "",
            ownerAmountText ?? "",
            workDayTypeRaw ?? "",
            dailyAmountText ?? ""
        ].joined(separator: ":")
    }
}

private struct DraftExpenseRow: Identifiable, Codable, Equatable {
    var id = UUID()
    var category: ExpenseCategory?
    var description = ""
    var rawCostText = ""
    var markupText = ""
    var isBillable = true

    var hasContent: Bool {
        category != nil
            || !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !rawCostText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !markupText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !isBillable
    }

    var fingerprint: String {
        [
            id.uuidString,
            category?.rawValue ?? "",
            description,
            rawCostText,
            markupText,
            isBillable ? "1" : "0"
        ].joined(separator: ":")
    }
}

private struct DraftEquipmentRow: Identifiable, Codable, Equatable {
    var id = UUID()
    var equipmentID: UUID?
    var quantityText = ""
    var chargeText = ""
    var internalCostText = ""
    var billingUnitRaw: String?
    var notes = ""

    var billingUnit: BillingUnit {
        get { BillingUnit(rawValue: billingUnitRaw ?? "") ?? .hourly }
        set { billingUnitRaw = newValue.rawValue }
    }

    var hasContent: Bool {
        equipmentID != nil
            || !quantityText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !chargeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !internalCostText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || billingUnit != .hourly
            || !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var fingerprint: String {
        [
            id.uuidString,
            equipmentID?.uuidString ?? "",
            quantityText,
            chargeText,
            internalCostText,
            billingUnitRaw ?? "",
            notes
        ].joined(separator: ":")
    }
}

private struct DraftEquipmentPricingRow {
    let row: DraftEquipmentRow
    let item: Equipment
    let quantity: Decimal
    let billingUnit: BillingUnit
    let chargeRate: Decimal
    let internalRate: Decimal

    var charge: Decimal { quantity * chargeRate }
    var cost: Decimal { quantity * internalRate }
}

private struct DraftLaborRowView: View {
    @Binding var row: DraftLaborRow
    let workers: [Worker]
    let suggestedSellingRate: Decimal?
    let defaultWorkDayType: (Worker) -> WorkDayType
    let remove: () -> Void
    @FocusState private var focusedField: Field?

    private var selectedWorker: Worker? {
        workers.first { $0.id == row.workerID }
    }
    private var hours: Decimal {
        AppFormat.decimal(from: row.hoursText) ?? 0
    }
    private var sellingRate: Decimal {
        AppFormat.decimal(from: row.sellingRateText ?? "") ?? defaultSellingRate
    }
    private var defaultSellingRate: Decimal {
        guard let selectedWorker else { return 0 }
        if selectedWorker.isOwner { return selectedWorker.sellingHourlyRate }
        return suggestedSellingRate ?? selectedWorker.sellingHourlyRate
    }
    private var manualOwnerAmount: Decimal? {
        guard selectedWorker?.isOwner == true else { return nil }
        return AppFormat.decimal(from: row.ownerAmountText ?? "")
    }
    private var isDailyCollaborator: Bool {
        selectedWorker?.isOwner == false && selectedWorker?.paymentType == .daily
    }
    private var collaboratorCost: Decimal {
        accountingValues.collaboratorCost
    }
    private var clientCharge: Decimal {
        accountingValues.clientCharge
    }
    private var accountingValues: LaborRowAccountingValues {
        guard let selectedWorker else {
            return LaborRowAccountingValues(workedHours: 0, clientCharge: 0, collaboratorCost: 0)
        }
        return PricingService.laborRowAccounting(
            isOwner: selectedWorker.isOwner,
            workedHours: hours,
            paymentType: selectedWorker.paymentType,
            dailyRate: selectedWorker.dailyRate,
            internalHourlyCost: selectedWorker.internalHourlyCost,
            sellingRate: sellingRate,
            dayType: row.workDayType,
            customDailyAmount: AppFormat.decimal(from: row.dailyAmountText ?? ""),
            ownerAmount: manualOwnerAmount
        )
    }
    private var shouldShowDailyHoursWarning: Bool {
        guard isDailyCollaborator else { return false }
        return AppFormat.decimal(from: row.hoursText).map { $0 > 0 } != true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Picker("Collaboratore", selection: $row.workerID) {
                    Text("Seleziona").tag(nil as UUID?)
                    ForEach(workers) { worker in
                        Text(worker.isOwner ? "\(worker.name) · Titolare" : worker.name)
                            .tag(worker.id as UUID?)
                    }
                }
                Button(role: .destructive, action: remove) {
                    Image(systemName: "minus.circle")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Rimuovi collaboratore")
            }
            HStack {
                Text("Ore lavorate")
                Spacer()
                TextField("Ore lavorate", text: $row.hoursText)
                    .multilineTextAlignment(.trailing)
                    .decimalInputStyle()
            }
            if let selectedWorker {
                HStack {
                    Text(selectedWorker.isOwner ? "Tariffa titolare" : "Tariffa vendita")
                    Spacer()
                    TextField(selectedWorker.isOwner ? "Tariffa titolare" : "Tariffa vendita", text: sellingRateText)
                        .multilineTextAlignment(.trailing)
                        .decimalInputStyle()
                        .focused($focusedField, equals: .sellingRate)
                        .onSubmit { formatSellingRateIfValid() }
                }
                if selectedWorker.isOwner {
                    HStack {
                        Text("Importo manuale titolare")
                        Spacer()
                        TextField("Lascia vuoto per usare ore × tariffa", text: ownerAmountText)
                            .multilineTextAlignment(.trailing)
                            .decimalInputStyle()
                            .focused($focusedField, equals: .ownerAmount)
                            .onSubmit { formatOwnerAmountIfValid() }
                    }
                    Text("Se compilato, questo importo totale sostituisce ore × tariffa per la riga titolare.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if !selectedWorker.isOwner, selectedWorker.paymentType == .daily {
                    Picker("Tipo giornata", selection: workDayTypeBinding) {
                        ForEach(WorkDayType.interventionSelectableCases) { type in
                            Text(type.title).tag(type)
                        }
                    }
                    if row.workDayType == .custom {
                        HStack {
                            Text("Importo personalizzato")
                            Spacer()
                            TextField("Importo personalizzato", text: dailyAmountText)
                                .multilineTextAlignment(.trailing)
                                .decimalInputStyle()
                                .focused($focusedField, equals: .dailyAmount)
                                .onSubmit { formatDailyAmountIfValid() }
                        }
                    }
                }
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 5) {
                    if !selectedWorker.isOwner, selectedWorker.paymentType == .daily {
                        GridRow {
                            Text("Compenso giornata")
                                .foregroundStyle(.secondary)
                            Text(AppFormat.currency(selectedWorker.dailyRate))
                        }
                        GridRow {
                            Text("Costo collaboratore")
                                .foregroundStyle(.secondary)
                            Text(AppFormat.currency(collaboratorCost))
                        }
                    }
                    if !selectedWorker.isOwner, selectedWorker.paymentType != .daily {
                        GridRow {
                            Text("Costo collaboratore")
                                .foregroundStyle(.secondary)
                            Text(AppFormat.currency(collaboratorCost))
                        }
                    }
                    GridRow {
                        Text(selectedWorker.isOwner ? "Tariffa titolare" : "Tariffa vendita")
                            .foregroundStyle(.secondary)
                        Text("\(AppFormat.currency(sellingRate))/h")
                    }
                    GridRow {
                        Text(selectedWorker.isOwner ? "Valore lavoro titolare" : "Addebitato al cliente")
                            .foregroundStyle(.secondary)
                        Text(AppFormat.currency(clientCharge))
                    }
                    if selectedWorker.isOwner {
                        GridRow {
                            Text("Costo interno titolare")
                                .foregroundStyle(.secondary)
                            Text(AppFormat.currency(hours * selectedWorker.internalHourlyCost))
                        }
                        GridRow {
                            Text("Margine titolare")
                                .foregroundStyle(.secondary)
                            Text(AppFormat.currency(clientCharge - (hours * selectedWorker.internalHourlyCost)))
                        }
                    }
                }
                .font(.caption)
                .monospacedDigit()
                if !selectedWorker.isOwner, selectedWorker.paymentType == .daily {
                    if shouldShowDailyHoursWarning {
                        Text("Inserisci le ore lavorate per statistiche e ripartizione.")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    Text("Il costo collaboratore resta separato dall’addebito al cliente.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
        .onAppear {
            ensureDefaultSellingRate()
            ensureDefaultWorkDayType()
        }
        .onChange(of: row.workerID) {
            ensureDefaultSellingRate(force: true)
            ensureDefaultWorkDayType(force: true)
            row.ownerAmountText = nil
            row.dailyAmountText = nil
        }
        .onChange(of: suggestedSellingRate) {
            applySuggestedSellingRateIfAppropriate()
        }
        .onChange(of: focusedField) {
            if focusedField != .sellingRate {
                formatSellingRateIfValid()
            }
            if focusedField != .ownerAmount {
                formatOwnerAmountIfValid()
            }
            if focusedField != .dailyAmount {
                formatDailyAmountIfValid()
            }
        }
    }

    private var sellingRateText: Binding<String> {
        Binding(
            get: { row.sellingRateText ?? "" },
            set: { row.sellingRateText = $0 }
        )
    }

    private var ownerAmountText: Binding<String> {
        Binding(
            get: { row.ownerAmountText ?? "" },
            set: { row.ownerAmountText = $0 }
        )
    }

    private var dailyAmountText: Binding<String> {
        Binding(
            get: { row.dailyAmountText ?? "" },
            set: { row.dailyAmountText = $0 }
        )
    }

    private var workDayTypeBinding: Binding<WorkDayType> {
        Binding(
            get: { row.workDayType },
            set: { row.workDayType = $0 }
        )
    }

    private func ensureDefaultSellingRate(force: Bool = false) {
        guard selectedWorker != nil else { return }
        if force || (row.sellingRateText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            row.sellingRateText = AppFormat.currencyInput(defaultSellingRate)
        }
    }

    private func applySuggestedSellingRateIfAppropriate() {
        guard
            let selectedWorker,
            !selectedWorker.isOwner,
            let suggestedSellingRate
        else { return }
        let current = AppFormat.decimal(from: row.sellingRateText ?? "")
        if current == nil || current == selectedWorker.sellingHourlyRate {
            row.sellingRateText = AppFormat.currencyInput(suggestedSellingRate)
        }
    }

    private func ensureDefaultWorkDayType(force: Bool = false) {
        guard let selectedWorker, !selectedWorker.isOwner, selectedWorker.paymentType == .daily else { return }
        if force || row.workDayTypeRaw == nil {
            row.workDayType = defaultWorkDayType(selectedWorker)
        }
    }

    private func formatSellingRateIfValid() {
        guard let value = AppFormat.decimal(from: row.sellingRateText ?? ""), value >= 0 else { return }
        row.sellingRateText = AppFormat.currencyInput(value)
    }

    private func formatOwnerAmountIfValid() {
        guard let value = AppFormat.decimal(from: row.ownerAmountText ?? ""), value >= 0 else { return }
        row.ownerAmountText = AppFormat.currencyInput(value)
    }

    private func formatDailyAmountIfValid() {
        guard let value = AppFormat.decimal(from: row.dailyAmountText ?? ""), value >= 0 else { return }
        row.dailyAmountText = AppFormat.currencyInput(value)
    }

    private enum Field: Hashable {
        case sellingRate, ownerAmount, dailyAmount
    }
}

private struct DraftExpenseRowView: View {
    @Binding var row: DraftExpenseRow
    let remove: () -> Void
    @FocusState private var focusedField: Field?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Picker("Categoria", selection: $row.category) {
                    Text("Seleziona").tag(nil as ExpenseCategory?)
                    ForEach(ExpenseCategory.allCases) { category in
                        Text(category.title).tag(category as ExpenseCategory?)
                    }
                }
                Button(role: .destructive, action: remove) {
                    Image(systemName: "minus.circle")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Rimuovi spesa")
            }
            TextField("Descrizione", text: $row.description)
            TextField("Costo netto", text: $row.rawCostText)
                .decimalInputStyle()
                .focused($focusedField, equals: .rawCost)
            Toggle("Addebitabile al cliente", isOn: $row.isBillable)
            if row.isBillable {
                TextField("Ricarico %", text: $row.markupText)
                    .decimalInputStyle()
            }
        }
        .padding(.vertical, 4)
        .onChange(of: focusedField) {
            guard focusedField != .rawCost,
                  let rawCost = AppFormat.decimal(from: row.rawCostText),
                  rawCost >= 0
            else { return }
            row.rawCostText = AppFormat.currencyInput(rawCost)
        }
    }

    private enum Field: Hashable {
        case rawCost
    }
}

private struct DraftEquipmentRowView: View {
    @Binding var row: DraftEquipmentRow
    let equipment: [Equipment]
    let remove: () -> Void
    @FocusState private var focusedField: Field?

    private var selectedEquipment: Equipment? {
        row.equipmentID.flatMap { id in equipment.first { $0.id == id } }
    }

    private var quantity: Decimal {
        max(0, AppFormat.decimal(from: row.quantityText) ?? 0)
    }

    private var chargeRate: Decimal {
        AppFormat.decimal(from: row.chargeText) ?? selectedEquipment?.hourlyCharge ?? 0
    }

    private var internalRate: Decimal {
        AppFormat.decimal(from: row.internalCostText) ?? selectedEquipment?.internalHourlyCost ?? 0
    }

    private var equipmentCharge: Decimal {
        quantity * chargeRate
    }

    private var equipmentCost: Decimal {
        quantity * internalRate
    }

    private var quantityLabel: String {
        switch row.billingUnit {
        case .hourly:
            return "Ore attrezzatura"
        case .daily:
            return "Giornate attrezzatura"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Picker("Attrezzatura", selection: $row.equipmentID) {
                    Text("Seleziona").tag(nil as UUID?)
                    ForEach(equipment.filter(\.isActive)) { item in
                        Text("\(item.name) · \(AppFormat.currency(item.hourlyCharge))\(item.billingUnit.shortSuffix)")
                            .tag(item.id as UUID?)
                    }
                }
                Button(role: .destructive, action: remove) {
                    Image(systemName: "minus.circle")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Rimuovi attrezzatura")
            }

            if selectedEquipment != nil {
                Picker("Addebito", selection: billingUnitBinding) {
                    ForEach(BillingUnit.allCases) { unit in
                        Text(unit.title).tag(unit)
                    }
                }
                HStack {
                    Text(quantityLabel)
                    Spacer()
                    TextField(quantityLabel, text: $row.quantityText)
                        .multilineTextAlignment(.trailing)
                        .decimalInputStyle()
                        .focused($focusedField, equals: .quantity)
                        .onSubmit { formatQuantityIfValid() }
                }
                HStack {
                    Text(row.billingUnit.rateLabel)
                    Spacer()
                    TextField(row.billingUnit.rateLabel, text: $row.chargeText)
                        .multilineTextAlignment(.trailing)
                        .decimalInputStyle()
                        .focused($focusedField, equals: .charge)
                        .onSubmit { formatChargeIfValid() }
                }
                HStack {
                    Text("Costo interno \(row.billingUnit.shortSuffix)")
                    Spacer()
                    TextField("Costo interno \(row.billingUnit.shortSuffix)", text: $row.internalCostText)
                        .multilineTextAlignment(.trailing)
                        .decimalInputStyle()
                        .focused($focusedField, equals: .internalCost)
                        .onSubmit { formatInternalCostIfValid() }
                }
                TextField("Note attrezzatura", text: $row.notes, axis: .vertical)
                    .lineLimit(1...3)

                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 5) {
                    GridRow {
                        Text("Costo attrezzatura")
                            .foregroundStyle(.secondary)
                        Text(AppFormat.currency(equipmentCost))
                    }
                    GridRow {
                        Text("Addebitato al cliente")
                            .foregroundStyle(.secondary)
                        Text(AppFormat.currency(equipmentCharge))
                    }
                }
                .font(.caption)
                .monospacedDigit()
            }
        }
        .padding(.vertical, 4)
        .onAppear {
            applySelectedEquipmentDefaults()
        }
        .onChange(of: row.equipmentID) {
            applySelectedEquipmentDefaults(force: true)
        }
        .onChange(of: focusedField) {
            if focusedField != .quantity {
                formatQuantityIfValid()
            }
            if focusedField != .charge {
                formatChargeIfValid()
            }
            if focusedField != .internalCost {
                formatInternalCostIfValid()
            }
        }
    }

    private var billingUnitBinding: Binding<BillingUnit> {
        Binding(
            get: { row.billingUnit },
            set: { row.billingUnit = $0 }
        )
    }

    private func applySelectedEquipmentDefaults(force: Bool = false) {
        guard let selectedEquipment else { return }
        if force || row.billingUnitRaw == nil {
            row.billingUnit = selectedEquipment.billingUnit
        }
        if force || row.chargeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            row.chargeText = AppFormat.currencyInput(selectedEquipment.hourlyCharge)
        }
        if force || row.internalCostText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            row.internalCostText = AppFormat.currencyInput(selectedEquipment.internalHourlyCost)
        }
    }

    private func formatQuantityIfValid() {
        guard let value = AppFormat.decimal(from: row.quantityText), value >= 0 else { return }
        row.quantityText = AppFormat.inputNumber(value)
    }

    private func formatChargeIfValid() {
        guard let value = AppFormat.decimal(from: row.chargeText), value >= 0 else { return }
        row.chargeText = AppFormat.currencyInput(value)
    }

    private func formatInternalCostIfValid() {
        guard let value = AppFormat.decimal(from: row.internalCostText), value >= 0 else { return }
        row.internalCostText = AppFormat.currencyInput(value)
    }

    private enum Field: Hashable {
        case quantity, charge, internalCost
    }
}

private struct AddLaborEntryView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Worker.name) private var workers: [Worker]
    @Query(sort: \Job.date, order: .reverse) private var allJobs: [Job]
    @Query private var workDays: [CollaboratorWorkDay]
    let job: Job

    @State private var workerID: UUID?
    @State private var hours: Decimal?
    @State private var sellingRate: Decimal?
    @State private var ownerAmount: Decimal?
    @State private var dayType: WorkDayType = .fullDay
    @State private var customDailyAmount: Decimal?
    @State private var errorMessage: String?

    private var selectedWorker: Worker? {
        workers.first { $0.id == workerID }
    }
    private var resolvedHours: Decimal {
        max(0, hours ?? 0)
    }
    private var collaboratorCost: Decimal {
        accountingValues.collaboratorCost
    }
    private var clientCharge: Decimal {
        accountingValues.clientCharge
    }
    private var accountingValues: LaborRowAccountingValues {
        guard let selectedWorker else {
            return LaborRowAccountingValues(workedHours: 0, clientCharge: 0, collaboratorCost: 0)
        }
        return PricingService.laborRowAccounting(
            isOwner: selectedWorker.isOwner,
            workedHours: resolvedHours,
            paymentType: selectedWorker.paymentType,
            dailyRate: selectedWorker.dailyRate,
            internalHourlyCost: selectedWorker.internalHourlyCost,
            sellingRate: sellingRate ?? selectedWorker.sellingHourlyRate,
            dayType: dayType,
            customDailyAmount: customDailyAmount,
            ownerAmount: ownerAmount
        )
    }
    private var shouldShowDailyHoursWarning: Bool {
        guard selectedWorker?.isOwner == false, selectedWorker?.paymentType == .daily else { return false }
        return hours.map { $0 > 0 } != true
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Collaboratore", selection: $workerID) {
                    Text("Seleziona un collaboratore").tag(nil as UUID?)
                    ForEach(workers.filter(\.isActive)) { worker in
                        Text(workerPickerTitle(worker))
                            .tag(worker.id as UUID?)
                    }
                }
                HStack {
                    Text("Ore lavorate")
                    Spacer()
                    TextField("Ore lavorate", value: $hours, format: .number)
                        .multilineTextAlignment(.trailing)
                        .decimalInputStyle()
                }
                if let selectedWorker {
                    HStack {
                        Text(selectedWorker.isOwner ? "Tariffa titolare" : "Tariffa vendita")
                        Spacer()
                        TextField(selectedWorker.isOwner ? "Tariffa titolare" : "Tariffa vendita", value: $sellingRate, format: .currency(code: AppFormat.currencyCode))
                            .multilineTextAlignment(.trailing)
                            .decimalInputStyle()
                    }
                    if selectedWorker.isOwner {
                        HStack {
                            Text("Importo manuale titolare")
                            Spacer()
                            TextField("Lascia vuoto per usare ore × tariffa", value: $ownerAmount, format: .currency(code: AppFormat.currencyCode))
                                .multilineTextAlignment(.trailing)
                                .decimalInputStyle()
                        }
                        Text("Se compilato, questo importo totale sostituisce ore × tariffa per questa riga.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        LabeledValue(label: "Valore lavoro titolare", value: AppFormat.currency(clientCharge), symbol: "person.crop.circle")
                        LabeledValue(label: "Costo interno titolare", value: AppFormat.currency(resolvedHours * selectedWorker.internalHourlyCost), symbol: "person.crop.circle.badge.minus")
                        LabeledValue(label: "Margine titolare", value: AppFormat.currency(clientCharge - (resolvedHours * selectedWorker.internalHourlyCost)), symbol: "chart.line.uptrend.xyaxis")
                    }
                    if !selectedWorker.isOwner, selectedWorker.paymentType == .daily {
                        Picker("Tipo giornata", selection: $dayType) {
                            ForEach(WorkDayType.interventionSelectableCases) { type in
                                Text(type.title).tag(type)
                            }
                        }
                        if dayType == .custom {
                            HStack {
                                Text("Importo personalizzato")
                                Spacer()
                                TextField("Importo personalizzato", value: $customDailyAmount, format: .currency(code: AppFormat.currencyCode))
                                    .multilineTextAlignment(.trailing)
                                    .decimalInputStyle()
                            }
                        }
                        LabeledValue(label: "Compenso giornata", value: AppFormat.currency(selectedWorker.dailyRate), symbol: "calendar")
                        LabeledValue(label: "Costo collaboratore", value: AppFormat.currency(collaboratorCost), symbol: "person.2")
                        LabeledValue(label: "Addebitato al cliente", value: AppFormat.currency(clientCharge), symbol: "tag")
                        if shouldShowDailyHoursWarning {
                            Text("Inserisci le ore lavorate per statistiche e ripartizione.")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                        Text("Il costo collaboratore resta separato dall’addebito al cliente.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                if let errorMessage {
                    ValidationMessage(errorMessage)
                }
            }
            .navigationTitle("Ore collaboratore")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Aggiungi") { add() }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 380, minHeight: 260)
        .onChange(of: workerID) {
            sellingRate = selectedWorker?.sellingHourlyRate
            ownerAmount = nil
            customDailyAmount = nil
            dayType = selectedWorker.map(existingWorkDayType(for:)) ?? .fullDay
        }
    }

    private func add() {
        guard let worker = workers.first(where: { $0.id == workerID }) else {
            errorMessage = "Seleziona un collaboratore."
            return
        }
        let resolvedHours = max(0, hours ?? 0)
        if worker.paymentType != .daily, resolvedHours <= 0 {
            errorMessage = "Le ore devono essere maggiori di zero."
            return
        }
        if hours.map({ $0 >= 0 }) == false {
            errorMessage = "Le ore lavorate devono essere zero o positive."
            return
        }
        guard sellingRate.map({ $0 >= 0 }) ?? true else {
            errorMessage = "La tariffa deve essere zero o positiva."
            return
        }
        guard ownerAmount.map({ $0 >= 0 }) ?? true else {
            errorMessage = "Il valore lavoro titolare deve essere zero o positivo."
            return
        }
        if worker.paymentType == .daily, dayType == .custom, customDailyAmount.map({ $0 >= 0 }) != true {
            errorMessage = "Inserisci un importo personalizzato zero o positivo."
            return
        }
        let entry = LaborEntry(
            worker: worker,
            hours: resolvedHours,
            paymentTypeSnapshot: worker.paymentType,
            dailyRateSnapshot: worker.dailyRate,
            internalHourlyCostSnapshot: worker.internalHourlyCost,
            sellingHourlyRateSnapshot: resolvedSellingRate(for: worker, hours: resolvedHours),
            collaboratorCostSnapshot: collaboratorCost,
            clientChargeSnapshot: clientCharge
        )
        modelContext.insert(entry)
        job.laborEntries.append(entry)
        job.updatedAt = .now
        if worker.paymentType == .daily,
           let workDay = CollaboratorAccountingService.ensureWorkDay(
            for: worker,
            on: job.date,
            jobs: allJobs,
            workDays: workDays,
            context: modelContext
           ) {
            CollaboratorAccountingService.apply(
                dayType: dayType,
                to: workDay,
                worker: worker,
                dailyRateOverride: worker.dailyRate,
                customAmount: customDailyAmount
            )
        } else {
            CollaboratorAccountingService.ensureWorkDays(
                for: job,
                allJobs: allJobs,
                workDays: workDays,
                context: modelContext
            )
        }
        dismiss()
    }

    private func existingWorkDayType(for worker: Worker) -> WorkDayType {
        workDays.first {
            $0.worker?.id == worker.id && Calendar.current.isDate($0.date, inSameDayAs: job.date)
        }?.dayType ?? .fullDay
    }

    private func workerPickerTitle(_ worker: Worker) -> String {
        if !worker.isOwner, worker.paymentType == .daily {
            return "\(worker.name) · \(AppFormat.currency(worker.dailyRate))/giorno"
        }
        return "\(worker.name) · \(AppFormat.currency(worker.sellingHourlyRate))/h"
    }

    private func resolvedSellingRate(for worker: Worker, hours: Decimal) -> Decimal {
        if worker.isOwner, let ownerAmount, hours > 0 {
            return ownerAmount / hours
        }
        return sellingRate ?? worker.sellingHourlyRate
    }

}

private struct AddClientIncassoView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    let job: Job
    let totalAmount: Decimal
    let currentCollected: Decimal
    let existingIncassi: [ClientIncasso]

    @State private var amount: Decimal?
    @State private var method: PaymentMethod?
    @State private var date = Date.now
    @State private var notes = ""
    @State private var attemptedSave = false
    @State private var showingOverIncassoWarning = false

    init(job: Job, totalAmount: Decimal, currentCollected: Decimal, existingIncassi: [ClientIncasso]) {
        self.job = job
        self.totalAmount = totalAmount
        self.currentCollected = currentCollected
        self.existingIncassi = existingIncassi
        let remaining = max(0, totalAmount - currentCollected)
        _amount = State(initialValue: remaining > 0 ? remaining : nil)
    }

    private var remainingBeforeSave: Decimal {
        max(0, totalAmount - currentCollected)
    }

    private var amountAfterSave: Decimal {
        currentCollected + max(0, amount ?? 0)
    }

    private var usesProjectedCollectionLabels: Bool {
        switch job.status {
        case .draft, .scheduled, .inProgress:
            return true
        case .completed, .toInvoice, .invoiced, .paid, .cancelled:
            return false
        }
    }

    private var collectionTotalLabel: String {
        usesProjectedCollectionLabels ? "Valore previsto cliente" : "Totale da chiedere al cliente"
    }

    private var remainingCollectionLabel: String {
        usesProjectedCollectionLabels ? "Residuo previsto" : "Da riscuotere"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Nuovo incasso") {
                    LabeledValue(label: collectionTotalLabel, value: AppFormat.currency(totalAmount), symbol: "sum")
                    LabeledValue(label: "Già incassato", value: AppFormat.currency(currentCollected), symbol: "checkmark.circle")
                    LabeledValue(label: remainingCollectionLabel, value: AppFormat.currency(remainingBeforeSave), symbol: "banknote")
                    TextField("Importo", value: $amount, format: .currency(code: AppFormat.currencyCode))
                        .decimalInputStyle()
                    Picker("Metodo", selection: $method) {
                        Text("Seleziona").tag(nil as PaymentMethod?)
                        ForEach(PaymentMethod.allCases) { option in
                            Text(option.title).tag(option as PaymentMethod?)
                        }
                    }
                    DatePicker("Data", selection: $date, displayedComponents: .date)
                    TextField("Note", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                }

                if attemptedSave {
                    if amount.map({ $0 > 0 }) != true {
                        ValidationMessage("L’importo deve essere maggiore di zero.")
                    }
                    if method == nil {
                        ValidationMessage("Seleziona un metodo incasso.")
                    }
                }
            }
            .navigationTitle("Aggiungi incasso")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") { save() }
                        .fontWeight(.semibold)
                }
            }
            .alert("Incasso superiore al totale", isPresented: $showingOverIncassoWarning) {
                Button("Annulla", role: .cancel) {}
                Button("Registra eccedenza") { save(allowOverIncasso: true) }
            } message: {
                Text("L’incasso supera il totale dell’intervento. Vuoi registrare l’eccedenza?")
            }
        }
        .adaptiveSheetFrame(minWidth: 420, minHeight: 430)
    }

    private func save(allowOverIncasso: Bool = false) {
        attemptedSave = true
        guard let amount, amount > 0 else { return }
        guard let method else { return }
        if amountAfterSave > totalAmount, !allowOverIncasso {
            showingOverIncassoWarning = true
            return
        }

        var updatedIncassi = existingIncassi
        if updatedIncassi.isEmpty, job.paidAmount > 0 {
            let legacyIncasso = ClientIncasso(
                job: job,
                client: job.client,
                linkedJobID: job.id,
                linkedClientID: job.client?.id,
                date: job.paymentDate ?? job.date,
                amount: job.paidAmount,
                method: job.paymentMethod ?? .other,
                notes: job.paymentNotes.isEmpty ? "Incasso importato dallo storico intervento." : job.paymentNotes,
                createdAt: job.updatedAt
            )
            modelContext.insert(legacyIncasso)
            updatedIncassi.append(legacyIncasso)
        }

        let incasso = ClientIncasso(
            job: job,
            client: job.client,
            linkedJobID: job.id,
            linkedClientID: job.client?.id,
            date: date,
            amount: amount,
            method: method,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        modelContext.insert(incasso)
        updatedIncassi.append(incasso)
        ClientIncassoService.syncLegacyFields(for: job, incassi: updatedIncassi, totalAmount: totalAmount)
        try? modelContext.save()
        dismiss()
    }
}

struct AddExpenseView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Client.name) private var clients: [Client]
    let job: Job?

    @State private var clientID: UUID?
    @State private var date = Date.now
    @State private var category: ExpenseCategory?
    @State private var supplier = ""
    @State private var description = ""
    @State private var rawCost: Decimal?
    @State private var markup: Decimal?
    @State private var isBillable = false
    @State private var fundingSource: PaymentFundingSource = .standard
    @State private var attemptedSave = false

    init(job: Job? = nil) {
        self.job = job
        _clientID = State(initialValue: job?.client?.id)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Spesa") {
                    DatePicker("Data", selection: $date, displayedComponents: .date)
                    if job == nil {
                        Picker("Cliente", selection: $clientID) {
                            Text("Spesa aziendale").tag(nil as UUID?)
                            ForEach(clients) { client in
                                Text(client.name).tag(client.id as UUID?)
                            }
                        }
                    }
                    Picker("Categoria", selection: $category) {
                        Text("Seleziona una categoria").tag(nil as ExpenseCategory?)
                        ForEach(ExpenseCategory.allCases) { option in
                            Label(option.title, systemImage: option.symbol).tag(option as ExpenseCategory?)
                        }
                    }
                    TextField("Descrizione", text: $description)
                    TextField("Fornitore", text: $supplier)
                }

                Section("Prezzo") {
                    TextField("Costo netto", value: $rawCost, format: .currency(code: AppFormat.currencyCode))
                        .decimalInputStyle()
                    Picker("Fonte pagamento", selection: $fundingSource) {
                        ForEach(PaymentFundingSource.allCases) { source in
                            Label(source.title, systemImage: source.symbol).tag(source)
                        }
                    }
                    Toggle("Addebitabile al cliente", isOn: $isBillable)
                    if isBillable {
                        TextField("Ricarico %", value: $markup, format: .number)
                            .decimalInputStyle()
                        LabeledValue(
                            label: "Addebito al cliente",
                            value: AppFormat.currency(customerCharge),
                            symbol: "tag"
                        )
                    }
                }

                if attemptedSave && !isValid {
                    ValidationMessage("Scegli una categoria e compila descrizione, costo e ricarico richiesto.")
                }
            }
            .navigationTitle("Nuova spesa")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") { save() }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 420, minHeight: 450)
    }

    private var customerCharge: Decimal {
        guard let rawCost else { return 0 }
        return rawCost * (1 + (markup ?? 0) / 100)
    }

    private var isValid: Bool {
        category != nil
            && !description.trimmingCharacters(in: .whitespaces).isEmpty
            && rawCost.map { $0 > 0 } == true
            && (!isBillable || markup.map { $0 >= 0 } == true)
    }

    private func save() {
        attemptedSave = true
        guard
            isValid,
            let category,
            let rawCost
        else { return }
        let client = job?.client ?? clients.first { $0.id == clientID }
        let expense = Expense(
            date: date,
            client: client,
            job: job,
            category: category,
            supplier: supplier,
            expenseDescription: description.trimmingCharacters(in: .whitespaces),
            rawCost: rawCost,
            markupPercentage: isBillable ? (markup ?? 0) : 0,
            isBillable: isBillable,
            fundingSource: fundingSource
        )
        modelContext.insert(expense)
        job?.expenses.append(expense)
        job?.updatedAt = .now
        dismiss()
    }
}

private struct AddEquipmentUsageView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Equipment.name) private var equipment: [Equipment]
    let job: Job

    @State private var equipmentID: UUID?
    @State private var hours: Decimal?
    @State private var hourlyCharge: Decimal?
    @State private var internalHourlyCost: Decimal?
    @State private var billingUnit: BillingUnit = .hourly
    @State private var notes = ""
    @State private var errorMessage: String?

    private var selectedEquipment: Equipment? {
        equipment.first { $0.id == equipmentID }
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Attrezzatura", selection: $equipmentID) {
                    Text("Seleziona").tag(nil as UUID?)
                    ForEach(equipment.filter(\.isActive)) { item in
                        Text("\(item.name) · \(AppFormat.currency(item.hourlyCharge))\(item.billingUnit.shortSuffix)")
                            .tag(item.id as UUID?)
                    }
                }
                if equipmentID != nil {
                    Picker("Addebito", selection: $billingUnit) {
                        ForEach(BillingUnit.allCases) { unit in
                            Text(unit.title).tag(unit)
                        }
                    }
                    TextField(billingUnit.quantityLabel, value: $hours, format: .number)
                        .decimalInputStyle()
                    TextField(billingUnit.rateLabel, value: $hourlyCharge, format: .currency(code: AppFormat.currencyCode))
                        .decimalInputStyle()
                    TextField("Costo interno opzionale \(billingUnit.shortSuffix)", value: $internalHourlyCost, format: .currency(code: AppFormat.currencyCode))
                        .decimalInputStyle()
                    TextField("Note", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                }
                if equipment.isEmpty {
                    Text("Crea prima un’attrezzatura in Impostazioni.")
                        .foregroundStyle(.secondary)
                }
                if let errorMessage {
                    ValidationMessage(errorMessage)
                }
            }
            .navigationTitle("Utilizzo attrezzatura")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Aggiungi") { add() }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 390, minHeight: 280)
        .onChange(of: equipmentID) {
            guard let item = selectedEquipment else { return }
            hourlyCharge = item.hourlyCharge
            internalHourlyCost = item.internalHourlyCost
            billingUnit = item.billingUnit
        }
    }

    private func add() {
        guard let item = equipment.first(where: { $0.id == equipmentID }) else {
            errorMessage = "Seleziona un’attrezzatura."
            return
        }
        guard let hours, hours > 0 else {
            errorMessage = "Inserisci un valore maggiore di zero."
            return
        }
        guard hourlyCharge.map({ $0 >= 0 }) ?? true else {
            errorMessage = "La tariffa deve essere zero o positiva."
            return
        }
        guard internalHourlyCost.map({ $0 >= 0 }) ?? true else {
            errorMessage = "Il costo interno deve essere zero o positivo."
            return
        }
        let usage = EquipmentUsage(
            job: job,
            equipment: item,
            equipmentNameSnapshot: item.name,
            hours: hours,
            hourlyChargeSnapshot: hourlyCharge ?? item.hourlyCharge,
            internalHourlyCostSnapshot: internalHourlyCost ?? item.internalHourlyCost,
            billingUnitSnapshot: billingUnit,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        modelContext.insert(usage)
        job.equipmentUsages.append(usage)
        job.updatedAt = .now
        dismiss()
    }
}

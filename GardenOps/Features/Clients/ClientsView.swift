import Foundation
import SwiftData
import SwiftUI

struct ClientsView: View {
    @Query(sort: \Client.name) private var clients: [Client]
    @State private var searchText = ""
    @State private var showingNewClient = false
    @State private var showingClientsGuide = false

    private var filteredClients: [Client] {
        let matches = clients.filter {
            searchText.isEmpty
                || $0.name.localizedCaseInsensitiveContains(searchText)
                || $0.phone.localizedCaseInsensitiveContains(searchText)
                || $0.address.localizedCaseInsensitiveContains(searchText)
                || $0.email.localizedCaseInsensitiveContains(searchText)
        }
        return RecordOrdering.clientsAlphabetically(matches, name: \.name, id: \.id)
    }

    var body: some View {
        VStack(spacing: 0) {
            if filteredClients.isEmpty {
                EmptyState(
                    title: "Nessun cliente",
                    message: "Aggiungi un cliente prima di creare il suo primo intervento.",
                    symbol: "person.2",
                    actionTitle: "Nuovo cliente",
                    action: { showingNewClient = true }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(filteredClients) { client in
                    NavigationLink {
                        ClientDetailView(clientID: client.id)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "person.crop.circle")
                                .font(.title2)
                                .foregroundStyle(client.isActive ? .green : .secondary)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(client.name).fontWeight(.medium)
                                Text(client.address.isEmpty ? client.email : client.address)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if !client.isActive {
                                Text("Inattivo")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 5)
                    }
                }
            }
        }
        .navigationTitle("Clienti")
        .searchable(text: $searchText, prompt: "Nome, telefono, email o indirizzo")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showingClientsGuide = true
                } label: {
                    Label("Come funziona Clienti", systemImage: "info.circle")
                }

                Button {
                    showingNewClient = true
                } label: {
                    Label("Nuovo cliente", systemImage: "person.badge.plus")
                }
            }
        }
        .sheet(isPresented: $showingNewClient) {
            NewClientView()
        }
        .sheet(isPresented: $showingClientsGuide) {
            ClientsGuideView()
        }
    }
}

private struct ClientsGuideView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Archivio clienti", systemImage: "person.2")
                            .font(.headline)
                            .foregroundStyle(Color.accentColor)

                        Text("Clienti raccoglie anagrafiche, contatti, storico lavori e situazione economica di ogni cliente.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                ClientsGuideSection(
                    title: "Elenco clienti",
                    rows: [
                        ClientsGuideRow(
                            title: "Ricerca",
                            explanation: "Trova un cliente per nome, telefono, email o indirizzo."
                        ),
                        ClientsGuideRow(
                            title: "Cliente attivo",
                            explanation: "I clienti attivi compaiono normalmente quando crei nuovi interventi, progetti o documenti."
                        ),
                        ClientsGuideRow(
                            title: "Cliente inattivo",
                            explanation: "Resta nello storico, ma viene evidenziato come inattivo per non usarlo per nuovi lavori per errore."
                        ),
                        ClientsGuideRow(
                            title: "Nuovo cliente",
                            explanation: "Crea una scheda con nome, telefono, email, indirizzo e note operative."
                        )
                    ]
                )

                ClientsGuideSection(
                    title: "Scheda cliente",
                    rows: [
                        ClientsGuideRow(
                            title: "Dati contatto",
                            explanation: "Nome, telefono, email e indirizzo sono modificabili direttamente dalla scheda."
                        ),
                        ClientsGuideRow(
                            title: "Situazione contabile",
                            explanation: "Mostra quanto è stato incassato, quanto resta da riscuotere e l’utile generato dai lavori del cliente."
                        ),
                        ClientsGuideRow(
                            title: "Archivio cliente",
                            explanation: "Raccoglie date, ore, interventi, spese e totali in un unico riepilogo, con esportazione CSV tramite Estrai."
                        ),
                        ClientsGuideRow(
                            title: "Tutte le date interventi",
                            explanation: "Mostra tutto lo storico lavori collegato al cliente e permette di crearne uno nuovo già associato a lui."
                        ),
                        ClientsGuideRow(
                            title: "Fatture",
                            explanation: "Riepiloga gli ultimi documenti collegati al cliente, con importo residuo e stato."
                        ),
                        ClientsGuideRow(
                            title: "Spese",
                            explanation: "Conta le spese registrate per il cliente e il loro costo netto."
                        )
                    ]
                )

                ClientsGuideSection(
                    title: "Gestione e sicurezza",
                    rows: [
                        ClientsGuideRow(
                            title: "Note",
                            explanation: "Usale per accessi, preferenze, contatti aggiuntivi o dettagli utili per il lavoro."
                        ),
                        ClientsGuideRow(
                            title: "Elimina cliente",
                            explanation: "È disponibile solo quando non ci sono interventi, fatture, pagamenti, progetti, ricorrenze o spese collegati."
                        )
                    ]
                )
            }
            .navigationTitle("Guida Clienti")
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

private struct ClientsGuideSection: View {
    let title: String
    let rows: [ClientsGuideRow]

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

private struct ClientsGuideRow: Identifiable {
    let id = UUID()
    let title: String
    let explanation: String
}

private enum ClientBillingFilter: String, CaseIterable, Identifiable {
    case all
    case toInvoice
    case invoiced
    case collaborator

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "Tutti"
        case .toInvoice: "Da documentare"
        case .invoiced: "Fatturati"
        case .collaborator: "Conto / da documentare"
        }
    }
}

private struct ClientDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Client.name) private var clients: [Client]
    @Query(sort: \Job.date, order: .reverse) private var allJobs: [Job]
    @Query private var workDays: [CollaboratorWorkDay]
    @Query(sort: \Expense.date, order: .reverse) private var allExpenses: [Expense]
    @Query(sort: \ClientIncasso.date, order: .reverse) private var allClientIncassi: [ClientIncasso]
    @Query(sort: \Invoice.dateIssued, order: .reverse) private var allInvoices: [Invoice]
    @Query(sort: \Payment.date, order: .reverse) private var allPayments: [Payment]
    @Query(sort: \RecurringJob.nextDate) private var allRecurringJobs: [RecurringJob]
    @Query(sort: \Project.startDate, order: .reverse) private var allProjects: [Project]
    @Query(sort: \AnnualMaintenancePlanItem.date) private var allAnnualPlanItems: [AnnualMaintenancePlanItem]
    @State private var showingNewJob = false
    @State private var showingGenerateInvoice = false
    @State private var billingFilter = ClientBillingFilter.all
    @State private var showingDeleteConfirmation = false
    @State private var showingHistoryShare = false
    @State private var isDeleting = false
    @State private var cachedTitle = "Cliente"
    @State private var deletionError: String?
    @State private var historyExportURL: URL?
    @State private var historyExportMessage: String?
    private let clientID: UUID

    init(clientID: UUID) {
        self.clientID = clientID
    }

    private var client: Client? { clients.first { $0.id == clientID } }
    private var jobs: [Job] { allJobs.filter { $0.client?.id == clientID } }
    private var expenses: [Expense] { allExpenses.filter { $0.client?.id == clientID } }
    private var clientIncassi: [ClientIncasso] { allClientIncassi.filter { $0.linkedClientID == clientID } }
    private var invoices: [Invoice] { allInvoices.filter { $0.client?.id == clientID } }
    private var payments: [Payment] { allPayments.filter { $0.client?.id == clientID } }
    private var recurringJobs: [RecurringJob] { allRecurringJobs.filter { $0.client?.id == clientID } }
    private var projects: [Project] { allProjects.filter { $0.client?.id == clientID } }
    private var annualPlanItems: [AnnualMaintenancePlanItem] {
        allAnnualPlanItems.filter { $0.client?.id == clientID }
    }
    private var activeInvoices: [Invoice] {
        invoices.filter { $0.documentType == .invoice || $0.documentType == .creditNote }
    }
    private var historicalAccounts: [Invoice] {
        invoices.filter { $0.documentType == .account }
    }
    private var filteredHistoryJobs: [Job] {
        jobs.filter { job in
            let billing = InvoiceService.billingSnapshot(for: job, allInvoices: invoices)
            switch billingFilter {
            case .all:
                return true
            case .toInvoice:
                return billing.remainingBillableAmount > 0 && job.status != .cancelled
            case .invoiced:
                return billing.billingStatus == .fatturato
            case .collaborator:
                return job.billingOwner == .collaboratore
            }
        }
    }
    private var hasLinkedRecords: Bool {
        !jobs.isEmpty
            || !expenses.isEmpty
            || !clientIncassi.isEmpty
            || !invoices.isEmpty
            || !payments.isEmpty
            || !recurringJobs.isEmpty
            || !projects.isEmpty
            || !annualPlanItems.isEmpty
    }
    private var jobLevelPaid: Decimal {
        jobs.filter { $0.invoice == nil }.reduce(0) { total, job in
            let financials = PricingService.financials(for: job, allJobs: allJobs, workDays: workDays)
            return total + min(ClientIncassoService.total(for: job, incassi: clientIncassi), financials.sellingPrice)
        }
    }
    private var jobLevelDue: Decimal {
        jobs.filter { $0.invoice == nil && [.completed, .toInvoice].contains($0.status) }.reduce(0) { total, job in
            let financials = PricingService.financials(for: job, allJobs: allJobs, workDays: workDays)
            return total + max(0, financials.sellingPrice - ClientIncassoService.total(for: job, incassi: clientIncassi))
        }
    }
    private var openInvoiceCredits: Decimal {
        activeInvoices.reduce(0) { $0 + InvoiceService.remainingAmount($1, allInvoices: invoices) }
    }
    private var uncollectedJobValue: Decimal { jobLevelDue }
    private var paid: Decimal {
        invoices
            .filter(shouldCountCollectedAmount)
            .reduce(0) { $0 + InvoiceService.paidAmount($1) } + jobLevelPaid
    }
    private var realProfit: Decimal {
        jobs
            .filter { [.completed, .toInvoice, .invoiced, .paid].contains($0.status) }
            .reduce(0) { $0 + PricingService.financials(for: $1, allJobs: allJobs, workDays: workDays).profit }
    }

    private func shouldCountCollectedAmount(for invoice: Invoice) -> Bool {
        guard invoice.documentType == .account else { return true }
        let linkedJobIDs = Set(invoice.items.compactMap(\.linkedJobID))
        let linkedJobs = allJobs.filter { linkedJobIDs.contains($0.id) }
        return linkedJobs.isEmpty || linkedJobs.contains { !InvoiceService.hasFiscalDocument($0) }
    }
    private var plannedProfit: Decimal {
        jobs
            .filter { [.draft, .scheduled, .inProgress].contains($0.status) }
            .reduce(0) { $0 + PricingService.financials(for: $1, allJobs: allJobs, workDays: workDays).profit }
    }
    private var totalHours: Decimal { jobs.reduce(0) { $0 + jobHours($1) } }
    private var interventionDays: Int {
        Set(jobs.map { Calendar.current.startOfDay(for: $0.date) }).count
    }
    private var recordedDates: Int {
        let dates = jobs.map(\.date)
            + expenses.map(\.date)
            + clientIncassi.map(\.date)
            + invoices.map(\.dateIssued)
            + payments.map(\.date)
            + recurringJobs.map(\.nextDate)
            + projects.map(\.startDate)
            + annualPlanItems.map(\.date)
        return Set(dates.map { Calendar.current.startOfDay(for: $0) }).count
    }
    private var totalExpenseCost: Decimal { expenses.reduce(0) { $0 + $1.rawCost } }
    private var totalWorkValue: Decimal {
        jobs.reduce(0) { $0 + PricingService.financials(for: $1, allJobs: allJobs, workDays: workDays).sellingPrice }
    }
    private var totalInvoiceValue: Decimal {
        invoices
            .filter { $0.documentType.countsAsFiscalRevenue && $0.status != .cancelled }
            .reduce(0) { $0 + InvoiceService.total($1) }
    }
    private var currentFiscalYear: Int {
        Calendar.current.component(.year, from: .now)
    }
    private var cashBasisReport: CashBasisYearReport {
        ReportService.cashBasisYear(currentFiscalYear, invoices: invoices)
    }
    private var cashBasisPaymentRows: [CashBasisPaymentRow] {
        (cashBasisReport.currentYearPaymentRows + cashBasisReport.previousYearGroups.flatMap(\.rows))
            .sorted {
                if $0.paymentDate == $1.paymentDate { return $0.invoiceNumber < $1.invoiceNumber }
                return $0.paymentDate > $1.paymentDate
            }
    }
    private var remainingAnnualPlanItems: [AnnualMaintenancePlanItem] {
        annualPlanItems
            .filter { $0.status == .planned || $0.isGeneratedJobMissing }
            .sorted { $0.date < $1.date }
    }
    private var generatedAnnualPlanItems: [AnnualMaintenancePlanItem] {
        annualPlanItems
            .filter { $0.status == .generated || $0.generatedJob != nil }
            .sorted { $0.date > $1.date }
    }
    private var completedAnnualPlanItems: [AnnualMaintenancePlanItem] {
        annualPlanItems.filter { item in
            item.status == .completed
                || item.generatedJob.map { [.completed, .toInvoice, .invoiced, .paid].contains($0.status) } == true
        }
    }
    private var nextAnnualPlanItem: AnnualMaintenancePlanItem? {
        remainingAnnualPlanItems.first { $0.date >= Calendar.current.startOfDay(for: .now) }
    }

    var body: some View {
        Group {
            if isDeleting {
                ProgressView("Eliminazione in corso…")
            } else if let client {
                detailContent(for: client)
            } else {
                ContentUnavailableView("Cliente non disponibile", systemImage: "person.crop.circle.badge.questionmark")
            }
        }
        .navigationTitle(isDeleting ? cachedTitle : client?.name ?? cachedTitle)
        .onAppear {
            if let client {
                cachedTitle = client.name
            }
            InvoiceService.reconcileBilling(jobs: jobs, allInvoices: invoices)
            try? modelContext.save()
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

    private func detailContent(for client: Client) -> some View {
        let accountingPaid = paid
        let accountingOpenInvoiceCredits = openInvoiceCredits
        let accountingUncollectedJobValue = uncollectedJobValue
        let accountingRealProfit = realProfit
        let accountingPlannedProfit = plannedProfit
        let fiscalYear = currentFiscalYear
        let fiscalReport = cashBasisReport
        let fiscalPaymentRows = cashBasisPaymentRows
        let archiveRecordedDates = recordedDates
        let archiveInterventionDays = interventionDays
        let archiveTotalHours = totalHours
        let archiveTotalExpenseCost = totalExpenseCost
        let archiveTotalWorkValue = totalWorkValue
        let archiveTotalInvoiceValue = totalInvoiceValue
        let historyJobs = filteredHistoryJobs
        let visibleActiveInvoices = activeInvoices
        let visibleHistoricalAccounts = historicalAccounts

        return List {
            Section {
                TextField("Nome", text: textBinding(for: client, \.name))
                    .font(.title2.bold())
                TextField("Telefono", text: textBinding(for: client, \.phone))
                    .phoneInputStyle()
                TextField("Email", text: textBinding(for: client, \.email))
                    .emailInputStyle()
                TextField("Indirizzo", text: textBinding(for: client, \.address), axis: .vertical)
            }

            Section("Situazione contabile") {
                LabeledValue(label: "Incassato", value: AppFormat.currency(accountingPaid), symbol: "checkmark.circle")
                LabeledValue(label: "Crediti fatturati aperti", value: AppFormat.currency(accountingOpenInvoiceCredits), symbol: "doc.text")
                LabeledValue(label: "Lavori non ancora incassati", value: AppFormat.currency(accountingUncollectedJobValue), symbol: "banknote")
                LabeledValue(label: "Utile reale", value: AppFormat.currency(accountingRealProfit), symbol: "chart.line.uptrend.xyaxis")
                LabeledValue(label: "Utile previsto", value: AppFormat.currency(accountingPlannedProfit), symbol: "calendar.badge.clock")
            }

            Section("Contabilità per cassa \(fiscalYear)") {
                LabeledValue(
                    label: "Incassato fiscale cliente",
                    value: AppFormat.currency(fiscalReport.totalCollectedFiscal),
                    symbol: "eurosign.circle"
                )
                LabeledValue(
                    label: "Fatturato cliente nell’anno",
                    value: AppFormat.currency(fiscalReport.issuedInvoicesNetTotal),
                    symbol: "doc.text"
                )
                LabeledValue(
                    label: "Crediti aperti cliente",
                    value: AppFormat.currency(fiscalReport.openCreditsTotal),
                    symbol: "banknote"
                )
                if fiscalReport.issuedCreditNotesTotal != 0 {
                    LabeledValue(
                        label: "Note di credito / rettifiche",
                        value: AppFormat.currency(fiscalReport.issuedCreditNotesTotal),
                        symbol: "arrow.uturn.backward.circle"
                    )
                }
                if fiscalPaymentRows.isEmpty {
                    Text("Nessun incasso fiscale registrato nell’anno.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(fiscalPaymentRows.prefix(5)) { row in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(AppFormat.currency(row.amount))
                                    .fontWeight(.medium)
                                Spacer()
                                Text(row.invoiceNumber)
                                    .foregroundStyle(.secondary)
                            }
                            Text("Incasso \(AppFormat.date(row.paymentDate)) · Fattura \(AppFormat.date(row.invoiceDate)) · Residuo \(AppFormat.currency(row.remainingAmount))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section {
                LabeledValue(label: "Date registrate", value: "\(archiveRecordedDates)", symbol: "calendar")
                LabeledValue(label: "Giorni con interventi", value: "\(archiveInterventionDays)", symbol: "calendar.badge.clock")
                NavigationLink {
                    ClientInterventionsView(clientID: client.id, clientName: client.name)
                } label: {
                    LabeledValue(label: "Interventi", value: "\(jobs.count)", symbol: "leaf")
                }
                LabeledValue(label: "Ore registrate", value: AppFormat.hours(archiveTotalHours), symbol: "clock")
                LabeledValue(label: "Spese registrate", value: AppFormat.currency(archiveTotalExpenseCost), symbol: "creditcard")
                LabeledValue(label: "Totale lavori", value: AppFormat.currency(archiveTotalWorkValue), symbol: "sum")
                LabeledValue(label: "Totale fatturato", value: AppFormat.currency(archiveTotalInvoiceValue), symbol: "doc.text")
                Button {
                    exportHistory(for: client)
                } label: {
                    Label("Estrai storico cliente CSV", systemImage: "square.and.arrow.up")
                }
            } header: {
                Text("Archivio cliente")
            } footer: {
                Text("Lo storico usa i dati già collegati al cliente: interventi, ore, spese, fatture, pagamenti, progetti e ricorrenze.")
            }

            Section("Piano annuale") {
                if annualPlanItems.isEmpty {
                    Text("Nessun lavoro nel piano annuale.")
                        .foregroundStyle(.secondary)
                } else {
                    LabeledValue(label: "Lavori programmati", value: "\(annualPlanItems.count)", symbol: "calendar.badge.clock")
                    LabeledValue(label: "Generati", value: "\(generatedAnnualPlanItems.count)", symbol: "leaf")
                    LabeledValue(label: "Rimanenti", value: "\(remainingAnnualPlanItems.count)", symbol: "clock")
                    LabeledValue(label: "Completati", value: "\(completedAnnualPlanItems.count)", symbol: "checkmark.circle")
                    if let nextAnnualPlanItem {
                        LabeledValue(
                            label: "Prossimo lavoro",
                            value: "\(nextAnnualPlanItem.displayServiceName) · \(AppFormat.date(nextAnnualPlanItem.date))",
                            symbol: "calendar"
                        )
                    }
                    ForEach(annualPlanItems.sorted(by: { $0.date < $1.date }).prefix(8)) { item in
                        ClientAnnualPlanItemRow(item: item)
                    }
                    NavigationLink {
                        AnnualPlansView()
                    } label: {
                        Label("Apri Piani annuali", systemImage: "calendar.badge.clock")
                    }
                }
            }

            Section("Tutte le date interventi") {
                Picker("Filtro interventi", selection: $billingFilter) {
                    ForEach(ClientBillingFilter.allCases) { filter in
                        Text(filter.title).tag(filter)
                    }
                }
                .pickerStyle(.menu)
                if jobs.isEmpty {
                    Text("Nessun intervento").foregroundStyle(.secondary)
                } else if historyJobs.isEmpty {
                    Text("Nessun intervento per questo filtro.").foregroundStyle(.secondary)
                }
                ForEach(historyJobs) { job in
                    NavigationLink {
                        ClientJobDetailDestination(jobID: job.id)
                    } label: {
                        ClientJobHistoryRow(job: job, allJobs: allJobs, workDays: workDays, invoices: invoices)
                    }
                }
                Button {
                    showingGenerateInvoice = true
                } label: {
                    Label("Crea fattura o conto", systemImage: "doc.badge.plus")
                }
                Button {
                    showingNewJob = true
                } label: {
                    Label("Nuovo intervento", systemImage: "plus")
                }
            }

            Section("Fatture") {
                if visibleActiveInvoices.isEmpty {
                    Text("Nessuna fattura").foregroundStyle(.secondary)
                }
                ForEach(visibleActiveInvoices.prefix(5)) { invoice in
                    NavigationLink {
                        InvoiceDetailDestination(invoiceID: invoice.id)
                    } label: {
                        ViewThatFits(in: .horizontal) {
                            HStack {
                                Text(invoice.displayNumber)
                                    .fontWeight(.medium)
                                Spacer(minLength: 10)
                                Text(AppFormat.currency(InvoiceService.total(invoice)))
                                    .foregroundStyle(invoice.isCreditNote ? .red : .primary)
                                    .monospacedDigit()
                                StatusBadge(status: InvoiceService.refreshedStatus(for: invoice, allInvoices: invoices))
                            }

                            VStack(alignment: .leading, spacing: 7) {
                                HStack {
                                    Text(invoice.displayNumber)
                                        .fontWeight(.medium)
                                    Spacer()
                                    Text(AppFormat.currency(InvoiceService.total(invoice)))
                                        .foregroundStyle(invoice.isCreditNote ? .red : .primary)
                                        .monospacedDigit()
                                }
                                StatusBadge(status: InvoiceService.refreshedStatus(for: invoice, allInvoices: invoices))
                            }
                        }
                    }
                }
            }

            if !visibleHistoricalAccounts.isEmpty {
                Section("Conti / da documentare") {
                    NavigationLink {
                        HistoricalAccountsArchiveView(clientID: client.id)
                    } label: {
                        LabeledValue(
                            label: "Conti non fiscali",
                            value: "\(visibleHistoricalAccounts.count)",
                            symbol: "archivebox"
                        )
                    }
                }
            }

            Section("Spese") {
                LabeledValue(label: "Registrazioni", value: "\(expenses.count)", symbol: "creditcard")
                LabeledValue(label: "Costo netto", value: AppFormat.currency(expenses.reduce(0) { $0 + $1.rawCost }))
            }

            Section("Incassi interventi") {
                if clientIncassi.isEmpty {
                    Text("Nessun incasso intervento").foregroundStyle(.secondary)
                }
                ForEach(clientIncassi.prefix(6)) { incasso in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(AppFormat.currency(incasso.amount))
                                .fontWeight(.medium)
                            Spacer()
                            Text(incasso.method.title)
                                .foregroundStyle(.secondary)
                        }
                        Text("\(AppFormat.date(incasso.date)) · \(incasso.linkedJobID.flatMap { id in jobs.first { $0.id == id } }.map { JobDisplay.title(for: $0) } ?? "Intervento")")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("Note") {
                TextField("Note", text: textBinding(for: client, \.notes), axis: .vertical)
                    .lineLimit(3...8)
                Toggle("Cliente attivo", isOn: activeBinding(for: client))
                    .onChange(of: client.isActive) { client.updatedAt = .now }
            }
        }
        .toolbar {
            ToolbarItem(placement: .destructiveAction) {
                Button(role: .destructive) {
                    showingDeleteConfirmation = true
                } label: {
                    Label("Elimina cliente", systemImage: "trash")
                }
                .disabled(hasLinkedRecords)
            }
        }
        .sheet(isPresented: $showingNewJob) {
            NewJobView(initialClientID: client.id)
        }
        .sheet(isPresented: $showingGenerateInvoice) {
            GenerateInvoiceView(initialClientID: client.id)
        }
        .sheet(isPresented: $showingHistoryShare, onDismiss: {
            historyExportURL = nil
        }) {
            if let historyExportURL {
                SystemShareSheet(items: [historyExportURL])
            }
        }
        .alert("Estrazione cliente", isPresented: Binding(
            get: { historyExportMessage != nil },
            set: { if !$0 { historyExportMessage = nil } }
        )) {
            Button("OK") { historyExportMessage = nil }
        } message: {
            Text(historyExportMessage ?? "")
        }
        .alert("Eliminare cliente?", isPresented: $showingDeleteConfirmation) {
            Button("Annulla", role: .cancel) {}
            Button("Elimina cliente", role: .destructive) {
                deleteClient(client)
            }
        } message: {
            Text("Il cliente “\(cachedTitle)” può essere eliminato solo quando non ha interventi, fatture o altri movimenti collegati.")
        }
    }

    private func textBinding(
        for client: Client,
        _ keyPath: ReferenceWritableKeyPath<Client, String>
    ) -> Binding<String> {
        Binding(
            get: { client[keyPath: keyPath] },
            set: { newValue in
                client[keyPath: keyPath] = newValue
                client.updatedAt = .now
            }
        )
    }

    private func activeBinding(for client: Client) -> Binding<Bool> {
        Binding(
            get: { client.isActive },
            set: { newValue in
                client.isActive = newValue
                client.updatedAt = .now
            }
        )
    }

    private func jobHours(_ job: Job) -> Decimal {
        job.laborEntries.reduce(0) { $0 + $1.hours }
    }

    private func jobExpenseCost(_ job: Job) -> Decimal {
        job.expenses.reduce(0) { $0 + $1.rawCost }
    }

    private func exportHistory(for client: Client) {
        do {
            historyExportURL = try makeClientHistoryCSV(for: client)
            showingHistoryShare = true
        } catch {
            historyExportMessage = error.localizedDescription
        }
    }

    private func makeClientHistoryCSV(for client: Client) throws -> URL {
        let dateFormatter = DateFormatter()
        dateFormatter.locale = AppFormat.italianLocale
        dateFormatter.dateFormat = "dd/MM/yyyy"

        func decimal(_ value: Decimal) -> String {
            AppFormat.number(value)
        }

        func notes(_ values: String...) -> String {
            values
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: " — ")
        }

        func date(_ value: Date) -> String {
            dateFormatter.string(from: value)
        }

        func yesNo(_ value: Bool) -> String {
            value ? "Sì" : "No"
        }

        func paymentKey(documentID: UUID?, date: Date, amount: Decimal, method: PaymentMethod) -> String {
            [
                documentID?.uuidString ?? "",
                "\(date.timeIntervalSinceReferenceDate)",
                "\(amount)",
                method.rawValue
            ].joined(separator: "|")
        }

        func linkedJobs(for invoice: Invoice?) -> [Job] {
            guard let invoice else { return [] }
            let linkedJobIDs = Set(invoice.items.compactMap(\.linkedJobID))
            return allJobs.filter { linkedJobIDs.contains($0.id) }
        }

        func appendSection(_ title: String, header: [String], to rows: inout [[String]]) {
            rows.append([])
            rows.append([title])
            rows.append(header)
        }

        var rows: [[String]] = [
            ["Cliente", client.name],
            ["Telefono", client.phone],
            ["Email", client.email],
            ["Indirizzo", client.address],
            ["Generato il", date(.now)],
            [],
            ["Riepilogo", "Valore"],
            ["Date registrate", "\(recordedDates)"],
            ["Giorni con interventi", "\(interventionDays)"],
            ["Interventi", "\(jobs.count)"],
            ["Ore registrate", decimal(totalHours)],
            ["Spese registrate", decimal(totalExpenseCost)],
            ["Totale lavori", decimal(totalWorkValue)],
            ["Totale fatturato", decimal(totalInvoiceValue)],
            ["Incassato", decimal(paid)],
            ["Crediti fatturati aperti", decimal(openInvoiceCredits)],
            ["Lavori non ancora incassati", decimal(uncollectedJobValue)],
            ["Utile reale", decimal(realProfit)],
            ["Utile previsto", decimal(plannedProfit)]
        ]

        appendSection(
            "Interventi",
            header: ["interventionId", "date", "title", "operationalStatus", "billingStatus", "billingOwner", "service", "hours", "totalAmount", "invoicedAmount", "remainingBillableAmount", "internalCost", "profit", "linkedInvoiceIds", "documentNumber", "notes"],
            to: &rows
        )
        for job in jobs.sorted(by: { $0.date > $1.date }) {
            let financials = PricingService.financials(for: job, allJobs: allJobs, workDays: workDays)
            let billing = InvoiceService.billingSnapshot(for: job, allInvoices: invoices)
            rows.append([
                job.id.uuidString,
                date(job.date),
                JobDisplay.title(for: job),
                job.status.title,
                billing.billingStatus.title,
                job.billingOwner.title,
                job.serviceType?.name ?? "",
                decimal(jobHours(job)),
                decimal(billing.totalAmount),
                decimal(billing.invoicedAmount),
                decimal(billing.remainingBillableAmount),
                decimal(financials.internalCost),
                decimal(financials.profit),
                billing.linkedInvoiceIds.map(\.uuidString).joined(separator: " | "),
                job.invoice?.displayNumber ?? "",
                notes(job.jobDescription, job.notes)
            ])
        }

        appendSection(
            "Fatture",
            header: ["documentId", "number", "type", "dateIssued", "dueDate", "status", "subtotal", "tax", "total", "paid", "remaining", "notes"],
            to: &rows
        )
        for invoice in invoices.sorted(by: { $0.dateIssued > $1.dateIssued }) {
            rows.append([
                invoice.id.uuidString,
                invoice.displayNumber,
                invoice.documentType.shortTitle,
                date(invoice.dateIssued),
                date(invoice.dueDate),
                InvoiceService.refreshedStatus(for: invoice, allInvoices: invoices).title,
                decimal(InvoiceService.subtotal(invoice)),
                decimal(InvoiceService.taxAmount(invoice)),
                decimal(InvoiceService.total(invoice)),
                decimal(InvoiceService.paidAmount(invoice)),
                decimal(InvoiceService.remainingAmount(invoice, allInvoices: invoices)),
                invoice.notes
            ])
        }

        let documentPaymentKeys = Set(payments.compactMap { payment -> String? in
            paymentKey(
                documentID: payment.invoice?.id,
                date: payment.date,
                amount: payment.amount,
                method: payment.method
            )
        })

        appendSection(
            "Incassi documento",
            header: ["paymentId", "sourceType", "originPaymentId", "linkedInterventionId", "linkedInterventionTitle", "linkedDocumentId", "linkedDocumentNumber", "amount", "date", "method", "notes"],
            to: &rows
        )
        for invoice in invoices.sorted(by: { $0.dateIssued > $1.dateIssued }) {
            let invoiceJobs = linkedJobs(for: invoice)
            for payment in invoice.payments.sorted(by: { $0.date > $1.date }) {
                rows.append([
                    payment.id.uuidString,
                    payment.sourceType.title,
                    payment.originPaymentID?.uuidString ?? "",
                    invoiceJobs.map { $0.id.uuidString }.joined(separator: " | "),
                    invoiceJobs.map { JobDisplay.title(for: $0) }.joined(separator: " | "),
                    invoice.id.uuidString,
                    invoice.displayNumber,
                    decimal(payment.amount),
                    date(payment.date),
                    payment.method.title,
                    payment.notes
                ])
            }
        }

        appendSection(
            "Incassi intervento",
            header: ["paymentId", "sourceType", "originPaymentId", "linkedInterventionId", "linkedInterventionTitle", "linkedDocumentId", "linkedDocumentNumber", "amount", "date", "method", "notes"],
            to: &rows
        )
        var exportedInterventionIncassi: [ClientIncasso] = []
        for incasso in clientIncassi.sorted(by: { $0.date > $1.date }) {
            let linkedJob = incasso.linkedJobID.flatMap { jobID in
                jobs.first { $0.id == jobID }
            }
            let linkedInvoice = incasso.linkedInvoiceID.flatMap { invoiceID in
                invoices.first { $0.id == invoiceID }
            } ?? invoices.first { invoice in
                invoice.payments.contains { $0.originPaymentID == incasso.id }
            }
            let duplicateDocumentPayment = documentPaymentKeys.contains(paymentKey(
                documentID: linkedInvoice?.id,
                date: incasso.date,
                amount: incasso.amount,
                method: incasso.method
            ))
            guard !duplicateDocumentPayment else { continue }
            exportedInterventionIncassi.append(incasso)
            rows.append([
                incasso.id.uuidString,
                incasso.sourceType.title,
                incasso.originPaymentID?.uuidString ?? "",
                incasso.linkedJobID?.uuidString ?? "",
                linkedJob.map { JobDisplay.title(for: $0) } ?? "",
                linkedInvoice?.id.uuidString ?? "",
                linkedInvoice?.displayNumber ?? "",
                decimal(incasso.amount),
                date(incasso.date),
                incasso.method.title,
                incasso.notes
            ])
        }

        appendSection(
            "Spese/materiali",
            header: ["date", "interventionId", "interventionTitle", "itemName", "category", "rawCost", "billable", "markup", "clientCharge", "profit"],
            to: &rows
        )
        for expense in expenses.sorted(by: { $0.date > $1.date }) {
            let linkedJob = expense.job
            rows.append([
                date(expense.date),
                linkedJob?.id.uuidString ?? "",
                linkedJob.map { JobDisplay.title(for: $0) } ?? "Spesa non collegata",
                expense.expenseDescription,
                expense.category.title,
                decimal(expense.rawCost),
                yesNo(expense.isBillable),
                decimal(expense.markupPercentage),
                decimal(PricingService.expenseCharge(expense)),
                decimal(PricingService.expenseProfit(expense))
            ])
        }

        appendSection(
            "Attrezzature",
            header: ["interventionDate", "interventionId", "interventionTitle", "equipmentName", "unit", "quantity", "sellingRate", "clientCharge", "internalCost", "equipmentProfit"],
            to: &rows
        )
        for job in jobs.sorted(by: { $0.date > $1.date }) {
            for usage in job.equipmentUsages {
                let clientCharge = usage.hours * usage.hourlyChargeSnapshot
                let internalCost = usage.hours * usage.internalHourlyCostSnapshot
                rows.append([
                    date(job.date),
                    job.id.uuidString,
                    JobDisplay.title(for: job),
                    usage.displayName,
                    usage.billingUnitSnapshot.title,
                    decimal(usage.hours),
                    decimal(usage.hourlyChargeSnapshot),
                    decimal(clientCharge),
                    decimal(internalCost),
                    decimal(clientCharge - internalCost)
                ])
            }
        }

        appendSection(
            "Collaboratori/lavoro",
            header: ["interventionDate", "interventionId", "interventionTitle", "workerName", "role", "paymentType", "hours", "clientCharge", "internalCost", "margin"],
            to: &rows
        )
        for job in jobs.sorted(by: { $0.date > $1.date }) {
            for entry in job.laborEntries {
                let clientCharge = PricingService.laborCharge(entry)
                let internalCost = PricingService.laborCost(entry, in: job, allJobs: allJobs, workDays: workDays)
                rows.append([
                    date(job.date),
                    job.id.uuidString,
                    JobDisplay.title(for: job),
                    entry.worker?.name ?? "Ex collaboratore",
                    entry.worker?.isOwner == true ? "Titolare" : "Collaboratore",
                    entry.paymentTypeSnapshot == .daily ? "Giornaliero" : "Orario",
                    decimal(entry.hours),
                    decimal(clientCharge),
                    decimal(internalCost),
                    decimal(clientCharge - internalCost)
                ])
            }
        }

        appendSection(
            "Piano annuale",
            header: ["planItemId", "date", "service", "description", "status", "priceMode", "amount", "generatedInterventionId", "generatedInterventionTitle", "notes"],
            to: &rows
        )
        for item in annualPlanItems.sorted(by: { $0.date < $1.date }) {
            rows.append([
                item.id.uuidString,
                date(item.date),
                item.displayServiceName,
                item.itemDescription,
                item.isGeneratedJobMissing ? "Intervento eliminato" : item.status.title,
                item.priceMode.title,
                decimal(item.amount),
                item.generatedJob?.id.uuidString ?? "",
                item.generatedJob.map { JobDisplay.title(for: $0) } ?? "",
                item.recurrenceNote
            ])
        }

        appendSection(
            "Totali finali",
            header: ["Voce", "Valore"],
            to: &rows
        )
        let documentPaymentsTotal = payments.reduce(Decimal(0)) { $0 + $1.amount }
        let exportedInterventionIncassiTotal = exportedInterventionIncassi.reduce(Decimal(0)) { $0 + $1.amount }
        rows.append(["Totale lavori", decimal(totalWorkValue)])
        rows.append(["Totale fatturato", decimal(totalInvoiceValue)])
        rows.append(["Incassi documento esportati", decimal(documentPaymentsTotal)])
        rows.append(["Incassi intervento esportati", decimal(exportedInterventionIncassiTotal)])
        rows.append(["Incassi esportati senza doppioni", decimal(documentPaymentsTotal + exportedInterventionIncassiTotal)])
        rows.append(["Crediti fatturati aperti", decimal(openInvoiceCredits)])
        rows.append(["Lavori non ancora incassati", decimal(uncollectedJobValue)])
        rows.append(["Utile reale", decimal(realProfit)])
        rows.append(["Utile previsto", decimal(plannedProfit)])

        let csv = "\u{feff}" + rows.map { row in
            row.map(escapeCSVField).joined(separator: ";")
        }.joined(separator: "\n")

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("GardenOps-\(safeFileName(client.name))-storico-cliente-\(safeTimestamp()).csv")
        try csv.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func escapeCSVField(_ value: String) -> String {
        let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
        if escaped.contains(";") || escaped.contains("\n") || escaped.contains("\"") {
            return "\"\(escaped)\""
        }
        return escaped
    }

    private func safeFileName(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let scalars = value
            .folding(options: .diacriticInsensitive, locale: AppFormat.italianLocale)
            .unicodeScalars
            .map { allowed.contains($0) ? Character($0) : "-" }
        let name = String(scalars)
            .split(separator: "-")
            .joined(separator: "-")
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return name.isEmpty ? "cliente" : name
    }

    private func safeTimestamp() -> String {
        ISO8601DateFormatter().string(from: .now)
            .replacingOccurrences(of: ":", with: "-")
    }

    @MainActor
    private func deleteClient(_ client: Client) {
        let clientID = client.id
        cachedTitle = client.name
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
                _ = try await deletionActor.deleteClient(id: clientID)
                modelContext.processPendingChanges()
                dismiss()
            } catch {
                isDeleting = false
                deletionError = "Il cliente non è stato eliminato. I dati sono rimasti invariati: \(error.localizedDescription)"
            }
        }
    }
}

private struct ClientJobHistoryRow: View {
    let job: Job
    let allJobs: [Job]
    let workDays: [CollaboratorWorkDay]
    let invoices: [Invoice]

    private var hours: Decimal {
        job.laborEntries.reduce(0) { $0 + $1.hours }
    }

    private var expenseCost: Decimal {
        job.expenses.reduce(0) { $0 + $1.rawCost }
    }

    private var total: Decimal {
        PricingService.financials(for: job, allJobs: allJobs, workDays: workDays).sellingPrice
    }

    private var billing: JobBillingSnapshot {
        InvoiceService.billingSnapshot(for: job, allInvoices: invoices)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top) {
                    identity
                    Spacer(minLength: 12)
                    StatusBadge(status: billing.billingStatus)
                }

                VStack(alignment: .leading, spacing: 6) {
                    identity
                    StatusBadge(status: billing.billingStatus)
                }
            }

            HStack(spacing: 12) {
                Label("Totale \(AppFormat.currency(total))", systemImage: "sum")
                Label("Fatturato \(AppFormat.currency(billing.invoicedAmount))", systemImage: "doc.text")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)

            HStack(spacing: 12) {
                Label("Residuo \(AppFormat.currency(billing.remainingBillableAmount))", systemImage: "doc.badge.plus")
                Label(job.billingOwner.shortTitle, systemImage: job.billingOwner == .titolare ? "person.crop.circle" : "person.2")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
    }

    private var identity: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(AppFormat.date(job.date))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(JobDisplay.title(for: job))
                .fontWeight(.medium)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ClientAnnualPlanItemRow: View {
    let item: AnnualMaintenancePlanItem

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(AnnualPlansView.color(for: item.displayServiceName))
                .frame(width: 10, height: 10)
                .padding(.top, 6)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.displayServiceName)
                    .fontWeight(.medium)
                    .lineLimit(2)
                Text(AppFormat.date(item.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !item.itemDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(item.itemDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            StatusBadge(status: item.status, title: item.isGeneratedJobMissing ? "Eliminato" : nil)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

private struct ClientJobDetailDestination: View {
    @Query(sort: \Job.date, order: .reverse) private var jobs: [Job]
    let jobID: UUID

    private var job: Job? {
        jobs.first { $0.id == jobID }
    }

    var body: some View {
        if let job {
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

private struct ClientInterventionsView: View {
    @Query(sort: \Job.date, order: .reverse) private var allJobs: [Job]
    @Query(sort: \CollaboratorWorkDay.date, order: .reverse) private var workDays: [CollaboratorWorkDay]
    let clientID: UUID
    let clientName: String

    init(clientID: UUID, clientName: String) {
        self.clientID = clientID
        self.clientName = clientName
    }

    private var jobs: [Job] {
        allJobs.filter { $0.client?.id == clientID }
    }

    private var totalCost: Decimal {
        jobs.reduce(0) { $0 + PricingService.financials(for: $1, allJobs: allJobs, workDays: workDays).sellingPrice }
    }

    var body: some View {
        List {
            Section {
                LabeledValue(label: "Cliente", value: clientName, symbol: "person")
                LabeledValue(label: "Interventi", value: "\(jobs.count)", symbol: "leaf")
                LabeledValue(label: "Costo totale", value: AppFormat.currency(totalCost), symbol: "sum")
            }

            Section("Interventi") {
                if jobs.isEmpty {
                    Text("Nessun intervento registrato.")
                        .foregroundStyle(.secondary)
                }

                ForEach(jobs) { job in
                    NavigationLink {
                        ClientJobDetailDestination(jobID: job.id)
                    } label: {
                        ClientInterventionCostRow(job: job, allJobs: allJobs, workDays: workDays)
                    }
                }
            }
        }
        .navigationTitle("Interventi")
    }
}

private struct ClientInterventionCostRow: View {
    let job: Job
    let allJobs: [Job]
    let workDays: [CollaboratorWorkDay]

    private var cost: Decimal {
        PricingService.financials(for: job, allJobs: allJobs, workDays: workDays).sellingPrice
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(JobDisplay.title(for: job))
                    .fontWeight(.medium)
                    .lineLimit(2)
                Text(AppFormat.date(job.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 12)

            Text(AppFormat.currency(cost))
                .fontWeight(.semibold)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
    }
}

struct NewClientView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    private let onCreated: ((Client) -> Void)?
    @State private var name = ""
    @State private var phone = ""
    @State private var email = ""
    @State private var address = ""
    @State private var notes = ""
    @State private var attemptedSave = false

    init(onCreated: ((Client) -> Void)? = nil) {
        self.onCreated = onCreated
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Cliente") {
                    TextField("Nome", text: $name)
                    if attemptedSave && name.trimmingCharacters(in: .whitespaces).isEmpty {
                        ValidationMessage("Il nome del cliente è obbligatorio.")
                    }
                    TextField("Telefono", text: $phone)
                        .phoneInputStyle()
                    TextField("Email", text: $email)
                        .emailInputStyle()
                    TextField("Indirizzo", text: $address, axis: .vertical)
                }
                Section("Note") {
                    TextField("Accessi, preferenze, contatti…", text: $notes, axis: .vertical)
                        .lineLimit(3...7)
                }
            }
            .navigationTitle("Nuovo cliente")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 420, minHeight: 440)
    }

    private func save() {
        attemptedSave = true
        let cleanName = name.trimmingCharacters(in: .whitespaces)
        guard !cleanName.isEmpty else { return }
        let client = Client(
            name: cleanName,
            phone: phone,
            email: email,
            address: address,
            notes: notes
        )
        modelContext.insert(client)
        onCreated?(client)
        dismiss()
    }
}

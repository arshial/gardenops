import SwiftData
import SwiftUI

struct DashboardView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(sort: \Client.name) private var clients: [Client]
    @Query(sort: \Job.date, order: .reverse) private var jobs: [Job]
    @Query(sort: \ClientIncasso.date, order: .reverse) private var clientIncassi: [ClientIncasso]
    @Query(sort: \Invoice.dueDate) private var invoices: [Invoice]
    @Query private var expenses: [Expense]
    @Query private var supplierBills: [SupplierBill]
    @Query private var workerPayments: [WorkerPayment]
    @Query private var workers: [Worker]
    @Query private var workDays: [CollaboratorWorkDay]
    @Query(sort: \AnnualMaintenancePlanItem.date) private var annualPlanItems: [AnnualMaintenancePlanItem]
    @Binding var showingNewJob: Bool
    @State private var showingNewClient = false
    @State private var showingOverviewGuide = false

    private var todayJobs: [Job] {
        jobs.filter { Calendar.current.isDateInToday($0.date) && $0.status != .cancelled }
    }

    private var toInvoice: [Job] {
        jobs.filter { InvoiceService.isJobBillableByOwner($0, allInvoices: invoices) }
    }

    private var receivables: [Invoice] {
        invoices.filter {
            $0.documentType == .invoice
                && !$0.isCreditNote
                && InvoiceService.remainingAmount($0, allInvoices: invoices) > 0
                && $0.status != .cancelled
                && $0.status != .draft
        }
    }

    private var receivablesAmount: Decimal {
        receivables.reduce(0) { $0 + InvoiceService.remainingAmount($1, allInvoices: invoices) }
    }

    private var overdue: [Invoice] {
        receivables.filter { $0.dueDate < .now }
    }

    private var report: MonthlyReport {
        ReportService.monthly(
            containing: .now,
            jobs: jobs,
            clientIncassi: clientIncassi,
            expenses: expenses,
            invoices: invoices,
            supplierBills: supplierBills,
            workerPayments: workerPayments,
            workers: workers,
            workDays: workDays
        )
    }

    private var currentFiscalYear: Int {
        Calendar.current.component(.year, from: .now)
    }

    private var cashBasisReport: CashBasisYearReport {
        ReportService.cashBasisYear(currentFiscalYear, invoices: invoices)
    }

    private var pendingDocumentationFund: PendingDocumentationFundSummary {
        ReportService.pendingDocumentationFund(
            jobs: jobs,
            clientIncassi: clientIncassi,
            expenses: expenses,
            invoices: invoices,
            supplierBills: supplierBills,
            workerPayments: workerPayments,
            workDays: workDays
        )
    }

    private var upcomingAnnualPlanItems: [AnnualMaintenancePlanItem] {
        annualPlanItems
            .filter { item in
                item.date >= Calendar.current.startOfDay(for: .now)
                    && (item.status == .planned || item.isGeneratedJobMissing)
            }
            .sorted { $0.date < $1.date }
    }

    private var hasOperationalData: Bool {
        !clients.isEmpty
            || !jobs.isEmpty
            || !invoices.isEmpty
            || !expenses.isEmpty
            || !supplierBills.isEmpty
            || !workerPayments.isEmpty
            || !workDays.isEmpty
            || !annualPlanItems.isEmpty
    }

    private var metricColumns: [GridItem] {
        if dynamicTypeSize.isAccessibilitySize {
            return [GridItem(.flexible())]
        }
        if horizontalSizeClass == .compact {
            return [
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10)
            ]
        }
        return [GridItem(.adaptive(minimum: 190), spacing: 14)]
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                header
                LazyVGrid(columns: metricColumns, spacing: horizontalSizeClass == .compact ? 10 : 14) {
                    MetricCard(title: "Oggi", value: "\(todayJobs.count)", symbol: "calendar", tint: .blue, caption: "interventi pianificati")
                    MetricCard(title: "Da documentare", value: "\(toInvoice.count)", symbol: "doc.badge.plus", tint: .orange, caption: "interventi con residuo")
                    MetricCard(title: "Da riscuotere", value: AppFormat.currency(receivablesAmount), symbol: "banknote", tint: .orange)
                    MetricCard(title: "Scadute", value: "\(overdue.count)", symbol: "exclamationmark.triangle", tint: .red, caption: "documenti")
                    MetricCard(title: "Fatturato del mese", value: AppFormat.currency(report.invoiced), symbol: "doc.text", tint: .green)
                    MetricCard(title: "Incassato fatture mese", value: AppFormat.currency(report.invoiceCollected), symbol: "checkmark.circle", tint: .blue)
                    MetricCard(
                        title: "Giacenza Conto",
                        value: AppFormat.currency(pendingDocumentationFund.available),
                        symbol: "wallet.pass",
                        tint: pendingDocumentationFund.available >= 0 ? .green : .red,
                        caption: "da documentare"
                    )
                    MetricCard(
                        title: "Incassi fiscali \(currentFiscalYear)",
                        value: AppFormat.currency(cashBasisReport.totalCollectedFiscal),
                        symbol: "eurosign.circle",
                        tint: cashBasisReport.totalCollectedFiscal >= 0 ? .teal : .red,
                        caption: "per data pagamento"
                    )
                    MetricCard(
                        title: "Crediti fiscali aperti",
                        value: AppFormat.currency(cashBasisReport.openCreditsTotal),
                        symbol: "calendar.badge.clock",
                        tint: cashBasisReport.openCreditsTotal > 0 ? .orange : .green,
                        caption: "\(currentFiscalYear) e anni precedenti"
                    )
                    MetricCard(title: "Utile del mese", value: AppFormat.currency(report.profit), symbol: "chart.line.uptrend.xyaxis", tint: report.profit >= 0 ? .green : .red)
                    if report.collaboratorBalance > 0 {
                        MetricCard(title: "Da pagare collaboratori", value: AppFormat.currency(report.collaboratorBalance), symbol: "person.2.fill", tint: .red)
                    }
                }

                if !hasOperationalData {
                    emptyArchivePanel
                }

                if !todayJobs.isEmpty {
                    sectionHeader("Interventi di oggi", symbol: "calendar")
                    VStack(spacing: 0) {
                        ForEach(todayJobs) { job in
                            NavigationLink {
                                JobDetailDestination(jobID: job.id)
                            } label: {
                                JobRow(job: job, clientIncassi: clientIncassi, allInvoices: invoices)
                            }
                            .buttonStyle(.plain)
                            if job.id != todayJobs.last?.id { Divider() }
                        }
                    }
                    .padding(.horizontal)
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
                }

                if !upcomingAnnualPlanItems.isEmpty {
                    sectionHeader("Prossimi lavori programmati", symbol: "calendar.badge.clock")
                    VStack(spacing: 0) {
                        ForEach(upcomingAnnualPlanItems.prefix(5)) { item in
                            NavigationLink {
                                AnnualPlansView()
                            } label: {
                                DashboardAnnualPlanItemRow(item: item)
                            }
                            .buttonStyle(.plain)
                            if item.id != upcomingAnnualPlanItems.prefix(5).last?.id { Divider() }
                        }
                    }
                    .padding(.horizontal)
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
                }

                sectionHeader("Interventi recenti", symbol: "clock.arrow.circlepath")
                if jobs.isEmpty {
                    EmptyState(
                        title: "Nessun intervento recente",
                        message: clients.isEmpty
                            ? "Crea il primo cliente e poi registra gli interventi."
                            : "Registra il primo intervento per vedere qui l'attività recente.",
                        symbol: "leaf",
                        actionTitle: clients.isEmpty ? "Nuovo cliente" : "Nuovo intervento",
                        action: clients.isEmpty ? { showingNewClient = true } : { showingNewJob = true }
                    )
                    .frame(maxWidth: .infinity, minHeight: 220)
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(jobs.prefix(6))) { job in
                            NavigationLink {
                                JobDetailDestination(jobID: job.id)
                            } label: {
                                JobRow(job: job, clientIncassi: clientIncassi, allInvoices: invoices)
                            }
                            .buttonStyle(.plain)
                            if job.id != jobs.prefix(6).last?.id { Divider() }
                        }
                    }
                    .padding(.horizontal)
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .padding()
        }
        .navigationTitle("Panoramica")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showingOverviewGuide = true
                } label: {
                    Label("Come funziona la Panoramica", systemImage: "info.circle")
                }

                if horizontalSizeClass == .compact {
                    Button {
                        showingNewJob = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Nuovo intervento")
                }
            }
        }
        .sheet(isPresented: $showingNewClient) {
            NewClientView()
        }
        .sheet(isPresented: $showingOverviewGuide) {
            OverviewGuideView()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(greeting)
                .font(.title2.weight(.semibold))
            Text(AppFormat.completeDate(.now))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: "Buongiorno"
        case 12..<18: "Buon pomeriggio"
        default: "Buonasera"
            }
    }

    private var emptyArchivePanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Archivio vuoto", systemImage: "tray")
                .font(.title2.bold())

            Text("Aggiungi il primo cliente oppure importa i CSV da Impostazioni.")
                .foregroundStyle(.secondary)

            ViewThatFits(in: .horizontal) {
                HStack {
                    Button {
                        showingNewClient = true
                    } label: {
                        Label("Nuovo cliente", systemImage: "person.badge.plus")
                    }
                    .buttonStyle(.borderedProminent)

                    NavigationLink {
                        SettingsView()
                    } label: {
                        Label("Importa dati", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.bordered)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Button {
                        showingNewClient = true
                    } label: {
                        Label("Nuovo cliente", systemImage: "person.badge.plus")
                    }
                    .buttonStyle(.borderedProminent)

                    NavigationLink {
                        SettingsView()
                    } label: {
                        Label("Importa dati", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
    }

    private func sectionHeader(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.title2.bold())
    }
}

struct JobRow: View {
    let job: Job
    let clientIncassi: [ClientIncasso]
    let allInvoices: [Invoice]

    private var financials: JobFinancials {
        PricingService.financials(for: job)
    }

    private var totalAmount: Decimal {
        max(0, financials.sellingPrice)
    }

    private var effectivePaidAmount: Decimal {
        return ClientIncassoService.total(for: job, incassi: clientIncassi)
    }

    private var remainingAmount: Decimal {
        max(0, totalAmount - effectivePaidAmount)
    }

    private var collectionStatus: JobPaymentStatus {
        PricingService.paymentStatus(paidAmount: effectivePaidAmount, totalAmount: totalAmount)
    }

    private var isPlannedWorkflow: Bool {
        [.draft, .scheduled, .inProgress].contains(job.status)
    }

    private var collectionBadgeTitle: String {
        if isPlannedWorkflow {
            return "Valore previsto"
        }
        return switch collectionStatus {
        case .paid: "Incassato"
        case .partiallyPaid: "Parziale"
        case .unpaid: "Da incassare"
        }
    }

    private var workflowStatusTitle: String {
        InvoiceService.billingSnapshot(for: job, allInvoices: allInvoices).billingStatus.title
    }

    private var workflowStatusSymbol: String {
        InvoiceService.billingSnapshot(for: job, allInvoices: allInvoices).billingStatus.symbol
    }

    private var workflowStatusTint: Color {
        switch InvoiceService.billingSnapshot(for: job, allInvoices: allInvoices).billingStatus {
        case .daFatturare: .orange
        case .parzialmenteFatturato: .blue
        case .fatturato: .green
        }
    }

    private var collectionTint: Color {
        if isPlannedWorkflow {
            return .blue
        }
        switch collectionStatus {
        case .paid:
            return .green
        case .partiallyPaid, .unpaid:
            return .orange
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: job.serviceType == nil ? "leaf" : "leaf.fill")
                .foregroundStyle(.green)
                .frame(width: 28, height: 28)
                .background(.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 7) {
                Text(JobDisplay.title(for: job))
                    .fontWeight(.medium)
                    .lineLimit(2)
                Text(JobDisplay.subtitle(for: job))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 9) {
                        rowMeta(workflowStatusTitle, symbol: workflowStatusSymbol, tint: workflowStatusTint)
                        rowMeta(collectionBadgeTitle, symbol: collectionStatus.symbol, tint: collectionTint)
                        if isPlannedWorkflow, totalAmount > 0 {
                            plannedValueText
                        } else if collectionStatus != .paid, totalAmount > 0 {
                            remainingText
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 9) {
                            rowMeta(workflowStatusTitle, symbol: workflowStatusSymbol, tint: workflowStatusTint)
                            rowMeta(collectionBadgeTitle, symbol: collectionStatus.symbol, tint: collectionTint)
                        }
                        if isPlannedWorkflow, totalAmount > 0 {
                            plannedValueText
                        } else if collectionStatus != .paid, totalAmount > 0 {
                            remainingText
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }

    private var remainingText: some View {
        Text("Resta \(AppFormat.currency(remainingAmount))")
            .font(.caption)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }

    private var plannedValueText: some View {
        Text(AppFormat.currency(totalAmount))
            .font(.caption)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }

    private func rowMeta(_ title: String, symbol: String, tint: Color) -> some View {
        Label(title, systemImage: symbol)
            .font(.caption.weight(.medium))
            .foregroundStyle(tint)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
}

private struct DashboardAnnualPlanItemRow: View {
    let item: AnnualMaintenancePlanItem

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: item.isGeneratedJobMissing ? "exclamationmark.triangle" : "calendar.badge.clock")
                .foregroundStyle(item.isGeneratedJobMissing ? .orange : AnnualPlansView.color(for: item.displayServiceName))
                .frame(width: 28, height: 28)
                .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 6) {
                Text(item.displayServiceName)
                    .fontWeight(.medium)
                    .lineLimit(2)
                Text([
                    item.client?.name ?? "Cliente non disponibile",
                    AppFormat.date(item.date)
                ].joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(.secondary)
                if item.isGeneratedJobMissing {
                    Text("Intervento eliminato")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.orange)
                }
            }
            Spacer()
            if item.amount > 0 {
                Text(AppFormat.currency(item.amount))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }
}

private struct OverviewGuideView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Una sintesi operativa", systemImage: "square.grid.2x2")
                            .font(.headline)
                            .foregroundStyle(Color.accentColor)

                        Text("La Panoramica raccoglie le informazioni più importanti: interventi, documenti, incassi, scadenze e risultato economico del mese corrente.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                OverviewGuideSection(
                    title: "Indicatori principali",
                    rows: [
                        OverviewGuideRow(
                            title: "Oggi",
                            explanation: "Conta gli interventi con data di oggi che non sono annullati."
                        ),
                        OverviewGuideRow(
                            title: "Da documentare",
                            explanation: "Conta tutti gli interventi con un residuo da trasformare in fattura ufficiale o Conto / da documentare."
                        ),
                        OverviewGuideRow(
                            title: "Da riscuotere",
                            explanation: "Somma il netto delle fatture aperte, meno pagamenti e note di credito collegate."
                        ),
                        OverviewGuideRow(
                            title: "Scadute",
                            explanation: "Conta le fatture con saldo ancora aperto e data di scadenza già superata."
                        ),
                        OverviewGuideRow(
                            title: "Fatturato del mese",
                            explanation: "Mostra le fatture emesse nel mese meno le note di credito."
                        ),
                        OverviewGuideRow(
                            title: "Incassato del mese",
                            explanation: "Mostra il denaro realmente incassato nel mese, separato dal fatturato."
                        ),
                        OverviewGuideRow(
                            title: "Utile del mese",
                            explanation: "Mostra ricavi meno costi del mese corrente. Verde indica utile positivo, rosso indica risultato negativo."
                        )
                    ]
                )

                OverviewGuideSection(
                    title: "Liste operative",
                    rows: [
                        OverviewGuideRow(
                            title: "Interventi di oggi",
                            explanation: "Elenca gli interventi pianificati per oggi, così puoi aprirli e aggiornarli rapidamente."
                        ),
                        OverviewGuideRow(
                            title: "Interventi recenti",
                            explanation: "Mostra gli ultimi interventi registrati, ordinati dal più recente al meno recente."
                        ),
                        OverviewGuideRow(
                            title: "Archivio vuoto",
                            explanation: "Compare solo quando non ci sono ancora clienti, interventi, fatture, spese o movimenti."
                        )
                    ]
                )
            }
            .navigationTitle("Guida Panoramica")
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

private struct OverviewGuideSection: View {
    let title: String
    let rows: [OverviewGuideRow]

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

private struct OverviewGuideRow: Identifiable {
    let id = UUID()
    let title: String
    let explanation: String
}

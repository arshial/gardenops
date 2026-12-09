import Charts
import SwiftData
import SwiftUI

struct ReportsView: View {
    @Query private var jobs: [Job]
    @Query private var clientIncassi: [ClientIncasso]
    @Query private var expenses: [Expense]
    @Query private var invoices: [Invoice]
    @Query private var supplierBills: [SupplierBill]
    @Query private var workerPayments: [WorkerPayment]
    @Query private var workers: [Worker]
    @Query private var workDays: [CollaboratorWorkDay]

    @State private var selectedMonth = Date.now
    @State private var selectedTrendDate: Date?
    @State private var showingNewJob = false
    @State private var showingReportGuide = false

    private var calendar: Calendar { Calendar.current }
    private var selectedYear: Int {
        calendar.component(.year, from: selectedMonth)
    }

    private var report: MonthlyReport {
        ReportService.monthly(
            containing: selectedMonth,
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

    private var cashBasisReport: CashBasisYearReport {
        ReportService.cashBasisYear(selectedYear, invoices: invoices, calendar: calendar)
    }

    private var selectedYearInterval: DateInterval {
        let start = calendar.date(from: DateComponents(year: selectedYear, month: 1, day: 1)) ?? Date.distantPast
        let end = calendar.date(from: DateComponents(year: selectedYear + 1, month: 1, day: 1)) ?? Date.distantFuture
        return DateInterval(start: start, end: end)
    }

    private var pendingDocumentationYearSummary: PendingDocumentationFundSummary {
        ReportService.pendingDocumentationFund(
            jobs: jobs,
            clientIncassi: clientIncassi,
            expenses: expenses,
            invoices: invoices,
            supplierBills: supplierBills,
            workerPayments: workerPayments,
            workDays: workDays,
            dateInterval: selectedYearInterval
        )
    }

    private var pendingDocumentationTotalSummary: PendingDocumentationFundSummary {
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

    private var previousReport: MonthlyReport {
        let previousMonth = calendar.date(byAdding: .month, value: -1, to: selectedMonth) ?? selectedMonth
        return ReportService.monthly(
            containing: previousMonth,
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

    private var trend: [ReportTrendPoint] {
        (0..<6).reversed().compactMap { offset in
            guard let date = calendar.date(byAdding: .month, value: -offset, to: selectedMonth) else {
                return nil
            }
            let monthReport = ReportService.monthly(
                containing: date,
                jobs: jobs,
                clientIncassi: clientIncassi,
                expenses: expenses,
                invoices: invoices,
                supplierBills: supplierBills,
                workerPayments: workerPayments,
                workers: workers,
                workDays: workDays
            )
            return ReportTrendPoint(
                date: date,
                workValue: decimalDouble(monthReport.workValue),
                profit: decimalDouble(monthReport.profit)
            )
        }
    }

    private var selectedTrendPoint: ReportTrendPoint? {
        guard let selectedTrendDate else { return nil }
        return trend.min {
            abs($0.date.timeIntervalSince(selectedTrendDate))
                < abs($1.date.timeIntervalSince(selectedTrendDate))
        }
    }

    private var costItems: [CostReportItem] {
        var items = [CostReportItem(name: "Costi collaboratori", amount: report.laborCost, symbol: "person.2")]
        items += report.expenseBreakdown.map {
            CostReportItem(name: $0.category.title, amount: $0.amount, symbol: $0.category.symbol)
        }
        return items.filter { $0.amount > 0 }.sorted { $0.amount > $1.amount }
    }

    private var visibleCollaboratorOpenBalance: Decimal {
        CollaboratorAccountingService.openBalance(for: report.workerAccounting)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                monthHeader
                reportHeadline
                primaryMetrics

                if report.jobsToInvoice > 0 || report.overdueInvoices > 0 {
                    priorities
                }

                trendSection

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 330), spacing: 18)], spacing: 18) {
                    realAccountingSection
                    forecastSection
                    cashBasisSection
                    collectionSection
                    operationsSection
                    costSection
                    collaboratorsSection
                    clientsSection
                    taxSection
                }
            }
            .padding()
        }
        .navigationTitle("Report")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingReportGuide = true
                } label: {
                    Label("Come funziona il report", systemImage: "info.circle")
                }
            }
        }
        .sheet(isPresented: $showingNewJob) {
            NewJobView()
        }
        .sheet(isPresented: $showingReportGuide) {
            ReportGuideView()
        }
    }

    private var monthHeader: some View {
        HStack(spacing: 12) {
            Button {
                changeMonth(by: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Mese precedente")

            VStack(alignment: .leading, spacing: 2) {
                Text(monthTitle)
                    .font(.title2.bold())
                Text("Prestazioni, costi e incassi")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Mese corrente") {
                withAnimation(.snappy) {
                    selectedMonth = .now
                    selectedTrendDate = nil
                }
            }
            .buttonStyle(.bordered)

            Button {
                changeMonth(by: 1)
            } label: {
                Image(systemName: "chevron.right")
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Mese successivo")
        }
    }

    private var reportHeadline: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(headlineTitle)
                        .font(.title2.bold())
                    Text(headlineDescription)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: headlineSymbol)
                    .font(.title)
                    .foregroundStyle(headlineTint)
                    .accessibilityHidden(true)
            }

            HStack(spacing: 16) {
                Label("\(AppFormat.number(report.marginPercentage))% margine reale", systemImage: "percent")
                Label("\(report.completedJobs) completati su \(report.jobs)", systemImage: "checkmark.circle")
                if report.plannedJobs > 0 {
                    Label("\(report.plannedJobs) pianificati", systemImage: "calendar")
                }
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
        }
        .padding()
        .background(
            LinearGradient(
                colors: [.green.opacity(0.13), .blue.opacity(0.06)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .accessibilityElement(children: .combine)
    }

    private var primaryMetrics: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 14)], spacing: 14) {
            ReportMetricCard(
                title: "Lavori fatturati",
                value: AppFormat.currency(report.workValue),
                symbol: "leaf.fill",
                tint: .green,
                change: percentageChange(current: report.workValue, previous: previousReport.workValue)
            )
            ReportMetricCard(
                title: "Fatturato",
                value: AppFormat.currency(report.invoiced),
                symbol: "doc.text.fill",
                tint: .blue,
                change: percentageChange(current: report.invoiced, previous: previousReport.invoiced)
            )
            ReportMetricCard(
                title: "Incassato",
                value: AppFormat.currency(report.collected),
                symbol: "banknote.fill",
                tint: .teal,
                change: percentageChange(current: report.collected, previous: previousReport.collected)
            )
            ReportMetricCard(
                title: "Utile operativo reale",
                value: AppFormat.currency(report.profit),
                symbol: "chart.line.uptrend.xyaxis",
                tint: report.profit >= 0 ? .green : .red,
                change: percentageChange(current: report.profit, previous: previousReport.profit)
            )
        }
    }

    private var realAccountingSection: some View {
        ReportPanel(
            title: "Consuntivo / Reale",
            subtitle: "Solo lavori completati, documenti e incassi effettivi",
            symbol: "checkmark.seal"
        ) {
            VStack(spacing: 13) {
                ReportValueRow(label: "Lavori fatturati", value: report.workValue, symbol: "leaf.fill")
                ReportValueRow(label: "Fatturato", value: report.invoiced, symbol: "doc.text")
                ReportValueRow(label: "Incassato", value: report.collected, symbol: "banknote")
                ReportValueRow(label: "Costi reali", value: report.totalCost, symbol: "arrow.down.circle")
                ReportValueRow(
                    label: "Utile operativo reale",
                    value: report.profit,
                    symbol: "chart.line.uptrend.xyaxis",
                    tint: report.profit >= 0 ? .green : .red,
                    emphasis: true
                )
                OperationRow(label: "Margine reale", value: "\(AppFormat.number(report.marginPercentage))%", symbol: "percent")
            }
        }
    }

    private var forecastSection: some View {
        ReportPanel(
            title: "Previsionale / Pianificato",
            subtitle: "Interventi non completati e valori attesi",
            symbol: "calendar.badge.clock"
        ) {
            VStack(spacing: 13) {
                OperationRow(label: "Interventi pianificati", value: "\(report.plannedJobs)", symbol: "calendar")
                ReportValueRow(label: "Valore previsto", value: report.plannedValue, symbol: "sum")
                ReportValueRow(label: "Costi previsti", value: report.plannedCost, symbol: "arrow.down.circle")
                ReportValueRow(
                    label: "Utile previsto",
                    value: report.plannedProfit,
                    symbol: "chart.line.uptrend.xyaxis",
                    tint: report.plannedProfit >= 0 ? .green : .red,
                    emphasis: true
                )
                OperationRow(label: "Margine previsto", value: "\(AppFormat.number(report.plannedMarginPercentage))%", symbol: "percent")
            }
        }
    }

    private var priorities: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Da fare", systemImage: "checklist")
                .font(.title3.bold())

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 12)], spacing: 12) {
                if report.jobsToInvoice > 0 {
                    NavigationLink {
                        JobsView(showingNewJob: $showingNewJob)
                    } label: {
                        PriorityCard(
                            title: "\(report.jobsToInvoice) interventi da documentare",
                            value: AppFormat.currency(report.toInvoiceValue),
                            message: "Crea direttamente la fattura dagli interventi selezionati.",
                            symbol: "doc.badge.plus",
                            tint: .orange
                        )
                    }
                    .buttonStyle(.plain)
                }

                if report.overdueInvoices > 0 {
                    NavigationLink {
                        InvoicesView(receivablesOnly: true)
                    } label: {
                        PriorityCard(
                            title: "\(report.overdueInvoices) fatture scadute",
                            value: AppFormat.currency(report.overdueAmount),
                            message: "Crediti che richiedono un sollecito.",
                            symbol: "exclamationmark.triangle.fill",
                            tint: .red
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var trendSection: some View {
        ReportPanel(
            title: "Andamento economico",
            subtitle: "Lavori fatturati e utile reale negli ultimi sei mesi",
            symbol: "chart.xyaxis.line"
        ) {
            if let point = selectedTrendPoint {
                HStack(spacing: 16) {
                    Text(point.date.formatted(.dateTime.month(.wide).year().locale(AppFormat.italianLocale)).capitalized)
                        .fontWeight(.semibold)
                    Spacer()
                    Label(AppFormat.currency(decimal(point.workValue)), systemImage: "leaf.fill")
                        .foregroundStyle(.green)
                    Label(AppFormat.currency(decimal(point.profit)), systemImage: "circle.fill")
                        .foregroundStyle(.blue)
                }
                .font(.subheadline)
                .padding(.horizontal, 4)
            } else {
                Text("Tocca o trascina sul grafico per leggere un mese.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Chart {
                ForEach(trend) { point in
                    BarMark(
                        x: .value("Mese", point.date, unit: .month),
                        y: .value("Lavori fatturati", point.workValue)
                    )
                    .foregroundStyle(.green.opacity(0.7))
                    .cornerRadius(4)

                    LineMark(
                        x: .value("Mese", point.date, unit: .month),
                        y: .value("Utile reale", point.profit)
                    )
                    .foregroundStyle(.blue)
                    .lineStyle(.init(lineWidth: 3))
                    .symbol(.circle)
                    .symbolSize(45)
                }

                if let selectedTrendPoint {
                    RuleMark(x: .value("Mese selezionato", selectedTrendPoint.date, unit: .month))
                        .foregroundStyle(.secondary.opacity(0.5))
                        .lineStyle(.init(lineWidth: 1, dash: [4]))
                }
            }
            .chartLegend(.hidden)
            .chartXAxis {
                AxisMarks(values: .stride(by: .month)) { value in
                    AxisValueLabel(format: .dateTime.month(.abbreviated), centered: true)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine()
                        .foregroundStyle(.secondary.opacity(0.18))
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(compactCurrency(amount))
                        }
                    }
                }
            }
            .chartXSelection(value: $selectedTrendDate)
            .frame(minHeight: 260)
            .accessibilityLabel("Andamento dei lavori fatturati e dell’utile reale negli ultimi sei mesi")

            HStack(spacing: 18) {
                Label("Lavori fatturati", systemImage: "square.fill")
                    .foregroundStyle(.green)
                Label("Utile reale", systemImage: "line.diagonal")
                    .foregroundStyle(.blue)
            }
            .font(.caption)
        }
    }

    private var collectionSection: some View {
        ReportPanel(
            title: "Incassi e crediti",
            subtitle: "Quanto hai fatturato e quanto resta da riscuotere",
            symbol: "banknote"
        ) {
            VStack(spacing: 13) {
                ReportValueRow(label: "Fatturato nel mese", value: report.invoiced, symbol: "doc.text")
                ReportValueRow(label: "Incassato nel mese", value: report.collected, symbol: "checkmark.circle")
                ReportValueRow(label: "Incassato fatture ufficiali", value: report.invoiceCollected, symbol: "doc.text")
                ReportValueRow(label: "Entrate Conto / da documentare", value: report.pendingInvoiceCollected, symbol: "doc.badge.plus", tint: .orange)
                ReportValueRow(label: "Uscite da Conto / da documentare", value: report.pendingInvoiceFundSpent, symbol: "arrow.down.circle", tint: .orange)
                ReportValueRow(
                    label: "Saldo mese Conto / da documentare",
                    value: report.pendingInvoiceFundAvailable,
                    symbol: "wallet.pass",
                    tint: report.pendingInvoiceFundAvailable >= 0 ? .green : .red,
                    emphasis: true
                )
                Divider()
                ReportValueRow(label: "Crediti aperti", value: report.receivables, symbol: "banknote", emphasis: true)
                ReportValueRow(
                    label: "Di cui scaduti",
                    value: report.overdueAmount,
                    symbol: "exclamationmark.triangle",
                    tint: report.overdueAmount > 0 ? .red : .secondary
                )
            }

            if report.invoiced > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Copertura incassi del mese")
                        Spacer()
                        Text("\(AppFormat.number(min(100, report.invoiceCollected / report.invoiced * 100)))%")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    ProgressView(value: min(1, decimalDouble(report.invoiceCollected / report.invoiced)))
                        .tint(.teal)
                }
            }
        }
    }

    private var cashBasisSection: some View {
        let cashReport = cashBasisReport
        let pendingYear = pendingDocumentationYearSummary
        let pendingTotal = pendingDocumentationTotalSummary

        return ReportPanel(
            title: "Contabilità per cassa",
            subtitle: "Incassi fiscali \(selectedYear) per data pagamento",
            symbol: "calendar.badge.clock"
        ) {
            VStack(spacing: 13) {
                ReportValueRow(label: "Fatture emesse \(selectedYear)", value: cashReport.issuedInvoicesTotal, symbol: "doc.text")
                if cashReport.issuedCreditNotesTotal != 0 {
                    ReportValueRow(
                        label: "Note di credito emesse",
                        value: cashReport.issuedCreditNotesTotal,
                        symbol: "arrow.uturn.backward.circle",
                        tint: .red
                    )
                    ReportValueRow(
                        label: "Fatturato netto emesso",
                        value: cashReport.issuedInvoicesNetTotal,
                        symbol: "sum",
                        emphasis: true
                    )
                }
                Divider()
                ReportValueRow(
                    label: "Incassato da fatture \(selectedYear)",
                    value: cashReport.collectedFromCurrentYearInvoices,
                    symbol: "checkmark.circle",
                    tint: .teal
                )
                ReportValueRow(
                    label: "Incassato da fatture anni precedenti",
                    value: cashReport.collectedFromPreviousYearInvoices,
                    symbol: "clock.arrow.circlepath",
                    tint: .blue
                )
                ReportValueRow(
                    label: "Totale incassato fiscale \(selectedYear)",
                    value: cashReport.totalCollectedFiscal,
                    symbol: "eurosign.circle",
                    tint: cashReport.totalCollectedFiscal >= 0 ? .green : .red,
                    emphasis: true
                )
                Divider()
                ReportValueRow(
                    label: "Entrate Conto / da documentare \(selectedYear)",
                    value: pendingYear.collected,
                    symbol: "list.clipboard",
                    tint: .orange
                )
                ReportValueRow(
                    label: "Uscite Conto / da documentare \(selectedYear)",
                    value: pendingYear.spent,
                    symbol: "arrow.down.circle",
                    tint: .orange
                )
                ReportValueRow(
                    label: "Saldo Conto / da documentare \(selectedYear)",
                    value: pendingYear.available,
                    symbol: "wallet.pass",
                    tint: pendingYear.available >= 0 ? .green : .red
                )
                ReportValueRow(
                    label: "Giacenza totale Conto / da documentare",
                    value: pendingTotal.available,
                    symbol: "banknote",
                    tint: pendingTotal.available >= 0 ? .green : .red,
                    emphasis: true
                )
                Divider()
                ReportValueRow(label: "Crediti aperti fatture \(selectedYear)", value: cashReport.openCreditsCurrentYear, symbol: "doc.text")
                ReportValueRow(label: "Crediti aperti anni precedenti", value: cashReport.openCreditsPreviousYears, symbol: "clock")
                ReportValueRow(
                    label: "Crediti aperti totali",
                    value: cashReport.openCreditsTotal,
                    symbol: "banknote",
                    tint: cashReport.openCreditsTotal > 0 ? .orange : .secondary,
                    emphasis: true
                )
            }

            VStack(alignment: .leading, spacing: 10) {
                CashBasisDisclosure(
                    title: "Fatture emesse \(selectedYear)",
                    rowsAreEmpty: cashReport.issuedInvoiceRows.isEmpty
                ) {
                    ForEach(cashReport.issuedInvoiceRows) { row in
                        CashBasisInvoiceReportRow(row: row)
                    }
                }

                CashBasisDisclosure(
                    title: "Incassate nell’anno da fatture \(selectedYear)",
                    rowsAreEmpty: cashReport.currentYearPaymentRows.isEmpty
                ) {
                    ForEach(cashReport.currentYearPaymentRows) { row in
                        CashBasisPaymentReportRow(row: row)
                    }
                }

                ForEach(cashReport.previousYearGroups) { group in
                    CashBasisDisclosure(
                        title: "Incassate da fatture \(group.title)",
                        rowsAreEmpty: group.rows.isEmpty
                    ) {
                        ForEach(group.rows) { row in
                            CashBasisPaymentReportRow(row: row)
                        }
                    }
                }

                CashBasisDisclosure(
                    title: "Crediti aperti \(selectedYear)",
                    rowsAreEmpty: cashReport.openCurrentYearRows.isEmpty
                ) {
                    ForEach(cashReport.openCurrentYearRows) { row in
                        CashBasisInvoiceReportRow(row: row)
                    }
                }

                CashBasisDisclosure(
                    title: "Crediti aperti anni precedenti",
                    rowsAreEmpty: cashReport.openPreviousYearRows.isEmpty
                ) {
                    ForEach(cashReport.openPreviousYearRows) { row in
                        CashBasisInvoiceReportRow(row: row)
                    }
                }

                CashBasisDisclosure(
                    title: "Note di credito / rettifiche",
                    rowsAreEmpty: cashReport.creditNoteRows.isEmpty
                ) {
                    ForEach(cashReport.creditNoteRows) { row in
                        CashBasisCreditNoteReportRow(row: row)
                    }
                }
            }
            .font(.subheadline)
        }
    }

    private var operationsSection: some View {
        ReportPanel(
            title: "Operatività",
            subtitle: "Volume e produttività del mese",
            symbol: "leaf"
        ) {
            VStack(spacing: 13) {
                OperationRow(label: "Interventi", value: "\(report.jobs)", symbol: "leaf")
                OperationRow(label: "Completati", value: "\(report.completedJobs)", symbol: "checkmark.circle")
                OperationRow(label: "Pianificati", value: "\(report.plannedJobs)", symbol: "calendar")
                OperationRow(label: "Ore registrate", value: AppFormat.hours(report.laborHours), symbol: "clock")
                OperationRow(label: "Valore medio intervento", value: AppFormat.currency(report.averageJobValue), symbol: "divide.circle")
                OperationRow(label: "Costi reali", value: AppFormat.currency(report.totalCost), symbol: "arrow.down.circle")
                OperationRow(label: "Margine reale", value: "\(AppFormat.number(report.marginPercentage))%", symbol: "percent")
            }
        }
    }

    private var costSection: some View {
        ReportPanel(
            title: "Struttura dei costi reali",
            subtitle: "Dove sono state impiegate le risorse nel consuntivo",
            symbol: "chart.bar.xaxis"
        ) {
            if costItems.isEmpty {
                if report.totalCost > 0 {
                    HStack {
                        Label("Altri costi", systemImage: "tray.full")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(AppFormat.currency(report.totalCost))
                            .fontWeight(.medium)
                    }
                    .font(.subheadline)
                } else {
                    Text(report.plannedCost > 0 ? "Nessun costo reale nel mese. I costi previsti sono nel pianificato." : "Nessun costo reale registrato nel mese.")
                        .foregroundStyle(.secondary)
                }
            } else {
                Chart(costItems) { item in
                    BarMark(
                        x: .value("Costo", decimalDouble(item.amount)),
                        y: .value("Categoria", item.name)
                    )
                    .foregroundStyle(.blue.gradient)
                    .cornerRadius(4)
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 3)) { value in
                        AxisGridLine()
                            .foregroundStyle(.secondary.opacity(0.15))
                        AxisValueLabel {
                            if let amount = value.as(Double.self) {
                                Text(compactCurrency(amount))
                            }
                        }
                    }
                }
                .frame(minHeight: CGFloat(max(180, costItems.count * 38)))
                .accessibilityLabel("Ripartizione dei costi del mese")

                VStack(spacing: 9) {
                    ForEach(costItems.prefix(4)) { item in
                        HStack {
                            Label(item.name, systemImage: item.symbol)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(AppFormat.currency(item.amount))
                                .fontWeight(.medium)
                        }
                        .font(.subheadline)
                    }
                }
            }
        }
    }

    private var clientsSection: some View {
        ReportPanel(
            title: "Clienti principali",
            subtitle: "Valore fatturato e utile per cliente",
            symbol: "person.2"
        ) {
            if report.topClients.isEmpty {
                Text("Nessun lavoro cliente registrato nel mese.")
                    .foregroundStyle(.secondary)
            } else {
                let maximum = report.topClients.map(\.workValue).max() ?? 1
                VStack(spacing: 15) {
                    ForEach(report.topClients) { client in
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                Text(client.clientName)
                                    .fontWeight(.medium)
                                Spacer()
                                Text(AppFormat.currency(client.workValue))
                                    .fontWeight(.semibold)
                            }
                            ProgressView(value: decimalDouble(client.workValue / maximum))
                                .tint(.green)
                            HStack {
                                Text("Utile \(AppFormat.currency(client.profit))")
                                Spacer()
                                Text("Margine \(AppFormat.number(client.marginPercentage))%")
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private var collaboratorsSection: some View {
        ReportPanel(
            title: "Contabilità collaboratori",
            subtitle: "Giorni, ore, maturato e pagamenti del mese",
            symbol: "person.2.fill"
        ) {
            if report.workerAccounting.isEmpty {
                Text("Nessuna contabilità collaboratori nel mese.")
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 13) {
                    ReportValueRow(
                        label: "Saldo collaboratori aperto",
                        value: visibleCollaboratorOpenBalance,
                        symbol: "banknote",
                        tint: visibleCollaboratorOpenBalance > 0 ? .red : .green,
                        emphasis: true
                    )
                    Divider()
                    ForEach(report.workerAccounting) { item in
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                Label(item.workerName, systemImage: item.isOwner ? "person.crop.circle" : item.paymentType.symbol)
                                    .fontWeight(.medium)
                                Spacer()
                                Text(AppFormat.currency(item.balance))
                                    .fontWeight(.semibold)
                                    .foregroundStyle(item.balance > 0 ? .red : .secondary)
                            }
                            HStack(spacing: 10) {
                                Text("\(item.workedDays) giorni")
                                Text(AppFormat.hours(item.totalHours))
                                Text("Maturato \(AppFormat.currency(item.accrued))")
                                Text("Pagato \(AppFormat.currency(item.paid))")
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            if item.credit > 0 {
                                Label("Anticipo/Credito collaboratore: \(AppFormat.currency(item.credit))", systemImage: "exclamationmark.triangle")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.orange)
                            }
                        }
                    }
                }
            }
        }
    }

    private var annualTaxableAmount: Decimal {
        return invoices
            .filter {
                $0.year == selectedYear
                    && $0.status != .cancelled
                    && $0.status != .draft
                    && ($0.documentType == .invoice || $0.isCreditNote)
            }
            .reduce(0) { $0 + InvoiceService.subtotal($1) }
    }

    private var taxSection: some View {
        ReportPanel(
            title: "Proiezione imposte",
            subtitle: "Calcolo annuale sulle fatture dell’anno selezionato",
            symbol: "percent"
        ) {
            ReportValueRow(label: "Imponibile annuale", value: annualTaxableAmount, symbol: "sum", emphasis: true)
            ReportValueRow(label: "Stima 12,75%", value: annualTaxableAmount * Decimal(string: "0.1275")!, symbol: "percent")
            ReportValueRow(label: "Stima 14%", value: annualTaxableAmount * Decimal(string: "0.14")!, symbol: "percent")
            ReportValueRow(label: "Stima 30%", value: annualTaxableAmount * Decimal(string: "0.30")!, symbol: "percent")
            Text("Sono proiezioni gestionali e non sostituiscono il calcolo del commercialista.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var monthTitle: String {
        selectedMonth
            .formatted(.dateTime.month(.wide).year().locale(AppFormat.italianLocale))
            .capitalized
    }

    private var headlineTitle: String {
        if report.jobs == 0 {
            return "Nessuna attività registrata"
        }
        if report.completedJobs == 0, report.plannedJobs > 0 {
            return "Nessun lavoro completato"
        }
        if report.profit < 0 {
            return "Il mese è in perdita"
        }
        if report.marginPercentage >= 35 {
            return "Un mese con un margine solido"
        }
        return "Il lavoro genera utile, ma il margine può crescere"
    }

    private var headlineDescription: String {
        guard report.jobs > 0 else {
            return "Aggiungi interventi, ore e spese per ottenere un quadro economico utile."
        }
        if report.completedJobs == 0, report.plannedJobs > 0 {
            return "Hai \(report.plannedJobs) interventi pianificati e \(AppFormat.currency(report.plannedProfit)) di utile previsto."
        }
        return "Hai \(AppFormat.currency(report.workValue)) di lavori fatturati, \(AppFormat.currency(report.collected)) incassati e \(AppFormat.currency(report.profit)) di utile operativo reale."
    }

    private var headlineSymbol: String {
        if report.completedJobs == 0, report.plannedJobs > 0 {
            return "calendar.badge.clock"
        }
        return report.profit >= 0 ? "chart.line.uptrend.xyaxis" : "chart.line.downtrend.xyaxis"
    }

    private var headlineTint: Color {
        if report.completedJobs == 0, report.plannedJobs > 0 {
            return .orange
        }
        return report.profit >= 0 ? .green : .red
    }

    private func changeMonth(by amount: Int) {
        guard let date = calendar.date(byAdding: .month, value: amount, to: selectedMonth) else { return }
        withAnimation(.snappy) {
            selectedMonth = date
            selectedTrendDate = nil
        }
    }

    private func percentageChange(current: Decimal, previous: Decimal) -> Decimal? {
        guard previous != 0 else { return nil }
        return (current - previous) / abs(previous) * 100
    }

    private func decimalDouble(_ value: Decimal) -> Double {
        NSDecimalNumber(decimal: value).doubleValue
    }

    private func decimal(_ value: Double) -> Decimal {
        Decimal(value)
    }

    private func compactCurrency(_ value: Double) -> String {
        AppFormat.currency(decimal(value))
    }
}

private struct ReportTrendPoint: Identifiable {
    let date: Date
    let workValue: Double
    let profit: Double

    var id: Date { date }
}

private struct CostReportItem: Identifiable {
    let name: String
    let amount: Decimal
    let symbol: String

    var id: String { name }
}

private struct CashBasisDisclosure<Content: View>: View {
    let title: String
    let rowsAreEmpty: Bool
    @ViewBuilder let content: Content

    var body: some View {
        DisclosureGroup {
            if rowsAreEmpty {
                Text("Nessun movimento.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
            } else {
                VStack(spacing: 10) {
                    content
                }
                .padding(.top, 6)
            }
        } label: {
            Text(title)
                .fontWeight(.semibold)
        }
    }
}

private struct CashBasisPaymentReportRow: View {
    let row: CashBasisPaymentRow

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(row.invoiceNumber) · \(row.clientName)")
                        .fontWeight(.medium)
                    Text("Emessa \(AppFormat.date(row.invoiceDate)) · Incasso \(AppFormat.date(row.paymentDate))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                Text(AppFormat.currency(row.amount))
                    .fontWeight(.semibold)
                    .monospacedDigit()
            }
            HStack(spacing: 10) {
                Text("Residuo \(AppFormat.currency(row.remainingAmount))")
                StatusBadge(status: row.status)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

private struct CashBasisInvoiceReportRow: View {
    let row: CashBasisInvoiceRow

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(row.invoiceNumber) · \(row.clientName)")
                        .fontWeight(.medium)
                    Text("Emessa \(AppFormat.date(row.invoiceDate))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                Text(AppFormat.currency(row.totalAmount))
                    .fontWeight(.semibold)
                    .monospacedDigit()
            }
            HStack(spacing: 10) {
                Text("Residuo \(AppFormat.currency(row.remainingAmount))")
                StatusBadge(status: row.status)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

private struct CashBasisCreditNoteReportRow: View {
    let row: CashBasisCreditNoteRow

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(row.documentNumber) · \(row.clientName)")
                        .fontWeight(.medium)
                    Text(detailText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                Text(AppFormat.currency(row.amount))
                    .fontWeight(.semibold)
                    .foregroundStyle(.red)
                    .monospacedDigit()
            }
            HStack(spacing: 10) {
                if row.isRefundAdjustment {
                    Label("Rimborso/rettifica", systemImage: "arrow.left.arrow.right.circle")
                } else {
                    Label("Riduce credito aperto", systemImage: "minus.circle")
                }
                StatusBadge(status: row.status)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private var detailText: String {
        let linked = row.linkedInvoiceNumber.map { " · Rif. \($0)" } ?? ""
        return "Emessa \(AppFormat.date(row.issueDate))\(linked)"
    }
}

private struct ReportMetricCard: View {
    let title: String
    let value: String
    let symbol: String
    let tint: Color
    let change: Decimal?

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Image(systemName: symbol)
                    .foregroundStyle(tint)
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            Text(value)
                .font(.title2.bold())
                .monospacedDigit()
                .minimumScaleFactor(0.75)

            if let change {
                Label(
                    "\(change >= 0 ? "+" : "")\(AppFormat.number(change))% rispetto al mese precedente",
                    systemImage: change >= 0 ? "arrow.up.right" : "arrow.down.right"
                )
                .font(.caption)
                .foregroundStyle(change >= 0 ? .green : .red)
            } else {
                Text("Confronto non disponibile")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 17))
        .accessibilityElement(children: .combine)
    }
}

private struct PriorityCard: View {
    let title: String
    let value: String
    let message: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(tint)
                .frame(width: 42, height: 42)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .fontWeight(.semibold)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text(value)
                    .fontWeight(.semibold)
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding()
        .background(tint.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(tint.opacity(0.18))
        }
    }
}

private struct ReportPanel<Content: View>: View {
    let title: String
    let subtitle: String
    let symbol: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                Image(systemName: symbol)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 32, height: 32)
                    .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 19))
    }
}

private struct ReportValueRow: View {
    let label: String
    let value: Decimal
    let symbol: String
    var tint: Color = .secondary
    var emphasis = false

    var body: some View {
        HStack {
            Label(label, systemImage: symbol)
                .foregroundStyle(tint)
            Spacer()
            Text(AppFormat.currency(value))
                .fontWeight(emphasis ? .bold : .medium)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

private struct OperationRow: View {
    let label: String
    let value: String
    let symbol: String

    var body: some View {
        HStack {
            Label(label, systemImage: symbol)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .fontWeight(.medium)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ReportGuideView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Una fotografia del mese", systemImage: "calendar")
                            .font(.headline)
                            .foregroundStyle(Color.accentColor)

                        Text("Il Report unisce lavoro, costi, fatture e pagamenti. Ogni dato viene inserito una sola volta nelle normali sezioni di GardenOps e qui viene riepilogato automaticamente.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                ReportGuideSection(
                    title: "Navigazione mese",
                    symbol: "chevron.left.forwardslash.chevron.right",
                    rows: [
                        ReportGuideRow(
                            title: "Frecce mese",
                            explanation: "Passano al mese precedente o successivo e aggiornano tutti i numeri del report."
                        ),
                        ReportGuideRow(
                            title: "Mese corrente",
                            explanation: "Riporta il report al mese di oggi e azzera la selezione del grafico."
                        ),
                        ReportGuideRow(
                            title: "Periodo selezionato",
                            explanation: "Quasi tutte le metriche leggono dati del mese selezionato; la proiezione imposte guarda invece l'intero anno del mese selezionato."
                        )
                    ]
                )

                ReportGuideSection(
                    title: "Quale data viene usata?",
                    symbol: "calendar.badge.clock",
                    rows: [
                        ReportGuideRow(
                            title: "Interventi",
                            explanation: "Entrano nel mese indicato dalla data dell’intervento. Gli interventi annullati non vengono contati."
                        ),
                        ReportGuideRow(
                            title: "Spese",
                            explanation: "Entrano nel mese indicato dalla data della spesa."
                        ),
                        ReportGuideRow(
                            title: "Fatture",
                            explanation: "Entrano nel fatturato del mese indicato dalla data di emissione."
                        ),
                        ReportGuideRow(
                            title: "Incassi",
                            explanation: "Entrano negli incassi del mese indicato dalla data dell’incasso. Gli interventi da documentare vengono trattati come incassati alla data dell’intervento."
                        )
                    ]
                )

                ReportGuideSection(
                    title: "Numeri principali",
                    symbol: "square.grid.2x2",
                    rows: [
                        ReportGuideRow(
                            title: "Lavori fatturati",
                            explanation: "È il valore degli interventi del mese già collegati a un documento o chiusi. Gli interventi completati o da documentare restano fuori da questo totale."
                        ),
                        ReportGuideRow(
                            title: "Fatturato",
                            explanation: "È il totale delle fatture emesse nel mese meno le note di credito. Può differire dal valore operativo dei lavori."
                        ),
                        ReportGuideRow(
                            title: "Incassato",
                            explanation: "È la somma degli incassi su fatture più gli importi degli interventi già incassati ma ancora da documentare."
                        ),
                        ReportGuideRow(
                            title: "Utile operativo reale",
                            explanation: "Somma valore lavoro titolare, ricarichi di collaboratori, materiali e mezzi, poi sottrae i costi aziendali del mese."
                        ),
                        ReportGuideRow(
                            title: "Margine reale",
                            explanation: "Formula: utile operativo reale ÷ valore reale dei lavori completati × 100."
                        ),
                        ReportGuideRow(
                            title: "Previsionale",
                            explanation: "Mostra valore, costi, utile e margine degli interventi non ancora completati. Non viene sommato all’utile operativo reale."
                        )
                    ]
                )

                ReportGuideSection(
                    title: "Confronto con il mese precedente",
                    symbol: "arrow.left.arrow.right",
                    rows: [
                        ReportGuideRow(
                            title: "Percentuale verde o rossa",
                            explanation: "Mostra quanto il valore è aumentato o diminuito rispetto al mese precedente."
                        ),
                        ReportGuideRow(
                            title: "Confronto non disponibile",
                            explanation: "Compare quando il valore del mese precedente era zero, perché non è possibile calcolare una percentuale corretta."
                        )
                    ]
                )

                ReportGuideSection(
                    title: "Sezione “Da fare”",
                    symbol: "checklist",
                    rows: [
                        ReportGuideRow(
                            title: "Interventi da documentare",
                            explanation: "Sono gli interventi con importo residuo da documentare. Puoi trasformarli in fattura ufficiale oppure in Conto / da documentare."
                        ),
                        ReportGuideRow(
                            title: "Fatture scadute",
                            explanation: "Sono fatture con una scadenza superata e un saldo ancora aperto. Toccando la scheda si apre l’elenco da riscuotere."
                        )
                    ]
                )

                ReportGuideSection(
                    title: "Andamento economico",
                    symbol: "chart.xyaxis.line",
                    rows: [
                        ReportGuideRow(
                            title: "Barre verdi",
                            explanation: "Mostrano il valore dei lavori fatturati in ciascuno degli ultimi sei mesi."
                        ),
                        ReportGuideRow(
                            title: "Linea blu",
                            explanation: "Mostra l’utile reale di ciascun mese, senza includere gli interventi ancora pianificati."
                        ),
                        ReportGuideRow(
                            title: "Interazione",
                            explanation: "Tocca o trascina sul grafico per vedere i valori precisi di un mese."
                        )
                    ]
                )

                ReportGuideSection(
                    title: "Incassi e crediti",
                    symbol: "banknote",
                    rows: [
                        ReportGuideRow(
                            title: "Crediti aperti",
                            explanation: "È il saldo ancora da riscuotere di tutte le fatture emesse fino al periodo selezionato."
                        ),
                        ReportGuideRow(
                            title: "Di cui scaduti",
                            explanation: "È la parte dei crediti aperti la cui data di scadenza è già passata."
                        ),
                        ReportGuideRow(
                            title: "Copertura incassi",
                            explanation: "Confronta solo gli incassi collegati a fatture con il fatturato emesso nello stesso mese. Gli importi da documentare sono mostrati a parte."
                        ),
                        ReportGuideRow(
                            title: "Entrate Conto / da documentare",
                            explanation: "Somma incassi non fiscali, acconti e pagamenti collegati a Conti / da documentare, senza duplicare incassi già riutilizzati in fattura."
                        ),
                        ReportGuideRow(
                            title: "Uscite Conto / da documentare",
                            explanation: "Somma spese, fatture fornitore pagate e pagamenti collaboratori marcati con fonte Incassi da documentare."
                        ),
                        ReportGuideRow(
                            title: "Saldo Conto / da documentare",
                            explanation: "Formula: entrate del Conto / da documentare meno uscite pagate con quella fonte. Verde se resta giacenza, rosso se hai speso più di quanto segnato."
                        ),
                        ReportGuideRow(
                            title: "Incassato su fatture",
                            explanation: "Mostra solo i pagamenti registrati sulle fatture, separandoli dagli incassi non ancora documentati."
                        )
                    ]
                )

                ReportGuideSection(
                    title: "Operatività",
                    symbol: "leaf",
                    rows: [
                        ReportGuideRow(
                            title: "Interventi",
                            explanation: "Numero di interventi non annullati con data nel mese selezionato."
                        ),
                        ReportGuideRow(
                            title: "Completati",
                            explanation: "Comprende gli interventi completati, da documentare, già fatturati o chiusi."
                        ),
                        ReportGuideRow(
                            title: "Ore registrate",
                            explanation: "Somma delle ore dei collaboratori inserite negli interventi del mese."
                        ),
                        ReportGuideRow(
                            title: "Valore medio intervento",
                            explanation: "Formula: valore degli interventi del mese ÷ numero degli interventi non annullati del mese."
                        ),
                        ReportGuideRow(
                            title: "Costi reali",
                            explanation: "Somma i costi collegati agli interventi completati o documentati del mese. I costi degli interventi pianificati restano nella sezione previsionale."
                        )
                    ]
                )

                ReportGuideSection(
                    title: "Costi e clienti",
                    symbol: "chart.bar.xaxis",
                    rows: [
                        ReportGuideRow(
                            title: "Struttura dei costi",
                            explanation: "Divide i costi tra manodopera e categorie di spesa, per mostrare dove vengono impiegate più risorse."
                        ),
                        ReportGuideRow(
                            title: "Clienti principali",
                            explanation: "Ordina fino a cinque clienti per valore dei lavori fatturati nel mese e mostra utile e margine di ciascuno."
                        )
                    ]
                )

                ReportGuideSection(
                    title: "Proiezione imposte",
                    symbol: "percent",
                    rows: [
                        ReportGuideRow(
                            title: "Imponibile annuale",
                            explanation: "Somma l'imponibile delle fatture non annullate nell'anno del mese selezionato."
                        ),
                        ReportGuideRow(
                            title: "Stime 12,75%, 14% e 30%",
                            explanation: "Applicano percentuali rapide all'imponibile annuale per avere una previsione gestionale."
                        ),
                        ReportGuideRow(
                            title: "Uso corretto",
                            explanation: "Sono stime interne: non sostituiscono il calcolo fiscale ufficiale del commercialista."
                        )
                    ]
                )

                Section("Per ottenere numeri affidabili") {
                    Label("Registra sempre le ore lavorate.", systemImage: "clock")
                    Label("Inserisci tutte le spese con la data corretta.", systemImage: "creditcard")
                    Label("Genera i documenti dagli interventi pronti.", systemImage: "doc.badge.plus")
                    Label("Registra ogni incasso cliente nel giorno in cui viene ricevuto.", systemImage: "checkmark.circle")
                }

                Section {
                    Text("Il Report è uno strumento gestionale interno. Per dichiarazioni fiscali e contabilità ufficiale usa sempre i documenti e il supporto del tuo commercialista.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Guida al Report")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fine") {
                        dismiss()
                    }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 560, minHeight: 640)
    }
}

private struct ReportGuideSection: View {
    let title: String
    let symbol: String
    let rows: [ReportGuideRow]

    var body: some View {
        Section {
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 5) {
                    Text(row.title)
                        .font(.headline)
                    Text(row.explanation)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            }
        } header: {
            Label(title, systemImage: symbol)
        }
    }
}

private struct ReportGuideRow: Identifiable {
    let title: String
    let explanation: String

    var id: String { title }
}

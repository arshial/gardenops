import SwiftData
import SwiftUI

private enum InvoiceListFilter: String, CaseIterable, Identifiable {
    case all
    case issuedInYear
    case collectedInYear
    case previousYearsCollectedInYear
    case unpaid
    case partiallyPaid
    case creditNotes

    var id: String { rawValue }

    func title(for year: Int) -> String {
        switch self {
        case .all: "Tutti"
        case .issuedInYear: "Emesse nel \(year)"
        case .collectedInYear: "Incassate nel \(year)"
        case .previousYearsCollectedInYear: "Anni precedenti incassate nel \(year)"
        case .unpaid: "Non pagate"
        case .partiallyPaid: "Parzialmente pagate"
        case .creditNotes: "Note di credito"
        }
    }
}

struct InvoicesView: View {
    @Query(sort: \Invoice.dateIssued, order: .reverse) private var invoices: [Invoice]
    @Query(sort: \Job.date, order: .reverse) private var jobs: [Job]
    @Query(sort: \ClientIncasso.date, order: .reverse) private var clientIncassi: [ClientIncasso]
    let receivablesOnly: Bool
    @State private var searchText = ""
    @State private var showingGenerate = false
    @State private var showingCreateDocument = false
    @State private var showingInvoicesGuide = false
    @State private var invoiceFilter: InvoiceListFilter = .all
    @AppStorage("invoiceNumberSortDirection") private var invoiceOrder: RecordOrdering.InvoiceDirection = .descending

    private var activeInvoices: [Invoice] {
        invoices.filter { $0.documentType == .invoice || $0.documentType == .creditNote }
    }

    private var historicalAccounts: [Invoice] {
        invoices.filter { $0.documentType == .account }
    }

    private var filteredInvoices: [Invoice] {
        let matchingInvoices = activeInvoices.filter { invoice in
            let matchesSearch = searchText.isEmpty
                || invoice.displayNumber.localizedCaseInsensitiveContains(searchText)
                || (invoice.client?.name.localizedCaseInsensitiveContains(searchText) ?? false)
            let matchesReceivable = !receivablesOnly
                || (!invoice.isCreditNote
                    && InvoiceService.remainingAmount(invoice, allInvoices: invoices) > 0
                    && invoice.status != .cancelled
                    && invoice.status != .draft)
            let matchesListFilter = receivablesOnly || matchesInvoiceFilter(invoice)
            return matchesSearch && matchesReceivable && matchesListFilter
        }
        guard !receivablesOnly else { return matchingInvoices }
        return matchingInvoices.map { invoice in
            (RecordOrdering.InvoiceKey(
                year: invoice.year,
                storedSequence: invoice.invoiceNumber,
                displayNumber: invoice.displayNumber,
                issuedOn: invoice.dateIssued,
                id: invoice.id
            ), invoice)
        }
        .sorted { $0.0.precedes($1.0, direction: invoiceOrder) }
        .map { $0.1 }
    }

    private var filteredReceivableJobs: [Job] {
        []
    }

    private var receivablesTotal: Decimal {
        openDocumentCredits
    }

    private var openDocumentCredits: Decimal {
        filteredInvoices.reduce(0) { $0 + InvoiceService.remainingAmount($1, allInvoices: invoices) }
    }

    private var undocumentedJobReceivables: Decimal {
        filteredReceivableJobs.reduce(0) { $0 + InvoiceService.jobReceivableAmount($1, incassi: clientIncassi) }
    }

    private var annualReferenceYear: Int {
        Calendar.current.component(.year, from: .now)
    }

    private var annualInvoicedTotal: Decimal {
        cashBasisReport.issuedInvoicesNetTotal
    }

    private var annualCollectedTotal: Decimal {
        cashBasisReport.totalCollectedFiscal
    }

    private var cashBasisReport: CashBasisYearReport {
        ReportService.cashBasisYear(annualReferenceYear, invoices: invoices)
    }

    private func matchesInvoiceFilter(_ invoice: Invoice) -> Bool {
        let calendar = Calendar.current
        let invoiceYear = calendar.component(.year, from: invoice.dateIssued)
        let hasPaymentInReferenceYear = invoice.payments.contains {
            calendar.component(.year, from: $0.date) == annualReferenceYear
        }
        let remaining = InvoiceService.remainingAmount(invoice, allInvoices: invoices)
        let paid = InvoiceService.paidAmount(invoice)

        switch invoiceFilter {
        case .all:
            return true
        case .issuedInYear:
            return !invoice.isCreditNote
                && invoice.status != .cancelled
                && invoiceYear == annualReferenceYear
        case .collectedInYear:
            return !invoice.isCreditNote
                && invoice.status != .cancelled
                && hasPaymentInReferenceYear
        case .previousYearsCollectedInYear:
            return !invoice.isCreditNote
                && invoice.status != .cancelled
                && invoiceYear < annualReferenceYear
                && hasPaymentInReferenceYear
        case .unpaid:
            return !invoice.isCreditNote
                && invoice.status != .cancelled
                && paid <= 0
                && remaining > 0
        case .partiallyPaid:
            return !invoice.isCreditNote
                && invoice.status != .cancelled
                && paid > 0
                && remaining > 0
        case .creditNotes:
            return invoice.isCreditNote && invoice.status != .cancelled
        }
    }

    var body: some View {
        Group {
            if filteredInvoices.isEmpty && filteredReceivableJobs.isEmpty && (receivablesOnly || activeInvoices.isEmpty) && historicalAccounts.isEmpty {
                EmptyState(
                    title: receivablesOnly ? "Nulla da riscuotere" : "Nessun documento",
                    message: receivablesOnly
                        ? "Le fatture e gli interventi non documentati con residuo aperto compaiono qui automaticamente."
                        : "Crea una fattura ufficiale o un Conto / da documentare dagli interventi.",
                    symbol: receivablesOnly ? "checkmark.seal" : "doc.text",
                    actionTitle: receivablesOnly ? nil : "Nuovo documento",
                    action: receivablesOnly ? nil : { showingCreateDocument = true }
                )
            } else {
                List {
                    if !receivablesOnly {
                        Section("Filtro") {
                            Picker("Mostra", selection: $invoiceFilter) {
                                ForEach(InvoiceListFilter.allCases) { filter in
                                    Text(filter.title(for: annualReferenceYear)).tag(filter)
                                }
                            }
                            .pickerStyle(.menu)
                            Picker("Ordina per", selection: $invoiceOrder) {
                                ForEach(RecordOrdering.InvoiceDirection.allCases) { direction in
                                    Text(direction.label).tag(direction)
                                }
                            }
                            .pickerStyle(.menu)
                        }

                        Section("Totali \(annualReferenceYear)") {
                            LabeledValue(label: "Fatturato fiscale emesso", value: AppFormat.currency(annualInvoicedTotal), symbol: "doc.text")
                            LabeledValue(label: "Incassato fiscale per cassa", value: AppFormat.currency(annualCollectedTotal), symbol: "checkmark.circle")
                        }
                    }
                    if receivablesOnly {
                        Section {
                            LabeledValue(
                                label: "Crediti fatturati aperti",
                                value: AppFormat.currency(openDocumentCredits),
                                symbol: "doc.text"
                            )
                            LabeledValue(
                                label: "Totale da riscuotere",
                                value: AppFormat.currency(receivablesTotal),
                                symbol: "banknote"
                            )
                            .fontWeight(.semibold)
                        }
                    }
                    if !filteredInvoices.isEmpty {
                        Section(receivablesOnly ? "Crediti fatturati aperti" : "") {
                            ForEach(filteredInvoices) { invoice in
                                NavigationLink {
                                    if DocumentCorrectionService.canEditFiscalDraft(invoice) {
                                        if invoice.draftKindRaw == "generated" {
                                            GenerateInvoiceView(existingDraftID: invoice.id)
                                        } else {
                                            CreateManualDocumentView(existingDraftID: invoice.id)
                                        }
                                    } else {
                                        InvoiceDetailDestination(invoiceID: invoice.id)
                                    }
                                } label: {
                                    InvoiceRow(invoice: invoice, allInvoices: invoices, showAging: receivablesOnly)
                                }
                            }
                        }
                    } else if !receivablesOnly {
                        Section {
                            Text("Nessun documento per il filtro selezionato.")
                                .foregroundStyle(.secondary)
                        }
                    }
                    if !receivablesOnly && !historicalAccounts.isEmpty {
                        Section {
                            NavigationLink {
                                HistoricalAccountsArchiveView()
                            } label: {
                                LabeledValue(
                                    label: "Conti non fiscali",
                                    value: "\(historicalAccounts.count)",
                                    symbol: "archivebox"
                                )
                            }
                        } header: {
                            Text("Conti / da documentare")
                        } footer: {
                            Text("Questi documenti non entrano nel fatturato fiscale. Servono per seguire contanti, somme da documentare e saldo residuo del cliente.")
                        }
                    }
                    if receivablesOnly && !filteredReceivableJobs.isEmpty {
                        Section("Interventi non documentati da incassare") {
                            ForEach(filteredReceivableJobs) { job in
                                NavigationLink {
                                    JobDetailDestination(jobID: job.id)
                                } label: {
                                    JobReceivableRow(job: job, clientIncassi: clientIncassi)
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(receivablesOnly ? "Da riscuotere" : "Fatture")
        .searchable(text: $searchText, prompt: "Cliente o numero documento")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showingInvoicesGuide = true
                } label: {
                    Label(
                        receivablesOnly ? "Come funziona Da riscuotere" : "Come funzionano le fatture",
                        systemImage: "info.circle"
                    )
                }

                if !receivablesOnly {
                    Menu {
                        Button {
                            showingCreateDocument = true
                        } label: {
                            Label("Nuova fattura o nota di credito", systemImage: "doc.badge.plus")
                        }
                        Button {
                            showingGenerate = true
                        } label: {
                            Label("Crea fattura o conto dagli interventi", systemImage: "leaf")
                        }
                    } label: {
                        Label("Nuovo", systemImage: "plus")
                    }
                }
            }
        }
        .sheet(isPresented: $showingGenerate) {
            GenerateInvoiceView()
        }
        .sheet(isPresented: $showingCreateDocument) {
            CreateManualDocumentView()
        }
        .sheet(isPresented: $showingInvoicesGuide) {
            if receivablesOnly {
                ReceivablesGuideView()
            } else {
                InvoicesGuideView()
            }
        }
    }
}

private struct InvoiceRow: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let invoice: Invoice
    let allInvoices: [Invoice]
    let showAging: Bool

    private var status: InvoiceStatus { InvoiceService.refreshedStatus(for: invoice, allInvoices: allInvoices) }
    private var remaining: Decimal { InvoiceService.remainingAmount(invoice, allInvoices: allInvoices) }
    private var paid: Decimal { InvoiceService.paidAmount(invoice) }
    private var total: Decimal { InvoiceService.total(invoice) }
    private var netTotal: Decimal { InvoiceService.netTotal(invoice, allInvoices: allInvoices) }
    private var displayedAmount: Decimal { showAging || invoice.documentType == .account ? remaining : total }
    private var latestPaymentDate: Date? {
        invoice.payments.sorted { $0.date > $1.date }.first?.date
    }
    private var daysOverdue: Int {
        guard invoice.dueDate < .now, remaining > 0 else { return 0 }
        return max(0, Calendar.current.dateComponents([.day], from: invoice.dueDate, to: .now).day ?? 0)
    }

    var body: some View {
        Group {
            if horizontalSizeClass == .compact {
                compactLayout
            } else {
                ViewThatFits(in: .horizontal) {
                    regularLayout
                    compactLayout
                }
            }
        }
        .padding(.vertical, 7)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var regularLayout: some View {
        HStack(spacing: 12) {
            statusIcon

            invoiceIdentity

            Spacer(minLength: 16)

            VStack(alignment: .trailing, spacing: 6) {
                amount
                StatusBadge(status: status, title: compactStatusTitle)
                Text("Incassato \(AppFormat.currency(paid))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("Residuo \(AppFormat.currency(remaining))")
                    .font(.caption)
                    .foregroundStyle(remaining > 0 ? .orange : .secondary)
            }
        }
    }

    private var compactLayout: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 10) {
                statusIcon
                invoiceIdentity
                Spacer(minLength: 8)
                amount
            }

            HStack(spacing: 8) {
                StatusBadge(
                    status: status,
                    title: compactStatusTitle,
                    showsSymbol: false
                )

                if showAging && daysOverdue > 0 {
                    Text("\(daysOverdue) giorni di ritardo")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.red)
                        .lineLimit(1)
                }

                Text("Inc. \(AppFormat.currency(paid)) · Res. \(AppFormat.currency(remaining))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.leading, 38)
        }
    }

    private var statusIcon: some View {
        Image(systemName: status.symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(statusTint)
            .frame(width: 28, height: 28)
            .background(statusTint.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityHidden(true)
    }

    private var invoiceIdentity: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(invoice.client?.name ?? "Cliente mancante")
                .font(.body.weight(.medium))
                .lineLimit(1)

            Text("\(invoice.documentType.shortTitle) \(invoice.displayNumber)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Text("Emessa \(AppFormat.date(invoice.dateIssued)) · \(rowDateText)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

                Text("Totale \(AppFormat.currency(total)) · Incassato \(AppFormat.currency(paid)) · Saldo \(AppFormat.currency(remaining))")
                    .font(.caption)
                    .foregroundStyle(invoice.isCreditNote ? .red : .secondary)
                    .lineLimit(1)

                if !invoice.isCreditNote, netTotal != total {
                    Text("Netto dopo note \(AppFormat.currency(netTotal))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

            if showAging && daysOverdue > 0 && horizontalSizeClass != .compact {
                Text("Scaduta da \(daysOverdue) giorni")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.red)
            }
        }
    }

    private var amount: some View {
        Text(AppFormat.currency(displayedAmount))
            .font(.body.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(displayedAmount < 0 || invoice.isCreditNote ? .red : .primary)
            .lineLimit(1)
            .minimumScaleFactor(0.82)
    }

    private var rowDateText: String {
        if let latestPaymentDate {
            return "Pagamento \(AppFormat.date(latestPaymentDate))"
        }
        return "Scadenza \(AppFormat.date(invoice.dueDate))"
    }

    private var compactStatusTitle: String {
        switch status {
        case .partiallyPaid: "Parziale"
        case .issued: "Da pagare"
        default: status.title
        }
    }

    private var statusTint: Color {
        switch status {
        case .paid, .applied:
            .green
        case .overdue, .cancelled:
            .red
        case .partiallyPaid:
            .orange
        case .issued:
            .blue
        case .refunded:
            .teal
        case .draft:
            .secondary
        }
    }
}

private struct JobReceivableRow: View {
    let job: Job
    let clientIncassi: [ClientIncasso]

    private var total: Decimal {
        PricingService.financials(for: job).sellingPrice
    }

    private var collected: Decimal {
        ClientIncassoService.total(for: job, incassi: clientIncassi)
    }

    private var remaining: Decimal {
        max(0, total - collected)
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "leaf")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)
                .frame(width: 28, height: 28)
                .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(job.client?.name ?? "Cliente mancante")
                    .fontWeight(.medium)
                    .lineLimit(1)
                Text(JobDisplay.title(for: job))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text("Incassato \(AppFormat.currency(collected)) di \(AppFormat.currency(total))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 10)

            Text(AppFormat.currency(remaining))
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
        .padding(.vertical, 7)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct InvoicesGuideView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Documenti e incassi", systemImage: "doc.text")
                            .font(.headline)
                            .foregroundStyle(Color.accentColor)

                        Text("Questa sezione raccoglie fatture, note di credito, pagamenti e crediti ancora da riscuotere. I vecchi Conti restano nell’archivio storico.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                InvoicesGuideSection(
                    title: "Elenco documenti",
                    rows: [
                        InvoicesGuideRow(
                            title: "Documenti",
                            explanation: "Mostra i documenti attivi: fatture e note di credito."
                        ),
                        InvoicesGuideRow(
                            title: "Da riscuotere",
                            explanation: "Mostra solo i documenti con saldo ancora aperto e non annullati."
                        ),
                        InvoicesGuideRow(
                            title: "Ricerca",
                            explanation: "Trova un documento per nome cliente o numero documento."
                        ),
                        InvoicesGuideRow(
                            title: "Importo in elenco",
                            explanation: "In Documenti mostra il totale del documento. In Da riscuotere mostra solo il residuo ancora aperto."
                        )
                    ]
                )

                InvoicesGuideSection(
                    title: "Stati",
                    rows: [
                        InvoicesGuideRow(
                            title: "Emessa",
                            explanation: "Documento creato e non ancora saldato."
                        ),
                        InvoicesGuideRow(
                            title: "Parzialmente pagata",
                            explanation: "È stato registrato almeno un incasso, ma resta un saldo da riscuotere."
                        ),
                        InvoicesGuideRow(
                            title: "Pagata",
                            explanation: "I pagamenti registrati coprono il totale del documento."
                        ),
                        InvoicesGuideRow(
                            title: "Scaduta",
                            explanation: "La data di scadenza è passata e il documento ha ancora un residuo aperto."
                        ),
                        InvoicesGuideRow(
                            title: "Annullata",
                            explanation: "Documento escluso dai crediti aperti e dai promemoria di incasso."
                        )
                    ]
                )

                InvoicesGuideSection(
                    title: "Creazione",
                    rows: [
                        InvoicesGuideRow(
                            title: "Nuovo documento",
                            explanation: "Crea manualmente una fattura o una nota di credito per un cliente, indicando descrizione, importo, data e incasso."
                        ),
                        InvoicesGuideRow(
                            title: "Fattura o Conto dagli interventi",
                            explanation: "Seleziona uno o più interventi con importo residuo e scegli se creare una fattura ufficiale oppure un Conto / da documentare."
                        ),
                        InvoicesGuideRow(
                            title: "Conti / da documentare",
                            explanation: "I Conti restano separati dal fatturato fiscale, mostrano acconti già ricevuti e saldo residuo, e mantengono PDF e pagamenti."
                        ),
                        InvoicesGuideRow(
                            title: "Fattura",
                            explanation: "Usa scadenza e aliquota IVA configurate nelle impostazioni, modificabili anche nel dettaglio."
                        )
                    ]
                )

                InvoicesGuideSection(
                    title: "Dettaglio documento",
                    rows: [
                        InvoicesGuideRow(
                            title: "Voci",
                            explanation: "Ogni riga contribuisce al totale con quantità e prezzo unitario."
                        ),
                        InvoicesGuideRow(
                            title: "Saldo",
                            explanation: "Mostra imponibile, IVA, totale documento, incassato e residuo."
                        ),
                        InvoicesGuideRow(
                            title: "Pagamenti",
                            explanation: "Registra ogni incasso con data, importo, metodo e note. Lo stato si aggiorna in base al saldo."
                        ),
                        InvoicesGuideRow(
                            title: "PDF",
                            explanation: "Crea il PDF del documento e poi lo condivide dal pulsante dedicato."
                        ),
                        InvoicesGuideRow(
                            title: "Nota di credito",
                            explanation: "Disponibile sulle fatture per stornare tutto o parte dell’imponibile originale."
                        )
                    ]
                )

                Section {
                    Text("Per i dati fiscali ufficiali verifica sempre impostazioni, aliquote e testi del documento con il tuo commercialista.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Guida Documenti")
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

private struct ReceivablesGuideView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Guida Da riscuotere", systemImage: "banknote")
                            .font(.headline)
                            .foregroundStyle(Color.accentColor)

                        Text("Questa sezione mostra solo i documenti con un saldo ancora aperto. Serve per vedere chi deve pagare, quanto manca e quali incassi sono in ritardo.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                InvoicesGuideSection(
                    title: "Cosa compare qui",
                    rows: [
                        InvoicesGuideRow(
                            title: "Saldo aperto",
                            explanation: "Un documento entra qui quando il totale e maggiore dei pagamenti registrati."
                        ),
                        InvoicesGuideRow(
                            title: "Documenti esclusi",
                            explanation: "I documenti pagati, annullati o senza residuo non vengono mostrati in Da riscuotere."
                        ),
                        InvoicesGuideRow(
                            title: "Importo ancora da riscuotere",
                            explanation: "Il totale in alto somma solo il residuo aperto dei documenti visibili dopo la ricerca."
                        ),
                        InvoicesGuideRow(
                            title: "Ricerca",
                            explanation: "Cerca per nome cliente o numero documento. Anche il totale in alto si aggiorna sui risultati trovati."
                        )
                    ]
                )

                InvoicesGuideSection(
                    title: "Righe elenco",
                    rows: [
                        InvoicesGuideRow(
                            title: "Cliente",
                            explanation: "Mostra a chi devi ancora riscuotere il saldo."
                        ),
                        InvoicesGuideRow(
                            title: "Documento e numero",
                            explanation: "Indica se si tratta di fattura o nota di credito e mostra il numero da comunicare al cliente."
                        ),
                        InvoicesGuideRow(
                            title: "Scadenza",
                            explanation: "Per le fatture mostra la data entro cui l’incasso è previsto."
                        ),
                        InvoicesGuideRow(
                            title: "Importo riga",
                            explanation: "Qui non vedi il totale documento, ma solo quanto resta da incassare."
                        ),
                        InvoicesGuideRow(
                            title: "Ritardo",
                            explanation: "Se la scadenza e superata e resta un saldo aperto, la riga mostra da quanti giorni il documento e scaduto."
                        )
                    ]
                )

                InvoicesGuideSection(
                    title: "Stati",
                    rows: [
                        InvoicesGuideRow(
                            title: "Emessa",
                            explanation: "Documento creato, non annullato e ancora senza pagamenti completi."
                        ),
                        InvoicesGuideRow(
                            title: "Parzialmente pagata",
                            explanation: "Hai registrato almeno un incasso, ma manca ancora una parte da riscuotere."
                        ),
                        InvoicesGuideRow(
                            title: "Scaduta",
                            explanation: "La data di scadenza e passata e il documento ha ancora residuo aperto."
                        ),
                        InvoicesGuideRow(
                            title: "Pagata",
                            explanation: "Quando i pagamenti coprono tutto il totale, il documento esce automaticamente da questa sezione."
                        )
                    ]
                )

                InvoicesGuideSection(
                    title: "Come registrare un incasso",
                    rows: [
                        InvoicesGuideRow(
                            title: "Apri il documento",
                            explanation: "Tocca una riga per entrare nel dettaglio della fattura o nota di credito."
                        ),
                        InvoicesGuideRow(
                            title: "Saldo",
                            explanation: "Nel dettaglio controlli totale documento, incassato e residuo prima di aggiungere un nuovo incasso."
                        ),
                        InvoicesGuideRow(
                            title: "Pagamenti",
                            explanation: "Aggiungi ogni incasso con importo, data, metodo e note. L'app impedisce di registrare un incasso superiore al residuo."
                        ),
                        InvoicesGuideRow(
                            title: "Chiusura automatica",
                            explanation: "Quando il residuo arriva a zero, lo stato diventa Pagata e anche gli interventi collegati passano a Pagati."
                        )
                    ]
                )

                InvoicesGuideSection(
                    title: "Promemoria e report",
                    rows: [
                        InvoicesGuideRow(
                            title: "Promemoria incasso",
                            explanation: "Se attivati nelle impostazioni, i promemoria segnalano fatture in scadenza e continuano per quelle scadute finche resta un residuo."
                        ),
                        InvoicesGuideRow(
                            title: "Report",
                            explanation: "Gli importi aperti alimentano Crediti aperti, Scadute e Importo scaduto nel report."
                        ),
                        InvoicesGuideRow(
                            title: "Panoramica",
                            explanation: "Il totale Da riscuotere nella panoramica usa lo stesso residuo aperto mostrato qui."
                        )
                    ]
                )
            }
            .navigationTitle("Guida Da riscuotere")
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

private struct InvoicesGuideSection: View {
    let title: String
    let rows: [InvoicesGuideRow]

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

private struct InvoicesGuideRow: Identifiable {
    let id = UUID()
    let title: String
    let explanation: String
}

struct InvoiceDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var settings: [BusinessSettings]
    @Query private var allInvoices: [Invoice]
    @Query private var allJobs: [Job]
    @Query(sort: \ClientIncasso.date, order: .reverse) private var clientIncassi: [ClientIncasso]
    @Bindable var invoice: Invoice
    @State private var showingPayment = false
    @State private var showingCreditNote = false
    @State private var pdfURL: URL?
    @State private var showingDeleteConfirmation = false
    @State private var isDeleting = false
    @State private var cachedTitle = "Documento"
    @State private var deletionError: String?

    private var canEditDraft: Bool { DocumentCorrectionService.canEditFiscalDraft(invoice) }
    private var canCreditInvoice: Bool {
        DocumentCorrectionService.canCreditInvoice(invoice, allInvoices: allInvoices)
    }

    private var total: Decimal { InvoiceService.total(invoice) }
    private var linkedJobs: [Job] {
        let linkedJobIDs = Set(invoice.items.compactMap(\.linkedJobID))
        return allJobs.filter { linkedJobIDs.contains($0.id) }
    }
    private var relatedCreditNotes: [Invoice] {
        InvoiceService.creditNotes(for: invoice, in: allInvoices)
            .sorted { $0.dateIssued > $1.dateIssued }
    }
    private var creditNotesTotal: Decimal {
        InvoiceService.creditNotesTotal(for: invoice, in: allInvoices)
    }
    private var netTotal: Decimal {
        InvoiceService.netTotal(invoice, allInvoices: allInvoices)
    }
    private var paid: Decimal { InvoiceService.paidAmount(invoice) }
    private var remaining: Decimal { InvoiceService.remainingAmount(invoice, allInvoices: allInvoices) }
    private var refundAdjustment: Decimal {
        InvoiceService.refundAdjustmentAmount(for: invoice, allInvoices: allInvoices)
    }
    private var balanceFingerprint: String {
        let items = invoice.items
            .sorted { $0.id.uuidString < $1.id.uuidString }
            .map { "\($0.id.uuidString):\(decimalKey($0.quantity)):\(decimalKey($0.unitPrice))" }
            .joined(separator: "|")
        let payments = invoice.payments
            .sorted { $0.id.uuidString < $1.id.uuidString }
            .map { "\($0.id.uuidString):\(decimalKey($0.amount))" }
            .joined(separator: "|")
        return [
            decimalKey(invoice.taxRateSnapshot),
            "\(invoice.dueDate.timeIntervalSinceReferenceDate)",
            invoice.documentType.rawValue,
            items,
            payments
        ].joined(separator: "#")
    }

    var body: some View {
        Group {
            if isDeleting {
                ProgressView("Eliminazione in corso…")
            } else {
                detailContent
            }
        }
        .navigationTitle(isDeleting ? cachedTitle : invoice.displayNumber)
        .onAppear {
            cachedTitle = invoice.displayNumber
        }
        .onChange(of: isDeleting ? "" : balanceFingerprint) {
            guard !isDeleting else { return }
            refreshInvoiceAndLinkedJobs()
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
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top) {
                        invoiceIdentity
                        Spacer(minLength: 12)
                            StatusBadge(status: InvoiceService.refreshedStatus(for: invoice, allInvoices: allInvoices))
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        invoiceIdentity
                            StatusBadge(status: InvoiceService.refreshedStatus(for: invoice, allInvoices: allInvoices))
                    }
                }
                if invoice.documentType == .account {
                    Label("Documento non fiscale / Conto di cortesia", systemImage: "info.circle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.orange)
                }
                if invoice.isCreditNote {
                    Label("Documento fiscale negativo", systemImage: "minus.circle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.red)
                }
            }

            if !canEditDraft {
                Section("Hai trovato un errore?") {
                    Text("Numero, data, voci e importi del documento restano invariati. Gli incassi si gestiscono separatamente qui sotto.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if canCreditInvoice {
                        Button {
                            showingCreditNote = true
                        } label: {
                            Label("Correggi con una nota di credito", systemImage: "arrow.uturn.backward.circle")
                        }
                        Text("La nota viene collegata alla fattura originale. L’app non la invia allo SdI.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Nessuna nuova nota di credito disponibile da questo documento.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if invoice.isCreditNote {
                Section("Collegamento") {
                    if let sourceInvoice = invoice.sourceInvoice {
                        NavigationLink {
                            InvoiceDetailDestination(invoiceID: sourceInvoice.id)
                        } label: {
                            LabeledValue(
                                label: "Fattura collegata",
                                value: sourceInvoice.displayNumber,
                                symbol: "doc.text"
                            )
                        }
                    } else {
                        Label("Nessuna fattura collegata", systemImage: "link.badge.plus")
                            .foregroundStyle(.orange)
                    }
                    if let sourceInvoice = invoice.sourceInvoice,
                       InvoiceService.refundAdjustmentAmount(for: sourceInvoice, allInvoices: allInvoices) > 0 {
                        LabeledValue(
                            label: "Rimborso / aggiustamento",
                            value: AppFormat.currency(InvoiceService.refundAdjustmentAmount(for: sourceInvoice, allInvoices: allInvoices)),
                            symbol: "arrow.left.arrow.right"
                        )
                    }
                }
            } else if !relatedCreditNotes.isEmpty {
                Section("Note di credito collegate") {
                    ForEach(relatedCreditNotes) { creditNote in
                        NavigationLink {
                            InvoiceDetailDestination(invoiceID: creditNote.id)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("\(creditNote.documentType.title) \(creditNote.displayNumber)")
                                        .fontWeight(.medium)
                                    Text(AppFormat.date(creditNote.dateIssued))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(AppFormat.currency(InvoiceService.total(creditNote)))
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.red)
                                    .monospacedDigit()
                            }
                        }
                    }
                }
            }

            Section("Voci") {
                if canEditDraft {
                    ForEach(invoice.items) { item in
                        @Bindable var item = item
                        VStack(alignment: .leading, spacing: 8) {
                            TextField("Voce", text: Binding(
                                get: { invoiceItemDisplayTitle(item, fallbackClientName: invoice.client?.name) },
                                set: { item.title = $0 }
                            ))
                                .fontWeight(.medium)
                            TextField("Descrizione", text: $item.itemDescription, axis: .vertical)
                                .font(.caption)
                            HStack {
                                BoundDecimalTextField("Quantità", value: $item.quantity)
                                BoundCurrencyTextField("Prezzo", value: $item.unitPrice)
                            }
                            Text("Totale voce \(AppFormat.currency(item.quantity * item.unitPrice))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { offsets in
                        let items = invoice.items
                        let itemsToDelete = offsets.compactMap { items[safe: $0] }
                        for item in itemsToDelete {
                            invoice.items.removeAll { $0.id == item.id }
                            modelContext.delete(item)
                        }
                    }
                    Button {
                        let item = InvoiceItem(title: "Nuova voce", unitPrice: 0)
                        modelContext.insert(item)
                        invoice.items.append(item)
                    } label: {
                        Label("Aggiungi voce", systemImage: "plus.circle")
                    }
                } else {
                    ForEach(invoice.items) { item in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(invoiceItemDisplayTitle(item, fallbackClientName: invoice.client?.name))
                                .fontWeight(.medium)
                            if !item.itemDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text(item.itemDescription).font(.caption)
                            }
                            Text("\(AppFormat.number(item.quantity)) × \(AppFormat.currency(item.unitPrice))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section("Emissione") {
                if invoice.isCreditNote {
                    LabeledValue(label: "Tipo documento", value: invoice.documentType.title, symbol: invoice.documentType.symbol)
                    Picker("Stato nota di credito", selection: Binding(
                        get: { invoice.status },
                        set: { invoice.status = $0 }
                    )) {
                        Text(InvoiceStatus.issued.title).tag(InvoiceStatus.issued)
                        Text(InvoiceStatus.applied.title).tag(InvoiceStatus.applied)
                        Text(InvoiceStatus.refunded.title).tag(InvoiceStatus.refunded)
                    }
                } else {
                    LabeledValue(
                        label: "Tipo documento",
                        value: invoice.documentType.title,
                        symbol: invoice.documentType.symbol
                    )
                }
                if canEditDraft {
                    TextField("Numero documento", text: Binding(
                        get: { invoice.displayNumber },
                        set: { invoice.documentNumber = $0 }
                    ))
                    .currencyCodeInputStyle()
                    if InvoiceService.hasDuplicateDocumentNumber(
                        invoice.displayNumber,
                        year: invoice.year,
                        documentType: invoice.documentType,
                        invoices: allInvoices,
                        ignoring: invoice.id
                    ) {
                        WarningMessage("Numero documento già presente per \(invoice.year) e tipo \(invoice.documentType.title).")
                    }
                    DatePicker(
                        "Data emissione",
                        selection: Binding(
                            get: { invoice.dateIssued },
                            set: { newDate in
                                invoice.dateIssued = newDate
                                invoice.year = Calendar.current.component(.year, from: newDate)
                            }
                        ),
                        displayedComponents: .date
                    )
                    if invoice.documentType == .occasionalReceipt, let paymentDate = invoice.payments.sorted(by: { $0.date > $1.date }).first?.date {
                        LabeledValue(label: "Incasso ricevuto", value: AppFormat.date(paymentDate), symbol: "banknote")
                    } else {
                        DatePicker("Scadenza", selection: $invoice.dueDate, displayedComponents: .date)
                    }
                    if !invoice.documentType.appliesTax {
                        LabeledValue(label: "IVA", value: "Non applicata", symbol: "percent")
                    } else {
                        BoundDecimalTextField("Aliquota IVA %", value: $invoice.taxRateSnapshot)
                    }
                } else {
                    LabeledValue(label: "Numero documento", value: invoice.displayNumber, symbol: "number")
                    LabeledValue(label: "Data emissione", value: AppFormat.date(invoice.dateIssued), symbol: "calendar")
                    LabeledValue(label: "Scadenza", value: AppFormat.date(invoice.dueDate), symbol: "calendar.badge.clock")
                    LabeledValue(label: "IVA", value: invoice.documentType.appliesTax ? "\(AppFormat.number(invoice.taxRateSnapshot))%" : "Non applicata", symbol: "percent")
                }
                if let sentOn = invoice.sentOn {
                    LabeledValue(label: "Inviata", value: AppFormat.date(sentOn), symbol: "paperplane")
                    Button("Segna come non inviata") { invoice.sentOn = nil }
                } else {
                    Button {
                        invoice.sentOn = .now
                    } label: {
                        Label("Segna come inviata", systemImage: "paperplane")
                    }
                }
            }

            Section("Saldo") {
                if invoice.documentType == .account {
                    LabeledValue(label: "Totale lavori / interventi", value: AppFormat.currency(total), symbol: "sum")
                    LabeledValue(label: "Acconti già ricevuti", value: paid > 0 ? "-\(AppFormat.currency(paid))" : AppFormat.currency(0), symbol: "checkmark.circle")
                    LabeledValue(label: "Residuo da pagare", value: AppFormat.currency(remaining), symbol: "banknote")
                        .fontWeight(remaining > 0 ? .semibold : .regular)
                } else {
                    LabeledValue(label: "Imponibile", value: AppFormat.currency(InvoiceService.subtotal(invoice)), symbol: "sum")
                    if !invoice.documentType.appliesTax {
                        LabeledValue(label: "IVA", value: "Non applicata", symbol: "percent")
                    } else {
                        LabeledValue(label: "IVA \(AppFormat.number(invoice.taxRateSnapshot))%", value: AppFormat.currency(InvoiceService.taxAmount(invoice)), symbol: "percent")
                    }
                    LabeledValue(label: invoice.isCreditNote ? "Totale nota di credito" : "Totale interventi", value: AppFormat.currency(total), symbol: "doc.text")
                    if !invoice.isCreditNote {
                        LabeledValue(label: "Note di credito", value: AppFormat.currency(creditNotesTotal), symbol: "arrow.uturn.backward.circle")
                        LabeledValue(label: "Netto documento", value: AppFormat.currency(netTotal), symbol: "equal")
                    }
                    LabeledValue(label: "Pagamenti / acconti già ricevuti", value: AppFormat.currency(paid), symbol: "checkmark.circle")
                    LabeledValue(label: "Residuo da pagare", value: AppFormat.currency(remaining), symbol: "banknote")
                    .fontWeight(remaining > 0 ? .semibold : .regular)
                    if refundAdjustment > 0 {
                        LabeledValue(label: "Rimborso / aggiustamento", value: AppFormat.currency(refundAdjustment), symbol: "arrow.left.arrow.right")
                            .foregroundStyle(.orange)
                    }
                }
            }

            Section(invoice.documentType == .account ? "Acconti già ricevuti" : "Incassi") {
                if invoice.payments.isEmpty {
                    Text(invoice.documentType == .account ? "Nessun acconto registrato" : "Nessun incasso registrato")
                        .foregroundStyle(.secondary)
                }
                ForEach(invoice.payments.sorted { $0.date > $1.date }) { payment in
                    @Bindable var payment = payment
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            DatePicker("Data", selection: $payment.date, displayedComponents: .date)
                            BoundCurrencyTextField("Importo", value: $payment.amount)
                        }
                        Picker("Metodo", selection: Binding(
                            get: { payment.method },
                            set: { payment.method = $0 }
                        )) {
                            ForEach(PaymentMethod.allCases) { method in
                                Text(method.title).tag(method)
                            }
                        }
                        TextField("Note", text: $payment.notes)
                    }
                }
                .onDelete { offsets in
                    let sorted = invoice.payments.sorted { $0.date > $1.date }
                    let paymentsToDelete = offsets.compactMap { sorted[safe: $0] }
                    for payment in paymentsToDelete {
                        invoice.payments.removeAll { $0.id == payment.id }
                        modelContext.delete(payment)
                    }
                    refreshInvoiceAndLinkedJobs()
                }
                if remaining > 0 {
                    Button {
                        showingPayment = true
                    } label: {
                        Label(invoice.documentType == .account ? "Registra altro acconto" : "Registra incasso", systemImage: "plus.circle")
                    }
                }
            }

            Section("Note") {
                if canEditDraft {
                    TextField("Note documento", text: $invoice.notes, axis: .vertical)
                        .lineLimit(2...6)
                } else {
                    Text(invoice.notes.isEmpty ? "Nessuna nota." : invoice.notes)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if remaining > 0 && !invoice.isCreditNote {
                    Button {
                        showingPayment = true
                    } label: {
                        Label(invoice.documentType == .account ? "Acconti" : "Incassi", systemImage: "banknote")
                    }
                }
                if let pdfURL {
                    ShareLink(item: pdfURL) {
                        Label("PDF", systemImage: "square.and.arrow.up")
                    }
                } else {
                    Button {
                        pdfURL = try? InvoicePDFService.makePDF(
                            invoice: invoice,
                            settings: settings.first,
                            jobs: allJobs
                        )
                    } label: {
                        Label("Crea PDF", systemImage: "doc.richtext")
                    }
                }
                if canEditDraft {
                    Button(role: .destructive) {
                        showingDeleteConfirmation = true
                    } label: {
                        Label("Elimina bozza", systemImage: "trash")
                    }
                }
            }
        }
        .sheet(isPresented: $showingPayment) {
            AddPaymentView(invoice: invoice)
        }
        .sheet(isPresented: $showingCreditNote) {
            CreateCreditNoteView(source: invoice, allInvoices: allInvoices)
        }
        .alert("Eliminare documento?", isPresented: $showingDeleteConfirmation) {
            Button("Annulla", role: .cancel) {}
            Button("Elimina documento", role: .destructive) {
                deleteInvoice()
            }
        } message: {
            Text("Il documento “\(cachedTitle)” verrà eliminato. Gli interventi collegati torneranno allo stato precedente al documento.")
        }
    }

    private var invoiceIdentity: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(invoice.client?.name ?? "Cliente obbligatorio")
                .font(.title2.bold())
                .lineLimit(2)
            Text("\(invoice.documentType.title) \(invoice.displayNumber)")
                .foregroundStyle(.secondary)
            Text(identityDateText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var identityDateText: String {
        if invoice.documentType == .occasionalReceipt,
           let paymentDate = invoice.payments.sorted(by: { $0.date > $1.date }).first?.date {
            return "Emessa il \(AppFormat.date(invoice.dateIssued)) · Incasso ricevuto \(AppFormat.date(paymentDate))"
        }
        return "Emessa il \(AppFormat.date(invoice.dateIssued)) · Scadenza \(AppFormat.date(invoice.dueDate))"
    }

    private func decimalKey(_ value: Decimal) -> String {
        NSDecimalNumber(decimal: value).stringValue
    }

    private func refreshInvoiceAndLinkedJobs() {
        let refreshedStatus = InvoiceService.refreshedStatus(for: invoice, allInvoices: allInvoices)
        invoice.status = refreshedStatus

        guard !invoice.isCreditNote else { return }
        for job in linkedJobs {
            if job.invoice?.id == invoice.id {
                if invoice.documentType == .account {
                    job.status = refreshedStatus == .paid ? .toInvoice : .completed
                } else {
                    job.status = refreshedStatus == .paid ? .paid : .invoiced
                }
                job.paymentStatus = InvoiceService.jobCollectionStatus(job, incassi: clientIncassi)
                job.updatedAt = .now
            }
            InvoiceService.reconcileBilling(for: job, allInvoices: allInvoices)
        }
    }

    private func deleteInvoice() {
        let invoiceID = invoice.id
        cachedTitle = "\(invoice.documentType.shortTitle) \(invoice.displayNumber)"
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
                _ = try await deletionActor.deleteInvoice(id: invoiceID)
                modelContext.processPendingChanges()
                dismiss()
            } catch {
                isDeleting = false
                deletionError = "Il documento non è stato eliminato. I dati sono rimasti invariati: \(error.localizedDescription)"
            }
        }
    }
}

struct InvoiceDetailDestination: View {
    @Query private var invoices: [Invoice]

    init(invoiceID: UUID) {
        _invoices = Query(filter: #Predicate<Invoice> { $0.id == invoiceID })
    }

    var body: some View {
        if let invoice = invoices.first {
            if DocumentCorrectionService.canEditFiscalDraft(invoice) {
                if invoice.draftKindRaw == "generated" {
                    GenerateInvoiceView(existingDraftID: invoice.id)
                } else {
                    CreateManualDocumentView(existingDraftID: invoice.id)
                }
            } else if invoice.documentType == .account {
                HistoricalAccountDetailView(account: invoice)
            } else {
                InvoiceDetailView(invoice: invoice)
            }
        } else {
            ContentUnavailableView(
                "Documento non disponibile",
                systemImage: "doc.badge.questionmark",
                description: Text("Il documento non è più presente nell’archivio locale.")
            )
        }
    }
}

struct HistoricalAccountsArchiveView: View {
    @Query(sort: \Invoice.dateIssued, order: .reverse) private var invoices: [Invoice]
    let clientID: UUID?

    init(clientID: UUID? = nil) {
        self.clientID = clientID
    }

    private var accounts: [Invoice] {
        invoices.filter {
            $0.documentType == .account
                && (clientID == nil || $0.client?.id == clientID)
        }
    }

    var body: some View {
        List {
            Section {
                Label("Conti separati dalle fatture ufficiali", systemImage: "list.clipboard")
                    .fontWeight(.semibold)
                Text("Questi documenti non entrano nel fatturato fiscale. Servono per seguire contanti, somme da documentare, acconti ricevuti e residui cliente.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Conti / da documentare") {
                if accounts.isEmpty {
                    Text("Nessun Conto / da documentare.")
                        .foregroundStyle(.secondary)
                }
                ForEach(accounts) { account in
                    NavigationLink {
                        InvoiceDetailDestination(invoiceID: account.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(account.client?.name ?? "Cliente")
                                    .fontWeight(.medium)
                                Spacer()
                                Text(AppFormat.currency(InvoiceService.total(account)))
                                    .monospacedDigit()
                            }
                            Text("Conto \(account.displayNumber) · \(AppFormat.date(account.dateIssued)) · Residuo \(AppFormat.currency(InvoiceService.remainingAmount(account)))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Conti / da documentare")
    }
}

private struct HistoricalAccountDetailView: View {
    @Query private var settings: [BusinessSettings]
    @Query private var allInvoices: [Invoice]
    @Query private var allJobs: [Job]
    @Query private var incassi: [ClientIncasso]
    let account: Invoice
    @State private var showingGenerateInvoice = false
    @State private var correctionSnapshot: DocumentCorrectionService.AccountSnapshot?
    @State private var pdfURL: URL?

    private var linkedJobs: [Job] {
        let linkedJobIDs = Set(account.items.compactMap(\.linkedJobID))
        return allJobs.filter { linkedJobIDs.contains($0.id) }
    }

    private var billableJobs: [Job] {
        linkedJobs.filter {
            $0.status != .cancelled
                && InvoiceService.billingSnapshot(for: $0, allInvoices: allInvoices).remainingBillableAmount > 0
        }
    }

    private var linkedInvoices: [Invoice] {
        let ids = Set(account.linkedInvoiceIds)
        return allInvoices
            .filter { ids.contains($0.id) && $0.documentType == .invoice }
            .sorted { $0.dateIssued > $1.dateIssued }
    }

    var body: some View {
        List {
            Section {
                Text(account.client?.name ?? "Cliente")
                    .font(.title2.bold())
                Text("Conto \(account.displayNumber) · \(AppFormat.date(account.dateIssued))")
                    .foregroundStyle(.secondary)
                Label("Documento non fiscale / Conto da documentare", systemImage: "list.clipboard")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
            }

            if let snapshot = DocumentCorrectionService.accountSnapshot(account, incassi: incassi) {
                Section("Hai trovato un errore?") {
                    Button {
                        correctionSnapshot = snapshot
                    } label: {
                        Label("Correggi conto", systemImage: "pencil")
                    }
                }
            }

            if !linkedInvoices.isEmpty {
                Section("Fatture collegate") {
                    ForEach(linkedInvoices) { invoice in
                        NavigationLink {
                            InvoiceDetailDestination(invoiceID: invoice.id)
                        } label: {
                            LabeledValue(
                                label: "Fattura \(invoice.displayNumber)",
                                value: AppFormat.currency(InvoiceService.total(invoice)),
                                symbol: "doc.text"
                            )
                        }
                    }
                }
            }

            Section("Interventi collegati") {
                if linkedJobs.isEmpty {
                    Text("Nessun intervento collegato nello storico.")
                        .foregroundStyle(.secondary)
                }
                ForEach(linkedJobs) { job in
                    let billing = InvoiceService.billingSnapshot(for: job, allInvoices: allInvoices)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(JobDisplay.title(for: job))
                            .fontWeight(.medium)
                        Text("\(AppFormat.date(job.date)) · Totale \(AppFormat.currency(billing.totalAmount)) · Già fatturato \(AppFormat.currency(billing.invoicedAmount)) · Residuo \(AppFormat.currency(billing.remainingBillableAmount))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                if !billableJobs.isEmpty {
                    Button {
                        showingGenerateInvoice = true
                    } label: {
                        Label("Crea fattura ufficiale dagli interventi", systemImage: "doc.badge.plus")
                    }
                }
            }

            Section("Voci storiche") {
                ForEach(account.items) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(invoiceItemDisplayTitle(item, fallbackClientName: account.client?.name))
                            .fontWeight(.medium)
                        if !item.itemDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(item.itemDescription)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text("\(AppFormat.number(item.quantity)) × \(AppFormat.currency(item.unitPrice))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("Pagamenti / acconti già ricevuti") {
                if account.payments.isEmpty {
                    Text("Nessun pagamento registrato.")
                        .foregroundStyle(.secondary)
                }
                ForEach(account.payments.sorted { $0.date < $1.date }) { payment in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("\(AppFormat.date(payment.date)) · \(payment.method.title)")
                            Spacer()
                            Text(AppFormat.currency(payment.amount))
                                .fontWeight(.semibold)
                                .monospacedDigit()
                        }
                        if !payment.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(payment.notes)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section("Riepilogo storico") {
                LabeledValue(label: "Totale interventi", value: AppFormat.currency(InvoiceService.total(account)), symbol: "sum")
                LabeledValue(label: "Pagamenti / acconti già ricevuti", value: AppFormat.currency(InvoiceService.paidAmount(account)), symbol: "checkmark.circle")
                LabeledValue(label: "Residuo da pagare", value: AppFormat.currency(InvoiceService.remainingAmount(account)), symbol: "banknote")
            }
        }
        .navigationTitle(account.displayNumber)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if let pdfURL {
                    ShareLink(item: pdfURL) {
                        Label("PDF", systemImage: "square.and.arrow.up")
                    }
                } else {
                    Button {
                        pdfURL = try? InvoicePDFService.makePDF(
                            invoice: account,
                            settings: settings.first,
                            jobs: allJobs
                        )
                    } label: {
                        Label("Crea PDF", systemImage: "doc.richtext")
                    }
                }
            }
        }
        .sheet(item: $correctionSnapshot, onDismiss: { pdfURL = nil }) { snapshot in
            AccountCorrectionView(account: account, snapshot: snapshot)
        }
        .sheet(isPresented: $showingGenerateInvoice) {
            GenerateInvoiceView(
                initialClientID: account.client?.id,
                initialJobIDs: Set(billableJobs.map(\.id))
            )
        }
    }
}

private func invoiceItemDisplayTitle(_ item: InvoiceItem, fallbackClientName: String?) -> String {
    let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
    if !title.isEmpty { return title }
    return fallbackClientName ?? "Voce"
}

struct GenerateInvoiceView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Client.name) private var clients: [Client]
    @Query(sort: \Job.date) private var jobs: [Job]
    @Query(sort: \ClientIncasso.date, order: .reverse) private var clientIncassi: [ClientIncasso]
    @Query private var invoices: [Invoice]
    @Query private var settings: [BusinessSettings]

    @State private var clientID: UUID?
    @State private var selectedJobIDs = Set<UUID>()
    @State private var billingAmountTexts: [UUID: String] = [:]
    @State private var documentType = InvoiceDocumentType.invoice
    @State private var issuedOn = Date.now
    @State private var paymentDate = Date.now
    @State private var paymentMethod: PaymentMethod?
    @State private var errorMessage: String?
    @State private var didLoadDraft = false
    @State private var isGenerating = false
    @State private var showingCloseConfirmation = false
    @State private var draftSaveTask: Task<Void, Never>?
    @SceneStorage("gardenops.invoice.activeGeneratedDraftID") private var storedDraftID = ""

    private let requestedDraftID: UUID?

    init(
        initialClientID: UUID? = nil,
        initialJobIDs: Set<UUID> = [],
        existingDraftID: UUID? = nil
    ) {
        requestedDraftID = existingDraftID
        _clientID = State(initialValue: initialClientID)
        _documentType = State(initialValue: .invoice)
        _selectedJobIDs = State(initialValue: initialJobIDs)
    }

    private var activeDraftID: UUID? {
        requestedDraftID ?? UUID(uuidString: storedDraftID)
    }

    private var activeDraft: Invoice? {
        guard let activeDraftID else { return nil }
        return invoices.first { $0.id == activeDraftID && $0.status == .draft }
    }

    private var draftFingerprint: String {
        let amounts = billingAmountTexts
            .sorted { $0.key.uuidString < $1.key.uuidString }
            .map { "\($0.key.uuidString):\($0.value)" }
            .joined(separator: ";")
        return [
            clientID?.uuidString ?? "",
            selectedJobIDs.map(\.uuidString).sorted().joined(separator: ","),
            amounts,
            String(issuedOn.timeIntervalSinceReferenceDate),
            String(paymentDate.timeIntervalSinceReferenceDate),
            paymentMethod?.rawValue ?? ""
        ].joined(separator: "|")
    }

    private var hasUsefulDraftContent: Bool {
        clientID != nil || !selectedJobIDs.isEmpty || !billingAmountTexts.isEmpty
    }

    private var eligibleJobs: [Job] {
        jobs.filter {
            isEligible($0)
                && (clientID == nil || $0.client?.id == clientID)
        }
    }

    private func isEligible(_ job: Job) -> Bool {
        switch documentType {
        case .invoice:
            return job.status != .cancelled
                && billingSnapshot(for: job).remainingBillableAmount > 0
        case .account:
            return InvoiceService.isJobEligibleForAccount(job)
        case .occasionalReceipt:
            return InvoiceService.isJobReadyToDocument(job, incassi: clientIncassi)
        case .creditNote:
            return false
        }
    }

    private var selectedJobs: [Job] {
        eligibleJobs.filter { selectedJobIDs.contains($0.id) }
    }

    private var needsPaymentDetails: Bool {
        guard documentType == .occasionalReceipt else { return false }
        return selectedJobs.contains { job in
            ClientIncassoService.incassi(for: job, in: clientIncassi).isEmpty
                && (job.paymentMethod == nil || job.paymentDate == nil)
                && InvoiceService.accountCollectedAmount(for: job) <= 0
        }
    }

    private var total: Decimal {
        if documentType == .invoice {
            return selectedJobs.reduce(0) { $0 + (billingAmount(for: $1) ?? 0) }
        }
        return selectedJobs.reduce(0) { $0 + PricingService.financials(for: $1).sellingPrice }
    }

    private var hasInvalidBillingAmounts: Bool {
        guard documentType == .invoice else { return false }
        return selectedJobs.contains { job in
            let remaining = billingSnapshot(for: job).remainingBillableAmount
            guard let amount = billingAmount(for: job) else { return true }
            return amount <= 0 || amount > remaining
        }
    }

    private var accountAdvancePayments: [AccountAdvancePayment] {
        guard documentType == .account else { return [] }
        return InvoiceService.accountAdvancePayments(for: selectedJobs, clientIncassi: clientIncassi)
    }

    private var accountAdvanceTotal: Decimal {
        accountAdvancePayments.reduce(Decimal(0)) { $0 + $1.amount }
    }

    private var accountResidual: Decimal {
        max(0, total - accountAdvanceTotal)
    }

    private var documentOptions: [InvoiceDocumentType] {
        [.invoice, .account]
    }

    private var generatedDocumentTitle: String {
        switch documentType {
        case .invoice: "Fattura ufficiale"
        case .account: "Conto / da documentare"
        default: documentType.title
        }
    }

    private var createButtonTitle: String {
        switch documentType {
        case .invoice: "Crea fattura"
        case .account: "Crea conto"
        default: "Crea documento"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Documento") {
                    Picker("Tipo documento", selection: $documentType) {
                        ForEach(documentOptions) { option in
                            Label(option.title, systemImage: option.symbol).tag(option)
                        }
                    }
                    .pickerStyle(.menu)
                    .onChange(of: documentType) {
                        if documentType != .invoice {
                            deleteGeneratedDraft(onlyIfEmpty: false)
                        }
                        selectedJobIDs.removeAll()
                        billingAmountTexts.removeAll()
                        errorMessage = nil
                    }
                    Text("Fattura ufficiale entra nel fatturato fiscale. Conto / da documentare resta separato: soldi non ancora fatturati, contanti o somme usate per pagare collaboratori.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Picker("Cliente", selection: $clientID) {
                        Text("Seleziona un cliente").tag(nil as UUID?)
                        ForEach(RecordOrdering.clientsAlphabetically(clients, name: \.name, id: \.id)) { client in
                            Text(client.name).tag(client.id as UUID?)
                        }
                    }
                    .onChange(of: clientID) {
                        selectedJobIDs.removeAll()
                        billingAmountTexts.removeAll()
                        errorMessage = nil
                    }
                    DatePicker("Data di emissione", selection: $issuedOn, displayedComponents: .date)
                }

                if clientID != nil {
                    Section("Da documentare cliente") {
                        LabeledValue(label: "Valore totale interventi", value: AppFormat.currency(clientInterventionsTotal), symbol: "sum")
                        LabeledValue(label: "Già fatturato", value: AppFormat.currency(clientAlreadyInvoicedTotal), symbol: "doc.text")
                        LabeledValue(label: "Da documentare", value: AppFormat.currency(clientRemainingBillableTotal), symbol: "doc.badge.plus")
                        LabeledValue(label: "Pagamenti già ricevuti", value: AppFormat.currency(clientPaymentsTotal), symbol: "checkmark.circle")
                        LabeledValue(label: "Saldo cliente attuale", value: AppFormat.currency(clientCurrentBalance), symbol: "banknote")
                    }
                }

                Section("Interventi") {
                    Text(interventionHelpText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if clientID == nil {
                        Text("Seleziona un cliente per vedere gli interventi disponibili.")
                            .foregroundStyle(.secondary)
                    } else if eligibleJobs.isEmpty {
                        Text(emptyInterventionsText)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(eligibleJobs) { job in
                            Toggle(isOn: Binding(
                                get: { selectedJobIDs.contains(job.id) },
                                set: { isSelected in
                                    if isSelected {
                                        selectedJobIDs.insert(job.id)
                                        if documentType == .invoice {
                                            billingAmountTexts[job.id] = AppFormat.currencyInput(
                                                billingSnapshot(for: job).remainingBillableAmount
                                            )
                                        }
                                    } else {
                                        selectedJobIDs.remove(job.id)
                                        billingAmountTexts[job.id] = nil
                                    }
                                    syncPaymentDefaults()
                                }
	                            )) {
	                                VStack(alignment: .leading) {
	                                    Text(JobDisplay.title(for: job))
	                                    Text(jobSubtitle(for: job))
	                                        .font(.caption)
	                                        .foregroundStyle(.secondary)
                                        if documentType == .invoice, selectedJobIDs.contains(job.id) {
                                            TextField("Importo da fatturare", text: billingAmountBinding(for: job))
                                                .decimalInputStyle()
                                            let remaining = billingSnapshot(for: job).remainingBillableAmount
                                            if let amount = billingAmount(for: job), amount > remaining {
                                                ValidationMessage("Massimo fatturabile: \(AppFormat.currency(remaining)).")
                                            }
                                        }
                                        Text("Pagamenti già ricevuti \(AppFormat.currency(existingPaymentsTotal(for: job))) · \(job.billingOwner.title)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        if let advanceSubtitle = accountAdvanceSubtitle(for: job) {
                                            Text(advanceSubtitle)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
	                                }
	                            }
	                        }
	                    }
	                }

                if needsPaymentDetails {
                    Section("Incasso già ricevuto") {
                        DatePicker("Data incasso", selection: $paymentDate, displayedComponents: .date)
                        Picker("Metodo", selection: $paymentMethod) {
                            Text("Seleziona un metodo").tag(nil as PaymentMethod?)
                            ForEach(PaymentMethod.allCases) { option in
                                Text(option.title).tag(option as PaymentMethod?)
                            }
                        }
                        Text("Il documento userà questi dati solo per gli interventi già incassati che non hanno ancora metodo o data salvati.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

	                Section("Riepilogo") {
	                    LabeledValue(label: "Interventi", value: "\(selectedJobs.count)", symbol: "leaf")
                        if documentType == .account {
                            LabeledValue(label: "Totale lavori / interventi", value: AppFormat.currency(total), symbol: "sum")
                            LabeledValue(label: "Acconti già ricevuti", value: accountAdvanceTotal > 0 ? "-\(AppFormat.currency(accountAdvanceTotal))" : AppFormat.currency(0), symbol: "checkmark.circle")
                            LabeledValue(label: "Residuo da pagare", value: AppFormat.currency(accountResidual), symbol: "banknote")
                                .fontWeight(accountResidual > 0 ? .semibold : .regular)
                        } else {
                            LabeledValue(label: "Totale interventi selezionati", value: AppFormat.currency(total), symbol: "doc.text")
                            LabeledValue(label: "Pagamenti / acconti già ricevuti", value: AppFormat.currency(selectedExistingPaymentsTotal), symbol: "checkmark.circle")
                            LabeledValue(label: "Residuo da pagare", value: AppFormat.currency(max(0, total - selectedExistingPaymentsTotal)), symbol: "banknote")
                    }
	                    if !selectedJobs.isEmpty {
	                        LabeledValue(label: "Stato dopo generazione", value: generatedDocumentTitle, symbol: documentType.symbol)
	                    }
	                }

                    if documentType == .account && !accountAdvancePayments.isEmpty {
                        Section("Acconti già ricevuti") {
                            ForEach(accountAdvancePayments) { advance in
                                HStack(alignment: .top, spacing: 12) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(advance.jobTitle)
                                            .fontWeight(.medium)
                                        Text("\(AppFormat.date(advance.date)) · \(advance.method.title)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        if !advance.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                            Text(advance.notes)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Text("-\(AppFormat.currency(advance.amount))")
                                        .fontWeight(.semibold)
                                        .monospacedDigit()
                                }
                            }
                        }
                    }

                if let errorMessage {
                    ValidationMessage(errorMessage)
                }
            }
            .navigationTitle(createButtonTitle)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") { requestClose() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(createButtonTitle) { generate() }
                        .disabled(isGenerating || clientID == nil || selectedJobs.isEmpty || hasInvalidBillingAmounts || (needsPaymentDetails && paymentMethod == nil))
                }
            }
	        }
	        .adaptiveSheetFrame(minWidth: 460, minHeight: 560)
	        .onAppear {
                prepareGeneratedDraft()
                for job in eligibleJobs where selectedJobIDs.contains(job.id) {
                    if billingAmountTexts[job.id] == nil {
                        billingAmountTexts[job.id] = AppFormat.currencyInput(
                            billingSnapshot(for: job).remainingBillableAmount
                        )
                    }
                }
                syncPaymentDefaults()
                GardenOpsLog.swiftData.debug("Invoice editor appeared id=\(activeDraftID?.uuidString ?? "none", privacy: .public)")
            }
	        .onChange(of: draftFingerprint) {
                scheduleGeneratedDraftSave()
            }
            .onChange(of: scenePhase) {
                GardenOpsLog.swiftData.debug("Invoice editor scenePhase changed value=\(String(describing: scenePhase), privacy: .public)")
                if scenePhase != .active {
                    draftSaveTask?.cancel()
                    saveGeneratedDraftNow()
                }
            }
            .onDisappear {
                draftSaveTask?.cancel()
                guard !isGenerating else { return }
                if hasUsefulDraftContent {
                    saveGeneratedDraftNow()
                } else {
                    deleteGeneratedDraft(onlyIfEmpty: true)
                }
                GardenOpsLog.swiftData.debug("Invoice editor disappeared id=\(activeDraftID?.uuidString ?? "none", privacy: .public)")
            }
            .alert("Chiudere la fattura?", isPresented: $showingCloseConfirmation) {
                Button("Continua modifica", role: .cancel) {}
                Button("Salva come bozza") {
                    saveGeneratedDraftNow()
                    dismiss()
                }
                Button("Elimina bozza", role: .destructive) {
                    deleteGeneratedDraft(onlyIfEmpty: false)
                    dismiss()
                }
            } message: {
                Text("Cliente, interventi e importi resteranno disponibili nella lista Fatture con stato Bozza.")
            }
            .interactiveDismissDisabled(hasUsefulDraftContent)
	    }

    private func jobSubtitle(for job: Job) -> String {
        if documentType == .invoice {
            let billing = billingSnapshot(for: job)
            return "\(AppFormat.date(job.date)) · Totale \(AppFormat.currency(billing.totalAmount)) · Già fatturato \(AppFormat.currency(billing.invoicedAmount)) · Residuo \(AppFormat.currency(billing.remainingBillableAmount))"
        }
        return "\(job.status.title) · \(AppFormat.date(job.date)) · \(AppFormat.currency(PricingService.financials(for: job).sellingPrice))"
    }

    private func existingPaymentsTotal(for job: Job) -> Decimal {
        InvoiceService.existingPaymentsTotal(
            for: job,
            allInvoices: invoices,
            clientIncassi: clientIncassi
        )
    }

    private var selectedExistingPaymentsTotal: Decimal {
        selectedJobs.reduce(Decimal(0)) { $0 + existingPaymentsTotal(for: $1) }
    }

    private var clientInterventionsTotal: Decimal {
        eligibleJobs.reduce(Decimal(0)) { $0 + billingSnapshot(for: $1).totalAmount }
    }

    private var clientAlreadyInvoicedTotal: Decimal {
        eligibleJobs.reduce(Decimal(0)) { $0 + billingSnapshot(for: $1).invoicedAmount }
    }

    private var clientRemainingBillableTotal: Decimal {
        eligibleJobs.reduce(Decimal(0)) { $0 + billingSnapshot(for: $1).remainingBillableAmount }
    }

    private var clientPaymentsTotal: Decimal {
        eligibleJobs.reduce(Decimal(0)) { $0 + existingPaymentsTotal(for: $1) }
    }

    private var clientCurrentBalance: Decimal {
        max(0, clientInterventionsTotal - clientPaymentsTotal)
    }

    private var interventionHelpText: String {
        switch documentType {
        case .invoice:
            "Mostriamo tutti gli interventi con un residuo da fatturare, indipendentemente dallo stato operativo e dai pagamenti ricevuti."
        case .account:
            "Mostriamo gli interventi che possono diventare un Conto / da documentare. Gli acconti già ricevuti vengono riportati e scalati dal residuo."
        case .occasionalReceipt:
            "Mostriamo gli interventi già incassati disponibili per una ricevuta."
        case .creditNote:
            ""
        }
    }

    private var emptyInterventionsText: String {
        switch documentType {
        case .invoice:
            "Nessun intervento con importo residuo da fatturare per questo cliente."
        case .account:
            "Nessun intervento disponibile per creare un Conto / da documentare."
        case .occasionalReceipt:
            "Nessun intervento incassato disponibile per una ricevuta."
        case .creditNote:
            "Nessun intervento disponibile."
        }
    }

    private func billingSnapshot(for job: Job) -> JobBillingSnapshot {
        InvoiceService.billingSnapshot(for: job, allInvoices: invoices)
    }

    private func billingAmount(for job: Job) -> Decimal? {
        guard let text = billingAmountTexts[job.id] else { return nil }
        return AppFormat.decimal(from: text)
    }

    private func billingAmountBinding(for job: Job) -> Binding<String> {
        Binding(
            get: { billingAmountTexts[job.id] ?? "" },
            set: { billingAmountTexts[job.id] = $0 }
        )
    }

    private func accountAdvanceSubtitle(for job: Job) -> String? {
        guard documentType == .account else { return nil }
        let jobTotal = PricingService.financials(for: job).sellingPrice
        let advances = accountAdvancePayments
            .filter { $0.jobID == job.id }
            .reduce(Decimal(0)) { $0 + $1.amount }
        guard advances > 0 else { return nil }
        return "Acconti già ricevuti \(AppFormat.currency(advances)) · Residuo \(AppFormat.currency(max(0, jobTotal - advances)))"
    }

	    private func syncPaymentDefaults() {
	        guard !selectedJobs.isEmpty else {
	            paymentMethod = nil
            return
        }
        if let latestJobDate = selectedJobs.map({ $0.paymentDate ?? $0.date }).max() {
            let latestIncassoDate = selectedJobs
                .flatMap { ClientIncassoService.incassi(for: $0, in: clientIncassi) }
                .map(\.date)
                .max()
            paymentDate = latestIncassoDate ?? latestJobDate
        }
        if paymentMethod == nil {
            paymentMethod = selectedJobs
                .flatMap { ClientIncassoService.incassi(for: $0, in: clientIncassi) }
                .sorted { $0.date > $1.date }
                .map(\.method)
                .first ?? selectedJobs.compactMap(\.paymentMethod).first
        }
    }

    private func prepareGeneratedDraft() {
        guard !didLoadDraft else { return }
        didLoadDraft = true
        guard let draft = activeDraft else { return }
        storedDraftID = draft.id.uuidString
        documentType = .invoice
        clientID = draft.client?.id
        issuedOn = draft.dateIssued
        selectedJobIDs = Set(draft.items.compactMap(\.linkedJobID))
        billingAmountTexts = Dictionary(uniqueKeysWithValues: draft.items.compactMap { item in
            guard let jobID = item.linkedJobID else { return nil }
            return (jobID, AppFormat.currencyInput(item.unitPrice))
        })
        GardenOpsLog.swiftData.debug("Invoice draft loaded by ID id=\(draft.id.uuidString, privacy: .public)")
    }

    private func scheduleGeneratedDraftSave() {
        guard didLoadDraft, !isGenerating, documentType == .invoice else { return }
        draftSaveTask?.cancel()
        draftSaveTask = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            await MainActor.run { saveGeneratedDraftNow() }
        }
    }

    private func saveGeneratedDraftNow() {
        guard didLoadDraft, !isGenerating, documentType == .invoice, hasUsefulDraftContent else { return }
        do {
            let draft: Invoice
            if let activeDraft {
                draft = activeDraft
            } else {
                draft = try InvoiceService.createManualDraft(
                    allInvoices: invoices,
                    issuedOn: issuedOn,
                    dueDays: settings.first?.invoiceDueDays ?? 30,
                    taxRate: settings.first?.taxRate ?? 0,
                    draftKind: "generated",
                    context: modelContext
                )
                storedDraftID = draft.id.uuidString
            }
            let amounts = Dictionary(uniqueKeysWithValues: selectedJobs.compactMap { job in
                billingAmount(for: job).map { (job.id, $0) }
            })
            try InvoiceService.updateGeneratedInvoiceDraft(
                draft,
                client: clientID.flatMap { id in clients.first { $0.id == id } },
                jobs: selectedJobs,
                amountsByJobID: amounts,
                issuedOn: issuedOn,
                dueDays: settings.first?.invoiceDueDays ?? 30,
                taxRate: settings.first?.taxRate ?? 0,
                context: modelContext
            )
        } catch {
            errorMessage = "Salvataggio automatico non riuscito: \(error.localizedDescription)"
        }
    }

    private func requestClose() {
        draftSaveTask?.cancel()
        guard documentType == .invoice, hasUsefulDraftContent else {
            deleteGeneratedDraft(onlyIfEmpty: true)
            dismiss()
            return
        }
        saveGeneratedDraftNow()
        showingCloseConfirmation = true
    }

    private func deleteGeneratedDraft(onlyIfEmpty: Bool) {
        guard let draft = activeDraft else {
            storedDraftID = ""
            return
        }
        let id = draft.id
        guard (try? InvoiceService.deleteManualDraft(draft, onlyIfEmpty: onlyIfEmpty, context: modelContext)) == true else { return }
        storedDraftID = ""
        GardenOpsLog.swiftData.debug("Invoice draft deleted id=\(id.uuidString, privacy: .public)")
    }

    private func generate() {
        guard clientID != nil else {
            errorMessage = "Seleziona un cliente."
            return
        }
        guard !selectedJobs.isEmpty else {
            errorMessage = "Seleziona almeno un intervento."
            return
        }
        if hasInvalidBillingAmounts {
            errorMessage = "Controlla gli importi: ogni riga deve essere maggiore di zero e non superare il residuo fatturabile."
            return
        }
        if needsPaymentDetails && paymentMethod == nil {
            errorMessage = "Seleziona il metodo dell’incasso già ricevuto."
            return
        }
        do {
            isGenerating = true
            let invoice: Invoice
            if documentType == .invoice {
                let amounts = Dictionary(uniqueKeysWithValues: selectedJobs.compactMap { job in
                    billingAmount(for: job).map { (job.id, $0) }
                })
                invoice = try InvoiceService.generateBillingInvoice(
                    jobs: selectedJobs,
                    amountsByJobID: amounts,
                    allInvoices: invoices,
                    issuedOn: issuedOn,
                    dueDays: settings.first?.invoiceDueDays ?? 30,
                    taxRate: settings.first?.taxRate ?? 0,
                    clientIncassi: clientIncassi,
                    existingDraft: activeDraft,
                    context: modelContext
                )
            } else {
                invoice = try InvoiceService.generate(
                    jobs: selectedJobs,
                    allInvoices: invoices,
                    issuedOn: issuedOn,
                    dueDays: settings.first?.invoiceDueDays ?? 30,
                    taxRate: settings.first?.taxRate ?? 0,
                    documentType: documentType,
                    paymentDate: needsPaymentDetails ? paymentDate : nil,
                    paymentMethod: needsPaymentDetails ? paymentMethod : nil,
                    paymentNotes: needsPaymentDetails ? "Incasso ricevuto prima della generazione del documento." : "",
                    clientIncassi: clientIncassi,
                    context: modelContext
                )
                try modelContext.save()
            }
            storedDraftID = ""
            Task {
                await InvoiceNotificationService.refresh(invoice: invoice)
            }
            dismiss()
        } catch {
            isGenerating = false
            errorMessage = error.localizedDescription
        }
    }
}

private struct CreateManualDocumentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Client.name) private var clients: [Client]
    @Query private var invoices: [Invoice]
    @Query private var settings: [BusinessSettings]

    @State private var documentType = InvoiceDocumentType.invoice
    @State private var clientID: UUID?
    @State private var issuedOn = Date.now
    @State private var documentNumber = ""
    @State private var documentNumberEdited = false
    @State private var linkedInvoiceID: UUID?
    @State private var documentDescription = ""
    @State private var amountText = ""
    @State private var notes = ""
    @State private var registerPayment = false
    @State private var paymentDate = Date.now
    @State private var paymentMethod: PaymentMethod?
    @State private var errorMessage: String?
    @State private var showingCloseConfirmation = false
    @State private var didLoadDraft = false
    @State private var isFinalizing = false
    @State private var draftSaveTask: Task<Void, Never>?
    @SceneStorage("gardenops.invoice.activeManualDraftID") private var storedDraftID = ""

    private let requestedDraftID: UUID?

    init(existingDraftID: UUID? = nil) {
        requestedDraftID = existingDraftID
    }

    private var issuedYear: Int {
        Calendar.current.component(.year, from: issuedOn)
    }

    private var suggestedDocumentNumber: String {
        InvoiceService.suggestedDocumentNumber(
            for: issuedYear,
            documentType: documentType,
            invoices: invoices
        )
    }

    private var selectedSourceInvoice: Invoice? {
        linkedInvoiceID.flatMap { id in invoices.first { $0.id == id } }
    }

    private var linkedInvoiceCandidates: [Invoice] {
        invoices
            .filter {
                $0.documentType == .invoice
                    && !$0.isCreditNote
                    && $0.status != .cancelled
                    && (clientID == nil || $0.client?.id == clientID)
            }
            .sorted { $0.dateIssued > $1.dateIssued }
    }

    private var hasDuplicateNumber: Bool {
        InvoiceService.hasDuplicateDocumentNumber(
            documentNumber,
            year: issuedYear,
            documentType: documentType,
            invoices: invoices,
            ignoring: activeDraftID
        )
    }

    private var activeDraftID: UUID? {
        requestedDraftID ?? UUID(uuidString: storedDraftID)
    }

    private var activeDraft: Invoice? {
        guard let activeDraftID else { return nil }
        return invoices.first { $0.id == activeDraftID && $0.status == .draft }
    }

    private var draftFingerprint: String {
        [
            documentType.rawValue,
            clientID?.uuidString ?? "",
            String(issuedOn.timeIntervalSinceReferenceDate),
            documentNumber,
            linkedInvoiceID?.uuidString ?? "",
            documentDescription,
            amountText,
            notes,
            String(registerPayment),
            String(paymentDate.timeIntervalSinceReferenceDate),
            paymentMethod?.rawValue ?? ""
        ].joined(separator: "|")
    }

    private var hasUsefulContent: Bool {
        clientID != nil
            || !documentDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || (AppFormat.decimal(from: amountText) ?? 0) != 0
            || !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || linkedInvoiceID != nil
            || registerPayment
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Documento") {
                    Text("Crea un documento manuale. Se l’incasso non è già ricevuto, il documento sarà registrato come da incassare.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Picker("Tipo documento", selection: $documentType) {
                        ForEach(InvoiceDocumentType.userSelectableCases) { option in
                            Label(option.title, systemImage: option.symbol).tag(option)
                        }
                    }
                    .onChange(of: documentType) {
                        if documentType == .creditNote {
                            registerPayment = false
                        } else {
                            linkedInvoiceID = nil
                        }
                        syncSuggestedDocumentNumber()
                        errorMessage = nil
                    }
                    Picker("Cliente", selection: $clientID) {
                        Text("Seleziona un cliente").tag(nil as UUID?)
                        ForEach(RecordOrdering.clientsAlphabetically(clients, name: \.name, id: \.id)) { client in
                            Text(client.name).tag(client.id as UUID?)
                        }
                    }
                    .onChange(of: clientID) {
                        linkedInvoiceID = nil
                        errorMessage = nil
                    }
                    TextField("Numero documento", text: Binding(
                        get: { documentNumber },
                        set: { newValue in
                            documentNumber = newValue
                            documentNumberEdited = true
                        }
                    ))
                    .currencyCodeInputStyle()
                    if hasDuplicateNumber {
                        WarningMessage("Numero documento già presente per \(issuedYear) e tipo \(documentType.title).")
                    }
                    DatePicker("Data emissione", selection: $issuedOn, displayedComponents: .date)
                        .onChange(of: issuedOn) {
                            syncSuggestedDocumentNumber()
                            errorMessage = nil
                        }
                    if documentType == .creditNote {
                        Picker("Fattura collegata", selection: $linkedInvoiceID) {
                            Text("Nessuna fattura collegata").tag(nil as UUID?)
                            ForEach(linkedInvoiceCandidates) { invoice in
                                Text("\(invoice.displayNumber) - \(AppFormat.currency(InvoiceService.netTotal(invoice, allInvoices: invoices)))")
                                    .tag(invoice.id as UUID?)
                            }
                        }
                        if linkedInvoiceID == nil {
                            WarningMessage("Collegare la fattura originale è consigliato per scalare automaticamente il residuo.")
                        }
                    }
                    TextField(
                        documentType == .creditNote ? "Motivo / descrizione (opzionale)" : "Descrizione documento (opzionale)",
                        text: $documentDescription,
                        axis: .vertical
                    )
                        .lineLimit(2...4)
                    CurrencyTextField("Importo", text: $amountText)
                    if !documentType.appliesTax {
                        LabeledValue(label: "IVA", value: "Non applicata", symbol: "percent")
                    } else {
                        LabeledValue(
                            label: "IVA",
                            value: "\(AppFormat.number(selectedSourceInvoice?.taxRateSnapshot ?? settings.first?.taxRate ?? 0))%",
                            symbol: "percent"
                        )
                    }
                    TextField("Note documento", text: $notes, axis: .vertical)
                        .lineLimit(2...5)
                }

                if documentType != .creditNote {
                    Section("Incasso cliente") {
                        Toggle("Incasso già ricevuto", isOn: $registerPayment)
                        if registerPayment {
                            DatePicker("Data incasso", selection: $paymentDate, displayedComponents: .date)
                            Picker("Metodo", selection: $paymentMethod) {
                                Text("Seleziona un metodo").tag(nil as PaymentMethod?)
                                ForEach(PaymentMethod.allCases) { option in
                                    Text(option.title).tag(option as PaymentMethod?)
                                }
                            }
                        }
                    }
                } else if let selectedSourceInvoice,
                          InvoiceService.paidAmount(selectedSourceInvoice) >= InvoiceService.total(selectedSourceInvoice) {
                    Section("Rimborso / aggiustamento") {
                        WarningMessage("La fattura collegata risulta già incassata: la nota ridurrà il fatturato e segnalerà un rimborso/aggiustamento, senza creare un nuovo incasso.")
                    }
                }

                if clients.isEmpty {
                    ValidationMessage("Crea almeno un cliente prima di registrare un documento.")
                }
                if let errorMessage {
                    ValidationMessage(errorMessage)
                }
            }
            .navigationTitle("Nuovo documento")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") { requestClose() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") { save() }
                        .disabled(clients.isEmpty || isFinalizing)
                }
            }
        }
        .onAppear {
            prepareDraft()
            GardenOpsLog.swiftData.debug("Invoice editor appeared id=\(activeDraftID?.uuidString ?? "none", privacy: .public)")
        }
        .onDisappear {
            draftSaveTask?.cancel()
            guard !isFinalizing else { return }
            if hasUsefulContent {
                saveDraftNow()
            } else {
                deleteEmptyDraft()
            }
            GardenOpsLog.swiftData.debug("Invoice editor disappeared id=\(activeDraftID?.uuidString ?? "none", privacy: .public)")
        }
        .onChange(of: draftFingerprint) {
            scheduleDraftSave()
        }
        .onChange(of: scenePhase) {
            GardenOpsLog.swiftData.debug("Invoice editor scenePhase changed value=\(String(describing: scenePhase), privacy: .public)")
            if scenePhase != .active {
                draftSaveTask?.cancel()
                saveDraftNow()
            }
        }
        .alert("Chiudere la fattura?", isPresented: $showingCloseConfirmation) {
            Button("Continua modifica", role: .cancel) {}
            Button("Salva come bozza") {
                draftSaveTask?.cancel()
                saveDraftNow()
                dismiss()
            }
            Button("Elimina bozza", role: .destructive) {
                discardDraft()
                dismiss()
            }
        } message: {
            Text("I dati inseriti resteranno disponibili nella lista Fatture con stato Bozza.")
        }
        .interactiveDismissDisabled(hasUsefulContent)
        .adaptiveSheetFrame(minWidth: 460, minHeight: 560)
    }

    private func save() {
        guard let clientID, let client = clients.first(where: { $0.id == clientID }) else {
            errorMessage = "Seleziona un cliente."
            return
        }
        let cleanNumber = documentNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanNumber.isEmpty else {
            errorMessage = "Inserisci il numero documento."
            return
        }
        guard !hasDuplicateNumber else {
            errorMessage = "Il numero documento esiste già nello stesso anno e tipo documento."
            return
        }
        guard let amount = AppFormat.decimal(from: amountText), amount > 0 else {
            errorMessage = "Inserisci un importo maggiore di zero."
            return
        }
        if registerPayment, paymentMethod == nil {
            errorMessage = "Seleziona un metodo di incasso."
            return
        }

        let cleanNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let sourceInvoice = documentType == .creditNote ? selectedSourceInvoice : nil
        let taxRate = sourceInvoice?.taxRateSnapshot ?? settings.first?.taxRate ?? 0

        do {
            guard let invoice = activeDraft else {
                errorMessage = "La bozza non è disponibile. Chiudi e riapri la schermata per riprovare."
                return
            }
            isFinalizing = true
            try InvoiceService.updateManualDraft(
                invoice,
                client: client,
                documentType: documentType,
                documentNumber: cleanNumber,
                description: documentDescription,
                amount: amount,
                issuedOn: issuedOn,
                dueDays: settings.first?.invoiceDueDays ?? 30,
                taxRate: taxRate,
                sourceInvoice: sourceInvoice,
                notes: cleanNotes,
                registerPayment: registerPayment,
                paymentDate: paymentDate,
                paymentMethod: paymentMethod,
                context: modelContext
            )
            try InvoiceService.finalizeManualDraft(invoice, context: modelContext)
            storedDraftID = ""
            Task {
                await InvoiceNotificationService.refresh(invoice: invoice)
            }
            dismiss()
        } catch {
            isFinalizing = false
            errorMessage = error.localizedDescription
        }
    }

    private func syncSuggestedDocumentNumber(force: Bool = false) {
        guard force || !documentNumberEdited else { return }
        documentNumber = suggestedDocumentNumber
        documentNumberEdited = false
    }

    private func prepareDraft() {
        guard !didLoadDraft else { return }
        didLoadDraft = true

        if let draft = activeDraft {
            storedDraftID = draft.id.uuidString
            load(draft)
            GardenOpsLog.swiftData.debug("Invoice draft loaded by ID id=\(draft.id.uuidString, privacy: .public)")
            return
        }

        do {
            let draft = try InvoiceService.createManualDraft(
                allInvoices: invoices,
                issuedOn: issuedOn,
                dueDays: settings.first?.invoiceDueDays ?? 30,
                taxRate: settings.first?.taxRate ?? 0,
                context: modelContext
            )
            storedDraftID = draft.id.uuidString
            load(draft)
        } catch {
            errorMessage = "Impossibile creare la bozza: \(error.localizedDescription)"
        }
    }

    private func load(_ draft: Invoice) {
        documentType = draft.documentType
        clientID = draft.client?.id
        issuedOn = draft.dateIssued
        documentNumber = draft.documentNumber
        documentNumberEdited = !draft.documentNumber.isEmpty
        linkedInvoiceID = draft.sourceInvoice?.id
        documentDescription = draft.items.first?.title ?? ""
        let amount = abs(draft.items.first?.unitPrice ?? 0)
        amountText = amount == 0 ? "" : AppFormat.currencyInput(amount)
        notes = draft.notes
        registerPayment = !draft.payments.isEmpty
        paymentDate = draft.payments.first?.date ?? .now
        paymentMethod = draft.payments.first?.method
    }

    private func scheduleDraftSave() {
        guard didLoadDraft, !isFinalizing else { return }
        draftSaveTask?.cancel()
        draftSaveTask = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            await MainActor.run { saveDraftNow() }
        }
    }

    private func saveDraftNow() {
        guard didLoadDraft, !isFinalizing, let draft = activeDraft else { return }
        do {
            try InvoiceService.updateManualDraft(
                draft,
                client: clientID.flatMap { id in clients.first { $0.id == id } },
                documentType: documentType,
                documentNumber: documentNumber,
                description: documentDescription,
                amount: AppFormat.decimal(from: amountText),
                issuedOn: issuedOn,
                dueDays: settings.first?.invoiceDueDays ?? 30,
                taxRate: selectedSourceInvoice?.taxRateSnapshot ?? settings.first?.taxRate ?? 0,
                sourceInvoice: selectedSourceInvoice,
                notes: notes,
                registerPayment: registerPayment,
                paymentDate: paymentDate,
                paymentMethod: paymentMethod,
                context: modelContext
            )
        } catch {
            errorMessage = "Salvataggio automatico non riuscito: \(error.localizedDescription)"
        }
    }

    private func requestClose() {
        draftSaveTask?.cancel()
        if hasUsefulContent {
            saveDraftNow()
            showingCloseConfirmation = true
        } else {
            discardDraft()
            dismiss()
        }
    }

    private func deleteEmptyDraft() {
        guard let draft = activeDraft else { return }
        let id = draft.id
        guard (try? InvoiceService.deleteManualDraft(draft, onlyIfEmpty: true, context: modelContext)) == true else { return }
        storedDraftID = ""
        GardenOpsLog.swiftData.debug("Invoice draft deleted id=\(id.uuidString, privacy: .public)")
    }

    private func discardDraft() {
        guard let draft = activeDraft else { return }
        let id = draft.id
        _ = try? InvoiceService.deleteManualDraft(draft, onlyIfEmpty: false, context: modelContext)
        storedDraftID = ""
        GardenOpsLog.swiftData.debug("Invoice draft deleted id=\(id.uuidString, privacy: .public)")
    }
}

private struct CreateCreditNoteView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    let source: Invoice
    let allInvoices: [Invoice]
    @State private var issuedOn = Date.now
    @State private var documentNumber: String
    @State private var documentNumberEdited = false
    @State private var amountText = ""
    @State private var reason = ""
    @State private var errorMessage: String?

    init(source: Invoice, allInvoices: [Invoice]) {
        self.source = source
        self.allInvoices = allInvoices
        let year = Calendar.current.component(.year, from: Date.now)
        _documentNumber = State(initialValue: InvoiceService.suggestedDocumentNumber(
            for: year,
            documentType: .creditNote,
            invoices: allInvoices
        ))
    }

    private var issuedYear: Int {
        Calendar.current.component(.year, from: issuedOn)
    }

    private var suggestedDocumentNumber: String {
        InvoiceService.suggestedDocumentNumber(
            for: issuedYear,
            documentType: .creditNote,
            invoices: allInvoices
        )
    }

    private var existingCreditSubtotal: Decimal {
        abs(InvoiceService.creditNotesSubtotal(for: source, in: allInvoices))
    }

    private var maxCreditSubtotal: Decimal {
        max(0, abs(InvoiceService.subtotal(source)) - existingCreditSubtotal)
    }

    private var hasDuplicateNumber: Bool {
        InvoiceService.hasDuplicateDocumentNumber(
            documentNumber,
            year: issuedYear,
            documentType: .creditNote,
            invoices: allInvoices
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Documento") {
                    LabeledValue(label: "Fattura collegata", value: source.displayNumber, symbol: "doc.text")
                    LabeledValue(label: "Totale originale", value: AppFormat.currency(InvoiceService.total(source)), symbol: "sum")
                    LabeledValue(label: "Gia stornato", value: AppFormat.currency(existingCreditSubtotal), symbol: "arrow.uturn.backward.circle")
                    LabeledValue(label: "Massimo imponibile stornabile", value: AppFormat.currency(maxCreditSubtotal), symbol: "equal")
                }

                Section("Nota di credito") {
                    TextField("Numero documento", text: Binding(
                        get: { documentNumber },
                        set: { newValue in
                            documentNumber = newValue
                            documentNumberEdited = true
                        }
                    ))
                    .currencyCodeInputStyle()
                    if hasDuplicateNumber {
                        WarningMessage("Numero documento già presente per \(issuedYear) e tipo Nota di credito.")
                    }
                    DatePicker("Data emissione", selection: $issuedOn, displayedComponents: .date)
                        .onChange(of: issuedOn) {
                            syncSuggestedDocumentNumber()
                        }
                    CurrencyTextField("Imponibile da stornare", text: $amountText)
                    TextField("Motivo / descrizione (opzionale)", text: $reason, axis: .vertical)
                        .lineLimit(2...4)
                }

                if InvoiceService.paidAmount(source) >= InvoiceService.total(source) {
                    Section("Rimborso / aggiustamento") {
                        WarningMessage("La fattura risulta già incassata: la nota segnalerà un rimborso/aggiustamento senza creare un nuovo incasso.")
                    }
                }

                if let errorMessage {
                    ValidationMessage(errorMessage)
                }
            }
            .navigationTitle("Nota di credito")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Crea") { create() }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 430, minHeight: 480)
    }

    private func create() {
        let cleanNumber = documentNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanNumber.isEmpty else {
            errorMessage = "Inserisci il numero documento."
            return
        }
        guard !hasDuplicateNumber else {
            errorMessage = "Il numero documento esiste già nello stesso anno per le note di credito."
            return
        }
        guard let amount = AppFormat.decimal(from: amountText), amount > 0, amount <= maxCreditSubtotal else {
            errorMessage = "Inserisci un importo valido entro l’imponibile originale."
            return
        }
        do {
            _ = try InvoiceService.createCreditNote(
                for: source,
                documentNumber: cleanNumber,
                amount: amount,
                reason: reason,
                allInvoices: allInvoices,
                issuedOn: issuedOn,
                context: modelContext
            )
            try modelContext.save()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func syncSuggestedDocumentNumber(force: Bool = false) {
        guard force || !documentNumberEdited else { return }
        documentNumber = suggestedDocumentNumber
        documentNumberEdited = false
    }
}

private struct AddPaymentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var allInvoices: [Invoice]
    @Query private var allJobs: [Job]
    @Query(sort: \ClientIncasso.date, order: .reverse) private var clientIncassi: [ClientIncasso]
    let invoice: Invoice

    @State private var amountText = ""
    @State private var method: PaymentMethod?
    @State private var date = Date.now
    @State private var notes = ""
    @State private var errorMessage: String?

	    var body: some View {
	        NavigationStack {
	            Form {
	                Section(invoice.documentType == .account ? "Acconto cliente" : "Incasso cliente") {
	                    LabeledValue(label: invoice.documentType == .account ? "Residuo da pagare" : "Residuo", value: AppFormat.currency(InvoiceService.remainingAmount(invoice, allInvoices: allInvoices)))
	                    CurrencyTextField("Importo", text: $amountText)
	                    DatePicker("Data", selection: $date, displayedComponents: .date)
                    Picker("Metodo", selection: $method) {
                        Text("Seleziona un metodo").tag(nil as PaymentMethod?)
                        ForEach(PaymentMethod.allCases) { option in
                            Text(option.title).tag(option as PaymentMethod?)
                        }
                    }
                    TextField("Note", text: $notes, axis: .vertical)
                }
                if let errorMessage {
                    ValidationMessage(errorMessage)
	                }
	            }
	            .navigationTitle(invoice.documentType == .account ? "Registra acconto" : "Registra incasso")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") { save() }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 400, minHeight: 400)
    }

    private func save() {
        guard let amount = AppFormat.decimal(from: amountText), amount > 0 else {
            errorMessage = "Inserisci un importo maggiore di zero."
            return
        }
        guard let method else {
            errorMessage = "Seleziona un metodo di incasso."
            return
        }

        do {
            _ = try InvoiceService.addPayment(
                amount: amount,
                method: method,
                date: date,
                notes: notes,
                to: invoice,
                allInvoices: allInvoices,
                clientIncassi: clientIncassi,
                allJobs: allJobs,
                context: modelContext
            )
            try modelContext.save()
            Task {
                await InvoiceNotificationService.refresh(invoice: invoice)
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct CurrencyTextField: View {
    let title: String
    @Binding var text: String
    @FocusState private var isFocused: Bool

    init(_ title: String, text: Binding<String>) {
        self.title = title
        _text = text
    }

    var body: some View {
        TextField(title, text: $text)
            .focused($isFocused)
            .decimalInputStyle()
            .onSubmit(formatIfPossible)
            .onChange(of: isFocused) {
                if isFocused {
                    stripFormattingIfPossible()
                } else {
                    formatIfPossible()
                }
            }
    }

    private func stripFormattingIfPossible() {
        let cleanText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanText.isEmpty, let value = AppFormat.decimal(from: cleanText) else { return }
        text = AppFormat.inputNumber(value)
    }

    private func formatIfPossible() {
        let cleanText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanText.isEmpty, let value = AppFormat.decimal(from: cleanText) else { return }
        text = AppFormat.currency(value)
    }
}

private struct BoundCurrencyTextField: View {
    let title: String
    @Binding var value: Decimal
    @State private var text: String
    @FocusState private var isFocused: Bool

    init(_ title: String, value: Binding<Decimal>) {
        self.title = title
        _value = value
        _text = State(initialValue: AppFormat.currency(value.wrappedValue))
    }

    var body: some View {
        TextField(title, text: $text)
            .focused($isFocused)
            .decimalInputStyle()
            .onSubmit(commit)
            .onChange(of: isFocused) {
                if isFocused {
                    text = AppFormat.inputNumber(value)
                } else {
                    commit()
                }
            }
            .onChange(of: value) {
                if !isFocused {
                    text = AppFormat.currency(value)
                }
            }
    }

    private func commit() {
        let cleanText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanText.isEmpty, let parsedValue = AppFormat.decimal(from: cleanText) else {
            text = AppFormat.currency(value)
            return
        }
        value = parsedValue
        text = AppFormat.currency(parsedValue)
    }
}

private struct BoundDecimalTextField: View {
    let title: String
    @Binding var value: Decimal
    @State private var text: String
    @FocusState private var isFocused: Bool

    init(_ title: String, value: Binding<Decimal>) {
        self.title = title
        _value = value
        _text = State(initialValue: AppFormat.inputNumber(value.wrappedValue))
    }

    var body: some View {
        TextField(title, text: $text)
            .focused($isFocused)
            .decimalInputStyle()
            .onSubmit(commit)
            .onChange(of: isFocused) {
                if !isFocused {
                    commit()
                }
            }
            .onChange(of: value) {
                if !isFocused {
                    text = AppFormat.inputNumber(value)
                }
            }
    }

    private func commit() {
        let cleanText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanText.isEmpty, let parsedValue = AppFormat.decimal(from: cleanText) else {
            text = AppFormat.inputNumber(value)
            return
        }
        value = parsedValue
        text = AppFormat.inputNumber(parsedValue)
    }
}

private struct WarningMessage: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle")
            .font(.caption)
            .foregroundStyle(.orange)
            .accessibilityElement(children: .combine)
    }
}

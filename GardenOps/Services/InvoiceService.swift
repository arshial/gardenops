import Foundation
import SwiftData

enum InvoiceServiceError: LocalizedError {
    case missingClient
    case noJobs
    case mixedClients
    case ineligibleJobs
    case missingDescription
    case missingDocumentNumber
    case invalidAmount
    case invalidPayment
    case missingPaymentMethod
    case missingPaymentDate
    case overpayment(remaining: Decimal)
    case invalidBillingAmount(job: String, remaining: Decimal)
    case collaboratorOwnedJob(job: String)
    case inactiveDocumentType

    var errorDescription: String? {
        switch self {
        case .missingClient: "Seleziona un cliente prima di generare il documento."
        case .noJobs: "Seleziona almeno un intervento."
        case .mixedClients: "Tutti gli interventi del documento devono appartenere allo stesso cliente."
        case .ineligibleJobs: "Gli interventi selezionati non sono disponibili per questo tipo di documento."
        case .missingDescription: "Inserisci una descrizione per il documento."
        case .missingDocumentNumber: "Inserisci il numero documento."
        case .invalidAmount: "L’importo del documento deve essere maggiore di zero."
        case .invalidPayment: "L’incasso deve essere maggiore di zero."
        case .missingPaymentMethod: "Seleziona un metodo di incasso."
        case .missingPaymentDate: "Seleziona una data incasso."
        case let .overpayment(remaining): "L’incasso non può superare il saldo residuo di \(AppFormat.currency(remaining))."
        case let .invalidBillingAmount(job, remaining): "L’importo da fatturare per \(job) deve essere maggiore di zero e non può superare il residuo di \(AppFormat.currency(remaining))."
        case let .collaboratorOwnedJob(job): "\(job) è assegnato al Conto / da documentare. Cambia prima la destinazione dell’incasso."
        case .inactiveDocumentType: "Questo tipo di documento non può essere creato direttamente dagli interventi."
        }
    }
}

struct JobBillingSnapshot {
    let totalAmount: Decimal
    let invoicedAmount: Decimal
    let remainingBillableAmount: Decimal
    let billingStatus: BillingStatus
    let linkedInvoiceIds: [UUID]
}

struct AccountAdvancePayment: Identifiable {
    let id: String
    let jobID: UUID
    let jobTitle: String
    let date: Date
    let amount: Decimal
    let method: PaymentMethod
    let notes: String
    let originPaymentID: UUID?
}

struct ExistingJobPayment: Identifiable {
    let id: UUID
    let date: Date
    let amount: Decimal
    let method: PaymentMethod
    let notes: String
}

enum InvoiceService {
    private struct AdvanceAllocationInput {
        let id: String
        let preferredJobID: UUID?
        let date: Date
        let amount: Decimal
        let method: PaymentMethod
        let notes: String
        let originPaymentID: UUID?
    }

    private struct AdvanceAllocationTarget {
        let jobID: UUID
        let jobTitle: String
        let date: Date
        let amount: Decimal
    }

    private struct BillingPaymentSource {
        let originID: UUID
        let date: Date
        let amount: Decimal
        let method: PaymentMethod
        let notes: String
    }

    static func subtotal(_ invoice: Invoice) -> Decimal {
        invoice.items.reduce(0) { $0 + ($1.quantity * $1.unitPrice) }
    }

    static func taxAmount(_ invoice: Invoice) -> Decimal {
        guard invoice.documentType.appliesTax else { return 0 }
        return subtotal(invoice) * invoice.taxRateSnapshot / 100
    }

    static func total(_ invoice: Invoice) -> Decimal {
        subtotal(invoice) + taxAmount(invoice)
    }

    static func paidAmount(_ invoice: Invoice) -> Decimal {
        invoice.payments.reduce(0) { $0 + $1.amount }
    }

    static func remainingAmount(_ invoice: Invoice) -> Decimal {
        max(0, total(invoice) - paidAmount(invoice))
    }

    static func billingSnapshot(for job: Job, allInvoices: [Invoice]) -> JobBillingSnapshot {
        let jobID = job.id
        let calculatedTotal = max(0, PricingService.financials(for: job).sellingPrice)
        let totalAmount = calculatedTotal > 0 ? calculatedTotal : max(0, job.totalAmount)
        var invoicedAmount: Decimal = 0
        var linkedInvoiceIds = Set<UUID>()

        for invoice in allInvoices where invoice.status != .cancelled && invoice.status != .draft {
            guard invoice.documentType == .invoice || invoice.documentType == .occasionalReceipt else {
                continue
            }
            let linkedAmount = invoice.items
                .filter { $0.linkedJobID == jobID }
                .reduce(Decimal(0)) { $0 + ($1.quantity * $1.unitPrice) }
            guard linkedAmount != 0 else { continue }
            invoicedAmount += linkedAmount
            linkedInvoiceIds.insert(invoice.id)
        }

        invoicedAmount = max(0, invoicedAmount)
        let remaining = max(totalAmount - invoicedAmount, 0)
        let status: BillingStatus
        if totalAmount > 0, remaining == 0 {
            status = .fatturato
        } else if invoicedAmount > 0, remaining > 0 {
            status = .parzialmenteFatturato
        } else {
            status = .daFatturare
        }

        return JobBillingSnapshot(
            totalAmount: totalAmount,
            invoicedAmount: invoicedAmount,
            remainingBillableAmount: remaining,
            billingStatus: status,
            linkedInvoiceIds: linkedInvoiceIds.sorted { $0.uuidString < $1.uuidString }
        )
    }

    static func reconcileBilling(for job: Job, allInvoices: [Invoice]) {
        let snapshot = billingSnapshot(for: job, allInvoices: allInvoices)
        job.totalAmount = snapshot.totalAmount
        job.invoicedAmount = snapshot.invoicedAmount
        job.billingStatus = snapshot.billingStatus
        job.linkedInvoiceIds = snapshot.linkedInvoiceIds
    }

    static func reconcileBilling(jobs: [Job], allInvoices: [Invoice]) {
        jobs.forEach { reconcileBilling(for: $0, allInvoices: allInvoices) }
    }

    static func isJobBillableByOwner(_ job: Job, allInvoices: [Invoice]) -> Bool {
        guard job.status != .cancelled else { return false }
        return billingSnapshot(for: job, allInvoices: allInvoices).remainingBillableAmount > 0
    }

    static func existingPayments(
        for job: Job,
        allInvoices: [Invoice],
        clientIncassi: [ClientIncasso]
    ) -> [ExistingJobPayment] {
        billingPaymentSources(for: job, allInvoices: allInvoices, clientIncassi: clientIncassi)
            .map {
                ExistingJobPayment(
                    id: $0.originID,
                    date: $0.date,
                    amount: $0.amount,
                    method: $0.method,
                    notes: $0.notes
                )
            }
    }

    static func existingPaymentsTotal(
        for job: Job,
        allInvoices: [Invoice],
        clientIncassi: [ClientIncasso]
    ) -> Decimal {
        existingPayments(for: job, allInvoices: allInvoices, clientIncassi: clientIncassi)
            .reduce(Decimal(0)) { $0 + $1.amount }
    }

    static func creditNotes(for invoice: Invoice, in allInvoices: [Invoice]) -> [Invoice] {
        allInvoices.filter {
            $0.isCreditNote
                && $0.status != .cancelled
                && $0.status != .draft
                && $0.sourceInvoice?.id == invoice.id
        }
    }

    static func creditNotesTotal(for invoice: Invoice, in allInvoices: [Invoice]) -> Decimal {
        creditNotes(for: invoice, in: allInvoices).reduce(0) { $0 + total($1) }
    }

    static func creditNotesSubtotal(for invoice: Invoice, in allInvoices: [Invoice]) -> Decimal {
        creditNotes(for: invoice, in: allInvoices).reduce(0) { $0 + subtotal($1) }
    }

    static func netTotal(_ invoice: Invoice, allInvoices: [Invoice]) -> Decimal {
        guard !invoice.isCreditNote else { return total(invoice) }
        return total(invoice) + creditNotesTotal(for: invoice, in: allInvoices)
    }

    static func remainingAmount(_ invoice: Invoice, allInvoices: [Invoice]) -> Decimal {
        guard !invoice.isCreditNote else { return 0 }
        return max(0, netTotal(invoice, allInvoices: allInvoices) - paidAmount(invoice))
    }

    static func refundAdjustmentAmount(for invoice: Invoice, allInvoices: [Invoice]) -> Decimal {
        guard !invoice.isCreditNote else { return 0 }
        return max(0, paidAmount(invoice) - netTotal(invoice, allInvoices: allInvoices))
    }

    static func hasFiscalDocument(_ job: Job) -> Bool {
        guard let invoice = job.invoice else { return false }
        return invoice.documentType.countsAsFiscalRevenue
    }

    static func accountCollectedAmount(for job: Job) -> Decimal {
        accountCollectedAmount(for: job, incassi: [])
    }

    static func accountCollectedAmount(for job: Job, incassi: [ClientIncasso]) -> Decimal {
        guard
            let account = job.invoice,
            account.documentType == .account
        else { return 0 }

        return accountPaymentAllocations(in: account, clientIncassi: incassi)
            .filter { $0.jobID == job.id }
            .reduce(Decimal(0)) { $0 + $1.amount }
    }

    static func jobCollectionStatus(_ job: Job, incassi: [ClientIncasso] = []) -> JobPaymentStatus {
        let paidAmount = if job.invoice?.documentType == .account {
            accountCollectedAmount(for: job, incassi: incassi)
        } else {
            ClientIncassoService.total(for: job, incassi: incassi)
        }
        return PricingService.paymentStatus(
            paidAmount: paidAmount,
            totalAmount: PricingService.financials(for: job).sellingPrice
        )
    }

    static func isJobReadyToDocument(_ job: Job, incassi: [ClientIncasso] = []) -> Bool {
        !hasFiscalDocument(job)
            && [.completed, .toInvoice, .paid].contains(job.status)
            && jobCollectionStatus(job, incassi: incassi) == .paid
    }

    static func isJobEligibleForAccount(_ job: Job) -> Bool {
        !hasFiscalDocument(job)
            && job.invoice?.documentType != .account
            && [.completed, .toInvoice].contains(job.status)
            && job.status != .cancelled
    }

    static func jobReceivableAmount(_ job: Job, incassi: [ClientIncasso] = []) -> Decimal {
        guard
            job.invoice == nil,
            [.completed, .toInvoice].contains(job.status),
            job.status != .cancelled
        else { return 0 }

        let total = PricingService.financials(for: job).sellingPrice
        guard jobCollectionStatus(job, incassi: incassi) != .paid else { return 0 }
        return max(0, total - ClientIncassoService.total(for: job, incassi: incassi))
    }

    static func accountAdvancePayments(for jobs: [Job], clientIncassi: [ClientIncasso]) -> [AccountAdvancePayment] {
        let targets = jobs.map {
            AdvanceAllocationTarget(
                jobID: $0.id,
                jobTitle: JobDisplay.title(for: $0),
                date: $0.date,
                amount: PricingService.financials(for: $0).sellingPrice
            )
        }
        let inputs = jobs.flatMap { job -> [AdvanceAllocationInput] in
            let jobIncassi = ClientIncassoService.incassi(for: job, in: clientIncassi)
            if !jobIncassi.isEmpty {
                return jobIncassi.map { incasso in
                    AdvanceAllocationInput(
                        id: "incasso-\(incasso.id.uuidString)",
                        preferredJobID: job.id,
                        date: incasso.date,
                        amount: incasso.amount,
                        method: incasso.method,
                        notes: incasso.notes,
                        originPaymentID: incasso.id
                    )
                }
            }

            guard job.paidAmount > 0, let method = job.paymentMethod, let date = job.paymentDate else {
                return []
            }
            return [
                AdvanceAllocationInput(
                    id: "legacy-\(job.id.uuidString)-\(date.timeIntervalSinceReferenceDate)",
                    preferredJobID: job.id,
                    date: date,
                    amount: job.paidAmount,
                    method: method,
                    notes: job.paymentNotes,
                    originPaymentID: nil
                )
            ]
        }

        return allocateAdvances(inputs, to: targets)
    }

    static func accountAdvanceTotal(for jobs: [Job], clientIncassi: [ClientIncasso]) -> Decimal {
        accountAdvancePayments(for: jobs, clientIncassi: clientIncassi).reduce(Decimal(0)) { $0 + $1.amount }
    }

    static func refreshedStatus(for invoice: Invoice, allInvoices: [Invoice] = [], now: Date = .now) -> InvoiceStatus {
        guard invoice.status != .cancelled else { return .cancelled }
        let total = allInvoices.isEmpty ? total(invoice) : netTotal(invoice, allInvoices: allInvoices)
        let paid = paidAmount(invoice)
        if invoice.isCreditNote {
            if invoice.status == .draft { return .draft }
            if invoice.status == .refunded { return .refunded }
            return invoice.sourceInvoice == nil ? .issued : .applied
        }
        if total <= 0 {
            return invoice.status == .draft ? .draft : .paid
        }
        if total > 0, paid >= total { return .paid }
        if paid > 0 { return .partiallyPaid }
        if invoice.dueDate < now { return .overdue }
        return invoice.status == .draft ? .draft : .issued
    }

    static func nextNumber(
        for year: Int,
        documentType: InvoiceDocumentType? = nil,
        invoices: [Invoice]
    ) -> Int {
        let matchingInvoices = invoices.filter { invoice in
            guard invoice.year == year else { return false }
            guard let documentType else { return true }
            return invoice.documentType == documentType
        }
        return (matchingInvoices.map(\.invoiceNumber).max() ?? 0) + 1
    }

    static func suggestedDocumentNumber(
        for year: Int,
        documentType: InvoiceDocumentType,
        invoices: [Invoice]
    ) -> String {
        let next = nextNumber(for: year, documentType: documentType, invoices: invoices)
        return "\(year)/\(String(format: "%03d", next))"
    }

    static func sequenceNumber(from documentNumber: String, fallback: Int) -> Int {
        let groups = documentNumber.split { !$0.isNumber }
        guard let lastGroup = groups.last, let value = Int(lastGroup) else {
            return fallback
        }
        return value
    }

    static func hasDuplicateDocumentNumber(
        _ documentNumber: String,
        year: Int,
        documentType: InvoiceDocumentType,
        invoices: [Invoice],
        ignoring ignoredID: UUID? = nil
    ) -> Bool {
        let cleanNumber = normalizedDocumentNumber(documentNumber)
        guard !cleanNumber.isEmpty else { return false }
        let parsedSequence = Int(documentNumber.split { !$0.isNumber }.last ?? "")

        return invoices.contains { invoice in
            guard invoice.id != ignoredID,
                  invoice.year == year,
                  invoice.documentType == documentType
            else { return false }

            if normalizedDocumentNumber(invoice.displayNumber) == cleanNumber {
                return true
            }

            let storedManualNumber = invoice.documentNumber.trimmingCharacters(in: .whitespacesAndNewlines)
            if !storedManualNumber.isEmpty {
                return normalizedDocumentNumber(storedManualNumber) == cleanNumber
            }

            return parsedSequence.map { invoice.invoiceNumber == $0 } ?? false
        }
    }

    @discardableResult
    static func createManualDraft(
        allInvoices: [Invoice],
        issuedOn: Date = .now,
        dueDays: Int = 30,
        taxRate: Decimal = 0,
        draftKind: String = "manual",
        context: ModelContext
    ) throws -> Invoice {
        let year = Calendar.current.component(.year, from: issuedOn)
        let invoice = Invoice(
            invoiceNumber: nextNumber(for: year, documentType: .invoice, invoices: allInvoices),
            year: year,
            documentNumber: suggestedDocumentNumber(for: year, documentType: .invoice, invoices: allInvoices),
            client: nil,
            dateIssued: issuedOn,
            dueDate: Calendar.current.date(byAdding: .day, value: dueDays, to: issuedOn) ?? issuedOn,
            status: .draft,
            draftKind: draftKind,
            documentType: .invoice,
            taxRateSnapshot: taxRate
        )
        context.insert(invoice)
        try context.save()
        GardenOpsLog.swiftData.debug("Invoice draft created id=\(invoice.id.uuidString, privacy: .public)")
        return invoice
    }

    static func isEmptyManualDraft(_ invoice: Invoice) -> Bool {
        guard invoice.status == .draft else { return false }
        return invoice.client == nil
            && invoice.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && invoice.sourceInvoice == nil
            && invoice.items.allSatisfy {
                $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    && $0.itemDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    && $0.unitPrice == 0
            }
            && invoice.payments.isEmpty
    }

    static func updateGeneratedInvoiceDraft(
        _ invoice: Invoice,
        client: Client?,
        jobs: [Job],
        amountsByJobID: [UUID: Decimal],
        issuedOn: Date,
        dueDays: Int,
        taxRate: Decimal,
        context: ModelContext
    ) throws {
        guard invoice.status == .draft else { return }
        let year = Calendar.current.component(.year, from: issuedOn)
        invoice.client = client
        invoice.documentType = .invoice
        invoice.year = year
        invoice.dateIssued = issuedOn
        invoice.dueDate = Calendar.current.date(byAdding: .day, value: dueDays, to: issuedOn) ?? issuedOn
        invoice.taxRateSnapshot = taxRate

        let existingByJobID = Dictionary(
            uniqueKeysWithValues: invoice.items.compactMap { item in
                item.linkedJobID.map { ($0, item) }
            }
        )
        var retainedIDs = Set<UUID>()
        invoice.items = jobs.map { job in
            let item = existingByJobID[job.id] ?? InvoiceItem(
                title: JobDisplay.title(for: job),
                unitPrice: 0,
                job: job,
                linkedJobID: job.id
            )
            if item.modelContext == nil { context.insert(item) }
            item.title = JobDisplay.title(for: job)
            item.itemDescription = [
                "Intervento del \(AppFormat.date(job.date))",
                job.jobDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            ].filter { !$0.isEmpty }.joined(separator: " · ")
            item.quantity = 1
            item.unitPrice = amountsByJobID[job.id] ?? 0
            item.job = job
            item.linkedJobID = job.id
            retainedIDs.insert(item.id)
            return item
        }
        for item in existingByJobID.values where !retainedIDs.contains(item.id) {
            context.delete(item)
        }
        try context.save()
        GardenOpsLog.swiftData.debug("Invoice draft saved id=\(invoice.id.uuidString, privacy: .public)")
    }

    static func updateManualDraft(
        _ invoice: Invoice,
        client: Client?,
        documentType: InvoiceDocumentType,
        documentNumber: String,
        description: String,
        amount: Decimal?,
        issuedOn: Date,
        dueDays: Int,
        taxRate: Decimal,
        sourceInvoice: Invoice?,
        notes: String,
        registerPayment: Bool,
        paymentDate: Date,
        paymentMethod: PaymentMethod?,
        context: ModelContext
    ) throws {
        guard invoice.status == .draft else { return }
        let year = Calendar.current.component(.year, from: issuedOn)
        invoice.client = client
        invoice.documentType = documentType
        invoice.documentNumber = documentNumber
        invoice.invoiceNumber = sequenceNumber(
            from: documentNumber,
            fallback: invoice.invoiceNumber
        )
        invoice.year = year
        invoice.dateIssued = issuedOn
        invoice.dueDate = documentType == .creditNote
            ? issuedOn
            : Calendar.current.date(byAdding: .day, value: dueDays, to: issuedOn) ?? issuedOn
        invoice.taxRateSnapshot = documentType.appliesTax ? taxRate : 0
        invoice.sourceInvoice = documentType == .creditNote ? sourceInvoice : nil
        invoice.notes = notes

        let line: InvoiceItem
        if let existing = invoice.items.first {
            line = existing
        } else {
            line = InvoiceItem(title: "", unitPrice: 0)
            context.insert(line)
            invoice.items.append(line)
        }
        line.title = description
        line.unitPrice = documentType == .creditNote ? -abs(amount ?? 0) : abs(amount ?? 0)
        for extra in invoice.items.dropFirst() {
            context.delete(extra)
        }
        invoice.items = [line]

        if registerPayment, documentType != .creditNote {
            let payment: Payment
            if let existing = invoice.payments.first {
                payment = existing
            } else {
                payment = Payment(invoice: invoice, client: client, amount: 0, method: .other)
                context.insert(payment)
                invoice.payments.append(payment)
            }
            payment.invoice = invoice
            payment.client = client
            payment.date = paymentDate
            payment.amount = abs(amount ?? 0)
            payment.method = paymentMethod ?? .other
            for extra in invoice.payments.dropFirst() {
                context.delete(extra)
            }
            invoice.payments = [payment]
        } else {
            for payment in invoice.payments {
                context.delete(payment)
            }
            invoice.payments = []
        }

        try context.save()
        GardenOpsLog.swiftData.debug("Invoice draft saved id=\(invoice.id.uuidString, privacy: .public)")
    }

    static func finalizeManualDraft(_ invoice: Invoice, context: ModelContext) throws {
        guard invoice.status == .draft else { return }
        invoice.status = invoice.documentType == .creditNote && invoice.sourceInvoice != nil ? .applied : .issued
        invoice.draftKindRaw = ""
        try context.save()
    }

    @discardableResult
    static func deleteManualDraft(
        _ invoice: Invoice,
        onlyIfEmpty: Bool,
        context: ModelContext
    ) throws -> Bool {
        guard invoice.status == .draft else { return false }
        guard !onlyIfEmpty || isEmptyManualDraft(invoice) else { return false }
        invoice.payments.forEach(context.delete)
        invoice.items.forEach(context.delete)
        context.delete(invoice)
        try context.save()
        return true
    }

    static func displayDescription(
        for documentType: InvoiceDocumentType,
        sourceInvoice: Invoice? = nil
    ) -> String {
        switch documentType {
        case .creditNote:
            if let sourceInvoice {
                return "Nota di credito \(sourceInvoice.displayNumber)"
            }
            return "Nota di credito"
        case .account:
            return "Conto"
        case .occasionalReceipt:
            return "Ricevuta"
        case .invoice:
            return "Fattura"
        }
    }

    @discardableResult
    static func generate(
        jobs: [Job],
        allInvoices: [Invoice],
        issuedOn: Date = .now,
        dueDays: Int = 30,
        taxRate: Decimal = 0,
        documentType: InvoiceDocumentType = .invoice,
        paymentDate: Date? = nil,
        paymentMethod: PaymentMethod? = nil,
        paymentNotes: String = "",
        clientIncassi: [ClientIncasso] = [],
        context: ModelContext
    ) throws -> Invoice {
        guard InvoiceDocumentType.jobGeneratedCases.contains(documentType) else {
            throw InvoiceServiceError.inactiveDocumentType
        }
        guard !jobs.isEmpty else { throw InvoiceServiceError.noJobs }
        guard let client = jobs.first?.client else { throw InvoiceServiceError.missingClient }
        guard jobs.allSatisfy({ $0.client?.id == client.id }) else {
            throw InvoiceServiceError.mixedClients
        }
        let jobsAreEligible = documentType == .account
            ? jobs.allSatisfy { isJobEligibleForAccount($0) }
            : jobs.allSatisfy { isJobReadyToDocument($0, incassi: clientIncassi) }
        guard jobsAreEligible else {
            throw InvoiceServiceError.ineligibleJobs
        }
        if paymentDate != nil, paymentMethod == nil {
            throw InvoiceServiceError.missingPaymentMethod
        }

        let year = Calendar.current.component(.year, from: issuedOn)
        let dueDate = if documentType == .occasionalReceipt {
            paymentDate ?? issuedOn
        } else {
            Calendar.current.date(byAdding: .day, value: dueDays, to: issuedOn) ?? issuedOn
        }
        let items = jobs.flatMap { documentItems(for: $0, documentType: documentType) }
        let invoice = Invoice(
            invoiceNumber: nextNumber(for: year, documentType: documentType, invoices: allInvoices),
            year: year,
            documentNumber: suggestedDocumentNumber(for: year, documentType: documentType, invoices: allInvoices),
            client: client,
            dateIssued: issuedOn,
            dueDate: dueDate,
            status: .issued,
            documentType: documentType,
            taxRateSnapshot: documentType.appliesTax ? taxRate : 0,
            items: items
        )
        context.insert(invoice)
        if documentType == .account {
            for advance in accountAdvancePayments(for: jobs, clientIncassi: clientIncassi) {
                let payment = Payment(
                    invoice: invoice,
                    client: client,
                    date: advance.date,
                    amount: advance.amount,
                    method: advance.method,
                    notes: advance.notes,
                    sourceType: .accountPayment,
                    originPaymentID: advance.originPaymentID
                )
                context.insert(payment)
                invoice.payments.append(payment)
            }
        } else {
            for job in jobs {
            let jobTotal = PricingService.financials(for: job).sellingPrice
            var remainingForJob = jobTotal
            let jobIncassi = ClientIncassoService.incassi(for: job, in: clientIncassi)
                .sorted { $0.date < $1.date }
            let accountPayments = accountPaymentAllocations(for: job, clientIncassi: clientIncassi)

            if jobIncassi.isEmpty && accountPayments.isEmpty {
                let amount = min(max(0, job.paidAmount), jobTotal)
                guard amount > 0 else { throw InvoiceServiceError.ineligibleJobs }
                guard let method = job.paymentMethod ?? paymentMethod else {
                    throw InvoiceServiceError.missingPaymentMethod
                }
                guard let date = job.paymentDate ?? paymentDate else {
                    throw InvoiceServiceError.missingPaymentDate
                }

                let payment = Payment(
                    invoice: invoice,
                    client: client,
                    date: date,
                    amount: amount,
                    method: method,
                    notes: job.paymentNotes.isEmpty ? paymentNotes : job.paymentNotes,
                    sourceType: .invoicePayment
                )
                context.insert(payment)
                invoice.payments.append(payment)
                job.paymentMethod = job.paymentMethod ?? method
                job.paymentDate = job.paymentDate ?? date
                if !paymentNotes.isEmpty, job.paymentNotes.isEmpty {
                    job.paymentNotes = paymentNotes
                }
                remainingForJob -= amount
            } else if !accountPayments.isEmpty {
                for accountPayment in accountPayments where remainingForJob > 0 {
                    let amount = min(max(0, accountPayment.amount), remainingForJob)
                    guard amount > 0 else { continue }
                    let payment = Payment(
                        invoice: invoice,
                        client: client,
                        date: accountPayment.date,
                        amount: amount,
                        method: accountPayment.method,
                        notes: accountPayment.notes,
                        sourceType: .invoicePayment,
                        originPaymentID: accountPayment.originPaymentID
                    )
                    context.insert(payment)
                    invoice.payments.append(payment)
                    remainingForJob -= amount
                }
                if let latest = accountPayments.sorted(by: { $0.date > $1.date }).first {
                    job.paymentMethod = latest.method
                    job.paymentDate = latest.date
                    job.paymentNotes = latest.notes
                }
            } else {
                for incasso in jobIncassi where remainingForJob > 0 {
                    let amount = min(max(0, incasso.amount), remainingForJob)
                    guard amount > 0 else { continue }
                    let payment = Payment(
                        invoice: invoice,
                        client: client,
                        date: incasso.date,
                        amount: amount,
                        method: incasso.method,
                        notes: incasso.notes,
                        sourceType: .invoicePayment,
                        originPaymentID: incasso.id
                    )
                    context.insert(payment)
                    invoice.payments.append(payment)
                    remainingForJob -= amount
                }
                if let latest = jobIncassi.sorted(by: { $0.date > $1.date }).first {
                    job.paymentMethod = latest.method
                    job.paymentDate = latest.date
                    job.paymentNotes = latest.notes
                }
            }
            guard remainingForJob <= 0 else { throw InvoiceServiceError.ineligibleJobs }
            }
        }
        invoice.status = refreshedStatus(for: invoice)
        jobs.forEach {
            $0.invoice = invoice
            $0.paymentStatus = jobCollectionStatus($0, incassi: clientIncassi)
            if documentType == .account {
                $0.status = invoice.status == .paid ? .toInvoice : .completed
            } else {
                $0.status = invoice.status == .paid ? .paid : .invoiced
            }
            $0.updatedAt = .now
        }
        return invoice
    }

    @discardableResult
    static func generateBillingInvoice(
        jobs: [Job],
        amountsByJobID: [UUID: Decimal],
        allInvoices: [Invoice],
        issuedOn: Date = .now,
        dueDays: Int = 30,
        taxRate: Decimal = 0,
        clientIncassi: [ClientIncasso] = [],
        existingDraft: Invoice? = nil,
        context: ModelContext
    ) throws -> Invoice {
        guard !jobs.isEmpty else { throw InvoiceServiceError.noJobs }
        guard let client = jobs.first?.client else { throw InvoiceServiceError.missingClient }
        guard jobs.allSatisfy({ $0.client?.id == client.id }) else {
            throw InvoiceServiceError.mixedClients
        }

        var resolvedAmounts: [UUID: Decimal] = [:]
        for job in jobs {
            let title = JobDisplay.title(for: job)
            let snapshot = billingSnapshot(for: job, allInvoices: allInvoices)
            let amount = amountsByJobID[job.id] ?? snapshot.remainingBillableAmount
            guard job.status != .cancelled, amount > 0, amount <= snapshot.remainingBillableAmount else {
                throw InvoiceServiceError.invalidBillingAmount(
                    job: title,
                    remaining: snapshot.remainingBillableAmount
                )
            }
            resolvedAmounts[job.id] = amount
        }

        let year = Calendar.current.component(.year, from: issuedOn)
        let dueDate = Calendar.current.date(byAdding: .day, value: dueDays, to: issuedOn) ?? issuedOn
        let items = jobs.map { job in
            let description = [
                "Intervento del \(AppFormat.date(job.date))",
                job.jobDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            ]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
            return InvoiceItem(
                title: JobDisplay.title(for: job),
                itemDescription: description,
                unitPrice: resolvedAmounts[job.id] ?? 0,
                job: job,
                linkedJobID: job.id
            )
        }
        let invoice: Invoice
        if let existingDraft, existingDraft.status == .draft {
            existingDraft.items.forEach(context.delete)
            existingDraft.invoiceNumber = sequenceNumber(
                from: existingDraft.documentNumber,
                fallback: existingDraft.invoiceNumber
            )
            existingDraft.year = year
            existingDraft.client = client
            existingDraft.dateIssued = issuedOn
            existingDraft.dueDate = dueDate
            existingDraft.documentType = .invoice
            existingDraft.taxRateSnapshot = taxRate
            existingDraft.items = items
            items.forEach(context.insert)
            invoice = existingDraft
        } else {
            invoice = Invoice(
                invoiceNumber: nextNumber(for: year, documentType: .invoice, invoices: allInvoices),
                year: year,
                documentNumber: suggestedDocumentNumber(for: year, documentType: .invoice, invoices: allInvoices),
                client: client,
                dateIssued: issuedOn,
                dueDate: dueDate,
                status: .issued,
                documentType: .invoice,
                taxRateSnapshot: taxRate,
                items: items
            )
            context.insert(invoice)
        }
        invoice.status = .issued
        invoice.draftKindRaw = ""

        let selectedJobIDs = Set(jobs.map(\.id))
        let linkedHistoricalAccounts = allInvoices.filter { historicalAccount in
            historicalAccount.documentType == .account
                && historicalAccount.status != .cancelled
                && historicalAccount.status != .draft
                && historicalAccount.items.contains { item in
                    item.linkedJobID.map(selectedJobIDs.contains) == true
                }
        }
        invoice.linkedInvoiceIds = linkedHistoricalAccounts.map(\.id)
        for historicalAccount in linkedHistoricalAccounts {
            historicalAccount.linkedInvoiceIds = historicalAccount.linkedInvoiceIds + [invoice.id]
        }

        var transferredByOrigin: [UUID: Decimal] = [:]
        for existingInvoice in allInvoices where existingInvoice.status != .cancelled && existingInvoice.status != .draft {
            guard existingInvoice.documentType == .invoice || existingInvoice.documentType == .occasionalReceipt else {
                continue
            }
            for payment in existingInvoice.payments {
                guard let originID = payment.originPaymentID else { continue }
                transferredByOrigin[originID, default: 0] += payment.amount
            }
        }
        for job in jobs {
            var amountToTransfer = resolvedAmounts[job.id] ?? 0
            for source in billingPaymentSources(
                for: job,
                allInvoices: allInvoices,
                clientIncassi: clientIncassi
            ) where amountToTransfer > 0 {
                let alreadyTransferred = transferredByOrigin[source.originID, default: 0]
                let available = max(source.amount - alreadyTransferred, 0)
                let amount = min(available, amountToTransfer)
                guard amount > 0 else { continue }
                let payment = Payment(
                    invoice: invoice,
                    client: client,
                    date: source.date,
                    amount: amount,
                    method: source.method,
                    notes: source.notes,
                    sourceType: .invoicePayment,
                    originPaymentID: source.originID
                )
                context.insert(payment)
                invoice.payments.append(payment)
                transferredByOrigin[source.originID, default: 0] += amount
                amountToTransfer -= amount
            }
        }
        invoice.status = refreshedStatus(for: invoice)

        // The invoice and its line links are the source of truth. Persist them before
        // updating the denormalized billing counters on each intervention.
        try context.save()

        let invoicesIncludingNew = allInvoices.contains(where: { $0.id == invoice.id })
            ? allInvoices
            : allInvoices + [invoice]
        for job in jobs {
            job.invoice = invoice
            reconcileBilling(for: job, allInvoices: invoicesIncludingNew)
            job.updatedAt = .now
        }
        try context.save()
        return invoice
    }

    private static func billingPaymentSources(
        for job: Job,
        allInvoices: [Invoice],
        clientIncassi: [ClientIncasso]
    ) -> [BillingPaymentSource] {
        var sources = ClientIncassoService.incassi(for: job, in: clientIncassi).map {
            BillingPaymentSource(
                originID: $0.id,
                date: $0.date,
                amount: $0.amount,
                method: $0.method,
                notes: $0.notes
            )
        }

        sources += allInvoices
            .filter {
                $0.documentType == .account
                    && $0.status != .cancelled
                    && $0.status != .draft
                    && $0.items.contains { $0.linkedJobID == job.id }
            }
            .flatMap { account in
                accountPaymentAllocations(in: account, clientIncassi: clientIncassi)
                    .filter { $0.jobID == job.id }
                    .compactMap {
                        guard let originID = $0.originPaymentID else { return nil }
                        return BillingPaymentSource(
                            originID: originID,
                            date: $0.date,
                            amount: $0.amount,
                            method: $0.method,
                            notes: $0.notes
                        )
                    }
            }
        if sources.isEmpty,
           job.paidAmount > 0,
           let method = job.paymentMethod,
           let date = job.paymentDate {
            sources.append(BillingPaymentSource(
                originID: job.id,
                date: date,
                amount: job.paidAmount,
                method: method,
                notes: job.paymentNotes
            ))
        }

        var uniqueByOrigin: [UUID: BillingPaymentSource] = [:]
        for source in sources.sorted(by: { $0.date < $1.date }) {
            if let existing = uniqueByOrigin[source.originID] {
                if source.amount > existing.amount {
                    uniqueByOrigin[source.originID] = source
                }
            } else {
                uniqueByOrigin[source.originID] = source
            }
        }
        return uniqueByOrigin.values.sorted {
            if $0.date == $1.date { return $0.originID.uuidString < $1.originID.uuidString }
            return $0.date < $1.date
        }
    }

    @discardableResult
    static func createManualDocument(
        client: Client,
        documentType: InvoiceDocumentType,
        documentNumber: String,
        description: String,
        amount: Decimal,
        allInvoices: [Invoice],
        issuedOn: Date = .now,
        dueDays: Int = 30,
        taxRate: Decimal = 0,
        sourceInvoice: Invoice? = nil,
        notes: String = "",
        paymentDate: Date? = nil,
        paymentMethod: PaymentMethod? = nil,
        paymentNotes: String = "",
        context: ModelContext
    ) throws -> Invoice {
        guard documentType == .invoice || documentType == .creditNote else {
            throw InvoiceServiceError.inactiveDocumentType
        }
        let cleanDescription = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard amount > 0 else { throw InvoiceServiceError.invalidAmount }
        let cleanNumber = documentNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanNumber.isEmpty else { throw InvoiceServiceError.missingDocumentNumber }
        if paymentDate != nil, paymentMethod == nil {
            throw InvoiceServiceError.missingPaymentMethod
        }

        let year = Calendar.current.component(.year, from: issuedOn)
        let sequenceNumber = sequenceNumber(
            from: cleanNumber,
            fallback: nextNumber(for: year, documentType: documentType, invoices: allInvoices)
        )
        let dueDate = if documentType == .occasionalReceipt || documentType == .creditNote {
            paymentDate ?? issuedOn
        } else {
            Calendar.current.date(byAdding: .day, value: dueDays, to: issuedOn) ?? issuedOn
        }
        let displayTitle = cleanDescription.isEmpty
            ? displayDescription(for: documentType, sourceInvoice: sourceInvoice)
            : cleanDescription
        let signedAmount = documentType == .creditNote ? -abs(amount) : amount
        let invoice = Invoice(
            invoiceNumber: sequenceNumber,
            year: year,
            documentNumber: cleanNumber,
            client: client,
            dateIssued: issuedOn,
            dueDate: dueDate,
            status: documentType == .creditNote && sourceInvoice != nil ? .applied : .issued,
            notes: notes,
            documentType: documentType,
            taxRateSnapshot: documentType.appliesTax ? taxRate : 0,
            isCreditNote: documentType == .creditNote,
            sourceInvoice: sourceInvoice,
            items: [
                InvoiceItem(
                    title: displayTitle,
                    itemDescription: "",
                    unitPrice: signedAmount
                )
            ]
        )
        context.insert(invoice)

        if documentType != .creditNote, let paymentDate {
            guard let paymentMethod else { throw InvoiceServiceError.missingPaymentMethod }
            let payment = Payment(
                invoice: invoice,
                client: client,
                date: paymentDate,
                amount: total(invoice),
                method: paymentMethod,
                notes: paymentNotes
            )
            context.insert(payment)
            invoice.payments.append(payment)
            invoice.status = .paid
        }

        return invoice
    }

    @discardableResult
    static func createCreditNote(
        for source: Invoice,
        documentNumber: String,
        amount: Decimal,
        reason: String = "",
        allInvoices: [Invoice],
        issuedOn: Date = .now,
        context: ModelContext
    ) throws -> Invoice {
        guard amount > 0 else { throw InvoiceServiceError.invalidPayment }
        let year = Calendar.current.component(.year, from: issuedOn)
        let cleanNumber = documentNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanNumber.isEmpty else { throw InvoiceServiceError.missingDocumentNumber }
        let sequenceNumber = sequenceNumber(
            from: cleanNumber,
            fallback: nextNumber(for: year, documentType: .creditNote, invoices: allInvoices)
        )
        let cleanReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        let item = InvoiceItem(
            title: cleanReason.isEmpty ? "Nota di credito fattura \(source.displayNumber)" : cleanReason,
            itemDescription: cleanReason.isEmpty ? source.notes : "",
            unitPrice: -amount
        )
        let creditNote = Invoice(
            invoiceNumber: sequenceNumber,
            year: year,
            documentNumber: cleanNumber,
            client: source.client,
            dateIssued: issuedOn,
            dueDate: issuedOn,
            status: .applied,
            notes: "Riferimento fattura \(source.displayNumber)",
            documentType: .creditNote,
            taxRateSnapshot: source.taxRateSnapshot,
            isCreditNote: true,
            sourceInvoice: source,
            items: [item]
        )
        context.insert(creditNote)
        return creditNote
    }

    @discardableResult
    static func addPayment(
        amount: Decimal,
        method: PaymentMethod,
        date: Date,
        notes: String,
        to invoice: Invoice,
        allInvoices: [Invoice] = [],
        clientIncassi: [ClientIncasso] = [],
        allJobs: [Job] = [],
        context: ModelContext
    ) throws -> Payment {
        guard amount > 0 else { throw InvoiceServiceError.invalidPayment }
        let remaining = allInvoices.isEmpty
            ? remainingAmount(invoice)
            : remainingAmount(invoice, allInvoices: allInvoices)
        guard amount <= remaining else { throw InvoiceServiceError.overpayment(remaining: remaining) }

        let payment = Payment(
            invoice: invoice,
            client: invoice.client,
            date: date,
            amount: amount,
            method: method,
            notes: notes,
            sourceType: invoice.documentType == .account ? .accountPayment : .invoicePayment
        )
        context.insert(payment)
        invoice.payments.append(payment)
        invoice.status = refreshedStatus(for: invoice, allInvoices: allInvoices)

        let jobsByID = Dictionary(uniqueKeysWithValues: allJobs.map { ($0.id, $0) })
        let linkedJobs = Set(invoice.items.compactMap(\.linkedJobID)).compactMap { jobsByID[$0] }
        if invoice.documentType == .account {
            linkedJobs.forEach {
                $0.status = invoice.status == .paid ? .toInvoice : .completed
                $0.paymentStatus = jobCollectionStatus($0, incassi: clientIncassi)
                $0.updatedAt = .now
            }
        } else if invoice.status == .paid {
            linkedJobs.forEach {
                $0.status = .paid
                $0.paymentStatus = jobCollectionStatus($0)
                $0.updatedAt = .now
            }
        }
        return payment
    }

    static func customerCostItems(for job: Job) -> [InvoiceItem] {
        let financials = PricingService.financials(for: job)
        var items = calculatedDocumentItems(for: job, financials: financials)
        let calculatedTotal = items.reduce(Decimal(0)) { $0 + ($1.quantity * $1.unitPrice) }

        if job.pricingMode == .fixed, calculatedTotal > 0 {
            let adjustment = financials.sellingPrice - calculatedTotal
            if adjustment != 0 {
                items.append(InvoiceItem(
                    title: "\(JobDisplay.title(for: job)) - Adeguamento prezzo concordato",
                    itemDescription: "Differenza tra voci calcolate e prezzo concordato con il cliente.",
                    unitPrice: adjustment,
                    job: job,
                    linkedJobID: job.id
                ))
            }
            return items
        }

        if items.isEmpty {
            return [
                InvoiceItem(
                    title: job.pricingMode == .fixed
                        ? "\(JobDisplay.title(for: job)) - Prezzo concordato"
                        : JobDisplay.title(for: job),
                    itemDescription: job.jobDescription,
                    unitPrice: financials.sellingPrice,
                    job: job,
                    linkedJobID: job.id
                )
            ]
        }
        return items
    }

    private static func documentItems(for job: Job, documentType: InvoiceDocumentType) -> [InvoiceItem] {
        customerCostItems(for: job)
    }

    private static func calculatedDocumentItems(for job: Job, financials: JobFinancials) -> [InvoiceItem] {
        var items: [InvoiceItem] = []
        if financials.laborCharge > 0 {
            items.append(InvoiceItem(
                title: "\(JobDisplay.title(for: job)) - Manodopera/servizio",
                itemDescription: jobLineDescription(for: job),
                unitPrice: financials.laborCharge,
                job: job,
                linkedJobID: job.id
            ))
        }
        for expense in job.expenses where expense.isBillable {
            let charge = PricingService.expenseCharge(expense)
            guard charge > 0 else { continue }
            items.append(InvoiceItem(
                title: "\(JobDisplay.title(for: job)) - \(expense.category.title)",
                itemDescription: expense.expenseDescription,
                unitPrice: charge,
                job: job,
                linkedJobID: job.id
            ))
        }
        for usage in job.equipmentUsages where usage.hourlyChargeSnapshot > 0 && usage.hours > 0 {
            items.append(InvoiceItem(
                title: "\(JobDisplay.title(for: job)) - \(usage.displayName)",
                itemDescription: equipmentDescription(for: usage),
                quantity: usage.hours,
                unitPrice: usage.hourlyChargeSnapshot,
                job: job,
                linkedJobID: job.id
            ))
        }
        return items
    }

    private static func jobLineDescription(for job: Job) -> String {
        [
            job.serviceType.map { "Servizio: \($0.name)" } ?? "",
            job.jobDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        ]
        .filter { !$0.isEmpty }
        .joined(separator: "\n")
    }

    private static func equipmentDescription(for usage: EquipmentUsage) -> String {
        let quantity = AppFormat.number(usage.hours)
        let label = usage.hours == 1
            ? usage.billingUnitSnapshot.singularQuantityLabel
            : usage.billingUnitSnapshot.quantityLabel
        return "\(usage.billingUnitSnapshot.title): \(quantity) \(label.lowercased()) × \(AppFormat.currency(usage.hourlyChargeSnapshot))"
    }

    private static func normalizedDocumentNumber(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")
            .lowercased()
    }

    private static func accountPaymentAllocations(
        for job: Job,
        clientIncassi: [ClientIncasso]
    ) -> [(date: Date, amount: Decimal, method: PaymentMethod, notes: String, originPaymentID: UUID?)] {
        guard
            let account = job.invoice,
            account.documentType == .account
        else { return [] }

        return accountPaymentAllocations(in: account, clientIncassi: clientIncassi)
            .filter { $0.jobID == job.id }
            .map { allocation in
                (
                    date: allocation.date,
                    amount: allocation.amount,
                    method: allocation.method,
                    notes: allocation.notes.isEmpty ? "Incasso da conto \(account.displayNumber)." : allocation.notes,
                    originPaymentID: allocation.originPaymentID
                )
            }
    }

    private static func accountPaymentAllocations(
        in account: Invoice,
        clientIncassi: [ClientIncasso]
    ) -> [AccountAdvancePayment] {
        var totalsByJobID: [UUID: Decimal] = [:]
        var titlesByJobID: [UUID: String] = [:]
        for item in account.items {
            guard let jobID = item.linkedJobID else { continue }
            totalsByJobID[jobID, default: 0] += item.quantity * item.unitPrice
            let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !title.isEmpty, titlesByJobID[jobID] == nil {
                titlesByJobID[jobID] = title
            }
        }

        let targets = totalsByJobID.map { jobID, amount in
            AdvanceAllocationTarget(
                jobID: jobID,
                jobTitle: titlesByJobID[jobID] ?? "Intervento",
                date: account.dateIssued,
                amount: amount
            )
        }
        let sourceJobByPaymentID = Dictionary(
            uniqueKeysWithValues: clientIncassi.compactMap { incasso in
                incasso.linkedJobID.map { (incasso.id, $0) }
            }
        )
        let inputs = account.payments.map { payment in
            AdvanceAllocationInput(
                id: "conto-\(payment.id.uuidString)",
                preferredJobID: payment.originPaymentID.flatMap { sourceJobByPaymentID[$0] },
                date: payment.date,
                amount: payment.amount,
                method: payment.method,
                notes: payment.notes,
                originPaymentID: payment.originPaymentID ?? payment.id
            )
        }
        return allocateAdvances(inputs, to: targets)
    }

    private static func allocateAdvances(
        _ inputs: [AdvanceAllocationInput],
        to targets: [AdvanceAllocationTarget]
    ) -> [AccountAdvancePayment] {
        let orderedTargets = targets
            .filter { $0.amount > 0 }
            .sorted {
                if $0.date == $1.date { return $0.jobID.uuidString < $1.jobID.uuidString }
                return $0.date < $1.date
            }
        var remainingByJobID = Dictionary(
            uniqueKeysWithValues: orderedTargets.map { ($0.jobID, max(0, $0.amount)) }
        )
        let orderedInputs = inputs
            .filter { $0.amount > 0 }
            .sorted {
                if $0.date == $1.date { return $0.id < $1.id }
                return $0.date < $1.date
            }
        var allocations: [AccountAdvancePayment] = []

        for input in orderedInputs {
            var remainingPayment = max(0, input.amount)
            let preferredIndex = input.preferredJobID.flatMap { preferredID in
                orderedTargets.firstIndex { $0.jobID == preferredID }
            }
            let allocationOrder: [AdvanceAllocationTarget]
            if let preferredIndex {
                allocationOrder = Array(orderedTargets[preferredIndex...]) + Array(orderedTargets[..<preferredIndex])
            } else {
                allocationOrder = orderedTargets
            }

            for target in allocationOrder where remainingPayment > 0 {
                let available = remainingByJobID[target.jobID, default: 0]
                guard available > 0 else { continue }
                let amount = min(remainingPayment, available)
                allocations.append(
                    AccountAdvancePayment(
                        id: "\(input.id)-\(target.jobID.uuidString)",
                        jobID: target.jobID,
                        jobTitle: target.jobTitle,
                        date: input.date,
                        amount: amount,
                        method: input.method,
                        notes: input.notes,
                        originPaymentID: input.originPaymentID
                    )
                )
                remainingPayment -= amount
                remainingByJobID[target.jobID] = available - amount
            }
        }

        return allocations.sorted {
            if $0.date == $1.date { return $0.id < $1.id }
            return $0.date < $1.date
        }
    }
}

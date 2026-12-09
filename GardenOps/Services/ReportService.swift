import Foundation

struct ExpenseReportItem: Identifiable {
    let category: ExpenseCategory
    let amount: Decimal

    var id: String { category.rawValue }
}

struct ClientReportItem: Identifiable {
    let clientID: UUID
    let clientName: String
    let workValue: Decimal
    let cost: Decimal
    let profit: Decimal

    var id: UUID { clientID }
    var marginPercentage: Decimal {
        guard workValue > 0 else { return 0 }
        return profit / workValue * 100
    }
}

struct MonthlyReport {
    let jobs: Int
    let completedJobs: Int
    let plannedJobs: Int
    let workValue: Decimal
    let realWorkValue: Decimal
    let invoiced: Decimal
    let invoiceCollected: Decimal
    let pendingInvoiceCollected: Decimal
    let collected: Decimal
    let laborCost: Decimal
    let materialCost: Decimal
    let businessCost: Decimal
    let totalCost: Decimal
    let profit: Decimal
    let marginPercentage: Decimal
    let plannedValue: Decimal
    let plannedCost: Decimal
    let plannedProfit: Decimal
    let plannedMarginPercentage: Decimal
    let laborHours: Decimal
    let averageJobValue: Decimal
    let paid: Decimal
    let unpaid: Decimal
    let receivables: Decimal
    let overdueAmount: Decimal
    let overdueInvoices: Int
    let jobsToInvoice: Int
    let toInvoiceValue: Decimal
    let pendingInvoiceFundSpent: Decimal
    let pendingInvoiceFundAvailable: Decimal
    let expenseBreakdown: [ExpenseReportItem]
    let topClients: [ClientReportItem]
    let workerAccounting: [WorkerReportItem]
    let collaboratorBalance: Decimal

    // Compatibilità con la panoramica esistente.
    var revenue: Decimal { invoiced }
    var expenses: Decimal { materialCost + businessCost }
}

struct PendingDocumentationFundSummary {
    let collected: Decimal
    let spent: Decimal
    let available: Decimal
}

struct CashBasisPaymentRow: Identifiable {
    let id: String
    let invoiceID: UUID
    let invoiceNumber: String
    let clientName: String
    let invoiceYear: Int
    let invoiceDate: Date
    let paymentDate: Date
    let amount: Decimal
    let remainingAmount: Decimal
    let status: InvoiceStatus
}

struct CashBasisInvoiceRow: Identifiable {
    let id: UUID
    let invoiceNumber: String
    let clientName: String
    let invoiceYear: Int
    let invoiceDate: Date
    let totalAmount: Decimal
    let remainingAmount: Decimal
    let status: InvoiceStatus
}

struct CashBasisCreditNoteRow: Identifiable {
    let id: UUID
    let documentNumber: String
    let clientName: String
    let issueDate: Date
    let amount: Decimal
    let linkedInvoiceNumber: String?
    let status: InvoiceStatus
    let isRefundAdjustment: Bool
}

struct CashBasisPreviousYearGroup: Identifiable {
    let id: String
    let title: String
    let sortOrder: Int
    let rows: [CashBasisPaymentRow]

    var total: Decimal {
        rows.reduce(0) { $0 + $1.amount }
    }
}

struct CashBasisYearReport {
    let year: Int
    let issuedInvoicesTotal: Decimal
    let issuedCreditNotesTotal: Decimal
    let issuedInvoicesNetTotal: Decimal
    let collectedFromCurrentYearInvoices: Decimal
    let collectedFromPreviousYearInvoices: Decimal
    let totalCollectedFiscal: Decimal
    let openCreditsCurrentYear: Decimal
    let openCreditsPreviousYears: Decimal
    let openCreditsTotal: Decimal
    let issuedInvoiceRows: [CashBasisInvoiceRow]
    let currentYearPaymentRows: [CashBasisPaymentRow]
    let previousYearGroups: [CashBasisPreviousYearGroup]
    let openCurrentYearRows: [CashBasisInvoiceRow]
    let openPreviousYearRows: [CashBasisInvoiceRow]
    let creditNoteRows: [CashBasisCreditNoteRow]
}

enum ReportService {
    static func pendingDocumentationFund(
        jobs: [Job],
        clientIncassi: [ClientIncasso] = [],
        expenses: [Expense] = [],
        invoices: [Invoice] = [],
        supplierBills: [SupplierBill] = [],
        workerPayments: [WorkerPayment] = [],
        workDays: [CollaboratorWorkDay] = [],
        dateInterval: DateInterval? = nil
    ) -> PendingDocumentationFundSummary {
        func isInScope(_ date: Date) -> Bool {
            guard let dateInterval else { return true }
            return date >= dateInterval.start && date < dateInterval.end
        }

        let scopedClientIncassi = clientIncassi.filter { isInScope($0.date) }
        let scopedJobs = jobs.filter { isInScope($0.paymentDate ?? $0.date) }
        let clientIncassoIDs = Set(clientIncassi.map(\.id))
        let jobsByID = Dictionary(uniqueKeysWithValues: jobs.map { ($0.id, $0) })

        let undocumentedClientIncassi = scopedClientIncassi
            .filter { incasso in
                guard
                    let linkedJobID = incasso.linkedJobID,
                    let job = jobsByID[linkedJobID]
                else { return false }
                return !InvoiceService.hasFiscalDocument(job) && job.status != .cancelled
            }
            .reduce(Decimal(0)) { $0 + max(0, $1.amount) }

        let legacyUndocumentedClientIncassi = scopedJobs
            .filter { job in
                guard !InvoiceService.hasFiscalDocument(job), job.status != .cancelled else { return false }
                guard job.invoice?.documentType != .account else { return false }
                return ClientIncassoService.incassi(for: job, in: clientIncassi).isEmpty
            }
            .reduce(Decimal(0)) { total, job in
                let financials = PricingService.financials(for: job, allJobs: jobs, workDays: workDays)
                return total + min(max(0, job.paidAmount), financials.sellingPrice)
            }

        let accountDocumentCollected = invoices
            .filter { account in
                guard account.documentType == .account, account.status != .cancelled else { return false }
                let linkedJobIDs = Set(account.items.compactMap(\.linkedJobID))
                let linkedJobs = linkedJobIDs.compactMap { jobsByID[$0] }
                return linkedJobs.isEmpty || linkedJobs.contains { !InvoiceService.hasFiscalDocument($0) }
            }
            .flatMap(\.payments)
            .filter { isInScope($0.date) }
            .reduce(Decimal(0)) { total, payment in
                if let originPaymentID = payment.originPaymentID,
                   clientIncassoIDs.contains(originPaymentID) {
                    return total
                }
                return total + max(0, payment.amount)
            }

        let collected = undocumentedClientIncassi + legacyUndocumentedClientIncassi + accountDocumentCollected
        let spent = expenses
            .filter { $0.fundingSource == .pendingInvoiceReceipts && isInScope($0.date) }
            .reduce(0) { $0 + $1.rawCost }
            + supplierBills
                .filter { bill in
                    bill.status == .paid
                        && bill.fundingSource == .pendingInvoiceReceipts
                        && isInScope(bill.paidOn ?? bill.date)
                }
                .reduce(0) { $0 + $1.amount }
            + workerPayments
                .filter { $0.fundingSource == .pendingInvoiceReceipts && isInScope($0.date) }
                .reduce(0) { $0 + $1.amount }

        return PendingDocumentationFundSummary(
            collected: collected,
            spent: spent,
            available: collected - spent
        )
    }

    static func cashBasisYear(
        _ year: Int,
        invoices: [Invoice],
        calendar: Calendar = .current
    ) -> CashBasisYearReport {
        let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) ?? Date.distantPast
        let nextYearStart = calendar.date(from: DateComponents(year: year + 1, month: 1, day: 1)) ?? Date.distantFuture
        let referenceDate = nextYearStart.addingTimeInterval(-1)

        func isInSelectedYear(_ date: Date) -> Bool {
            date >= start && date < nextYearStart
        }

        func invoiceYear(_ invoice: Invoice) -> Int {
            calendar.component(.year, from: invoice.dateIssued)
        }

        func isFiscalInvoice(_ invoice: Invoice) -> Bool {
            invoice.documentType == .invoice
                && !invoice.isCreditNote
                && invoice.status != .cancelled
                && invoice.status != .draft
        }

        func statusAsOf(_ invoice: Invoice) -> InvoiceStatus {
            guard invoice.status != .cancelled else { return .cancelled }
            let remaining = remainingAmount(of: invoice, at: referenceDate, allInvoices: invoices)
            let paid = invoice.payments
                .filter { $0.date <= referenceDate }
                .reduce(Decimal(0)) { $0 + $1.amount }
            if remaining <= 0 { return invoice.status == .draft ? .draft : .paid }
            if paid > 0 { return .partiallyPaid }
            if invoice.dueDate < referenceDate { return .overdue }
            return invoice.status == .draft ? .draft : .issued
        }

        func invoiceRow(_ invoice: Invoice) -> CashBasisInvoiceRow {
            CashBasisInvoiceRow(
                id: invoice.id,
                invoiceNumber: invoice.displayNumber,
                clientName: invoice.client?.name ?? "Cliente",
                invoiceYear: invoiceYear(invoice),
                invoiceDate: invoice.dateIssued,
                totalAmount: InvoiceService.netTotal(invoice, allInvoices: invoices),
                remainingAmount: remainingAmount(of: invoice, at: referenceDate, allInvoices: invoices),
                status: statusAsOf(invoice)
            )
        }

        let fiscalInvoices = invoices.filter(isFiscalInvoice)
        let issuedInvoices = fiscalInvoices
            .filter { isInSelectedYear($0.dateIssued) }
            .sorted { $0.dateIssued > $1.dateIssued }
        let issuedInvoiceRows = issuedInvoices.map(invoiceRow)
        let issuedInvoicesTotal = issuedInvoices.reduce(Decimal(0)) { $0 + InvoiceService.total($1) }

        let creditNotesInYear = invoices
            .filter { $0.isCreditNote && $0.status != .cancelled && $0.status != .draft && isInSelectedYear($0.dateIssued) }
            .sorted { $0.dateIssued > $1.dateIssued }
        let issuedCreditNotesTotal = creditNotesInYear.reduce(Decimal(0)) { $0 + InvoiceService.total($1) }
        let creditNoteRows = creditNotesInYear.map { note in
            let source = note.sourceInvoice
            let refundAmount = source.map { InvoiceService.refundAdjustmentAmount(for: $0, allInvoices: invoices) } ?? 0
            return CashBasisCreditNoteRow(
                id: note.id,
                documentNumber: note.displayNumber,
                clientName: note.client?.name ?? "Cliente",
                issueDate: note.dateIssued,
                amount: InvoiceService.total(note),
                linkedInvoiceNumber: source?.displayNumber,
                status: InvoiceService.refreshedStatus(for: note, allInvoices: invoices, now: referenceDate),
                isRefundAdjustment: refundAmount > 0 || note.status == .refunded
            )
        }

        let paymentRows = fiscalInvoices.flatMap { invoice in
            invoice.payments
                .filter { isInSelectedYear($0.date) }
                .sorted { $0.date > $1.date }
                .map { payment in
                    CashBasisPaymentRow(
                        id: "\(invoice.id.uuidString)-\(payment.id.uuidString)",
                        invoiceID: invoice.id,
                        invoiceNumber: invoice.displayNumber,
                        clientName: invoice.client?.name ?? "Cliente",
                        invoiceYear: invoiceYear(invoice),
                        invoiceDate: invoice.dateIssued,
                        paymentDate: payment.date,
                        amount: payment.amount,
                        remainingAmount: remainingAmount(of: invoice, at: referenceDate, allInvoices: invoices),
                        status: statusAsOf(invoice)
                    )
                }
        }
        .sorted {
            if $0.paymentDate == $1.paymentDate { return $0.invoiceNumber < $1.invoiceNumber }
            return $0.paymentDate > $1.paymentDate
        }

        let currentYearPaymentRows = paymentRows.filter { $0.invoiceYear == year }
        let previousYearPaymentRows = paymentRows.filter { $0.invoiceYear < year }
        let groupedPreviousRows = Dictionary(grouping: previousYearPaymentRows) { row -> String in
            row.invoiceYear >= year - 2 ? "\(row.invoiceYear)" : "\(year - 3) e precedenti"
        }
        let previousYearGroups = groupedPreviousRows.map { title, rows in
            let sortOrder = if let concreteYear = Int(title) {
                year - concreteYear
            } else {
                3
            }
            return CashBasisPreviousYearGroup(
                id: title,
                title: title,
                sortOrder: sortOrder,
                rows: rows.sorted {
                    if $0.paymentDate == $1.paymentDate { return $0.invoiceNumber < $1.invoiceNumber }
                    return $0.paymentDate > $1.paymentDate
                }
            )
        }
        .sorted { $0.sortOrder < $1.sortOrder }

        let openRows = fiscalInvoices
            .filter { $0.dateIssued < nextYearStart }
            .map(invoiceRow)
            .filter { $0.remainingAmount > 0 }
            .sorted {
                if $0.invoiceDate == $1.invoiceDate { return $0.invoiceNumber < $1.invoiceNumber }
                return $0.invoiceDate > $1.invoiceDate
            }
        let openCurrentYearRows = openRows.filter { $0.invoiceYear == year }
        let openPreviousYearRows = openRows.filter { $0.invoiceYear < year }

        let collectedFromCurrentYearInvoices = currentYearPaymentRows.reduce(Decimal(0)) { $0 + $1.amount }
        let collectedFromPreviousYearInvoices = previousYearPaymentRows.reduce(Decimal(0)) { $0 + $1.amount }
        let totalCollectedFiscal = collectedFromCurrentYearInvoices + collectedFromPreviousYearInvoices + issuedCreditNotesTotal
        let openCreditsCurrentYear = openCurrentYearRows.reduce(Decimal(0)) { $0 + $1.remainingAmount }
        let openCreditsPreviousYears = openPreviousYearRows.reduce(Decimal(0)) { $0 + $1.remainingAmount }

        return CashBasisYearReport(
            year: year,
            issuedInvoicesTotal: issuedInvoicesTotal,
            issuedCreditNotesTotal: issuedCreditNotesTotal,
            issuedInvoicesNetTotal: issuedInvoicesTotal + issuedCreditNotesTotal,
            collectedFromCurrentYearInvoices: collectedFromCurrentYearInvoices,
            collectedFromPreviousYearInvoices: collectedFromPreviousYearInvoices,
            totalCollectedFiscal: totalCollectedFiscal,
            openCreditsCurrentYear: openCreditsCurrentYear,
            openCreditsPreviousYears: openCreditsPreviousYears,
            openCreditsTotal: openCreditsCurrentYear + openCreditsPreviousYears,
            issuedInvoiceRows: issuedInvoiceRows,
            currentYearPaymentRows: currentYearPaymentRows,
            previousYearGroups: previousYearGroups,
            openCurrentYearRows: openCurrentYearRows,
            openPreviousYearRows: openPreviousYearRows,
            creditNoteRows: creditNoteRows
        )
    }

    static func monthly(
        containing date: Date,
        jobs: [Job],
        clientIncassi: [ClientIncasso] = [],
        expenses: [Expense],
        invoices: [Invoice],
        supplierBills: [SupplierBill] = [],
        workerPayments: [WorkerPayment] = [],
        workers: [Worker] = [],
        workDays: [CollaboratorWorkDay] = []
    ) -> MonthlyReport {
        let calendar = Calendar.current
        let interval = calendar.dateInterval(of: .month, for: date)
        let end = interval?.end ?? date
        let now = Date.now
        let referenceDate = min(now, end.addingTimeInterval(-1))

        let jobsInMonth = jobs.filter {
            calendar.isDate($0.date, equalTo: date, toGranularity: .month) && $0.status != .cancelled
        }
        let expensesInMonth = expenses.filter {
            calendar.isDate($0.date, equalTo: date, toGranularity: .month)
        }
        let invoicesInMonth = invoices.filter {
            calendar.isDate($0.dateIssued, equalTo: date, toGranularity: .month)
                && $0.status != .cancelled
                && $0.status != .draft
        }
        let fiscalInvoicesInMonth = invoicesInMonth.filter {
            $0.documentType == .invoice || $0.documentType == .creditNote
        }
        let supplierBillsInMonth = supplierBills.filter {
            calendar.isDate($0.date, equalTo: date, toGranularity: .month) && $0.status != .cancelled
        }
        let workerPaymentsInMonth = workerPayments.filter {
            calendar.isDate($0.date, equalTo: date, toGranularity: .month)
        }
        let paymentsInMonth = invoices
            .filter { $0.documentType == .invoice && $0.status != .cancelled && $0.status != .draft }
            .flatMap(\.payments)
            .filter { calendar.isDate($0.date, equalTo: date, toGranularity: .month) }

        let documentedJobs = jobsInMonth.filter { [.invoiced, .paid].contains($0.status) }
        let realJobs = jobsInMonth.filter { [.completed, .toInvoice, .invoiced, .paid].contains($0.status) }
        let plannedJobs = jobsInMonth.filter { [.draft, .scheduled, .inProgress].contains($0.status) }
        let documentedFinancials = documentedJobs.map {
            PricingService.financials(for: $0, allJobs: jobs, workDays: workDays)
        }
        let realFinancials = realJobs.map {
            PricingService.financials(for: $0, allJobs: jobs, workDays: workDays)
        }
        let plannedFinancials = plannedJobs.map {
            PricingService.financials(for: $0, allJobs: jobs, workDays: workDays)
        }
        let workValue = documentedFinancials.reduce(0) { $0 + $1.sellingPrice }
        let realWorkValue = realFinancials.reduce(0) { $0 + $1.sellingPrice }
        let plannedValue = plannedFinancials.reduce(0) { $0 + $1.sellingPrice }
        let laborCost = realFinancials.reduce(0) { $0 + $1.laborCost }
        let laborHours = jobsInMonth
            .flatMap(\.laborEntries)
            .reduce(0) { $0 + $1.hours }
        let supplierCost = supplierBillsInMonth.reduce(0) { $0 + $1.amount }
        let materialCost = realFinancials.reduce(0) { $0 + $1.expenseCost }
        let businessCost = expensesInMonth
            .filter { $0.job == nil }
            .reduce(0) { $0 + $1.rawCost } + supplierCost
        let realBusinessCost = realJobs.isEmpty ? Decimal(0) : businessCost
        let totalCost = realFinancials.reduce(0) { $0 + $1.internalCost } + realBusinessCost
        let profit = realJobs.isEmpty ? 0 : realFinancials.reduce(0) { $0 + $1.profit } - realBusinessCost
        let margin = realWorkValue > 0 ? profit / realWorkValue * 100 : 0
        let plannedCost = plannedFinancials.reduce(0) { $0 + $1.internalCost }
        let plannedProfit = plannedFinancials.reduce(0) { $0 + $1.profit }
        let plannedMargin = plannedValue > 0 ? plannedProfit / plannedValue * 100 : 0
        let openInvoices = invoices.filter {
            $0.documentType == .invoice
                && !$0.isCreditNote
                && $0.status != .cancelled
                && $0.status != .draft
                && $0.dateIssued < end
        }
        let receivables = openInvoices.reduce(0) {
            $0 + remainingAmount(of: $1, at: referenceDate, allInvoices: invoices)
        }
        let overdue = openInvoices.filter {
            $0.dueDate < referenceDate && remainingAmount(of: $0, at: referenceDate, allInvoices: invoices) > 0
        }
        let overdueAmount = overdue.reduce(0) {
            $0 + remainingAmount(of: $1, at: referenceDate, allInvoices: invoices)
        }
        let monthInvoiceOutstanding = invoicesInMonth
            .filter { $0.documentType == .invoice }
            .reduce(0) {
            $0 + remainingAmount(of: $1, at: referenceDate, allInvoices: invoices)
        }
        let toInvoiceJobs = jobsInMonth.filter {
            InvoiceService.isJobBillableByOwner($0, allInvoices: invoices)
        }
        let toInvoiceValue = toInvoiceJobs.reduce(Decimal(0)) {
            $0 + InvoiceService.billingSnapshot(for: $1, allInvoices: invoices).remainingBillableAmount
        }
        let pendingDocumentation = pendingDocumentationFund(
            jobs: jobs,
            clientIncassi: clientIncassi,
            expenses: expenses,
            invoices: invoices,
            supplierBills: supplierBills,
            workerPayments: workerPayments,
            workDays: workDays,
            dateInterval: interval
        )
        let invoiced = fiscalInvoicesInMonth.reduce(0) { $0 + InvoiceService.total($1) }
        let invoiceCollected = paymentsInMonth.reduce(0) { $0 + $1.amount }
        let collected = invoiceCollected + pendingDocumentation.collected
        let completedJobs = realJobs.count

        let reportExpensesInMonth = expensesInMonth.filter { expense in
            guard let job = expense.job else { return !realJobs.isEmpty }
            return realJobs.contains { $0.id == job.id }
        }
        let expenseBreakdown = Dictionary(grouping: reportExpensesInMonth, by: \.category)
            .map { category, values in
                ExpenseReportItem(
                    category: category,
                    amount: values.reduce(0) { $0 + $1.rawCost }
                )
            }
            .sorted { $0.amount > $1.amount }

        let jobsByClientID = Dictionary(grouping: documentedJobs.compactMap { job -> (UUID, Job)? in
            guard let clientID = job.client?.id else { return nil }
            return (clientID, job)
        }) { $0.0 }
        let topClients = jobsByClientID.compactMap { _, clientJobs -> ClientReportItem? in
            guard let client = clientJobs.first?.1.client else { return nil }
            let values = clientJobs.map { PricingService.financials(for: $0.1, allJobs: jobs, workDays: workDays) }
            let value = values.reduce(0) { $0 + $1.sellingPrice }
            let cost = values.reduce(0) { $0 + $1.internalCost }
            return ClientReportItem(
                clientID: client.id,
                clientName: client.name,
                workValue: value,
                cost: cost,
                profit: values.reduce(0) { $0 + $1.profit }
            )
        }
        .sorted { $0.workValue > $1.workValue }

        let workDaysInMonth = workDays.filter {
            calendar.isDate($0.date, equalTo: date, toGranularity: .month)
        }
        let collaboratorAccounting = CollaboratorAccountingService.report(
            workers: workers,
            jobs: jobsInMonth,
            payments: workerPaymentsInMonth,
            workDays: workDaysInMonth,
            calendar: calendar
        )

        return MonthlyReport(
            jobs: jobsInMonth.count,
            completedJobs: completedJobs,
            plannedJobs: plannedJobs.count,
            workValue: workValue,
            realWorkValue: realWorkValue,
            invoiced: invoiced,
            invoiceCollected: invoiceCollected,
            pendingInvoiceCollected: pendingDocumentation.collected,
            collected: collected,
            laborCost: laborCost,
            materialCost: materialCost,
            businessCost: realBusinessCost,
            totalCost: totalCost,
            profit: profit,
            marginPercentage: margin,
            plannedValue: plannedValue,
            plannedCost: plannedCost,
            plannedProfit: plannedProfit,
            plannedMarginPercentage: plannedMargin,
            laborHours: laborHours,
            averageJobValue: jobsInMonth.isEmpty ? 0 : (realWorkValue + plannedValue) / Decimal(jobsInMonth.count),
            paid: collected,
            unpaid: monthInvoiceOutstanding,
            receivables: receivables,
            overdueAmount: overdueAmount,
            overdueInvoices: overdue.count,
            jobsToInvoice: toInvoiceJobs.count,
            toInvoiceValue: toInvoiceValue,
            pendingInvoiceFundSpent: pendingDocumentation.spent,
            pendingInvoiceFundAvailable: pendingDocumentation.available,
            expenseBreakdown: expenseBreakdown,
            topClients: Array(topClients.prefix(5)),
            workerAccounting: collaboratorAccounting.items,
            collaboratorBalance: collaboratorAccounting.openBalance
        )
    }

    private static func remainingAmount(of invoice: Invoice, at date: Date, allInvoices: [Invoice]) -> Decimal {
        guard !invoice.isCreditNote else { return 0 }
        let paidAtDate = invoice.payments
            .filter { $0.date <= date }
            .reduce(0) { $0 + $1.amount }
        let creditNotesAtDate = InvoiceService.creditNotes(for: invoice, in: allInvoices)
            .filter { $0.dateIssued <= date }
            .reduce(Decimal(0)) { $0 + InvoiceService.total($1) }
        return max(0, InvoiceService.total(invoice) + creditNotesAtDate - paidAtDate)
    }
}

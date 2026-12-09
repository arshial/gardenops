import Foundation
import SwiftData

struct BusinessSettingsBackupDTO: Codable, Sendable {
    let businessName: String?
    let businessEmail: String?
    let businessPhone: String?
    let businessAddress: String?
    let currencyCode: String?
    let materialMarkup: String?
    let nurseryMarkup: String?
    let externalMarkup: String?
    let laborMarkup: String?
    let invoiceDueDays: Int?
    let taxRate: String?
    let legacyIncassoMigrationVersion: Int?
    let invoiceItemLinkMigrationVersion: Int?

    static let empty = BusinessSettingsBackupDTO(
        businessName: nil,
        businessEmail: nil,
        businessPhone: nil,
        businessAddress: nil,
        currencyCode: nil,
        materialMarkup: nil,
        nurseryMarkup: nil,
        externalMarkup: nil,
        laborMarkup: nil,
        invoiceDueDays: nil,
        taxRate: nil,
        legacyIncassoMigrationVersion: nil,
        invoiceItemLinkMigrationVersion: nil
    )
}

struct ClientBackupDTO: Codable, Sendable {
    let id: String
    let name: String
    let phone: String
    let email: String
    let address: String
    let notes: String
    let active: Bool
    let createdAt: String
    let updatedAt: String
}

struct WorkerBackupDTO: Codable, Sendable {
    let id: String
    let name: String
    let role: String
    let isOwner: Bool
    let paymentType: String
    let dailyRate: String
    let internalHourlyCost: String
    let sellingHourlyRate: String
    let active: Bool
    let notes: String
}

struct ServiceBackupDTO: Codable, Sendable {
    let id: String
    let name: String
    let description: String
    let defaultRate: String
    let defaultMarkup: String
    let category: String
    let billingUnit: String
    let active: Bool
}

struct LaborEntryBackupDTO: Codable, Sendable {
    let id: String
    let workerID: String
    let hours: String
    let workedHours: String
    let paymentType: String
    let dailyRate: String
    let internalRate: String
    let sellingRate: String
    let clientCharge: String
    let collaboratorCost: String
}

struct EquipmentUsageBackupDTO: Codable, Sendable {
    let id: String
    let equipmentID: String
    let equipmentName: String
    let hours: String
    let internalRate: String
    let sellingRate: String
    let billingUnit: String
    let notes: String
}

struct JobBackupDTO: Codable, Sendable {
    let id: String
    let clientID: String
    let date: String
    let title: String
    let description: String
    let status: String
    let pricingMode: String
    let fixedPrice: String
    let paymentStatus: String
    let paymentMethod: String
    let paidAmount: String
    let paymentDate: String
    let paymentNotes: String
    let totalAmount: String
    let invoicedAmount: String
    let remainingBillableAmount: String
    let billingStatus: String
    let billingOwner: String
    let linkedInvoiceIds: [String]
    let notes: String
    let serviceID: String
    let createdAt: String
    let updatedAt: String
    let source: String?
    let annualPlanID: String?
    let annualPlanItemID: String?
    let recurrenceID: String?
    let sourceOccurrenceDate: String?
    let laborEntries: [LaborEntryBackupDTO]
    let equipmentUsages: [EquipmentUsageBackupDTO]
}

struct ClientIncassoBackupDTO: Codable, Sendable {
    let id: String
    let jobID: String
    let invoiceID: String?
    let clientID: String
    let date: String
    let amount: String
    let method: String
    let notes: String
    let sourceType: String
    let originPaymentID: String
    let createdAt: String
}

struct ExpenseBackupDTO: Codable, Sendable {
    let id: String
    let date: String
    let clientID: String
    let jobID: String
    let category: String
    let supplier: String
    let description: String
    let rawCost: String
    let markup: String
    let billable: Bool
    let fundingSource: String
}

struct InvoiceItemBackupDTO: Codable, Sendable {
    let id: String
    let title: String
    let description: String
    let quantity: String
    let unitPrice: String
    let jobID: String
}

struct PaymentBackupDTO: Codable, Sendable {
    let id: String
    let date: String
    let amount: String
    let method: String
    let notes: String
    let sourceType: String
    let originPaymentID: String
}

struct InvoiceBackupDTO: Codable, Sendable {
    let id: String
    let number: String
    let documentNumber: String
    let sequenceNumber: Int
    let year: Int
    let clientID: String
    let sourceInvoiceID: String
    let linkedInvoiceIds: [String]
    let issued: String
    let due: String
    let status: String
    let draftKind: String
    let documentType: String
    let taxRate: String
    let creditNote: Bool
    let sentOn: String
    let notes: String
    let subtotal: String
    let total: String
    let paid: String
    let items: [InvoiceItemBackupDTO]
    let payments: [PaymentBackupDTO]
}

struct RecurringJobBackupDTO: Codable, Sendable {
    let id: String
    let clientID: String
    let serviceID: String
    let title: String
    let frequency: String
    let nextDate: String
    let active: Bool
    let notes: String
}

struct ProjectItemBackupDTO: Codable, Sendable {
    let id: String
    let title: String
    let description: String
    let estimatedCost: String
    let realCost: String
    let chargedAmount: String
    let status: String
    let notes: String
}

struct ProjectDepositBackupDTO: Codable, Sendable {
    let id: String
    let date: String
    let amount: String
    let notes: String
}

struct ProjectBackupDTO: Codable, Sendable {
    let id: String
    let clientID: String
    let title: String
    let description: String
    let status: String
    let startDate: String
    let endDate: String
    let items: [ProjectItemBackupDTO]
    let deposits: [ProjectDepositBackupDTO]
}

struct SupplierBillBackupDTO: Codable, Sendable {
    let id: String
    let supplier: String
    let date: String
    let dueDate: String
    let description: String
    let amount: String
    let status: String
    let paidOn: String
    let notes: String
    let fundingSource: String
}

struct EquipmentBackupDTO: Codable, Sendable {
    let id: String
    let name: String
    let internalHourlyCost: String
    let hourlyCharge: String
    let billingUnit: String
    let active: Bool
    let notes: String
}

struct WorkerPaymentBackupDTO: Codable, Sendable {
    let id: String
    let workerID: String
    let date: String
    let amount: String
    let method: String
    let notes: String
    let periodFrom: String
    let periodTo: String
    let fundingSource: String
}

struct WorkDayBackupDTO: Codable, Sendable {
    let id: String
    let workerID: String
    let date: String
    let dayType: String
    let dailyAmount: String
    let totalHoursFromJobs: String
    let notes: String
}

struct AnnualPlanBackupDTO: Codable, Sendable {
    let id: String
    let clientID: String
    let year: Int
    let name: String
    let notes: String
    let active: Bool
    let createdAt: String
    let updatedAt: String
}

struct AnnualPlanItemBackupDTO: Codable, Sendable {
    let id: String
    let planID: String
    let clientID: String
    let date: String
    let serviceName: String
    let serviceID: String
    let description: String
    let status: String
    let colorTag: String
    let priceMode: String
    let amount: String
    let recurrenceNote: String
    let generatedJobID: String
    let createdAt: String
    let updatedAt: String
}

struct ContractPricingRuleBackupDTO: Codable, Sendable {
    let id: String
    let clientID: String
    let serviceName: String
    let pricingType: String
    let amount: String
    let notes: String
    let active: Bool
}

struct BackupArchiveDTO: Codable, Sendable {
    static let schemaVersion = 13

    let version: Int
    let exportedAt: String
    let settings: BusinessSettingsBackupDTO
    let clients: [ClientBackupDTO]
    let workers: [WorkerBackupDTO]
    let services: [ServiceBackupDTO]
    let jobs: [JobBackupDTO]
    let clientIncassi: [ClientIncassoBackupDTO]
    let expenses: [ExpenseBackupDTO]
    let invoices: [InvoiceBackupDTO]
    let recurringJobs: [RecurringJobBackupDTO]
    let projects: [ProjectBackupDTO]
    let supplierBills: [SupplierBillBackupDTO]
    let equipment: [EquipmentBackupDTO]
    let workerPayments: [WorkerPaymentBackupDTO]
    let collaboratorWorkDays: [WorkDayBackupDTO]
    let annualMaintenancePlans: [AnnualPlanBackupDTO]
    let annualMaintenancePlanItems: [AnnualPlanItemBackupDTO]
    let contractPricingRules: [ContractPricingRuleBackupDTO]

    var recordCountSummary: String {
        [
            "clients=\(clients.count)",
            "workers=\(workers.count)",
            "services=\(services.count)",
            "jobs=\(jobs.count)",
            "clientIncassi=\(clientIncassi.count)",
            "expenses=\(expenses.count)",
            "invoices=\(invoices.count)",
            "recurringJobs=\(recurringJobs.count)",
            "projects=\(projects.count)",
            "supplierBills=\(supplierBills.count)",
            "equipment=\(equipment.count)",
            "workerPayments=\(workerPayments.count)",
            "workDays=\(collaboratorWorkDays.count)",
            "annualPlans=\(annualMaintenancePlans.count)",
            "annualPlanItems=\(annualMaintenancePlanItems.count)",
            "contractRules=\(contractPricingRules.count)"
        ].joined(separator: " ")
    }
}

@ModelActor
actor BackupSnapshotActor {
    func makeSnapshot(operationID: UUID) throws -> BackupArchiveDTO {
        GardenOpsLog.snapshot.info("Snapshot start operation=\(operationID.uuidString, privacy: .public) schema=\(BackupArchiveDTO.schemaVersion)")

        let clients = try modelContext.fetch(FetchDescriptor<Client>())
        let workers = try modelContext.fetch(FetchDescriptor<Worker>())
        let services = try modelContext.fetch(FetchDescriptor<ServiceType>())
        let jobs = try modelContext.fetch(FetchDescriptor<Job>())
        let clientIncassi = try modelContext.fetch(FetchDescriptor<ClientIncasso>())
        let expenses = try modelContext.fetch(FetchDescriptor<Expense>())
        let invoices = try modelContext.fetch(FetchDescriptor<Invoice>())
        let recurringJobs = try modelContext.fetch(FetchDescriptor<RecurringJob>())
        let projects = try modelContext.fetch(FetchDescriptor<Project>())
        let supplierBills = try modelContext.fetch(FetchDescriptor<SupplierBill>())
        let equipment = try modelContext.fetch(FetchDescriptor<Equipment>())
        let workerPayments = try modelContext.fetch(FetchDescriptor<WorkerPayment>())
        let workDays = try modelContext.fetch(FetchDescriptor<CollaboratorWorkDay>())
        let annualPlans = try modelContext.fetch(FetchDescriptor<AnnualMaintenancePlan>())
        let annualPlanItems = try modelContext.fetch(FetchDescriptor<AnnualMaintenancePlanItem>())
        let contractPricingRules = try modelContext.fetch(FetchDescriptor<ContractPricingRule>())
        let settings = try modelContext.fetch(FetchDescriptor<BusinessSettings>()).first

        let formatter = ISO8601DateFormatter()
        func date(_ value: Date) -> String { formatter.string(from: value) }
        func optionalDate(_ value: Date?) -> String { value.map(date) ?? "" }
        func decimal(_ value: Decimal) -> String { NSDecimalNumber(decimal: value).stringValue }
        func sorted<T>(_ values: [T], id: (T) -> String) -> [T] {
            values.sorted { id($0) < id($1) }
        }
        func linkedJobID(for incasso: ClientIncasso) -> UUID? {
            if let linkedJobID = incasso.linkedJobID { return linkedJobID }
            guard let relatedJob = incasso.job else { return nil }
            return jobs.first(where: { $0 === relatedJob })?.id
        }
        func linkedClientID(for incasso: ClientIncasso) -> UUID? {
            if let linkedClientID = incasso.linkedClientID { return linkedClientID }
            guard let relatedClient = incasso.client else { return nil }
            return clients.first(where: { $0 === relatedClient })?.id
        }
        func linkedJobID(for item: InvoiceItem) -> UUID? {
            if let linkedJobID = item.linkedJobID { return linkedJobID }
            guard let relatedJob = item.job else { return nil }
            return jobs.first(where: { $0 === relatedJob })?.id
        }
        func linkedJobID(for expense: Expense) -> UUID? {
            guard let relatedJob = expense.job else { return nil }
            return jobs.first(where: { $0 === relatedJob })?.id
        }
        let invoiceIDByOriginPaymentID: [UUID: UUID] = invoices.reduce(into: [:]) { result, invoice in
            let invoiceID = invoice.id
            for payment in invoice.payments {
                if let originPaymentID = payment.originPaymentID {
                    result[originPaymentID] = invoiceID
                }
            }
        }

        let snapshot = BackupArchiveDTO(
            version: BackupArchiveDTO.schemaVersion,
            exportedAt: date(.now),
            settings: settings.map {
                BusinessSettingsBackupDTO(
                    businessName: $0.businessName,
                    businessEmail: $0.businessEmail,
                    businessPhone: $0.businessPhone,
                    businessAddress: $0.businessAddress,
                    currencyCode: $0.currencyCode,
                    materialMarkup: decimal($0.defaultMaterialMarkup),
                    nurseryMarkup: decimal($0.defaultNurseryMarkup),
                    externalMarkup: decimal($0.defaultExternalServiceMarkup),
                    laborMarkup: decimal($0.defaultLaborMarkup),
                    invoiceDueDays: $0.invoiceDueDays,
                    taxRate: decimal($0.taxRate),
                    legacyIncassoMigrationVersion: $0.legacyIncassoMigrationVersion,
                    invoiceItemLinkMigrationVersion: $0.invoiceItemLinkMigrationVersion
                )
            } ?? .empty,
            clients: sorted(clients.map {
                ClientBackupDTO(
                    id: $0.id.uuidString,
                    name: $0.name,
                    phone: $0.phone,
                    email: $0.email,
                    address: $0.address,
                    notes: $0.notes,
                    active: $0.isActive,
                    createdAt: date($0.createdAt),
                    updatedAt: date($0.updatedAt)
                )
            }, id: \.id),
            workers: sorted(workers.map {
                WorkerBackupDTO(
                    id: $0.id.uuidString,
                    name: $0.name,
                    role: $0.role,
                    isOwner: $0.isOwner,
                    paymentType: $0.paymentType.rawValue,
                    dailyRate: decimal($0.dailyRate),
                    internalHourlyCost: decimal($0.internalHourlyCost),
                    sellingHourlyRate: decimal($0.sellingHourlyRate),
                    active: $0.isActive,
                    notes: $0.notes
                )
            }, id: \.id),
            services: sorted(services.map {
                ServiceBackupDTO(
                    id: $0.id.uuidString,
                    name: $0.name,
                    description: $0.serviceDescription,
                    defaultRate: decimal($0.defaultRate),
                    defaultMarkup: decimal($0.defaultMarkup),
                    category: $0.category,
                    billingUnit: $0.billingUnitRaw,
                    active: $0.isActive
                )
            }, id: \.id),
            jobs: sorted(jobs.map { job in
                let billing = InvoiceService.billingSnapshot(for: job, allInvoices: invoices)
                return JobBackupDTO(
                    id: job.id.uuidString,
                    clientID: job.client?.id.uuidString ?? "",
                    date: date(job.date),
                    title: JobDisplay.title(for: job),
                    description: job.jobDescription,
                    status: job.statusRaw,
                    pricingMode: job.pricingModeRaw,
                    fixedPrice: decimal(job.fixedPrice),
                    paymentStatus: job.paymentStatusRaw,
                    paymentMethod: job.paymentMethodRaw ?? "",
                    paidAmount: decimal(job.paidAmount),
                    paymentDate: optionalDate(job.paymentDate),
                    paymentNotes: job.paymentNotes,
                    totalAmount: decimal(billing.totalAmount),
                    invoicedAmount: decimal(billing.invoicedAmount),
                    remainingBillableAmount: decimal(billing.remainingBillableAmount),
                    billingStatus: billing.billingStatus.rawValue,
                    billingOwner: job.billingOwner.rawValue,
                    linkedInvoiceIds: billing.linkedInvoiceIds.map(\.uuidString),
                    notes: job.notes,
                    serviceID: job.serviceType?.id.uuidString ?? "",
                    createdAt: date(job.createdAt),
                    updatedAt: date(job.updatedAt),
                    source: job.source.rawValue,
                    annualPlanID: job.annualPlanID?.uuidString,
                    annualPlanItemID: job.annualPlanItemID?.uuidString,
                    recurrenceID: job.recurrenceID?.uuidString,
                    sourceOccurrenceDate: job.sourceOccurrenceDate.map(date),
                    laborEntries: sorted(job.laborEntries.map { entry in
                        LaborEntryBackupDTO(
                            id: entry.id.uuidString,
                            workerID: entry.worker?.id.uuidString ?? "",
                            hours: decimal(entry.hours),
                            workedHours: decimal(entry.hours),
                            paymentType: entry.paymentTypeSnapshot.rawValue,
                            dailyRate: decimal(entry.dailyRateSnapshot),
                            internalRate: decimal(entry.internalHourlyCostSnapshot),
                            sellingRate: decimal(entry.sellingHourlyRateSnapshot),
                            clientCharge: decimal(PricingService.laborCharge(entry)),
                            collaboratorCost: decimal(PricingService.laborCost(entry, in: job, allJobs: jobs, workDays: workDays))
                        )
                    }, id: \.id),
                    equipmentUsages: sorted(job.equipmentUsages.map { usage in
                        EquipmentUsageBackupDTO(
                            id: usage.id.uuidString,
                            equipmentID: usage.equipment?.id.uuidString ?? "",
                            equipmentName: usage.displayName,
                            hours: decimal(usage.hours),
                            internalRate: decimal(usage.internalHourlyCostSnapshot),
                            sellingRate: decimal(usage.hourlyChargeSnapshot),
                            billingUnit: usage.billingUnitRawSnapshot,
                            notes: usage.notes
                        )
                    }, id: \.id)
                )
            }, id: \.id),
            clientIncassi: sorted(clientIncassi.map {
                ClientIncassoBackupDTO(
                    id: $0.id.uuidString,
                    jobID: linkedJobID(for: $0)?.uuidString ?? "",
                    invoiceID: ($0.linkedInvoiceID ?? invoiceIDByOriginPaymentID[$0.id])?.uuidString,
                    clientID: linkedClientID(for: $0)?.uuidString ?? "",
                    date: date($0.date),
                    amount: decimal($0.amount),
                    method: $0.methodRaw,
                    notes: $0.notes,
                    sourceType: $0.sourceType.rawValue,
                    originPaymentID: $0.originPaymentID?.uuidString ?? "",
                    createdAt: date($0.createdAt)
                )
            }, id: \.id),
            expenses: sorted(expenses.map {
                ExpenseBackupDTO(
                    id: $0.id.uuidString,
                    date: date($0.date),
                    clientID: $0.client?.id.uuidString ?? "",
                    jobID: linkedJobID(for: $0)?.uuidString ?? "",
                    category: $0.categoryRaw,
                    supplier: $0.supplier,
                    description: $0.expenseDescription,
                    rawCost: decimal($0.rawCost),
                    markup: decimal($0.markupPercentage),
                    billable: $0.isBillable,
                    fundingSource: $0.fundingSourceRaw
                )
            }, id: \.id),
            invoices: sorted(invoices.map { invoice in
                InvoiceBackupDTO(
                    id: invoice.id.uuidString,
                    number: invoice.displayNumber,
                    documentNumber: invoice.documentNumber,
                    sequenceNumber: invoice.invoiceNumber,
                    year: invoice.year,
                    clientID: invoice.client?.id.uuidString ?? "",
                    sourceInvoiceID: invoice.sourceInvoice?.id.uuidString ?? "",
                    linkedInvoiceIds: invoice.linkedInvoiceIds.map(\.uuidString),
                    issued: date(invoice.dateIssued),
                    due: date(invoice.dueDate),
                    status: invoice.statusRaw,
                    draftKind: invoice.draftKindRaw,
                    documentType: invoice.documentType.rawValue,
                    taxRate: decimal(invoice.taxRateSnapshot),
                    creditNote: invoice.isCreditNote,
                    sentOn: optionalDate(invoice.sentOn),
                    notes: invoice.notes,
                    subtotal: decimal(InvoiceService.subtotal(invoice)),
                    total: decimal(InvoiceService.total(invoice)),
                    paid: decimal(InvoiceService.paidAmount(invoice)),
                    items: sorted(invoice.items.map {
                        InvoiceItemBackupDTO(
                            id: $0.id.uuidString,
                            title: $0.title,
                            description: $0.itemDescription,
                            quantity: decimal($0.quantity),
                            unitPrice: decimal($0.unitPrice),
                            jobID: linkedJobID(for: $0)?.uuidString ?? ""
                        )
                    }, id: \.id),
                    payments: sorted(invoice.payments.map {
                        PaymentBackupDTO(
                            id: $0.id.uuidString,
                            date: date($0.date),
                            amount: decimal($0.amount),
                            method: $0.methodRaw,
                            notes: $0.notes,
                            sourceType: $0.sourceType.rawValue,
                            originPaymentID: $0.originPaymentID?.uuidString ?? ""
                        )
                    }, id: \.id)
                )
            }, id: \.id),
            recurringJobs: sorted(recurringJobs.map {
                RecurringJobBackupDTO(
                    id: $0.id.uuidString,
                    clientID: $0.client?.id.uuidString ?? "",
                    serviceID: $0.serviceType?.id.uuidString ?? "",
                    title: $0.title,
                    frequency: $0.frequencyRaw,
                    nextDate: date($0.nextDate),
                    active: $0.isActive,
                    notes: $0.notes
                )
            }, id: \.id),
            projects: sorted(projects.map {
                ProjectBackupDTO(
                    id: $0.id.uuidString,
                    clientID: $0.client?.id.uuidString ?? "",
                    title: $0.title,
                    description: $0.projectDescription,
                    status: $0.statusRaw,
                    startDate: date($0.startDate),
                    endDate: optionalDate($0.endDate),
                    items: sorted($0.items.map {
                        ProjectItemBackupDTO(
                            id: $0.id.uuidString,
                            title: $0.title,
                            description: $0.itemDescription,
                            estimatedCost: decimal($0.estimatedCost),
                            realCost: decimal($0.realCost),
                            chargedAmount: decimal($0.chargedAmount),
                            status: $0.statusRaw,
                            notes: $0.notes
                        )
                    }, id: \.id),
                    deposits: sorted($0.deposits.map {
                        ProjectDepositBackupDTO(
                            id: $0.id.uuidString,
                            date: date($0.date),
                            amount: decimal($0.amount),
                            notes: $0.notes
                        )
                    }, id: \.id)
                )
            }, id: \.id),
            supplierBills: sorted(supplierBills.map {
                SupplierBillBackupDTO(
                    id: $0.id.uuidString,
                    supplier: $0.supplier,
                    date: date($0.date),
                    dueDate: date($0.dueDate),
                    description: $0.billDescription,
                    amount: decimal($0.amount),
                    status: $0.statusRaw,
                    paidOn: optionalDate($0.paidOn),
                    notes: $0.notes,
                    fundingSource: $0.fundingSourceRaw
                )
            }, id: \.id),
            equipment: sorted(equipment.map {
                EquipmentBackupDTO(
                    id: $0.id.uuidString,
                    name: $0.name,
                    internalHourlyCost: decimal($0.internalHourlyCost),
                    hourlyCharge: decimal($0.hourlyCharge),
                    billingUnit: $0.billingUnitRaw,
                    active: $0.isActive,
                    notes: $0.notes
                )
            }, id: \.id),
            workerPayments: sorted(workerPayments.map {
                WorkerPaymentBackupDTO(
                    id: $0.id.uuidString,
                    workerID: $0.worker?.id.uuidString ?? "",
                    date: date($0.date),
                    amount: decimal($0.amount),
                    method: $0.methodRaw,
                    notes: $0.notes,
                    periodFrom: optionalDate($0.periodFrom),
                    periodTo: optionalDate($0.periodTo),
                    fundingSource: $0.fundingSourceRaw
                )
            }, id: \.id),
            collaboratorWorkDays: sorted(workDays.map {
                WorkDayBackupDTO(
                    id: $0.id.uuidString,
                    workerID: $0.worker?.id.uuidString ?? "",
                    date: date($0.date),
                    dayType: $0.dayTypeRaw,
                    dailyAmount: decimal($0.dailyAmount),
                    totalHoursFromJobs: decimal($0.totalHoursFromJobs),
                    notes: $0.notes
                )
            }, id: \.id),
            annualMaintenancePlans: sorted(annualPlans.map {
                AnnualPlanBackupDTO(
                    id: $0.id.uuidString,
                    clientID: $0.client?.id.uuidString ?? "",
                    year: $0.year,
                    name: $0.name,
                    notes: $0.notes,
                    active: $0.isActive,
                    createdAt: date($0.createdAt),
                    updatedAt: date($0.updatedAt)
                )
            }, id: \.id),
            annualMaintenancePlanItems: sorted(annualPlanItems.map {
                AnnualPlanItemBackupDTO(
                    id: $0.id.uuidString,
                    planID: $0.plan?.id.uuidString ?? "",
                    clientID: $0.client?.id.uuidString ?? "",
                    date: date($0.date),
                    serviceName: $0.serviceNameSnapshot,
                    serviceID: $0.serviceType?.id.uuidString ?? "",
                    description: $0.itemDescription,
                    status: $0.statusRaw,
                    colorTag: $0.colorTag,
                    priceMode: $0.priceModeRaw,
                    amount: decimal($0.amount),
                    recurrenceNote: $0.recurrenceNote,
                    generatedJobID: $0.generatedJob?.id.uuidString ?? "",
                    createdAt: date($0.createdAt),
                    updatedAt: date($0.updatedAt)
                )
            }, id: \.id),
            contractPricingRules: sorted(contractPricingRules.map {
                ContractPricingRuleBackupDTO(
                    id: $0.id.uuidString,
                    clientID: $0.client?.id.uuidString ?? "",
                    serviceName: $0.serviceName,
                    pricingType: $0.pricingTypeRaw,
                    amount: decimal($0.amount),
                    notes: $0.notes,
                    active: $0.isActive
                )
            }, id: \.id)
        )

        GardenOpsLog.snapshot.info("Snapshot complete operation=\(operationID.uuidString, privacy: .public) \(snapshot.recordCountSummary, privacy: .public)")
        return snapshot
    }
}

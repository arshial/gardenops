import Foundation
import SwiftData

protocol DisplayableStatus {
    var title: String { get }
    var symbol: String { get }
}

enum JobStatus: String, Codable, CaseIterable, Identifiable, DisplayableStatus {
    case draft, scheduled, inProgress, completed, toInvoice, invoiced, paid, cancelled

    var id: String { rawValue }
    var title: String {
        switch self {
        case .draft: "Bozza"
        case .scheduled: "Pianificato"
        case .inProgress: "In corso"
        case .completed: "Completato"
        case .toInvoice: "Da documentare"
        case .invoiced: "Fatturato"
        case .paid: "Chiuso"
        case .cancelled: "Annullato"
        }
    }
    var symbol: String {
        switch self {
        case .draft: "doc"
        case .scheduled: "calendar"
        case .inProgress: "leaf"
        case .completed: "checkmark.circle"
        case .toInvoice: "doc.badge.plus"
        case .invoiced: "doc.text"
        case .paid: "checkmark.seal"
        case .cancelled: "xmark.circle"
        }
    }
}

enum BillingStatus: String, Codable, CaseIterable, Identifiable, DisplayableStatus {
    case daFatturare
    case parzialmenteFatturato
    case fatturato

    var id: String { rawValue }

    var title: String {
        switch self {
        case .daFatturare: "Da documentare"
        case .parzialmenteFatturato: "Parzialmente documentato"
        case .fatturato: "Documentato"
        }
    }

    var symbol: String {
        switch self {
        case .daFatturare: "doc.badge.plus"
        case .parzialmenteFatturato: "circle.lefthalf.filled"
        case .fatturato: "checkmark.seal"
        }
    }
}

enum BillingOwner: String, Codable, CaseIterable, Identifiable {
    case titolare
    case collaboratore

    var id: String { rawValue }

    var title: String {
        switch self {
        case .titolare: "Fattura ufficiale"
        case .collaboratore: "Conto / da documentare"
        }
    }

    var shortTitle: String {
        switch self {
        case .titolare: "Fattura"
        case .collaboratore: "Da documentare"
        }
    }
}

enum InvoiceStatus: String, Codable, CaseIterable, Identifiable, DisplayableStatus {
    case draft, issued, partiallyPaid, paid, overdue, cancelled, applied, refunded

    var id: String { rawValue }
    var title: String {
        switch self {
        case .draft: "Bozza"
        case .issued: "Emessa"
        case .partiallyPaid: "Parzialmente pagata"
        case .paid: "Pagata"
        case .overdue: "Scaduta"
        case .cancelled: "Annullata"
        case .applied: "Applicata"
        case .refunded: "Rimborsata"
        }
    }
    var symbol: String {
        switch self {
        case .draft: "doc"
        case .issued: "paperplane"
        case .partiallyPaid: "circle.lefthalf.filled"
        case .paid: "checkmark.seal"
        case .overdue: "exclamationmark.triangle"
        case .cancelled: "xmark.circle"
        case .applied: "arrow.uturn.backward.circle"
        case .refunded: "arrow.left.arrow.right.circle"
        }
    }
}

enum InvoiceDocumentType: String, Codable, CaseIterable, Identifiable {
    case invoice, account, occasionalReceipt, creditNote

    var id: String { rawValue }

    static var userSelectableCases: [InvoiceDocumentType] {
        [.invoice, .creditNote]
    }

    static var jobGeneratedCases: [InvoiceDocumentType] {
        [.invoice, .account]
    }

    static var editableStandardCases: [InvoiceDocumentType] {
        [.invoice]
    }

    var countsAsFiscalRevenue: Bool {
        switch self {
        case .invoice, .creditNote: true
        case .account, .occasionalReceipt: false
        }
    }

    var appliesTax: Bool {
        switch self {
        case .invoice, .creditNote: true
        case .account, .occasionalReceipt: false
        }
    }

    var title: String {
        switch self {
        case .invoice: "Fattura"
        case .account: "Conto / da documentare"
        case .occasionalReceipt: "Ricevuta prestazione occasionale"
        case .creditNote: "Nota di credito"
        }
    }

    var shortTitle: String {
        switch self {
        case .invoice: "Fattura"
        case .account: "Conto"
        case .occasionalReceipt: "Ricevuta"
        case .creditNote: "Nota credito"
        }
    }

    var symbol: String {
        switch self {
        case .invoice: "doc.text"
        case .account: "list.clipboard"
        case .occasionalReceipt: "doc.plaintext"
        case .creditNote: "arrow.uturn.backward.circle"
        }
    }

    var pdfTitle: String {
        switch self {
        case .invoice: "FATTURA"
        case .account: "CONTO"
        case .occasionalReceipt: "RICEVUTA PRESTAZIONE OCCASIONALE"
        case .creditNote: "NOTA DI CREDITO"
        }
    }
}

enum ExpenseCategory: String, Codable, CaseIterable, Identifiable {
    case nursery, materials, externalServices, tools, transport, general, other

    var id: String { rawValue }
    var title: String {
        switch self {
        case .nursery: "Vivaio"
        case .materials: "Materiali"
        case .externalServices: "Servizi esterni"
        case .tools: "Attrezzi"
        case .transport: "Trasporto"
        case .general: "Spese generali"
        case .other: "Altro"
        }
    }
    var symbol: String {
        switch self {
        case .nursery: "tree"
        case .materials: "shippingbox"
        case .externalServices: "person.2"
        case .tools: "wrench.and.screwdriver"
        case .transport: "truck.box"
        case .general: "building.2"
        case .other: "ellipsis.circle"
        }
    }
}

enum PaymentMethod: String, Codable, CaseIterable, Identifiable {
    case cash, bankTransfer, card, other

    var id: String { rawValue }
    var title: String {
        switch self {
        case .cash: "Contanti"
        case .bankTransfer: "Bonifico"
        case .card: "Carta"
        case .other: "Altro"
        }
    }
}

enum AccountingMovementSourceType: String, Codable, CaseIterable, Identifiable {
    case invoicePayment, accountPayment, clientIncasso, imported

    var id: String { rawValue }
    var title: String {
        switch self {
        case .invoicePayment: "Incasso fattura"
        case .accountPayment: "Incasso conto"
        case .clientIncasso: "Incasso intervento"
        case .imported: "Importato"
        }
    }
}

enum BillingUnit: String, Codable, CaseIterable, Identifiable {
    case hourly, daily

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hourly: "A ore"
        case .daily: "A giornata"
        }
    }

    var quantityLabel: String {
        switch self {
        case .hourly: "Ore"
        case .daily: "Giornate"
        }
    }

    var singularQuantityLabel: String {
        switch self {
        case .hourly: "Ora"
        case .daily: "Giornata"
        }
    }

    var rateLabel: String {
        switch self {
        case .hourly: "Tariffa oraria"
        case .daily: "Tariffa giornaliera"
        }
    }

    var shortSuffix: String {
        switch self {
        case .hourly: "/h"
        case .daily: "/giorno"
        }
    }
}

enum WorkerPaymentType: String, Codable, CaseIterable, Identifiable {
    case hourly, daily

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hourly: "Orario"
        case .daily: "Giornaliero"
        }
    }

    var symbol: String {
        switch self {
        case .hourly: "clock"
        case .daily: "calendar"
        }
    }
}

enum WorkDayType: String, Codable, CaseIterable, Identifiable {
    case fullDay, halfDay, custom

    var id: String { rawValue }

    static var interventionSelectableCases: [WorkDayType] {
        [.fullDay, .halfDay, .custom]
    }

    var title: String {
        switch self {
        case .fullDay: "Giornata intera"
        case .halfDay: "Mezza giornata"
        case .custom: "Personalizzata"
        }
    }
}

enum JobPaymentStatus: String, Codable, CaseIterable, Identifiable, DisplayableStatus {
    case unpaid, partiallyPaid, paid

    var id: String { rawValue }
    var title: String {
        switch self {
        case .unpaid: "Non incassato"
        case .partiallyPaid: "Incasso parziale"
        case .paid: "Incassato"
        }
    }
    var symbol: String {
        switch self {
        case .unpaid: "clock"
        case .partiallyPaid: "circle.lefthalf.filled"
        case .paid: "checkmark.seal"
        }
    }
}

enum PaymentFundingSource: String, Codable, CaseIterable, Identifiable {
    case standard, pendingInvoiceReceipts

    var id: String { rawValue }
    var title: String {
        switch self {
        case .standard: "Cassa normale"
        case .pendingInvoiceReceipts: "Incassi da documentare"
        }
    }
    var symbol: String {
        switch self {
        case .standard: "banknote"
        case .pendingInvoiceReceipts: "doc.badge.plus"
        }
    }
}

enum RecurrenceFrequency: String, Codable, CaseIterable, Identifiable {
    case weekly, biweekly, monthly, seasonal, custom

    var id: String { rawValue }
    var title: String {
        switch self {
        case .weekly: "Settimanale"
        case .biweekly: "Ogni due settimane"
        case .monthly: "Mensile"
        case .seasonal: "Stagionale"
        case .custom: "Personalizzata"
        }
    }
}

enum ProjectStatus: String, Codable, CaseIterable, Identifiable, DisplayableStatus {
    case planned, inProgress, completed, invoiced, paid, cancelled

    var id: String { rawValue }
    var title: String {
        switch self {
        case .planned: "Pianificato"
        case .inProgress: "In corso"
        case .completed: "Completato"
        case .invoiced: "Fatturato"
        case .paid: "Pagato"
        case .cancelled: "Annullato"
        }
    }
    var symbol: String {
        switch self {
        case .planned: "list.bullet.clipboard"
        case .inProgress: "hammer"
        case .completed: "checkmark.circle"
        case .invoiced: "doc.text"
        case .paid: "checkmark.seal"
        case .cancelled: "xmark.circle"
        }
    }
}

enum JobPricingMode: String, Codable, CaseIterable, Identifiable {
    case calculated, fixed

    var id: String { rawValue }
    var title: String {
        switch self {
        case .calculated: "Ore e spese"
        case .fixed: "Prezzo concordato"
        }
    }
}

/// Persistent provenance for every calendar intervention.  The scalar IDs are
/// deliberate: source records may subsequently be edited or removed without
/// making an historical intervention untraceable.
enum InterventionSource: String, Codable, CaseIterable, Identifiable {
    case manual, annualPlan, recurrence

    var id: String { rawValue }
}

enum BillStatus: String, Codable, CaseIterable, Identifiable, DisplayableStatus {
    case open, paid, cancelled

    var id: String { rawValue }
    var title: String {
        switch self {
        case .open: "Da pagare"
        case .paid: "Pagata"
        case .cancelled: "Annullata"
        }
    }
    var symbol: String {
        switch self {
        case .open: "clock.badge.exclamationmark"
        case .paid: "checkmark.seal"
        case .cancelled: "xmark.circle"
        }
    }
}

enum AnnualPlanItemStatus: String, Codable, CaseIterable, Identifiable, DisplayableStatus {
    case planned, generated, skipped, completed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .planned: "Pianificato"
        case .generated: "Generato"
        case .skipped: "Saltato"
        case .completed: "Completato"
        }
    }

    var symbol: String {
        switch self {
        case .planned: "calendar"
        case .generated: "leaf"
        case .skipped: "forward"
        case .completed: "checkmark.circle"
        }
    }
}

enum AnnualPlanPriceMode: String, Codable, CaseIterable, Identifiable {
    case none, perWork, monthlyIncluded, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "Nessun prezzo"
        case .perWork: "A volta"
        case .monthlyIncluded: "Compreso mensile"
        case .custom: "Personalizzato"
        }
    }
}

enum ContractPricingType: String, Codable, CaseIterable, Identifiable {
    case perWork, monthly, annual, included, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .perWork: "A volta"
        case .monthly: "Al mese"
        case .annual: "Annuale"
        case .included: "Compreso"
        case .custom: "Personalizzato"
        }
    }
}

@Model
final class Client {
    @Attribute(.unique) var id: UUID
    var name: String
    var phone: String
    var email: String
    var address: String
    var notes: String
    var isActive: Bool
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        phone: String = "",
        email: String = "",
        address: String = "",
        notes: String = "",
        isActive: Bool = true,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.phone = phone
        self.email = email
        self.address = address
        self.notes = notes
        self.isActive = isActive
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

@Model
final class Worker {
    @Attribute(.unique) var id: UUID
    var name: String
    var role: String
    var isOwner: Bool = false
    var paymentTypeRaw: String = ""
    var dailyRate: Decimal = 0
    var internalHourlyCost: Decimal
    var sellingHourlyRate: Decimal
    var isActive: Bool
    var notes: String

    var paymentType: WorkerPaymentType {
        get {
            if let type = WorkerPaymentType(rawValue: paymentTypeRaw) {
                return type
            }
            return !isOwner && dailyRate > 0 ? .daily : .hourly
        }
        set { paymentTypeRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        name: String,
        role: String,
        isOwner: Bool = false,
        paymentType: WorkerPaymentType? = nil,
        dailyRate: Decimal = 0,
        internalHourlyCost: Decimal,
        sellingHourlyRate: Decimal,
        isActive: Bool = true,
        notes: String = ""
    ) {
        self.id = id
        self.name = name
        self.role = role
        self.isOwner = isOwner
        self.paymentTypeRaw = (paymentType ?? (!isOwner && dailyRate > 0 ? .daily : .hourly)).rawValue
        self.dailyRate = dailyRate
        self.internalHourlyCost = internalHourlyCost
        self.sellingHourlyRate = sellingHourlyRate
        self.isActive = isActive
        self.notes = notes
    }
}

@Model
final class ServiceType {
    @Attribute(.unique) var id: UUID
    var name: String
    var serviceDescription: String
    var defaultRate: Decimal
    var defaultMarkup: Decimal
    var category: String
    var billingUnitRaw: String = BillingUnit.hourly.rawValue
    var isActive: Bool

    var billingUnit: BillingUnit {
        get { BillingUnit(rawValue: billingUnitRaw) ?? .hourly }
        set { billingUnitRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        name: String,
        serviceDescription: String = "",
        defaultRate: Decimal = 0,
        defaultMarkup: Decimal = 0,
        category: String = "Manutenzione",
        billingUnit: BillingUnit = .hourly,
        isActive: Bool = true
    ) {
        self.id = id
        self.name = name
        self.serviceDescription = serviceDescription
        self.defaultRate = defaultRate
        self.defaultMarkup = defaultMarkup
        self.category = category
        self.billingUnitRaw = billingUnit.rawValue
        self.isActive = isActive
    }
}

@Model
final class Job {
    @Attribute(.unique) var id: UUID
    var client: Client?
    var date: Date
    var title: String
    var jobDescription: String
    var serviceType: ServiceType?
    var statusRaw: String
    var notes: String
    var pricingModeRaw: String = JobPricingMode.calculated.rawValue
    var fixedPrice: Decimal = 0
    var sourceRaw: String = InterventionSource.manual.rawValue
    var annualPlanID: UUID?
    var annualPlanItemID: UUID?
    var recurrenceID: UUID?
    var sourceOccurrenceDate: Date?
    var paymentStatusRaw: String = JobPaymentStatus.unpaid.rawValue
    var paymentMethodRaw: String?
    var paidAmount: Decimal = 0
    var paymentDate: Date?
    var paymentNotes: String = ""
    var totalAmount: Decimal = 0
    var invoicedAmount: Decimal = 0
    var billingStatusRaw: String = BillingStatus.daFatturare.rawValue
    var billingOwnerRaw: String = BillingOwner.titolare.rawValue
    var linkedInvoiceIDsRaw: String = ""
    var createdAt: Date
    var updatedAt: Date
    var laborEntries: [LaborEntry]
    var expenses: [Expense]
    var equipmentUsages: [EquipmentUsage] = []
    var invoice: Invoice?

    var status: JobStatus {
        get { JobStatus(rawValue: statusRaw) ?? .draft }
        set { statusRaw = newValue.rawValue }
    }

    var pricingMode: JobPricingMode {
        get { JobPricingMode(rawValue: pricingModeRaw) ?? .calculated }
        set { pricingModeRaw = newValue.rawValue }
    }

    var source: InterventionSource {
        get { InterventionSource(rawValue: sourceRaw) ?? .manual }
        set { sourceRaw = newValue.rawValue }
    }

    var paymentStatus: JobPaymentStatus {
        get { JobPaymentStatus(rawValue: paymentStatusRaw) ?? .unpaid }
        set { paymentStatusRaw = newValue.rawValue }
    }

    var paymentMethod: PaymentMethod? {
        get {
            guard let paymentMethodRaw else { return nil }
            return PaymentMethod(rawValue: paymentMethodRaw)
        }
        set { paymentMethodRaw = newValue?.rawValue }
    }

    var billingStatus: BillingStatus {
        get { BillingStatus(rawValue: billingStatusRaw) ?? .daFatturare }
        set { billingStatusRaw = newValue.rawValue }
    }

    var billingOwner: BillingOwner {
        get { BillingOwner(rawValue: billingOwnerRaw) ?? .titolare }
        set { billingOwnerRaw = newValue.rawValue }
    }

    var remainingBillableAmount: Decimal {
        max(totalAmount - invoicedAmount, 0)
    }

    var linkedInvoiceIds: [UUID] {
        get {
            linkedInvoiceIDsRaw
                .split(separator: ",")
                .compactMap { UUID(uuidString: String($0)) }
        }
        set {
            linkedInvoiceIDsRaw = Array(Set(newValue))
                .sorted { $0.uuidString < $1.uuidString }
                .map(\.uuidString)
                .joined(separator: ",")
        }
    }

    init(
        id: UUID = UUID(),
        client: Client? = nil,
        date: Date = .now,
        title: String,
        jobDescription: String = "",
        serviceType: ServiceType? = nil,
        status: JobStatus = .draft,
        notes: String = "",
        pricingMode: JobPricingMode = .calculated,
        fixedPrice: Decimal = 0,
        source: InterventionSource = .manual,
        annualPlanID: UUID? = nil,
        annualPlanItemID: UUID? = nil,
        recurrenceID: UUID? = nil,
        sourceOccurrenceDate: Date? = nil,
        paymentStatus: JobPaymentStatus = .unpaid,
        paymentMethod: PaymentMethod? = nil,
        paidAmount: Decimal = 0,
        paymentDate: Date? = nil,
        paymentNotes: String = "",
        totalAmount: Decimal = 0,
        invoicedAmount: Decimal = 0,
        billingStatus: BillingStatus = .daFatturare,
        billingOwner: BillingOwner = .titolare,
        linkedInvoiceIds: [UUID] = [],
        createdAt: Date = .now,
        updatedAt: Date = .now,
        laborEntries: [LaborEntry] = [],
        expenses: [Expense] = [],
        equipmentUsages: [EquipmentUsage] = []
    ) {
        self.id = id
        self.client = client
        self.date = date
        self.title = title
        self.jobDescription = jobDescription
        self.serviceType = serviceType
        self.statusRaw = status.rawValue
        self.notes = notes
        self.pricingModeRaw = pricingMode.rawValue
        self.fixedPrice = fixedPrice
        self.sourceRaw = source.rawValue
        self.annualPlanID = annualPlanID
        self.annualPlanItemID = annualPlanItemID
        self.recurrenceID = recurrenceID
        self.sourceOccurrenceDate = sourceOccurrenceDate
        self.paymentStatusRaw = paymentStatus.rawValue
        self.paymentMethodRaw = paymentMethod?.rawValue
        self.paidAmount = paidAmount
        self.paymentDate = paymentDate
        self.paymentNotes = paymentNotes
        self.totalAmount = totalAmount
        self.invoicedAmount = invoicedAmount
        self.billingStatusRaw = billingStatus.rawValue
        self.billingOwnerRaw = billingOwner.rawValue
        self.linkedInvoiceIDsRaw = linkedInvoiceIds
            .map(\.uuidString)
            .sorted()
            .joined(separator: ",")
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.laborEntries = laborEntries
        self.expenses = expenses
        self.equipmentUsages = equipmentUsages
    }
}

@Model
final class ClientIncasso {
    @Attribute(.unique) var id: UUID
    var job: Job?
    var client: Client?
    var linkedJobID: UUID?
    var linkedInvoiceID: UUID?
    var linkedClientID: UUID?
    var date: Date
    var amount: Decimal
    var methodRaw: String
    var notes: String
    var sourceTypeRaw: String = AccountingMovementSourceType.clientIncasso.rawValue
    var originPaymentID: UUID?
    var createdAt: Date

    var method: PaymentMethod {
        get { PaymentMethod(rawValue: methodRaw) ?? .other }
        set { methodRaw = newValue.rawValue }
    }

    var sourceType: AccountingMovementSourceType {
        get { AccountingMovementSourceType(rawValue: sourceTypeRaw) ?? .clientIncasso }
        set { sourceTypeRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        job: Job?,
        client: Client?,
        linkedJobID: UUID? = nil,
        linkedInvoiceID: UUID? = nil,
        linkedClientID: UUID? = nil,
        date: Date = .now,
        amount: Decimal,
        method: PaymentMethod,
        notes: String = "",
        sourceType: AccountingMovementSourceType = .clientIncasso,
        originPaymentID: UUID? = nil,
        createdAt: Date = .now
    ) {
        self.id = id
        self.job = job
        self.client = client
        self.linkedJobID = linkedJobID
        self.linkedInvoiceID = linkedInvoiceID
        self.linkedClientID = linkedClientID
        self.date = date
        self.amount = amount
        self.methodRaw = method.rawValue
        self.notes = notes
        self.sourceTypeRaw = sourceType.rawValue
        self.originPaymentID = originPaymentID
        self.createdAt = createdAt
    }
}

@Model
final class LaborEntry {
    @Attribute(.unique) var id: UUID
    var worker: Worker?
    var hours: Decimal
    var paymentTypeRawSnapshot: String = ""
    var dailyRateSnapshot: Decimal = 0
    var internalHourlyCostSnapshot: Decimal
    var sellingHourlyRateSnapshot: Decimal
    var collaboratorCostSnapshot: Decimal = 0
    var hasCollaboratorCostSnapshot: Bool = false
    var clientChargeSnapshot: Decimal = 0
    var hasClientChargeSnapshot: Bool = false

    var paymentTypeSnapshot: WorkerPaymentType {
        get {
            if let type = WorkerPaymentType(rawValue: paymentTypeRawSnapshot) {
                return type
            }
            if let worker, worker.paymentType == .daily, (dailyRateSnapshot > 0 || worker.dailyRate > 0) {
                return .daily
            }
            return .hourly
        }
        set { paymentTypeRawSnapshot = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        worker: Worker?,
        hours: Decimal,
        paymentTypeSnapshot: WorkerPaymentType? = nil,
        dailyRateSnapshot: Decimal = 0,
        internalHourlyCostSnapshot: Decimal,
        sellingHourlyRateSnapshot: Decimal,
        collaboratorCostSnapshot: Decimal? = nil,
        clientChargeSnapshot: Decimal? = nil
    ) {
        self.id = id
        self.worker = worker
        self.hours = hours
        let resolvedPaymentType = paymentTypeSnapshot ?? worker?.paymentType ?? .hourly
        self.paymentTypeRawSnapshot = resolvedPaymentType.rawValue
        self.dailyRateSnapshot = resolvedPaymentType == .daily && dailyRateSnapshot <= 0
            ? worker?.dailyRate ?? 0
            : dailyRateSnapshot
        self.internalHourlyCostSnapshot = internalHourlyCostSnapshot
        self.sellingHourlyRateSnapshot = sellingHourlyRateSnapshot
        if let collaboratorCostSnapshot {
            self.collaboratorCostSnapshot = collaboratorCostSnapshot
            self.hasCollaboratorCostSnapshot = true
        }
        if let clientChargeSnapshot {
            self.clientChargeSnapshot = clientChargeSnapshot
            self.hasClientChargeSnapshot = true
        }
    }
}

@Model
final class CollaboratorWorkDay {
    @Attribute(.unique) var id: UUID
    var worker: Worker?
    var date: Date
    var dayTypeRaw: String = WorkDayType.fullDay.rawValue
    var dailyAmount: Decimal
    var totalHoursFromJobs: Decimal
    var notes: String

    var dayType: WorkDayType {
        get { WorkDayType(rawValue: dayTypeRaw) ?? .fullDay }
        set { dayTypeRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        worker: Worker?,
        date: Date = .now,
        dayType: WorkDayType = .fullDay,
        dailyAmount: Decimal,
        totalHoursFromJobs: Decimal = 0,
        notes: String = ""
    ) {
        self.id = id
        self.worker = worker
        self.date = date
        self.dayTypeRaw = dayType.rawValue
        self.dailyAmount = dailyAmount
        self.totalHoursFromJobs = totalHoursFromJobs
        self.notes = notes
    }
}

@Model
final class Expense {
    @Attribute(.unique) var id: UUID
    var date: Date
    var client: Client?
    var job: Job?
    var categoryRaw: String
    var supplier: String
    var expenseDescription: String
    var rawCost: Decimal
    var markupPercentage: Decimal
    var isBillable: Bool
    var fundingSourceRaw: String = PaymentFundingSource.standard.rawValue

    var category: ExpenseCategory {
        get { ExpenseCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    var fundingSource: PaymentFundingSource {
        get { PaymentFundingSource(rawValue: fundingSourceRaw) ?? .standard }
        set { fundingSourceRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        date: Date = .now,
        client: Client? = nil,
        job: Job? = nil,
        category: ExpenseCategory,
        supplier: String = "",
        expenseDescription: String,
        rawCost: Decimal,
        markupPercentage: Decimal,
        isBillable: Bool = true,
        fundingSource: PaymentFundingSource = .standard
    ) {
        self.id = id
        self.date = date
        self.client = client
        self.job = job
        self.categoryRaw = category.rawValue
        self.supplier = supplier
        self.expenseDescription = expenseDescription
        self.rawCost = rawCost
        self.markupPercentage = markupPercentage
        self.isBillable = isBillable
        self.fundingSourceRaw = fundingSource.rawValue
    }
}

@Model
final class InvoiceItem {
    @Attribute(.unique) var id: UUID
    var title: String
    var itemDescription: String
    var quantity: Decimal
    var unitPrice: Decimal
    var job: Job?
    /// Durable accounting link. Unlike the SwiftData relationship, this remains
    /// readable after the related job is deleted or replaced by a sync import.
    var linkedJobID: UUID?

    init(
        id: UUID = UUID(),
        title: String,
        itemDescription: String = "",
        quantity: Decimal = 1,
        unitPrice: Decimal,
        job: Job? = nil,
        linkedJobID: UUID? = nil
    ) {
        self.id = id
        self.title = title
        self.itemDescription = itemDescription
        self.quantity = quantity
        self.unitPrice = unitPrice
        self.job = job
        self.linkedJobID = linkedJobID
    }
}

@Model
final class Invoice {
    @Attribute(.unique) var id: UUID
    var invoiceNumber: Int
    var year: Int
    var documentNumber: String = ""
    var client: Client?
    var dateIssued: Date
    var dueDate: Date
    var statusRaw: String
    var draftKindRaw: String = ""
    var notes: String
    var documentTypeRaw: String = InvoiceDocumentType.invoice.rawValue
    var taxRateSnapshot: Decimal = 0
    var isCreditNote: Bool = false
    var sentOn: Date?
    var sourceInvoice: Invoice?
    var linkedInvoiceIDsRaw: String = ""
    var items: [InvoiceItem]
    var payments: [Payment]

    var status: InvoiceStatus {
        get { InvoiceStatus(rawValue: statusRaw) ?? .draft }
        set { statusRaw = newValue.rawValue }
    }

    var documentType: InvoiceDocumentType {
        get {
            if isCreditNote { return .creditNote }
            return InvoiceDocumentType(rawValue: documentTypeRaw) ?? .invoice
        }
        set {
            documentTypeRaw = newValue.rawValue
            isCreditNote = newValue == .creditNote
        }
    }

    var displayNumber: String {
        let cleanNumber = documentNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleanNumber.isEmpty ? "\(year)/\(String(format: "%03d", invoiceNumber))" : cleanNumber
    }

    var linkedInvoiceIds: [UUID] {
        get {
            linkedInvoiceIDsRaw
                .split(separator: ",")
                .compactMap { UUID(uuidString: String($0)) }
        }
        set {
            linkedInvoiceIDsRaw = Array(Set(newValue))
                .sorted { $0.uuidString < $1.uuidString }
                .map(\.uuidString)
                .joined(separator: ",")
        }
    }

    init(
        id: UUID = UUID(),
        invoiceNumber: Int,
        year: Int,
        documentNumber: String = "",
        client: Client?,
        dateIssued: Date = .now,
        dueDate: Date,
        status: InvoiceStatus = .draft,
        draftKind: String = "",
        notes: String = "",
        documentType: InvoiceDocumentType = .invoice,
        taxRateSnapshot: Decimal = 0,
        isCreditNote: Bool = false,
        sentOn: Date? = nil,
        sourceInvoice: Invoice? = nil,
        linkedInvoiceIds: [UUID] = [],
        items: [InvoiceItem] = [],
        payments: [Payment] = []
    ) {
        self.id = id
        self.invoiceNumber = invoiceNumber
        self.year = year
        self.documentNumber = documentNumber
        self.client = client
        self.dateIssued = dateIssued
        self.dueDate = dueDate
        self.statusRaw = status.rawValue
        self.draftKindRaw = draftKind
        self.notes = notes
        let resolvedDocumentType: InvoiceDocumentType = isCreditNote ? .creditNote : documentType
        self.documentTypeRaw = resolvedDocumentType.rawValue
        self.taxRateSnapshot = taxRateSnapshot
        self.isCreditNote = resolvedDocumentType == .creditNote
        self.sentOn = sentOn
        self.sourceInvoice = sourceInvoice
        self.linkedInvoiceIDsRaw = linkedInvoiceIds
            .map(\.uuidString)
            .sorted()
            .joined(separator: ",")
        self.items = items
        self.payments = payments
    }
}

@Model
final class Payment {
    @Attribute(.unique) var id: UUID
    var invoice: Invoice?
    var client: Client?
    var date: Date
    var amount: Decimal
    var methodRaw: String
    var notes: String
    var sourceTypeRaw: String = AccountingMovementSourceType.invoicePayment.rawValue
    var originPaymentID: UUID?

    var method: PaymentMethod {
        get { PaymentMethod(rawValue: methodRaw) ?? .other }
        set { methodRaw = newValue.rawValue }
    }

    var sourceType: AccountingMovementSourceType {
        get { AccountingMovementSourceType(rawValue: sourceTypeRaw) ?? .invoicePayment }
        set { sourceTypeRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        invoice: Invoice?,
        client: Client?,
        date: Date = .now,
        amount: Decimal,
        method: PaymentMethod,
        notes: String = "",
        sourceType: AccountingMovementSourceType = .invoicePayment,
        originPaymentID: UUID? = nil
    ) {
        self.id = id
        self.invoice = invoice
        self.client = client
        self.date = date
        self.amount = amount
        self.methodRaw = method.rawValue
        self.notes = notes
        self.sourceTypeRaw = sourceType.rawValue
        self.originPaymentID = originPaymentID
    }
}

@Model
final class RecurringJob {
    @Attribute(.unique) var id: UUID
    var client: Client?
    var serviceType: ServiceType?
    var title: String
    var frequencyRaw: String
    var nextDate: Date
    var isActive: Bool
    var notes: String

    var frequency: RecurrenceFrequency {
        get { RecurrenceFrequency(rawValue: frequencyRaw) ?? .monthly }
        set { frequencyRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        client: Client?,
        serviceType: ServiceType?,
        title: String,
        frequency: RecurrenceFrequency,
        nextDate: Date,
        isActive: Bool = true,
        notes: String = ""
    ) {
        self.id = id
        self.client = client
        self.serviceType = serviceType
        self.title = title
        self.frequencyRaw = frequency.rawValue
        self.nextDate = nextDate
        self.isActive = isActive
        self.notes = notes
    }
}

@Model
final class Project {
    @Attribute(.unique) var id: UUID
    var client: Client?
    var title: String
    var projectDescription: String
    var statusRaw: String
    var startDate: Date
    var endDate: Date?
    var items: [ProjectItem]
    var deposits: [ProjectDeposit] = []

    var status: ProjectStatus {
        get { ProjectStatus(rawValue: statusRaw) ?? .planned }
        set { statusRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        client: Client?,
        title: String,
        projectDescription: String = "",
        status: ProjectStatus = .planned,
        startDate: Date = .now,
        endDate: Date? = nil,
        items: [ProjectItem] = [],
        deposits: [ProjectDeposit] = []
    ) {
        self.id = id
        self.client = client
        self.title = title
        self.projectDescription = projectDescription
        self.statusRaw = status.rawValue
        self.startDate = startDate
        self.endDate = endDate
        self.items = items
        self.deposits = deposits
    }
}

@Model
final class ProjectDeposit {
    @Attribute(.unique) var id: UUID
    var project: Project?
    var date: Date
    var amount: Decimal
    var notes: String

    init(id: UUID = UUID(), project: Project?, date: Date = .now, amount: Decimal, notes: String = "") {
        self.id = id
        self.project = project
        self.date = date
        self.amount = amount
        self.notes = notes
    }
}

@Model
final class ProjectItem {
    @Attribute(.unique) var id: UUID
    var title: String
    var itemDescription: String
    var estimatedCost: Decimal
    var realCost: Decimal
    var chargedAmount: Decimal
    var statusRaw: String
    var notes: String

    var status: ProjectStatus {
        get { ProjectStatus(rawValue: statusRaw) ?? .planned }
        set { statusRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        title: String,
        itemDescription: String = "",
        estimatedCost: Decimal = 0,
        realCost: Decimal = 0,
        chargedAmount: Decimal = 0,
        status: ProjectStatus = .planned,
        notes: String = ""
    ) {
        self.id = id
        self.title = title
        self.itemDescription = itemDescription
        self.estimatedCost = estimatedCost
        self.realCost = realCost
        self.chargedAmount = chargedAmount
        self.statusRaw = status.rawValue
        self.notes = notes
    }
}

@Model
final class BusinessSettings {
    @Attribute(.unique) var id: UUID
    var businessName: String
    var businessEmail: String
    var businessPhone: String
    var businessAddress: String
    var currencyCode: String
    var defaultMaterialMarkup: Decimal
    var defaultNurseryMarkup: Decimal
    var defaultExternalServiceMarkup: Decimal
    var defaultLaborMarkup: Decimal
    var invoiceDueDays: Int
    var taxRate: Decimal
    var legacyIncassoMigrationVersion: Int = 0
    var invoiceItemLinkMigrationVersion: Int = 0

    init(
        id: UUID = UUID(),
        businessName: String = "GardenOps Gestionale",
        businessEmail: String = "",
        businessPhone: String = "",
        businessAddress: String = "",
        currencyCode: String = "EUR",
        defaultMaterialMarkup: Decimal = 25,
        defaultNurseryMarkup: Decimal = 30,
        defaultExternalServiceMarkup: Decimal = 20,
        defaultLaborMarkup: Decimal = 0,
        invoiceDueDays: Int = 30,
        taxRate: Decimal = 0,
        legacyIncassoMigrationVersion: Int = 0,
        invoiceItemLinkMigrationVersion: Int = 0
    ) {
        self.id = id
        self.businessName = businessName
        self.businessEmail = businessEmail
        self.businessPhone = businessPhone
        self.businessAddress = businessAddress
        self.currencyCode = currencyCode
        self.defaultMaterialMarkup = defaultMaterialMarkup
        self.defaultNurseryMarkup = defaultNurseryMarkup
        self.defaultExternalServiceMarkup = defaultExternalServiceMarkup
        self.defaultLaborMarkup = defaultLaborMarkup
        self.invoiceDueDays = invoiceDueDays
        self.taxRate = taxRate
        self.legacyIncassoMigrationVersion = legacyIncassoMigrationVersion
        self.invoiceItemLinkMigrationVersion = invoiceItemLinkMigrationVersion
    }
}

@Model
final class Equipment {
    @Attribute(.unique) var id: UUID
    var name: String
    var hourlyCharge: Decimal
    var internalHourlyCost: Decimal
    var billingUnitRaw: String = BillingUnit.hourly.rawValue
    var isActive: Bool
    var notes: String

    var billingUnit: BillingUnit {
        get { BillingUnit(rawValue: billingUnitRaw) ?? .hourly }
        set { billingUnitRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        name: String,
        hourlyCharge: Decimal,
        internalHourlyCost: Decimal = 0,
        billingUnit: BillingUnit = .hourly,
        isActive: Bool = true,
        notes: String = ""
    ) {
        self.id = id
        self.name = name
        self.hourlyCharge = hourlyCharge
        self.internalHourlyCost = internalHourlyCost
        self.billingUnitRaw = billingUnit.rawValue
        self.isActive = isActive
        self.notes = notes
    }
}

@Model
final class EquipmentUsage {
    @Attribute(.unique) var id: UUID
    var job: Job?
    var equipment: Equipment?
    var equipmentNameSnapshot: String = ""
    var hours: Decimal
    var hourlyChargeSnapshot: Decimal
    var internalHourlyCostSnapshot: Decimal
    var billingUnitRawSnapshot: String = BillingUnit.hourly.rawValue
    var notes: String = ""

    var billingUnitSnapshot: BillingUnit {
        get { BillingUnit(rawValue: billingUnitRawSnapshot) ?? .hourly }
        set { billingUnitRawSnapshot = newValue.rawValue }
    }

    var displayName: String {
        let snapshot = equipmentNameSnapshot.trimmingCharacters(in: .whitespacesAndNewlines)
        if !snapshot.isEmpty { return snapshot }
        return equipment?.name ?? "Attrezzatura"
    }

    init(
        id: UUID = UUID(),
        job: Job?,
        equipment: Equipment?,
        equipmentNameSnapshot: String = "",
        hours: Decimal,
        hourlyChargeSnapshot: Decimal,
        internalHourlyCostSnapshot: Decimal,
        billingUnitSnapshot: BillingUnit = .hourly,
        notes: String = ""
    ) {
        self.id = id
        self.job = job
        self.equipment = equipment
        let cleanName = equipmentNameSnapshot.trimmingCharacters(in: .whitespacesAndNewlines)
        self.equipmentNameSnapshot = cleanName.isEmpty ? equipment?.name ?? "" : cleanName
        self.hours = hours
        self.hourlyChargeSnapshot = hourlyChargeSnapshot
        self.internalHourlyCostSnapshot = internalHourlyCostSnapshot
        self.billingUnitRawSnapshot = billingUnitSnapshot.rawValue
        self.notes = notes
    }
}

@Model
final class WorkerPayment {
    @Attribute(.unique) var id: UUID
    var worker: Worker?
    var date: Date
    var amount: Decimal
    var methodRaw: String = PaymentMethod.bankTransfer.rawValue
    var notes: String
    var periodFrom: Date?
    var periodTo: Date?
    var fundingSourceRaw: String = PaymentFundingSource.standard.rawValue

    var method: PaymentMethod {
        get { PaymentMethod(rawValue: methodRaw) ?? .other }
        set { methodRaw = newValue.rawValue }
    }

    var fundingSource: PaymentFundingSource {
        get { PaymentFundingSource(rawValue: fundingSourceRaw) ?? .standard }
        set { fundingSourceRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        worker: Worker?,
        date: Date = .now,
        amount: Decimal,
        method: PaymentMethod = .bankTransfer,
        notes: String = "",
        periodFrom: Date? = nil,
        periodTo: Date? = nil,
        fundingSource: PaymentFundingSource = .standard
    ) {
        self.id = id
        self.worker = worker
        self.date = date
        self.amount = amount
        self.methodRaw = method.rawValue
        self.notes = notes
        self.periodFrom = periodFrom
        self.periodTo = periodTo
        self.fundingSourceRaw = fundingSource.rawValue
    }
}

@Model
final class SupplierBill {
    @Attribute(.unique) var id: UUID
    var supplier: String
    var date: Date
    var dueDate: Date
    var billDescription: String
    var amount: Decimal
    var statusRaw: String
    var paidOn: Date?
    var notes: String
    var fundingSourceRaw: String = PaymentFundingSource.standard.rawValue

    var status: BillStatus {
        get { BillStatus(rawValue: statusRaw) ?? .open }
        set { statusRaw = newValue.rawValue }
    }

    var fundingSource: PaymentFundingSource {
        get { PaymentFundingSource(rawValue: fundingSourceRaw) ?? .standard }
        set { fundingSourceRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        supplier: String,
        date: Date = .now,
        dueDate: Date,
        billDescription: String,
        amount: Decimal,
        status: BillStatus = .open,
        paidOn: Date? = nil,
        notes: String = "",
        fundingSource: PaymentFundingSource = .standard
    ) {
        self.id = id
        self.supplier = supplier
        self.date = date
        self.dueDate = dueDate
        self.billDescription = billDescription
        self.amount = amount
        self.statusRaw = status.rawValue
        self.paidOn = paidOn
        self.notes = notes
        self.fundingSourceRaw = fundingSource.rawValue
    }
}

@Model
final class AnnualMaintenancePlan {
    @Attribute(.unique) var id: UUID
    var client: Client?
    var year: Int
    var name: String
    var notes: String
    var isActive: Bool
    var createdAt: Date
    var updatedAt: Date
    var items: [AnnualMaintenancePlanItem]

    init(
        id: UUID = UUID(),
        client: Client?,
        year: Int,
        name: String,
        notes: String = "",
        isActive: Bool = true,
        createdAt: Date = .now,
        updatedAt: Date = .now,
        items: [AnnualMaintenancePlanItem] = []
    ) {
        self.id = id
        self.client = client
        self.year = year
        self.name = name
        self.notes = notes
        self.isActive = isActive
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.items = items
    }
}

@Model
final class AnnualMaintenancePlanItem {
    @Attribute(.unique) var id: UUID
    var plan: AnnualMaintenancePlan?
    var client: Client?
    var date: Date
    var serviceNameSnapshot: String
    var serviceType: ServiceType?
    var itemDescription: String
    var statusRaw: String
    var colorTag: String
    var priceModeRaw: String
    var amount: Decimal
    var recurrenceNote: String
    var generatedJob: Job?
    var createdAt: Date
    var updatedAt: Date

    var status: AnnualPlanItemStatus {
        get { AnnualPlanItemStatus(rawValue: statusRaw) ?? .planned }
        set { statusRaw = newValue.rawValue }
    }

    var priceMode: AnnualPlanPriceMode {
        get { AnnualPlanPriceMode(rawValue: priceModeRaw) ?? .none }
        set { priceModeRaw = newValue.rawValue }
    }

    var displayServiceName: String {
        let clean = serviceNameSnapshot.trimmingCharacters(in: .whitespacesAndNewlines)
        if !clean.isEmpty { return clean }
        return serviceType?.name ?? "Lavoro programmato"
    }

    var isGeneratedJobMissing: Bool {
        status == .generated && generatedJob == nil
    }

    init(
        id: UUID = UUID(),
        plan: AnnualMaintenancePlan?,
        client: Client?,
        date: Date,
        serviceNameSnapshot: String,
        serviceType: ServiceType? = nil,
        itemDescription: String = "",
        status: AnnualPlanItemStatus = .planned,
        colorTag: String = "",
        priceMode: AnnualPlanPriceMode = .none,
        amount: Decimal = 0,
        recurrenceNote: String = "",
        generatedJob: Job? = nil,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.plan = plan
        self.client = client
        self.date = date
        let cleanService = serviceNameSnapshot.trimmingCharacters(in: .whitespacesAndNewlines)
        self.serviceNameSnapshot = cleanService.isEmpty ? serviceType?.name ?? "Lavoro programmato" : cleanService
        self.serviceType = serviceType
        self.itemDescription = itemDescription
        self.statusRaw = status.rawValue
        self.colorTag = colorTag
        self.priceModeRaw = priceMode.rawValue
        self.amount = amount
        self.recurrenceNote = recurrenceNote
        self.generatedJob = generatedJob
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

@Model
final class ContractPricingRule {
    @Attribute(.unique) var id: UUID
    var client: Client?
    var serviceName: String
    var pricingTypeRaw: String
    var amount: Decimal
    var notes: String
    var isActive: Bool

    var pricingType: ContractPricingType {
        get { ContractPricingType(rawValue: pricingTypeRaw) ?? .custom }
        set { pricingTypeRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        client: Client?,
        serviceName: String,
        pricingType: ContractPricingType,
        amount: Decimal = 0,
        notes: String = "",
        isActive: Bool = true
    ) {
        self.id = id
        self.client = client
        self.serviceName = serviceName
        self.pricingTypeRaw = pricingType.rawValue
        self.amount = amount
        self.notes = notes
        self.isActive = isActive
    }
}

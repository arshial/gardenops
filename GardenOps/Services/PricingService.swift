import Foundation
import SwiftData

struct JobFinancials {
    let ownerLaborCost: Decimal
    let ownerLaborCharge: Decimal
    let collaboratorLaborCost: Decimal
    let collaboratorLaborCharge: Decimal
    let expenseCost: Decimal
    let expenseCharge: Decimal
    let equipmentCost: Decimal
    let equipmentCharge: Decimal
    let fixedPrice: Decimal?

    var laborCost: Decimal { collaboratorLaborCost }
    var laborCharge: Decimal { ownerLaborCharge + collaboratorLaborCharge }
    var ownerLaborValue: Decimal { ownerLaborCharge }
    var ownerLaborProfit: Decimal { ownerLaborCharge - ownerLaborCost }
    var collaboratorLaborProfit: Decimal { collaboratorLaborCharge - collaboratorLaborCost }
    var expenseProfit: Decimal { expenseCharge - expenseCost }
    var equipmentProfit: Decimal { equipmentCharge - equipmentCost }
    var internalCost: Decimal { collaboratorLaborCost + expenseCost + equipmentCost }
    var calculatedPrice: Decimal { laborCharge + expenseCharge + equipmentCharge }
    var sellingPrice: Decimal { fixedPrice ?? calculatedPrice }
    var fixedPriceAdjustment: Decimal { fixedPrice.map { $0 - calculatedPrice } ?? 0 }
    var profit: Decimal {
        ownerLaborValue
            + collaboratorLaborProfit
            + expenseProfit
            + equipmentProfit
            + fixedPriceAdjustment
    }
    var amountDue: Decimal { max(0, sellingPrice) }
}

struct LaborPricingItem {
    let isOwner: Bool
    let hours: Decimal
    let paymentType: WorkerPaymentType
    let dailyRate: Decimal
    let dailyAllocationHours: Decimal?
    let internalHourlyCost: Decimal
    let sellingHourlyRate: Decimal
    let internalCostOverride: Decimal?
    let clientChargeOverride: Decimal?

    init(
        isOwner: Bool,
        hours: Decimal,
        paymentType: WorkerPaymentType = .hourly,
        dailyRate: Decimal = 0,
        dailyAllocationHours: Decimal? = nil,
        internalHourlyCost: Decimal,
        sellingHourlyRate: Decimal,
        internalCostOverride: Decimal? = nil,
        clientChargeOverride: Decimal? = nil
    ) {
        self.isOwner = isOwner
        self.hours = hours
        self.paymentType = paymentType
        self.dailyRate = dailyRate
        self.dailyAllocationHours = dailyAllocationHours
        self.internalHourlyCost = internalHourlyCost
        self.sellingHourlyRate = sellingHourlyRate
        self.internalCostOverride = internalCostOverride
        self.clientChargeOverride = clientChargeOverride
    }

    var workedHours: Decimal { max(0, hours) }

    var clientCharge: Decimal {
        if let clientChargeOverride {
            return clientChargeOverride
        }
        return workedHours * sellingHourlyRate
    }

    var collaboratorCost: Decimal {
        if let internalCostOverride {
            return internalCostOverride
        }
        if !isOwner, paymentType == .daily, dailyRate > 0 {
            let allocationHours = dailyAllocationHours ?? workedHours
            guard workedHours > 0, allocationHours > 0 else { return dailyRate }
            return dailyRate * workedHours / allocationHours
        }
        return workedHours * internalHourlyCost
    }

    var internalCost: Decimal {
        collaboratorCost
    }

    var charge: Decimal {
        clientCharge
    }
}

struct ExpensePricingItem {
    let rawCost: Decimal
    let markupPercentage: Decimal
    let isBillable: Bool
}

struct LaborRowAccountingValues {
    let workedHours: Decimal
    let clientCharge: Decimal
    let collaboratorCost: Decimal
}

enum PricingService {
    static func laborRowAccounting(
        isOwner: Bool,
        workedHours: Decimal,
        paymentType: WorkerPaymentType,
        dailyRate: Decimal,
        internalHourlyCost: Decimal,
        sellingRate: Decimal,
        dayType: WorkDayType = .fullDay,
        customDailyAmount: Decimal? = nil,
        ownerAmount: Decimal? = nil
    ) -> LaborRowAccountingValues {
        let workedHours = max(0, workedHours)
        let clientCharge: Decimal
        if isOwner, let ownerAmount, ownerAmount >= 0 {
            clientCharge = ownerAmount
        } else {
            clientCharge = workedHours * max(0, sellingRate)
        }

        let collaboratorCost: Decimal
        if isOwner {
            collaboratorCost = 0
        } else {
            switch paymentType {
            case .daily:
                switch dayType {
                case .fullDay:
                    collaboratorCost = max(0, dailyRate)
                case .halfDay:
                    collaboratorCost = max(0, dailyRate) / Decimal(2)
                case .custom:
                    collaboratorCost = max(0, customDailyAmount ?? 0)
                }
            case .hourly:
                collaboratorCost = workedHours * max(0, internalHourlyCost)
            }
        }

        return LaborRowAccountingValues(
            workedHours: workedHours,
            clientCharge: clientCharge,
            collaboratorCost: collaboratorCost
        )
    }

    static func laborCost(_ entry: LaborEntry) -> Decimal {
        if entry.hasCollaboratorCostSnapshot {
            return entry.collaboratorCostSnapshot
        }
        return entry.hours * entry.internalHourlyCostSnapshot
    }

    static func laborCost(
        _ entry: LaborEntry,
        in job: Job,
        allJobs: [Job],
        workDays: [CollaboratorWorkDay] = []
    ) -> Decimal {
        if entry.paymentTypeSnapshot == .daily, entry.worker?.isOwner != true {
            return CollaboratorAccountingService.allocatedCost(for: entry, in: job, allJobs: allJobs, workDays: workDays)
        }
        if entry.hasCollaboratorCostSnapshot {
            return entry.collaboratorCostSnapshot
        }
        return CollaboratorAccountingService.allocatedCost(for: entry, in: job, allJobs: allJobs, workDays: workDays)
    }

    static func laborCharge(_ entry: LaborEntry) -> Decimal {
        if entry.hasClientChargeSnapshot {
            return entry.clientChargeSnapshot
        }
        return entry.hours * entry.sellingHourlyRateSnapshot
    }

    static func laborProfit(_ entry: LaborEntry) -> Decimal {
        laborCharge(entry) - laborCost(entry)
    }

    static func laborProfit(
        _ entry: LaborEntry,
        in job: Job,
        allJobs: [Job],
        workDays: [CollaboratorWorkDay] = []
    ) -> Decimal {
        laborCharge(entry) - laborCost(entry, in: job, allJobs: allJobs, workDays: workDays)
    }

    static func isOwnerLabor(_ entry: LaborEntry) -> Bool {
        entry.worker?.isOwner == true
    }

    static func expenseCharge(_ expense: Expense) -> Decimal {
        guard expense.isBillable else { return 0 }
        return expense.rawCost * (1 + expense.markupPercentage / 100)
    }

    static func expenseProfit(_ expense: Expense) -> Decimal {
        expenseCharge(expense) - expense.rawCost
    }

    static func paymentStatus(paidAmount: Decimal, totalAmount: Decimal) -> JobPaymentStatus {
        let paidAmount = max(0, paidAmount)
        guard paidAmount > 0 else { return .unpaid }

        let totalAmount = max(0, totalAmount)
        if totalAmount <= 0 || paidAmount >= totalAmount {
            return .paid
        }
        return .partiallyPaid
    }

    static func financials(
        for job: Job,
        allJobs: [Job]? = nil,
        workDays: [CollaboratorWorkDay] = []
    ) -> JobFinancials {
        financials(
            laborItems: job.laborEntries.map { entry in
                LaborPricingItem(
                    isOwner: isOwnerLabor(entry),
                    hours: entry.hours,
                    paymentType: entry.paymentTypeSnapshot,
                    dailyRate: entry.dailyRateSnapshot,
                    dailyAllocationHours: entry.hours,
                    internalHourlyCost: entry.internalHourlyCostSnapshot,
                    sellingHourlyRate: entry.sellingHourlyRateSnapshot,
                    internalCostOverride: CollaboratorAccountingService.allocatedCost(
                        for: entry,
                        in: job,
                        allJobs: allJobs ?? [job],
                        workDays: workDays
                    ),
                    clientChargeOverride: entry.hasClientChargeSnapshot ? entry.clientChargeSnapshot : nil
                )
            },
            expenseItems: job.expenses.map {
                ExpensePricingItem(
                    rawCost: $0.rawCost,
                    markupPercentage: $0.markupPercentage,
                    isBillable: $0.isBillable
                )
            },
            equipmentCost: job.equipmentUsages.reduce(0) {
                $0 + ($1.hours * $1.internalHourlyCostSnapshot)
            },
            equipmentCharge: job.equipmentUsages.reduce(0) {
                $0 + ($1.hours * $1.hourlyChargeSnapshot)
            },
            fixedPrice: job.pricingMode == .fixed ? job.fixedPrice : nil
        )
    }

    static func financials(
        laborItems: [LaborPricingItem],
        expenseItems: [ExpensePricingItem],
        equipmentCost: Decimal = 0,
        equipmentCharge: Decimal = 0,
        fixedPrice: Decimal? = nil
    ) -> JobFinancials {
        let ownerItems = laborItems.filter { $0.isOwner }
        let collaboratorItems = laborItems.filter { !$0.isOwner }
        let expenseCost = expenseItems.reduce(Decimal(0)) { $0 + $1.rawCost }
        let expenseCharge = expenseItems.reduce(Decimal(0)) { partial, expense in
            guard expense.isBillable else { return partial }
            return partial + expense.rawCost * (1 + expense.markupPercentage / 100)
        }
        return JobFinancials(
            ownerLaborCost: ownerItems.reduce(Decimal(0)) { $0 + $1.internalCost },
            ownerLaborCharge: ownerItems.reduce(Decimal(0)) { $0 + $1.charge },
            collaboratorLaborCost: collaboratorItems.reduce(Decimal(0)) { $0 + $1.internalCost },
            collaboratorLaborCharge: collaboratorItems.reduce(Decimal(0)) { $0 + $1.charge },
            expenseCost: expenseCost,
            expenseCharge: expenseCharge,
            equipmentCost: equipmentCost,
            equipmentCharge: equipmentCharge,
            fixedPrice: fixedPrice
        )
    }

    static func projectFinancials(for project: Project) -> (cost: Decimal, charged: Decimal, profit: Decimal) {
        let cost = project.items.reduce(0) { $0 + $1.realCost }
        let charged = project.items.reduce(0) { $0 + $1.chargedAmount }
        return (cost, charged, charged - cost)
    }

    static func projectDeposits(_ project: Project) -> Decimal {
        project.deposits.reduce(0) { $0 + $1.amount }
    }

    static func defaultMarkup(for category: ExpenseCategory, settings: BusinessSettings?) -> Decimal {
        guard let settings else { return 0 }
        return switch category {
        case .nursery: settings.defaultNurseryMarkup
        case .materials: settings.defaultMaterialMarkup
        case .externalServices: settings.defaultExternalServiceMarkup
        default: 0
        }
    }
}

enum ClientIncassoService {
    static func incassi(for job: Job, in incassi: [ClientIncasso]) -> [ClientIncasso] {
        self.incassi(for: job.id, in: incassi)
    }

    static func incassi(for jobID: UUID, in incassi: [ClientIncasso]) -> [ClientIncasso] {
        incassi
            .filter { $0.linkedJobID == jobID }
            .sorted { $0.date > $1.date }
    }

    static func total(for job: Job, incassi: [ClientIncasso]) -> Decimal {
        let linked = self.incassi(for: job.id, in: incassi)
        guard !linked.isEmpty else { return max(0, job.paidAmount) }
        return linked.reduce(Decimal(0)) { $0 + max(0, $1.amount) }
    }

    static func total(for jobID: UUID, incassi: [ClientIncasso]) -> Decimal {
        self.incassi(for: jobID, in: incassi)
            .reduce(Decimal(0)) { $0 + max(0, $1.amount) }
    }

    static func remaining(for job: Job, totalAmount: Decimal, incassi: [ClientIncasso]) -> Decimal {
        max(0, max(0, totalAmount) - total(for: job, incassi: incassi))
    }

    static func status(for job: Job, totalAmount: Decimal, incassi: [ClientIncasso]) -> JobPaymentStatus {
        PricingService.paymentStatus(
            paidAmount: total(for: job, incassi: incassi),
            totalAmount: totalAmount
        )
    }

    static func syncLegacyFields(for job: Job, incassi: [ClientIncasso], totalAmount: Decimal) {
        let linked = self.incassi(for: job, in: incassi)
        let total = linked.reduce(Decimal(0)) { $0 + max(0, $1.amount) }
        job.paidAmount = total
        job.paymentStatus = PricingService.paymentStatus(paidAmount: total, totalAmount: totalAmount)
        if let latest = linked.first {
            job.paymentMethod = latest.method
            job.paymentDate = latest.date
            job.paymentNotes = latest.notes
        } else {
            job.paymentMethod = nil
            job.paymentDate = nil
            job.paymentNotes = ""
        }
        job.updatedAt = .now
    }

}

struct WorkerWorkday: Identifiable {
    let workerID: UUID
    let date: Date
    let jobCount: Int
    let hours: Decimal
    let accrued: Decimal
    let dayType: WorkDayType
    let notes: String
    let allocations: [WorkerWorkdayAllocation]

    var id: String {
        "\(workerID.uuidString)-\(Int(date.timeIntervalSince1970))"
    }
}

struct WorkerWorkdayAllocation: Identifiable {
    let id: UUID
    let jobID: UUID
    let jobTitle: String
    let hours: Decimal
    let amount: Decimal
}

struct WorkerAccountingSummary {
    let workedDays: Int
    let totalHours: Decimal
    let accrued: Decimal
    let paid: Decimal

    var balance: Decimal {
        max(0, accrued - paid)
    }

    var credit: Decimal {
        max(0, paid - accrued)
    }
}

struct WorkerReportItem: Identifiable {
    let workerID: UUID
    let workerName: String
    let isOwner: Bool
    let paymentType: WorkerPaymentType
    let workedDays: Int
    let totalHours: Decimal
    let accrued: Decimal
    let paid: Decimal
    let balance: Decimal
    let credit: Decimal

    var id: UUID { workerID }
}

struct WorkerAccountingReport {
    let items: [WorkerReportItem]

    var openBalance: Decimal {
        CollaboratorAccountingService.openBalance(for: items)
    }
}

enum CollaboratorAccountingService {
    static func standardDailyAmount(
        for worker: Worker,
        dayType: WorkDayType,
        dailyRateOverride: Decimal? = nil
    ) -> Decimal {
        let fullDayAmount = max(0, dailyRateOverride ?? worker.dailyRate)
        switch dayType {
        case .fullDay, .custom:
            return fullDayAmount
        case .halfDay:
            return fullDayAmount / Decimal(2)
        }
    }

    static func apply(
        dayType: WorkDayType,
        to workDay: CollaboratorWorkDay,
        worker: Worker,
        dailyRateOverride: Decimal? = nil,
        customAmount: Decimal? = nil
    ) {
        workDay.dayType = dayType
        switch dayType {
        case .fullDay, .halfDay:
            let amount = standardDailyAmount(
                for: worker,
                dayType: dayType,
                dailyRateOverride: dailyRateOverride
            )
            if amount > 0 {
                workDay.dailyAmount = amount
            }
        case .custom:
            if let customAmount, customAmount >= 0 {
                workDay.dailyAmount = customAmount
            } else if workDay.dailyAmount <= 0 {
                workDay.dailyAmount = standardDailyAmount(
                    for: worker,
                    dayType: .fullDay,
                    dailyRateOverride: dailyRateOverride
                )
            }
        }
    }

    static func summary(
        for worker: Worker,
        jobs: [Job],
        payments: [WorkerPayment],
        workDays: [CollaboratorWorkDay] = [],
        calendar: Calendar = .current
    ) -> WorkerAccountingSummary {
        let days = workdays(for: worker, jobs: jobs, workDays: workDays, calendar: calendar)
        let paid = worker.isOwner ? 0 : payments
            .filter { $0.worker?.id == worker.id }
            .reduce(Decimal(0)) { $0 + $1.amount }
        let accrued = worker.isOwner ? 0 : days.reduce(Decimal(0)) { $0 + $1.accrued }

        return WorkerAccountingSummary(
            workedDays: days.count,
            totalHours: days.reduce(Decimal(0)) { $0 + $1.hours },
            accrued: accrued,
            paid: paid
        )
    }

    static func workdays(
        for worker: Worker,
        jobs: [Job],
        workDays: [CollaboratorWorkDay] = [],
        calendar: Calendar = .current
    ) -> [WorkerWorkday] {
        dailyGroups(for: worker, jobs: jobs, calendar: calendar)
            .map { group in
                let persisted = persistedWorkDay(for: worker, on: group.day, workDays: workDays, calendar: calendar)
                let dailyAmount = group.hasDailyEntries ? dailyAmount(for: worker, group: group, persisted: persisted) : 0
                return WorkerWorkday(
                    workerID: worker.id,
                    date: group.day,
                    jobCount: group.jobIDs.count,
                    hours: group.hours,
                    accrued: group.hourlyFallbackCost + dailyAmount,
                    dayType: persisted?.dayType ?? .fullDay,
                    notes: persisted?.notes ?? "",
                    allocations: dailyAllocationRows(for: dailyAmount, group: group)
                )
            }
            .sorted { $0.date > $1.date }
    }

    static func allocatedCost(
        for entry: LaborEntry,
        in job: Job,
        allJobs: [Job],
        workDays: [CollaboratorWorkDay] = [],
        calendar: Calendar = .current
    ) -> Decimal {
        let hourlyCost = fallbackCost(for: entry)
        guard
            let worker = entry.worker,
            !worker.isOwner,
            entry.paymentTypeSnapshot == .daily,
            job.status != .cancelled
        else {
            return entry.hasCollaboratorCostSnapshot ? entry.collaboratorCostSnapshot : hourlyCost
        }

        let day = calendar.startOfDay(for: job.date)
        let group = dailyGroups(for: worker, jobs: allJobs, calendar: calendar)
            .first { calendar.isDate($0.day, inSameDayAs: day) }
        let persisted = persistedWorkDay(for: worker, on: day, workDays: workDays, calendar: calendar)

        guard let group, group.hasDailyEntries else { return hourlyCost }
        let amount = dailyAmount(for: worker, group: group, persisted: persisted)
        return dailyAllocations(for: amount, group: group)[entry.id] ?? 0
    }

    @MainActor
    static func ensureWorkDays(
        for job: Job,
        allJobs: [Job],
        workDays: [CollaboratorWorkDay],
        context: ModelContext,
        calendar: Calendar = .current
    ) {
        let workers = uniqueDailyWorkers(in: [job])
        for worker in workers {
            ensureWorkDay(for: worker, on: job.date, jobs: allJobs, workDays: workDays, context: context, calendar: calendar)
        }
    }

    @MainActor
    static func synchronize(
        workDays: [CollaboratorWorkDay],
        jobs: [Job],
        context: ModelContext,
        calendar: Calendar = .current
    ) {
        var synchronizedWorkDays = reconcileDuplicateWorkDays(
            workDays: workDays,
            jobs: jobs,
            context: context,
            calendar: calendar
        )
        for worker in uniqueDailyWorkers(in: jobs) {
            for group in dailyGroups(for: worker, jobs: jobs, calendar: calendar) where group.hasDailyEntries {
                if let workDay = ensureWorkDay(for: worker, on: group.day, jobs: jobs, workDays: synchronizedWorkDays, context: context, calendar: calendar),
                   !synchronizedWorkDays.contains(where: { $0.id == workDay.id }) {
                    synchronizedWorkDays.append(workDay)
                }
            }
        }
    }

    @discardableResult
    @MainActor
    static func ensureWorkDay(
        for worker: Worker,
        on date: Date,
        jobs: [Job],
        workDays: [CollaboratorWorkDay],
        context: ModelContext,
        calendar: Calendar = .current
    ) -> CollaboratorWorkDay? {
        guard !worker.isOwner, worker.paymentType == .daily else { return nil }
        let day = calendar.startOfDay(for: date)
        let synchronizedWorkDays = reconcileDuplicateWorkDays(
            workDays: workDays,
            jobs: jobs,
            context: context,
            calendar: calendar
        )
        guard let group = dailyGroups(for: worker, jobs: jobs, calendar: calendar)
            .first(where: { calendar.isDate($0.day, inSameDayAs: day) }),
            group.hasDailyEntries
        else { return nil }

        if let existing = persistedWorkDay(for: worker, on: day, workDays: synchronizedWorkDays, calendar: calendar) {
            existing.totalHoursFromJobs = group.dailyHours
            existing.dailyAmount = dailyAmount(for: worker, group: group, persisted: existing)
            return existing
        }

        let workDay = CollaboratorWorkDay(
            worker: worker,
            date: day,
            dailyAmount: dailyAmount(for: worker, group: group, persisted: nil),
            totalHoursFromJobs: group.dailyHours
        )
        context.insert(workDay)
        return workDay
    }

    static func reportItems(
        workers: [Worker],
        jobs: [Job],
        payments: [WorkerPayment],
        workDays: [CollaboratorWorkDay],
        calendar: Calendar = .current
    ) -> [WorkerReportItem] {
        let linkedWorkers = jobs
            .flatMap(\.laborEntries)
            .compactMap(\.worker)
            + payments.compactMap(\.worker)
            + workDays.compactMap(\.worker)
        let allWorkers = Dictionary(grouping: workers + linkedWorkers, by: \.id)
            .compactMap { $0.value.first }

        return allWorkers.map { worker in
            let summary = summary(for: worker, jobs: jobs, payments: payments, workDays: workDays, calendar: calendar)
            return WorkerReportItem(
                workerID: worker.id,
                workerName: worker.name,
                isOwner: worker.isOwner,
                paymentType: worker.paymentType,
                workedDays: summary.workedDays,
                totalHours: summary.totalHours,
                accrued: summary.accrued,
                paid: summary.paid,
                balance: summary.balance,
                credit: summary.credit
            )
        }
        .filter { $0.workedDays > 0 || $0.paid > 0 }
        .sorted {
            if $0.balance == $1.balance { return $0.workerName < $1.workerName }
            return $0.balance > $1.balance
        }
    }

    static func report(
        workers: [Worker],
        jobs: [Job],
        payments: [WorkerPayment],
        workDays: [CollaboratorWorkDay],
        calendar: Calendar = .current
    ) -> WorkerAccountingReport {
        WorkerAccountingReport(
            items: reportItems(
                workers: workers,
                jobs: jobs,
                payments: payments,
                workDays: workDays,
                calendar: calendar
            )
        )
    }

    static func openBalance(for items: [WorkerReportItem]) -> Decimal {
        items.reduce(Decimal(0)) { $0 + max($1.accrued - $1.paid, 0) }
    }

    private static func dailyGroups(
        for worker: Worker,
        jobs: [Job],
        calendar: Calendar
    ) -> [DailyWorkGroup] {
        var groups: [Date: DailyWorkGroup] = [:]

        for job in jobs where job.status != .cancelled {
            let day = calendar.startOfDay(for: job.date)
            for entry in job.laborEntries where entry.worker?.id == worker.id && (entry.hours > 0 || entry.paymentTypeSnapshot == .daily) {
                var group = groups[day] ?? DailyWorkGroup(day: day)
                group.hours += max(0, entry.hours)
                if !worker.isOwner, entry.paymentTypeSnapshot == .daily {
                    group.dailyEntryCount += 1
                    if entry.hasCollaboratorCostSnapshot {
                        group.dailyCostSnapshots.append(entry.collaboratorCostSnapshot)
                    }
                    if entry.hours > 0 {
                        group.dailyHours += entry.hours
                    } else {
                        group.zeroHourDailyEntryCount += 1
                    }
                    group.dailyRateSnapshot = max(group.dailyRateSnapshot, entry.dailyRateSnapshot)
                    group.dailyEntries.append(
                        DailyEntryAllocationSource(
                            entryID: entry.id,
                            jobID: job.id,
                            jobTitle: JobDisplay.title(for: job),
                            hours: max(0, entry.hours)
                        )
                    )
                } else {
                    group.hourlyFallbackCost += fallbackCost(for: entry)
                }
                group.jobIDs.insert(job.id)
                groups[day] = group
            }
        }

        return Array(groups.values)
    }

    private static func dailyAmount(
        for worker: Worker,
        group: DailyWorkGroup,
        persisted: CollaboratorWorkDay?
    ) -> Decimal {
        guard !worker.isOwner else { return 0 }
        if let persistedAmount = persistedDailyAmount(for: worker, group: group, persisted: persisted) {
            return persistedAmount
        }
        if group.dailyRateSnapshot > 0 { return group.dailyRateSnapshot }
        if let legacySnapshotAmount = legacyDailySnapshotAmount(for: group) {
            return legacySnapshotAmount
        }
        if worker.dailyRate > 0 { return worker.dailyRate }
        return 0
    }

    private static func persistedDailyAmount(
        for worker: Worker,
        group: DailyWorkGroup,
        persisted: CollaboratorWorkDay?
    ) -> Decimal? {
        guard let persisted else { return nil }
        let persistedAmount = roundedCurrency(max(0, persisted.dailyAmount))
        guard persistedAmount > 0 else { return nil }
        if persisted.dayType == .custom {
            return persistedAmount
        }

        let referenceRate = group.dailyRateSnapshot > 0 ? group.dailyRateSnapshot : worker.dailyRate
        let expectedAmount = roundedCurrency(
            standardDailyAmount(
                for: worker,
                dayType: persisted.dayType,
                dailyRateOverride: referenceRate > 0 ? referenceRate : nil
            )
        )
        if expectedAmount > 0,
           group.dailyEntryCount > 1,
           persistedAmount == roundedCurrency(expectedAmount * Decimal(group.dailyEntryCount)) {
            return expectedAmount
        }
        return persistedAmount
    }

    private static func dailyAllocationRows(
        for amount: Decimal,
        group: DailyWorkGroup
    ) -> [WorkerWorkdayAllocation] {
        let allocations = dailyAllocations(for: amount, group: group)
        return group.dailyEntries.map {
            WorkerWorkdayAllocation(
                id: $0.entryID,
                jobID: $0.jobID,
                jobTitle: $0.jobTitle,
                hours: $0.hours,
                amount: allocations[$0.entryID] ?? 0
            )
        }
    }

    private static func dailyAllocations(
        for amount: Decimal,
        group: DailyWorkGroup
    ) -> [UUID: Decimal] {
        let allEntries = group.dailyEntries
        guard !allEntries.isEmpty else { return [:] }

        let roundedAmount = roundedCurrency(max(0, amount))
        let weightedEntries = group.dailyHours > 0
            ? allEntries.filter { $0.hours > 0 }
            : allEntries
        guard !weightedEntries.isEmpty else {
            return Dictionary(uniqueKeysWithValues: allEntries.map { ($0.entryID, Decimal(0)) })
        }

        var allocations = Dictionary(uniqueKeysWithValues: allEntries.map { ($0.entryID, Decimal(0)) })
        var assigned = Decimal(0)
        for (index, source) in weightedEntries.enumerated() {
            let value: Decimal
            if index == weightedEntries.count - 1 {
                value = roundedCurrency(roundedAmount - assigned)
            } else if group.dailyHours > 0 {
                value = roundedCurrency(roundedAmount * source.hours / group.dailyHours)
            } else {
                value = roundedCurrency(roundedAmount / Decimal(weightedEntries.count))
            }
            allocations[source.entryID] = value
            assigned += value
        }
        return allocations
    }

    private static func legacyDailySnapshotAmount(for group: DailyWorkGroup) -> Decimal? {
        let snapshots = group.dailyCostSnapshots.map { roundedCurrency(max(0, $0)) }.filter { $0 > 0 }
        guard !snapshots.isEmpty else { return nil }
        if snapshots.count == 1 {
            return snapshots[0]
        }
        if Set(snapshots.map(currencyKey)).count == 1 {
            return snapshots[0]
        }
        return snapshots.reduce(Decimal(0), +)
    }

    private static func roundedCurrency(_ amount: Decimal) -> Decimal {
        var source = amount
        var result = Decimal()
        NSDecimalRound(&result, &source, 2, .plain)
        return result
    }

    private static func currencyKey(_ amount: Decimal) -> String {
        NSDecimalNumber(decimal: roundedCurrency(amount)).stringValue
    }

    private static func fallbackCost(for entry: LaborEntry) -> Decimal {
        entry.hours * entry.internalHourlyCostSnapshot
    }

    private static func persistedWorkDay(
        for worker: Worker,
        on date: Date,
        workDays: [CollaboratorWorkDay],
        calendar: Calendar
    ) -> CollaboratorWorkDay? {
        workDays.first {
            $0.worker?.id == worker.id && calendar.isDate($0.date, inSameDayAs: date)
        }
    }

    @MainActor
    private static func reconcileDuplicateWorkDays(
        workDays: [CollaboratorWorkDay],
        jobs: [Job],
        context: ModelContext,
        calendar: Calendar
    ) -> [CollaboratorWorkDay] {
        var normalizedWorkDays = workDays
        let keyedWorkDays = workDays.compactMap { workDay -> (DailyWorkDayKey, CollaboratorWorkDay)? in
            guard let workerID = workDay.worker?.id else { return nil }
            return (DailyWorkDayKey(workerID: workerID, day: calendar.startOfDay(for: workDay.date)), workDay)
        }
        let groups = Dictionary(grouping: keyedWorkDays, by: { $0.0 })

        for (key, values) in groups where values.count > 1 {
            let records = values.map(\.1)
            guard let keeper = records.sorted(by: shouldPreferWorkDay).first else { continue }
            let worker = keeper.worker
            keeper.date = key.day
            keeper.notes = mergedNotes(from: records)

            if let customRecord = records
                .filter({ $0.dayType == .custom })
                .sorted(by: shouldPreferWorkDay)
                .first {
                keeper.dayType = .custom
                keeper.dailyAmount = max(0, customRecord.dailyAmount)
            } else {
                keeper.dayType = records.contains(where: { $0.dayType == .halfDay }) ? .halfDay : .fullDay
                keeper.dailyAmount = max(keeper.dailyAmount, records.map(\.dailyAmount).max() ?? 0)
            }

            if let worker,
               let group = dailyGroups(for: worker, jobs: jobs, calendar: calendar)
                .first(where: { calendar.isDate($0.day, inSameDayAs: key.day) }) {
                keeper.totalHoursFromJobs = group.dailyHours
                keeper.dailyAmount = dailyAmount(for: worker, group: group, persisted: keeper)
            } else {
                keeper.totalHoursFromJobs = records.map(\.totalHoursFromJobs).max() ?? keeper.totalHoursFromJobs
            }

            for duplicate in records where duplicate.id != keeper.id {
                let duplicateID = duplicate.id
                normalizedWorkDays.removeAll { $0.id == duplicateID }
                context.delete(duplicate)
            }
        }

        return normalizedWorkDays
    }

    private static func shouldPreferWorkDay(_ lhs: CollaboratorWorkDay, _ rhs: CollaboratorWorkDay) -> Bool {
        if lhs.dayType == .custom, rhs.dayType != .custom { return true }
        if lhs.dayType != .custom, rhs.dayType == .custom { return false }

        let lhsHasNotes = !lhs.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let rhsHasNotes = !rhs.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if lhsHasNotes != rhsHasNotes { return lhsHasNotes }

        if lhs.dailyAmount != rhs.dailyAmount { return lhs.dailyAmount > rhs.dailyAmount }
        return lhs.id.uuidString < rhs.id.uuidString
    }

    private static func mergedNotes(from records: [CollaboratorWorkDay]) -> String {
        var seen: Set<String> = []
        let notes = records
            .map { $0.notes.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .filter { seen.insert($0).inserted }
        return notes.joined(separator: "\n")
    }

    private static func uniqueDailyWorkers(in jobs: [Job]) -> [Worker] {
        let workers = jobs
            .flatMap(\.laborEntries)
            .compactMap { entry -> Worker? in
                guard
                    let worker = entry.worker,
                    !worker.isOwner,
                    entry.paymentTypeSnapshot == .daily
                else { return nil }
                return worker
            }
        return Dictionary(grouping: workers, by: \.id)
            .compactMap { $0.value.first }
    }

    private struct DailyWorkGroup {
        let day: Date
        var hours: Decimal = 0
        var hourlyFallbackCost: Decimal = 0
        var dailyHours: Decimal = 0
        var dailyEntryCount: Int = 0
        var zeroHourDailyEntryCount: Int = 0
        var dailyRateSnapshot: Decimal = 0
        var dailyCostSnapshots: [Decimal] = []
        var dailyEntries: [DailyEntryAllocationSource] = []
        var jobIDs: Set<UUID> = []

        var hasDailyEntries: Bool { dailyEntryCount > 0 }
    }

    private struct DailyEntryAllocationSource {
        let entryID: UUID
        let jobID: UUID
        let jobTitle: String
        let hours: Decimal
    }

    private struct DailyWorkDayKey: Hashable {
        let workerID: UUID
        let day: Date
    }
}

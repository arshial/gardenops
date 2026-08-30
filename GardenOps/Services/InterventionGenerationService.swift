import Foundation
import SwiftData

/// The only domain entry point allowed to materialize calendar interventions
/// from plans and recurrences.  It makes generation idempotent by source ID,
/// rather than relying on a nullable SwiftData object relationship.
enum InterventionGenerationService {
    struct GenerationResult: Equatable {
        var created = 0
        var reconciled = 0
        var skipped = 0
    }

    @MainActor
    static func generateAnnualPlanItems(
        _ items: [AnnualMaintenancePlanItem],
        in context: ModelContext
    ) throws -> GenerationResult {
        let jobs = try context.fetch(FetchDescriptor<Job>())
        var result = GenerationResult()

        for item in items {
            guard let client = item.client else { result.skipped += 1; continue }
            if let existing = item.generatedJob ?? jobs.first(where: { $0.annualPlanItemID == item.id }) {
                repairAnnualPlanLink(item: item, job: existing)
                result.reconciled += 1
                continue
            }

            // `Job.fixedPrice` is the authoritative, immutable-at-generation
            // price snapshot.  It is what all Calendar and detail surfaces read.
            let hasPerInterventionPrice = [.perWork, .custom].contains(item.priceMode) && item.amount > 0
            let job = Job(
                client: client,
                date: item.date,
                title: item.displayServiceName,
                jobDescription: item.itemDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? item.displayServiceName : item.itemDescription,
                serviceType: item.serviceType,
                status: .scheduled,
                notes: item.recurrenceNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "Generato dal piano annuale." : "Generato dal piano annuale. \(item.recurrenceNote)",
                pricingMode: hasPerInterventionPrice ? .fixed : .calculated,
                fixedPrice: hasPerInterventionPrice ? item.amount : 0,
                source: .annualPlan,
                annualPlanID: item.plan?.id,
                annualPlanItemID: item.id,
                sourceOccurrenceDate: item.date
            )
            context.insert(job)
            repairAnnualPlanLink(item: item, job: job)
            result.created += 1
        }
        try context.save()
        return result
    }

    @MainActor
    static func convertRecurrence(_ recurring: RecurringJob, in context: ModelContext, calendar: Calendar = .current) throws -> Bool {
        let occurrence = recurring.nextDate
        let jobs = try context.fetch(FetchDescriptor<Job>())
        let alreadyGenerated = jobs.contains {
            $0.source == .recurrence && $0.recurrenceID == recurring.id
                && $0.sourceOccurrenceDate.map { calendar.isDate($0, inSameDayAs: occurrence) } == true
        }
        if !alreadyGenerated {
            context.insert(Job(
                client: recurring.client,
                date: occurrence,
                title: recurring.title,
                serviceType: recurring.serviceType,
                status: .scheduled,
                notes: recurring.notes,
                source: .recurrence,
                recurrenceID: recurring.id,
                sourceOccurrenceDate: occurrence
            ))
        }
        advance(recurring, calendar: calendar)
        try context.save()
        return !alreadyGenerated
    }

    @MainActor
    static func repairAnnualPlanLink(item: AnnualMaintenancePlanItem, job: Job) {
        job.source = .annualPlan
        job.annualPlanID = item.plan?.id
        job.annualPlanItemID = item.id
        job.recurrenceID = nil
        job.sourceOccurrenceDate = item.date
        item.generatedJob = job
        item.status = .generated
        item.updatedAt = .now
    }

    private static func advance(_ recurring: RecurringJob, calendar: Calendar) {
        switch recurring.frequency {
        case .weekly: recurring.nextDate = calendar.date(byAdding: .weekOfYear, value: 1, to: recurring.nextDate) ?? recurring.nextDate
        case .biweekly: recurring.nextDate = calendar.date(byAdding: .weekOfYear, value: 2, to: recurring.nextDate) ?? recurring.nextDate
        case .monthly: recurring.nextDate = calendar.date(byAdding: .month, value: 1, to: recurring.nextDate) ?? recurring.nextDate
        case .seasonal: recurring.nextDate = calendar.date(byAdding: .month, value: 3, to: recurring.nextDate) ?? recurring.nextDate
        case .custom: recurring.isActive = false
        }
    }
}

/// Repairs pre-provenance annual-plan links.  Existing unlinked interventions
/// remain manual; we never guess that a historical manual job came from a recurrence.
@ModelActor
actor InterventionProvenanceMigrationActor {
    func run() throws -> Int {
        var repaired = 0
        for item in try modelContext.fetch(FetchDescriptor<AnnualMaintenancePlanItem>()) {
            guard let job = item.generatedJob else { continue }
            if job.source != .annualPlan || job.annualPlanItemID != item.id {
                job.source = .annualPlan
                job.annualPlanID = item.plan?.id
                job.annualPlanItemID = item.id
                job.recurrenceID = nil
                job.sourceOccurrenceDate = item.date
                item.status = .generated
                item.updatedAt = .now
                repaired += 1
            }
        }
        if repaired > 0 { try modelContext.save() }
        return repaired
    }
}

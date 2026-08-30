import SwiftData
import XCTest
@testable import GardenOps

final class InterventionGenerationRegressionTests: XCTestCase {
    @MainActor
    func testAnnualPlanPriceIsPersistedOnJobAndGenerationIsIdempotent() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let client = Client(name: "Cliente piano")
        let plan = AnnualMaintenancePlan(client: client, year: 2026, name: "Piano")
        let item = AnnualMaintenancePlanItem(
            plan: plan, client: client, date: .now, serviceNameSnapshot: "Potatura",
            priceMode: .perWork, amount: 300
        )
        plan.items = [item]
        context.insert(client); context.insert(plan); context.insert(item)

        let first = try InterventionGenerationService.generateAnnualPlanItems([item], in: context)
        let job = try XCTUnwrap(item.generatedJob)
        XCTAssertEqual(first.created, 1)
        XCTAssertEqual(job.fixedPrice, 300)
        XCTAssertEqual(job.pricingMode, .fixed)
        XCTAssertEqual(PricingService.financials(for: job).sellingPrice, 300)
        XCTAssertEqual(job.source, .annualPlan)
        XCTAssertEqual(job.annualPlanID, plan.id)
        XCTAssertEqual(job.annualPlanItemID, item.id)

        item.amount = 500 // A later plan edit must not mutate the booked price.
        let second = try InterventionGenerationService.generateAnnualPlanItems([item], in: context)
        XCTAssertEqual(second.created, 0)
        XCTAssertEqual(second.reconciled, 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<Job>()).count, 1)
        XCTAssertEqual(job.fixedPrice, 300)
    }

    @MainActor
    func testRegenerationAfterDeletedGeneratedJobCreatesOneTraceableReplacement() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let client = Client(name: "Cliente")
        let plan = AnnualMaintenancePlan(client: client, year: 2026, name: "Piano")
        let item = AnnualMaintenancePlanItem(
            plan: plan, client: client, date: .now, serviceNameSnapshot: "Taglio",
            priceMode: .custom, amount: 300
        )
        plan.items = [item]
        context.insert(client); context.insert(plan); context.insert(item)
        _ = try InterventionGenerationService.generateAnnualPlanItems([item], in: context)
        let originalID = try XCTUnwrap(item.generatedJob).id

        _ = try await RecordDeletionActor(modelContainer: container).deleteJob(id: originalID)
        let verification = ModelContext(container)
        let restoredItem = try XCTUnwrap(verification.fetch(FetchDescriptor<AnnualMaintenancePlanItem>()).first)
        XCTAssertNil(restoredItem.generatedJob)

        _ = try InterventionGenerationService.generateAnnualPlanItems([restoredItem], in: verification)
        let replacement = try XCTUnwrap(restoredItem.generatedJob)
        XCTAssertNotEqual(replacement.id, originalID)
        XCTAssertEqual(replacement.fixedPrice, 300)
        XCTAssertEqual(replacement.annualPlanItemID, restoredItem.id)
        XCTAssertEqual(try verification.fetch(FetchDescriptor<Job>()).count, 1)
    }

    @MainActor
    func testRecurrenceConversionPersistsProvenanceAndDoesNotDuplicateOccurrence() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let occurrence = Date(timeIntervalSince1970: 1_800_000_000)
        let recurring = RecurringJob(client: Client(name: "Cliente"), serviceType: nil, title: "Siepi", frequency: .monthly, nextDate: occurrence)
        context.insert(recurring.client!)
        context.insert(recurring)

        XCTAssertTrue(try InterventionGenerationService.convertRecurrence(recurring, in: context))
        recurring.nextDate = occurrence // simulates a retry before state sync completes
        XCTAssertFalse(try InterventionGenerationService.convertRecurrence(recurring, in: context))
        let jobs = try context.fetch(FetchDescriptor<Job>())
        XCTAssertEqual(jobs.count, 1)
        XCTAssertEqual(jobs[0].source, .recurrence)
        XCTAssertEqual(jobs[0].recurrenceID, recurring.id)
        XCTAssertEqual(jobs[0].sourceOccurrenceDate, occurrence)
    }

    @MainActor
    func testDeletingPlanOrRecurrencePreservesGeneratedWorkAsManual() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let client = Client(name: "Cliente")
        let plan = AnnualMaintenancePlan(client: client, year: 2026, name: "Piano")
        let item = AnnualMaintenancePlanItem(plan: plan, client: client, date: .now, serviceNameSnapshot: "Taglio", priceMode: .perWork, amount: 300)
        plan.items = [item]
        let recurrence = RecurringJob(client: client, serviceType: nil, title: "Siepi", frequency: .monthly, nextDate: .now)
        context.insert(client); context.insert(plan); context.insert(item); context.insert(recurrence)
        _ = try InterventionGenerationService.generateAnnualPlanItems([item], in: context)
        _ = try InterventionGenerationService.convertRecurrence(recurrence, in: context)

        let actor = RecordDeletionActor(modelContainer: container)
        _ = try await actor.deleteAnnualPlan(id: plan.id)
        _ = try await actor.deleteRecurringJob(id: recurrence.id)
        let retained = try ModelContext(container).fetch(FetchDescriptor<Job>())
        XCTAssertEqual(retained.count, 2)
        XCTAssertTrue(retained.allSatisfy { $0.source == .manual })
        XCTAssertTrue(retained.allSatisfy { $0.annualPlanID == nil && $0.annualPlanItemID == nil && $0.recurrenceID == nil })
    }

    @MainActor
    private func makeContainer() throws -> ModelContainer {
        let schema = Schema([
            Client.self, Worker.self, ServiceType.self, Job.self, ClientIncasso.self,
            LaborEntry.self, CollaboratorWorkDay.self, Expense.self, Invoice.self,
            InvoiceItem.self, Payment.self, RecurringJob.self, Project.self,
            ProjectDeposit.self, ProjectItem.self, BusinessSettings.self, Equipment.self,
            EquipmentUsage.self, WorkerPayment.self, SupplierBill.self,
            AnnualMaintenancePlan.self, AnnualMaintenancePlanItem.self, ContractPricingRule.self
        ])
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}

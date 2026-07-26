import SwiftData
import XCTest
@testable import GardenOps

final class InvoiceItemLinkMigrationTests: XCTestCase {
    private enum ExpectedFailure: Error {
        case backup
    }

    @MainActor
    func testColdLaunchBackfillsLegacyItemAndReconcilesUsingScalarID() async throws {
        let container = try makeContainer()
        let uiContext = ModelContext(container)
        let job = Job(title: "Legacy invoice job", pricingMode: .fixed, fixedPrice: 100)
        let item = InvoiceItem(title: "Work", unitPrice: 60, job: job)
        let invoice = Invoice(
            invoiceNumber: 1,
            year: 2026,
            client: nil,
            dueDate: .now,
            status: .issued,
            items: [item]
        )
        uiContext.insert(job)
        uiContext.insert(invoice)
        uiContext.insert(BusinessSettings())
        try uiContext.save()
        let retainedUIJobs = try uiContext.fetch(FetchDescriptor<Job>())

        let result = try await runMigration(in: container)
        let verification = ModelContext(container)
        let migratedItem = try XCTUnwrap(verification.fetch(FetchDescriptor<InvoiceItem>()).first)
        let migratedJob = try XCTUnwrap(verification.fetch(FetchDescriptor<Job>()).first)
        let settings = try XCTUnwrap(verification.fetch(FetchDescriptor<BusinessSettings>()).first)

        XCTAssertEqual(retainedUIJobs.count, 1, "Retained @Query-style models are not passed to the actor")
        XCTAssertEqual(result.backfilledCount, 1)
        XCTAssertEqual(migratedItem.linkedJobID, job.id)
        XCTAssertEqual(migratedJob.invoicedAmount, 60)
        XCTAssertEqual(migratedJob.billingStatus, .parzialmenteFatturato)
        XCTAssertEqual(settings.invoiceItemLinkMigrationVersion, InvoiceItemLinkMigrationActor.requiredVersion)
    }

    @MainActor
    func testSecondLaunchIsAnIdempotentNoOp() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let job = Job(title: "Already linked")
        let item = InvoiceItem(title: "Work", unitPrice: 25, job: job, linkedJobID: job.id)
        context.insert(job)
        context.insert(Invoice(invoiceNumber: 1, year: 2026, client: nil, dueDate: .now, items: [item]))
        context.insert(BusinessSettings())
        try context.save()

        _ = try await runMigration(in: container)
        let second = try await runMigration(in: container)

        XCTAssertTrue(second.alreadyCompleted)
        XCTAssertEqual(second.backfilledCount, 0)
        XCTAssertEqual(second.repairedRelationshipCount, 0)
        XCTAssertEqual(try ModelContext(container).fetchCount(FetchDescriptor<InvoiceItem>()), 1)
    }

    @MainActor
    func testDeletedLegacyJobIsDetachedWithoutReadingInvalidBackingData() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let job = Job(title: "Deleted legacy job")
        let item = InvoiceItem(title: "Historical work", unitPrice: 80, job: job)
        context.insert(job)
        context.insert(Invoice(invoiceNumber: 1, year: 2026, client: nil, dueDate: .now, items: [item]))
        context.insert(BusinessSettings())
        try context.save()
        context.delete(job)
        try context.save()

        let result = try await runMigration(in: container)
        let remainingItem = try XCTUnwrap(ModelContext(container).fetch(FetchDescriptor<InvoiceItem>()).first)

        XCTAssertNil(remainingItem.linkedJobID)
        XCTAssertNil(remainingItem.job)
        XCTAssertEqual(result.warningCount, 1)
    }

    @MainActor
    func testScalarLinkKeepsBillingHistoryAfterJobRelationshipIsMissing() throws {
        let jobID = UUID()
        let job = Job(id: jobID, title: "Scalar billing", pricingMode: .fixed, fixedPrice: 120)
        let item = InvoiceItem(
            title: "Historical line",
            quantity: 1,
            unitPrice: 45,
            job: nil,
            linkedJobID: jobID
        )
        let invoice = Invoice(
            invoiceNumber: 1,
            year: 2026,
            client: nil,
            dueDate: .now,
            status: .issued,
            items: [item]
        )

        let snapshot = InvoiceService.billingSnapshot(for: job, allInvoices: [invoice])

        XCTAssertEqual(snapshot.invoicedAmount, 45)
        XCTAssertEqual(snapshot.remainingBillableAmount, 75)
        XCTAssertEqual(snapshot.linkedInvoiceIds.count, 1)
        XCTAssertEqual(snapshot.linkedInvoiceIds.first, invoice.id)
    }

    @MainActor
    func testBackupFailureLeavesLinksMarkerAndDerivedBillingUntouched() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let job = Job(title: "Must remain unchanged", totalAmount: 150, invoicedAmount: 10)
        let item = InvoiceItem(title: "Legacy", unitPrice: 50, job: job)
        context.insert(job)
        context.insert(Invoice(invoiceNumber: 1, year: 2026, client: nil, dueDate: .now, items: [item]))
        context.insert(BusinessSettings())
        try context.save()

        do {
            _ = try await InvoiceItemLinkMigrationActor(modelContainer: container)
                .runIfNeeded(backupWriter: { _ in throw ExpectedFailure.backup })
            XCTFail("Expected the injected backup failure")
        } catch ExpectedFailure.backup {
            // Expected.
        }

        let verification = ModelContext(container)
        XCTAssertNil(try verification.fetch(FetchDescriptor<InvoiceItem>()).first?.linkedJobID)
        XCTAssertEqual(try verification.fetch(FetchDescriptor<Job>()).first?.invoicedAmount, 10)
        XCTAssertEqual(
            try verification.fetch(FetchDescriptor<BusinessSettings>()).first?.invoiceItemLinkMigrationVersion,
            0
        )
    }

    @MainActor
    func testBackupRestorePreservesScalarInvoiceItemLink() async throws {
        let source = try makeContainer()
        let sourceContext = ModelContext(source)
        let job = Job(title: "Restored job")
        let item = InvoiceItem(title: "Restored work", unitPrice: 70, job: job, linkedJobID: job.id)
        sourceContext.insert(job)
        sourceContext.insert(Invoice(invoiceNumber: 1, year: 2026, client: nil, dueDate: .now, items: [item]))
        sourceContext.insert(BusinessSettings(invoiceItemLinkMigrationVersion: 1))
        try sourceContext.save()

        let snapshot = try await BackupSnapshotActor(modelContainer: source).makeSnapshot(operationID: UUID())
        let data = try DataExportService.makeBackupData(from: snapshot)
        let destination = try makeContainer()
        _ = try DataRestoreService.replaceAll(from: data, context: ModelContext(destination))

        let verification = ModelContext(destination)
        XCTAssertEqual(try verification.fetch(FetchDescriptor<InvoiceItem>()).first?.linkedJobID, job.id)
        XCTAssertEqual(
            try verification.fetch(FetchDescriptor<BusinessSettings>()).first?.invoiceItemLinkMigrationVersion,
            1
        )
    }

    private func runMigration(in container: ModelContainer) async throws -> InvoiceItemLinkMigrationResult {
        try await InvoiceItemLinkMigrationActor(modelContainer: container)
            .runIfNeeded(backupWriter: { _ in })
    }

    @MainActor
    private func makeContainer() throws -> ModelContainer {
        let schema = Schema([
            Client.self,
            Worker.self,
            ServiceType.self,
            Job.self,
            ClientIncasso.self,
            LaborEntry.self,
            CollaboratorWorkDay.self,
            Expense.self,
            Invoice.self,
            InvoiceItem.self,
            Payment.self,
            RecurringJob.self,
            Project.self,
            ProjectDeposit.self,
            ProjectItem.self,
            BusinessSettings.self,
            Equipment.self,
            EquipmentUsage.self,
            WorkerPayment.self,
            SupplierBill.self,
            AnnualMaintenancePlan.self,
            AnnualMaintenancePlanItem.self,
            ContractPricingRule.self
        ])
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}

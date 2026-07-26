import SwiftData
import XCTest
@testable import GardenOps

final class LegacyIncassoMigrationTests: XCTestCase {
    private enum ExpectedFailure: Error {
        case backup
    }

    @MainActor
    func testA_ColdLaunchUsesFreshMigrationContextInsteadOfRetainedModels() async throws {
        let container = try makeContainer()
        let uiContext = ModelContext(container)
        let job = Job(title: "Existing job", paymentMethod: .cash, paidAmount: 80)
        uiContext.insert(job)
        uiContext.insert(BusinessSettings())
        try uiContext.save()
        let retainedUIJobs = try uiContext.fetch(FetchDescriptor<Job>())

        let result = try await runMigration(in: container)
        let verificationContext = ModelContext(container)
        let incassi = try verificationContext.fetch(FetchDescriptor<ClientIncasso>())

        XCTAssertFalse(result.alreadyCompleted)
        XCTAssertEqual(retainedUIJobs.count, 1, "Retained UI models are never passed to the migration actor")
        XCTAssertEqual(incassi.count, 1)
        XCTAssertEqual(incassi.first?.linkedJobID, job.id)
    }

    @MainActor
    func testB_LegacyClientIncassoRelationshipIsMigratedOnce() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let client = Client(name: "Client")
        let job = Job(client: client, title: "Legacy job", paymentMethod: .cash, paidAmount: 50)
        let incasso = ClientIncasso(job: job, client: client, amount: 50, method: .cash)
        context.insert(client)
        context.insert(job)
        context.insert(incasso)
        context.insert(BusinessSettings())
        try context.save()

        let result = try await runMigration(in: container)
        let verificationContext = ModelContext(container)
        let migrated = try XCTUnwrap(verificationContext.fetch(FetchDescriptor<ClientIncasso>()).first)
        let settings = try XCTUnwrap(verificationContext.fetch(FetchDescriptor<BusinessSettings>()).first)

        XCTAssertEqual(result.migratedCount, 1)
        XCTAssertEqual(migrated.linkedJobID, job.id)
        XCTAssertEqual(migrated.linkedClientID, client.id)
        XCTAssertEqual(settings.legacyIncassoMigrationVersion, LegacyIncassoMigrationActor.requiredVersion)
    }

    @MainActor
    func testC_SecondLaunchDoesNotRunMigrationAgain() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        context.insert(Job(title: "Paid", paymentMethod: .card, paidAmount: 25))
        context.insert(BusinessSettings())
        try context.save()

        _ = try await runMigration(in: container)
        let second = try await runMigration(in: container)

        XCTAssertTrue(second.alreadyCompleted)
        XCTAssertEqual(second.migratedCount, 0)
        XCTAssertEqual(try ModelContext(container).fetchCount(FetchDescriptor<ClientIncasso>()), 1)
    }

    @MainActor
    func testD_MissingJobRelationshipIsSkippedWithoutDereference() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        context.insert(ClientIncasso(job: nil, client: nil, amount: 30, method: .other))
        context.insert(BusinessSettings())
        try context.save()

        let result = try await runMigration(in: container)
        let incassi = try ModelContext(container).fetch(FetchDescriptor<ClientIncasso>())

        XCTAssertEqual(incassi.count, 1)
        XCTAssertNil(incassi.first?.linkedJobID)
        XCTAssertEqual(result.warningCount, 1)
    }

    @MainActor
    func testE_ClientIncassoLinkedToDeletedJobDoesNotReadDeletedJobID() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let job = Job(title: "Deleted")
        let incasso = ClientIncasso(job: job, client: nil, amount: 20, method: .cash)
        context.insert(job)
        context.insert(incasso)
        context.insert(BusinessSettings())
        try context.save()
        context.delete(job)
        try context.save()

        let result = try await runMigration(in: container)
        let remainingIncassi = try ModelContext(container).fetch(FetchDescriptor<ClientIncasso>())

        XCTAssertEqual(remainingIncassi.count, 1)
        XCTAssertNil(remainingIncassi.first?.linkedJobID)
        XCTAssertEqual(result.warningCount, 1)
    }

    @MainActor
    func testF_LaunchAfterBackupRestoreUsesRestoredScalarLinks() async throws {
        let source = try makeContainer()
        let sourceContext = ModelContext(source)
        let client = Client(name: "Restored client")
        let job = Job(client: client, title: "Restored job")
        sourceContext.insert(client)
        sourceContext.insert(job)
        sourceContext.insert(ClientIncasso(
            job: job,
            client: client,
            linkedJobID: job.id,
            linkedClientID: client.id,
            amount: 45,
            method: .bankTransfer
        ))
        sourceContext.insert(BusinessSettings())
        try sourceContext.save()
        let data = try await archiveData(from: source)

        let destination = try makeContainer()
        _ = try DataRestoreService.replaceAll(from: data, context: ModelContext(destination))
        _ = try await runMigration(in: destination)
        let restored = try XCTUnwrap(ModelContext(destination).fetch(FetchDescriptor<ClientIncasso>()).first)

        XCTAssertEqual(restored.linkedJobID, job.id)
        XCTAssertEqual(restored.linkedClientID, client.id)
    }

    @MainActor
    func testG_LaunchAfterSynchronizationImportUsesFreshRecords() async throws {
        let source = try makeContainer()
        let sourceContext = ModelContext(source)
        let job = Job(title: "Synchronized", paymentMethod: .cash, paidAmount: 70)
        sourceContext.insert(job)
        sourceContext.insert(BusinessSettings())
        try sourceContext.save()
        let data = try await archiveData(from: source)

        let destination = try makeContainer()
        _ = try DataRestoreService.applyMergedArchive(from: data, context: ModelContext(destination))
        let result = try await runMigration(in: destination)
        let incassi = try ModelContext(destination).fetch(FetchDescriptor<ClientIncasso>())

        XCTAssertFalse(result.alreadyCompleted)
        XCTAssertEqual(incassi.count, 1)
        XCTAssertEqual(incassi.first?.linkedJobID, job.id)
    }

    @MainActor
    func testH_BackupFailureLeavesDataAndMigrationMarkerUntouched() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let job = Job(title: "Must remain", paymentMethod: .cash, paidAmount: 90)
        let settings = BusinessSettings()
        context.insert(job)
        context.insert(settings)
        try context.save()

        let actor = LegacyIncassoMigrationActor(modelContainer: container)
        do {
            _ = try await actor.runIfNeeded(backupWriter: { _ in throw ExpectedFailure.backup })
            XCTFail("Expected the injected backup failure")
        } catch ExpectedFailure.backup {
            // Expected: AppShell converts this into a recoverable startup message.
        }

        let verificationContext = ModelContext(container)
        XCTAssertEqual(try verificationContext.fetchCount(FetchDescriptor<Job>()), 1)
        XCTAssertEqual(try verificationContext.fetchCount(FetchDescriptor<ClientIncasso>()), 0)
        XCTAssertEqual(
            try verificationContext.fetch(FetchDescriptor<BusinessSettings>()).first?.legacyIncassoMigrationVersion,
            0
        )
    }

    @MainActor
    func testI_DuplicateLegacyPaymentsDoNotCreateAnotherIncasso() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let job = Job(title: "Duplicate history", paymentMethod: .cash, paidAmount: 100)
        context.insert(job)
        context.insert(ClientIncasso(job: job, client: nil, amount: 40, method: .cash))
        context.insert(ClientIncasso(job: job, client: nil, amount: 60, method: .cash))
        context.insert(BusinessSettings())
        try context.save()

        _ = try await runMigration(in: container)
        let incassi = try ModelContext(container).fetch(FetchDescriptor<ClientIncasso>())

        XCTAssertEqual(incassi.count, 2)
        XCTAssertTrue(incassi.allSatisfy { $0.linkedJobID == job.id })
    }

    @MainActor
    func testJ_ExistingPaymentTotalsRemainUnchanged() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let jobID = UUID()
        let job = Job(id: jobID, title: "Totals", paymentMethod: .cash, paidAmount: 100)
        let first = ClientIncasso(job: job, client: nil, amount: 35, method: .cash)
        let second = ClientIncasso(job: job, client: nil, amount: 65, method: .bankTransfer)
        context.insert(job)
        context.insert(first)
        context.insert(second)
        context.insert(BusinessSettings())
        try context.save()
        let totalBefore = first.amount + second.amount

        _ = try await runMigration(in: container)
        let verificationContext = ModelContext(container)
        let migratedIncassi = try verificationContext.fetch(FetchDescriptor<ClientIncasso>())
        let migratedJob = try XCTUnwrap(verificationContext.fetch(FetchDescriptor<Job>()).first)

        XCTAssertEqual(ClientIncassoService.total(for: jobID, incassi: migratedIncassi), totalBefore)
        XCTAssertEqual(migratedJob.paidAmount, totalBefore)
        XCTAssertEqual(migratedIncassi.count, 2)
    }

    private func runMigration(in container: ModelContainer) async throws -> LegacyIncassoMigrationResult {
        try await LegacyIncassoMigrationActor(modelContainer: container)
            .runIfNeeded(backupWriter: { _ in })
    }

    private func archiveData(from container: ModelContainer) async throws -> Data {
        let snapshot = try await BackupSnapshotActor(modelContainer: container)
            .makeSnapshot(operationID: UUID())
        return try DataExportService.makeBackupData(from: snapshot)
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

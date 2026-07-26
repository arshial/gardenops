import SwiftData
import XCTest
@testable import GardenOps

final class BackupSnapshotRegressionTests: XCTestCase {
    @MainActor
    func testA_NormalSynchronizationExportsJobsAndRelationshipsAsValues() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let clientID = UUID()
        let jobID = UUID()
        let client = Client(id: clientID, name: "Test client")
        let job = Job(
            id: jobID,
            client: client,
            date: Date(timeIntervalSince1970: 1_700_000_000),
            title: "Stored title",
            jobDescription: "Pruning",
            status: .completed
        )
        context.insert(client)
        context.insert(job)
        context.insert(BusinessSettings())
        try context.save()

        let actor = BackupSnapshotActor(modelContainer: container)
        let snapshot = try await actor.makeSnapshot(operationID: UUID())
        let data = try DataExportService.makeBackupData(from: snapshot)
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let rows = try XCTUnwrap(root["jobs"] as? [[String: Any]])

        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0]["id"] as? String, jobID.uuidString)
        XCTAssertEqual(rows[0]["clientID"] as? String, clientID.uuidString)
        XCTAssertEqual(rows[0]["description"] as? String, "Pruning")
        XCTAssertEqual(root["version"] as? Int, BackupArchiveDTO.schemaVersion)
    }

    @MainActor
    func testB_SynchronizeImmediatelyAfterImportUsesFreshFetches() async throws {
        let source = try makeContainer()
        let sourceContext = ModelContext(source)
        let importedJobID = UUID()
        sourceContext.insert(Job(id: importedJobID, title: "Imported job"))
        sourceContext.insert(BusinessSettings())
        try sourceContext.save()
        let sourceSnapshot = try await BackupSnapshotActor(modelContainer: source)
            .makeSnapshot(operationID: UUID())
        let sourceData = try DataExportService.makeBackupData(from: sourceSnapshot)

        let destination = try makeContainer()
        let importContext = ModelContext(destination)
        _ = try DataRestoreService.applyMergedArchive(from: sourceData, context: importContext)

        let synchronizedSnapshot = try await BackupSnapshotActor(modelContainer: destination)
            .makeSnapshot(operationID: UUID())
        XCTAssertEqual(synchronizedSnapshot.jobs.map(\.id), [importedJobID.uuidString])
    }

    @MainActor
    func testC_SnapshotImmediatelyAfterDestructiveRestoreUsesNewContextState() async throws {
        let source = try makeContainer()
        let sourceContext = ModelContext(source)
        let restoredJobID = UUID()
        sourceContext.insert(Job(id: restoredJobID, title: "Restored job", jobDescription: "Restored"))
        sourceContext.insert(BusinessSettings())
        try sourceContext.save()
        let sourceSnapshot = try await BackupSnapshotActor(modelContainer: source)
            .makeSnapshot(operationID: UUID())
        let sourceData = try DataExportService.makeBackupData(from: sourceSnapshot)

        let destination = try makeContainer()
        let oldUIContext = ModelContext(destination)
        oldUIContext.insert(Job(title: "Old job"))
        oldUIContext.insert(BusinessSettings())
        try oldUIContext.save()
        let retainedOldModels = try oldUIContext.fetch(FetchDescriptor<Job>())

        let restoreContext = ModelContext(destination)
        _ = try DataRestoreService.replaceAll(from: sourceData, context: restoreContext)

        let result = try await BackupSnapshotActor(modelContainer: destination)
            .makeSnapshot(operationID: UUID())
        XCTAssertEqual(result.jobs.map(\.id), [restoredJobID.uuidString])
        XCTAssertEqual(retainedOldModels.count, 1, "No retained UI model is consulted after restore")
    }

    @MainActor
    func testD_DeletedJobIsNotReadFromRetainedQueryResults() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let job = Job(title: "Will be deleted")
        context.insert(job)
        try context.save()

        // This deliberately simulates a view retaining an old @Query result.
        let retainedModels = try context.fetch(FetchDescriptor<Job>())
        XCTAssertEqual(retainedModels.count, 1)
        context.delete(job)
        try context.save()

        let actor = BackupSnapshotActor(modelContainer: container)
        let snapshot = try await actor.makeSnapshot(operationID: UUID())

        XCTAssertTrue(snapshot.jobs.isEmpty)
        XCTAssertEqual(retainedModels.count, 1, "The retained model array is never passed to or read by the snapshot actor")
    }

    @MainActor
    func testE_OpenJobDetailUsesStableIDWhileSnapshotRuns() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let jobID = UUID()
        context.insert(Job(id: jobID, title: "Open detail"))
        try context.save()

        // Navigation retains only this value; the snapshot performs its own fetch.
        let selectedJobID = jobID
        let snapshot = try await BackupSnapshotActor(modelContainer: container)
            .makeSnapshot(operationID: UUID())
        let currentJobs = try context.fetch(FetchDescriptor<Job>())

        XCTAssertEqual(snapshot.jobs.map(\.id), [selectedJobID.uuidString])
        XCTAssertEqual(currentJobs.first?.id, selectedJobID)
    }

    @MainActor
    func testF_OperationGateRejectsDoubleTapAndImportDuringSync() {
        let coordinator = ArchiveOperationCoordinator.shared
        let first = coordinator.begin(.synchronization)
        XCTAssertNotNil(first)
        XCTAssertNil(coordinator.begin(.synchronization))
        XCTAssertNil(coordinator.begin(.importData))
        if let first {
            coordinator.finish(first)
        }
        XCTAssertFalse(coordinator.isBusy)
    }

    @MainActor
    func testG_BackgroundForegroundReentryCannotStartDuplicateSync() async {
        let coordinator = ArchiveOperationCoordinator.shared
        let operationID = coordinator.begin(.synchronization)
        XCTAssertNotNil(operationID)

        await Task.yield()
        XCTAssertNil(coordinator.begin(.synchronization))
        await Task.yield()
        XCTAssertNil(coordinator.begin(.synchronization))

        if let operationID {
            coordinator.finish(operationID)
        }
        XCTAssertFalse(coordinator.isBusy)
    }

    func testH_TwoDeviceMergePreservesRecordsPresentOnOnlyOneDevice() throws {
        let localInvoiceID = UUID().uuidString
        let remoteInvoiceID = UUID().uuidString
        let localData = try archiveData(invoiceID: localInvoiceID, number: "LOCAL-1")
        let remoteData = try archiveData(invoiceID: remoteInvoiceID, number: "REMOTE-1")

        let session = try RecordSyncService.makePreview(
            localData: localData,
            remoteData: remoteData,
            remoteDeviceId: "remote-device",
            remoteDeviceName: "Remote"
        )
        XCTAssertEqual(session.summary.additions, 2)

        let mergedData = try RecordSyncService.mergedArchive(for: session, decisions: [:])
        let merged = try XCTUnwrap(JSONSerialization.jsonObject(with: mergedData) as? [String: Any])
        let invoices = try XCTUnwrap(merged["invoices"] as? [[String: Any]])
        XCTAssertEqual(Set(invoices.compactMap { $0["id"] as? String }), [localInvoiceID, remoteInvoiceID])
    }

    @MainActor
    func testI_PreMutationBackupRemainsValidAfterReplacement() async throws {
        let destination = try makeContainer()
        let destinationContext = ModelContext(destination)
        let originalJobID = UUID()
        destinationContext.insert(Job(id: originalJobID, title: "Before replacement"))
        destinationContext.insert(BusinessSettings())
        try destinationContext.save()

        let preMutationSnapshot = try await BackupSnapshotActor(modelContainer: destination)
            .makeSnapshot(operationID: UUID())
        let preMutationData = try DataExportService.makeBackupData(from: preMutationSnapshot)
        let backupURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("GardenOps-pre-mutation-\(UUID().uuidString).json")
        try preMutationData.write(to: backupURL, options: .atomic)
        defer { try? FileManager.default.removeItem(at: backupURL) }

        let source = try makeContainer()
        let sourceContext = ModelContext(source)
        let replacementJobID = UUID()
        sourceContext.insert(Job(id: replacementJobID, title: "After replacement"))
        sourceContext.insert(BusinessSettings())
        try sourceContext.save()
        let replacementSnapshot = try await BackupSnapshotActor(modelContainer: source)
            .makeSnapshot(operationID: UUID())
        let replacementData = try DataExportService.makeBackupData(from: replacementSnapshot)

        _ = try DataRestoreService.replaceAll(
            from: replacementData,
            context: ModelContext(destination)
        )

        let persistedBackup = try JSONDecoder().decode(
            BackupArchiveDTO.self,
            from: Data(contentsOf: backupURL)
        )
        let currentSnapshot = try await BackupSnapshotActor(modelContainer: destination)
            .makeSnapshot(operationID: UUID())
        XCTAssertEqual(persistedBackup.jobs.map(\.id), [originalJobID.uuidString])
        XCTAssertEqual(currentSnapshot.jobs.map(\.id), [replacementJobID.uuidString])
    }

    @MainActor
    func testJ_LargeRelationshipArchiveContainsEveryEntityAsValues() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let client = Client(name: "Relationship client")
        let worker = Worker(
            name: "Worker",
            role: "Gardener",
            internalHourlyCost: 20,
            sellingHourlyRate: 40
        )
        let service = ServiceType(name: "Maintenance", defaultRate: 50)
        let equipment = Equipment(name: "Mower", hourlyCharge: 30, internalHourlyCost: 10)
        context.insert(client)
        context.insert(worker)
        context.insert(service)
        context.insert(equipment)
        context.insert(BusinessSettings())

        for index in 0..<12 {
            let labor = LaborEntry(
                worker: worker,
                hours: 8,
                internalHourlyCostSnapshot: 20,
                sellingHourlyRateSnapshot: 40
            )
            let job = Job(
                client: client,
                title: "Job \(index)",
                serviceType: service,
                status: .completed,
                totalAmount: 100,
                laborEntries: [labor]
            )
            let usage = EquipmentUsage(
                job: job,
                equipment: equipment,
                hours: 2,
                hourlyChargeSnapshot: 30,
                internalHourlyCostSnapshot: 10
            )
            job.equipmentUsages = [usage]
            let expense = Expense(
                client: client,
                job: job,
                category: .materials,
                expenseDescription: "Materials \(index)",
                rawCost: 15,
                markupPercentage: 20
            )
            job.expenses = [expense]
            context.insert(job)
            context.insert(expense)

            let invoiceItem = InvoiceItem(
                title: "Work \(index)",
                quantity: 1,
                unitPrice: 100,
                job: job
            )
            let invoice = Invoice(
                invoiceNumber: index + 1,
                year: 2026,
                client: client,
                dueDate: .now.addingTimeInterval(86_400),
                status: .issued,
                items: [invoiceItem]
            )
            let payment = Payment(
                invoice: invoice,
                client: client,
                amount: 25,
                method: .bankTransfer
            )
            invoice.payments = [payment]
            job.invoice = invoice
            job.linkedInvoiceIds = [invoice.id]
            context.insert(invoice)
            context.insert(ClientIncasso(
                job: job,
                client: client,
                linkedJobID: job.id,
                linkedInvoiceID: invoice.id,
                linkedClientID: client.id,
                amount: 25,
                method: .bankTransfer
            ))
        }

        context.insert(RecurringJob(
            client: client,
            serviceType: service,
            title: "Recurring",
            frequency: .monthly,
            nextDate: .now
        ))
        let projectItem = ProjectItem(title: "Project item", estimatedCost: 100)
        let project = Project(client: client, title: "Project", items: [projectItem])
        project.deposits = [ProjectDeposit(project: project, amount: 50)]
        context.insert(project)
        context.insert(SupplierBill(
            supplier: "Supplier",
            dueDate: .now.addingTimeInterval(86_400),
            billDescription: "Supplies",
            amount: 75
        ))
        context.insert(WorkerPayment(worker: worker, amount: 100))
        context.insert(CollaboratorWorkDay(worker: worker, dailyAmount: 120, totalHoursFromJobs: 8))
        let plan = AnnualMaintenancePlan(client: client, year: 2026, name: "Annual plan")
        plan.items = [AnnualMaintenancePlanItem(
            plan: plan,
            client: client,
            date: .now,
            serviceNameSnapshot: service.name,
            serviceType: service
        )]
        context.insert(plan)
        context.insert(ContractPricingRule(
            client: client,
            serviceName: service.name,
            pricingType: .perWork,
            amount: 100
        ))
        try context.save()

        let snapshot = try await BackupSnapshotActor(modelContainer: container)
            .makeSnapshot(operationID: UUID())
        let data = try DataExportService.makeBackupData(from: snapshot)
        let decoded = try JSONDecoder().decode(BackupArchiveDTO.self, from: data)

        XCTAssertEqual(decoded.clients.count, 1)
        XCTAssertEqual(decoded.workers.count, 1)
        XCTAssertEqual(decoded.services.count, 1)
        XCTAssertEqual(decoded.jobs.count, 12)
        XCTAssertEqual(decoded.jobs.flatMap(\.laborEntries).count, 12)
        XCTAssertEqual(decoded.jobs.flatMap(\.equipmentUsages).count, 12)
        XCTAssertEqual(decoded.clientIncassi.count, 12)
        XCTAssertEqual(decoded.expenses.count, 12)
        XCTAssertEqual(decoded.invoices.count, 12)
        XCTAssertEqual(decoded.invoices.flatMap(\.items).count, 12)
        XCTAssertEqual(decoded.invoices.flatMap(\.payments).count, 12)
        XCTAssertEqual(decoded.recurringJobs.count, 1)
        XCTAssertEqual(decoded.projects.count, 1)
        XCTAssertEqual(decoded.projects.flatMap(\.items).count, 1)
        XCTAssertEqual(decoded.projects.flatMap(\.deposits).count, 1)
        XCTAssertEqual(decoded.supplierBills.count, 1)
        XCTAssertEqual(decoded.equipment.count, 1)
        XCTAssertEqual(decoded.workerPayments.count, 1)
        XCTAssertEqual(decoded.collaboratorWorkDays.count, 1)
        XCTAssertEqual(decoded.annualMaintenancePlans.count, 1)
        XCTAssertEqual(decoded.annualMaintenancePlanItems.count, 1)
        XCTAssertEqual(decoded.contractPricingRules.count, 1)
    }

    private func archiveData(invoiceID: String, number: String) throws -> Data {
        var root: [String: Any] = [
            "version": BackupArchiveDTO.schemaVersion,
            "exportedAt": ISO8601DateFormatter().string(from: .now),
            "settings": [String: Any](),
            "tombstones": [[String: Any]]()
        ]
        for spec in RecordSyncService.specs {
            root[spec.key] = [[String: Any]]()
        }
        root["invoices"] = [[
            "id": invoiceID,
            "number": number,
            "documentNumber": number,
            "items": [[String: Any]](),
            "payments": [[String: Any]]()
        ]]
        return try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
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

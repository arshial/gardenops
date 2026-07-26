import SwiftData
import XCTest
@testable import GardenOps

final class RecordDeletionRegressionTests: XCTestCase {
    @MainActor
    func testJobDeletionUsesIDAndClearsStaleObjectRelationships() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let client = Client(name: "Client")
        let job = Job(client: client, title: "Delete safely")
        let incasso = ClientIncasso(
            job: job,
            client: client,
            linkedClientID: client.id,
            amount: 50,
            method: .cash
        )
        let expense = Expense(
            client: client,
            job: job,
            category: .materials,
            expenseDescription: "Material",
            rawCost: 10,
            markupPercentage: 0
        )
        let invoiceItem = InvoiceItem(title: "Work", unitPrice: 100, job: job)
        let invoice = Invoice(
            invoiceNumber: 1,
            year: 2026,
            client: client,
            dueDate: .now,
            items: [invoiceItem]
        )
        let equipment = Equipment(name: "Tool", hourlyCharge: 10)
        let usage = EquipmentUsage(
            job: job,
            equipment: equipment,
            hours: 1,
            hourlyChargeSnapshot: 10,
            internalHourlyCostSnapshot: 2
        )
        let plan = AnnualMaintenancePlan(client: client, year: 2026, name: "Plan")
        let planItem = AnnualMaintenancePlanItem(
            plan: plan,
            client: client,
            date: .now,
            serviceNameSnapshot: "Work",
            status: .generated,
            generatedJob: job
        )
        plan.items = [planItem]
        job.expenses = [expense]
        job.equipmentUsages = [usage]

        context.insert(client)
        context.insert(job)
        context.insert(incasso)
        context.insert(expense)
        context.insert(invoiceItem)
        context.insert(invoice)
        context.insert(equipment)
        context.insert(usage)
        context.insert(plan)
        context.insert(planItem)
        try context.save()
        let jobID = job.id
        let incassoID = incasso.id

        let result = try await RecordDeletionActor(modelContainer: container).deleteJob(id: jobID)

        let verification = ModelContext(container)
        XCTAssertTrue(result.deleted)
        XCTAssertEqual(result.recordID, jobID)
        XCTAssertEqual(try verification.fetchCount(FetchDescriptor<Job>()), 0)
        let remainingIncasso = try XCTUnwrap(
            verification.fetch(FetchDescriptor<ClientIncasso>()).first { $0.id == incassoID }
        )
        XCTAssertEqual(remainingIncasso.linkedJobID, jobID)
        XCTAssertNil(remainingIncasso.job)
        XCTAssertNil(try verification.fetch(FetchDescriptor<Expense>()).first?.job)
        let remainingInvoiceItem = try XCTUnwrap(verification.fetch(FetchDescriptor<InvoiceItem>()).first)
        XCTAssertEqual(remainingInvoiceItem.linkedJobID, jobID)
        XCTAssertNil(remainingInvoiceItem.job)
        XCTAssertNil(try verification.fetch(FetchDescriptor<EquipmentUsage>()).first?.job)
        XCTAssertNil(try verification.fetch(FetchDescriptor<AnnualMaintenancePlanItem>()).first?.generatedJob)
    }

    @MainActor
    func testSecondJobDeletionIsAnIdempotentNoOp() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let job = Job(title: "Delete once")
        context.insert(job)
        try context.save()
        let jobID = job.id
        let actor = RecordDeletionActor(modelContainer: container)

        let first = try await actor.deleteJob(id: jobID)
        let second = try await actor.deleteJob(id: jobID)

        XCTAssertTrue(first.deleted)
        XCTAssertFalse(second.deleted)
        XCTAssertEqual(try ModelContext(container).fetchCount(FetchDescriptor<Job>()), 0)
    }

    @MainActor
    func testInvoiceDeletionClearsChildrenAndRepairsHistoricalLinks() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let job = Job(
            title: "Invoiced work",
            status: .invoiced,
            pricingMode: .fixed,
            fixedPrice: 100,
            paymentStatus: .unpaid
        )
        let item = InvoiceItem(
            title: "Work",
            unitPrice: 100,
            job: job,
            linkedJobID: job.id
        )
        let invoice = Invoice(
            invoiceNumber: 1,
            year: 2026,
            client: nil,
            dueDate: .now,
            status: .issued,
            items: [item]
        )
        let payment = Payment(invoice: invoice, client: nil, amount: 25, method: .cash)
        invoice.payments = [payment]
        let creditNote = Invoice(
            invoiceNumber: 2,
            year: 2026,
            client: nil,
            dueDate: .now,
            documentType: .creditNote,
            sourceInvoice: invoice,
            linkedInvoiceIds: [invoice.id]
        )
        job.invoice = invoice
        context.insert(job)
        context.insert(invoice)
        context.insert(creditNote)
        try context.save()
        let invoiceID = invoice.id

        let result = try await RecordDeletionActor(modelContainer: container).deleteInvoice(id: invoiceID)

        let verification = ModelContext(container)
        let remainingInvoice = try XCTUnwrap(verification.fetch(FetchDescriptor<Invoice>()).first)
        let remainingJob = try XCTUnwrap(verification.fetch(FetchDescriptor<Job>()).first)
        XCTAssertTrue(result.deleted)
        XCTAssertEqual(try verification.fetchCount(FetchDescriptor<Invoice>()), 1)
        XCTAssertNil(remainingInvoice.sourceInvoice)
        XCTAssertFalse(remainingInvoice.linkedInvoiceIds.contains(invoiceID))
        XCTAssertEqual(try verification.fetchCount(FetchDescriptor<InvoiceItem>()), 0)
        XCTAssertEqual(try verification.fetchCount(FetchDescriptor<Payment>()), 0)
        XCTAssertNil(remainingJob.invoice)
        XCTAssertEqual(remainingJob.invoicedAmount, 0)
        XCTAssertEqual(remainingJob.status, .completed)
    }

    @MainActor
    func testEquipmentDeletionPreservesUsageSnapshotAndDetachesRelationship() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let equipment = Equipment(name: "Tracked mower", hourlyCharge: 30)
        let usage = EquipmentUsage(
            job: nil,
            equipment: equipment,
            hours: 2,
            hourlyChargeSnapshot: 30,
            internalHourlyCostSnapshot: 10
        )
        usage.equipmentNameSnapshot = ""
        context.insert(equipment)
        context.insert(usage)
        try context.save()

        _ = try await RecordDeletionActor(modelContainer: container).deleteEquipment(id: equipment.id)

        let verification = ModelContext(container)
        let historicalUsage = try XCTUnwrap(verification.fetch(FetchDescriptor<EquipmentUsage>()).first)
        XCTAssertEqual(try verification.fetchCount(FetchDescriptor<Equipment>()), 0)
        XCTAssertNil(historicalUsage.equipment)
        XCTAssertEqual(historicalUsage.equipmentNameSnapshot, "Tracked mower")
        XCTAssertEqual(historicalUsage.displayName, "Tracked mower")
    }

    @MainActor
    func testSimpleTopLevelDeletionsUseFreshContextAndRemainIdempotent() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let job = Job(title: "Expense owner")
        let expense = Expense(
            job: job,
            category: .materials,
            expenseDescription: "Delete me",
            rawCost: 10,
            markupPercentage: 0
        )
        job.expenses = [expense]
        let recurring = RecurringJob(
            client: nil,
            serviceType: nil,
            title: "Delete recurrence",
            frequency: .monthly,
            nextDate: .now
        )
        let bill = SupplierBill(
            supplier: "Delete supplier",
            dueDate: .now,
            billDescription: "Delete bill",
            amount: 20
        )
        context.insert(job)
        context.insert(expense)
        context.insert(recurring)
        context.insert(bill)
        try context.save()
        let actor = RecordDeletionActor(modelContainer: container)

        let expenseResult = try await actor.deleteExpense(id: expense.id)
        let recurringResult = try await actor.deleteRecurringJob(id: recurring.id)
        let billResult = try await actor.deleteSupplierBill(id: bill.id)
        let repeatedBillResult = try await actor.deleteSupplierBill(id: bill.id)
        XCTAssertTrue(expenseResult.deleted)
        XCTAssertTrue(recurringResult.deleted)
        XCTAssertTrue(billResult.deleted)
        XCTAssertFalse(repeatedBillResult.deleted)

        let verification = ModelContext(container)
        XCTAssertEqual(try verification.fetchCount(FetchDescriptor<Expense>()), 0)
        XCTAssertEqual(try verification.fetchCount(FetchDescriptor<RecurringJob>()), 0)
        XCTAssertEqual(try verification.fetchCount(FetchDescriptor<SupplierBill>()), 0)
        XCTAssertTrue(try XCTUnwrap(verification.fetch(FetchDescriptor<Job>()).first).expenses.isEmpty)
    }

    @MainActor
    func testClientAndProjectDeletionDoNotLeaveInvalidRelationships() async throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let client = Client(name: "Delete")
        let job = Job(client: client, title: "Retained job")
        let project = Project(client: client, title: "Delete project")
        let deposit = ProjectDeposit(project: project, amount: 25)
        project.deposits = [deposit]
        context.insert(client)
        context.insert(job)
        context.insert(project)
        context.insert(deposit)
        try context.save()
        let clientID = client.id
        let projectID = project.id
        let actor = RecordDeletionActor(modelContainer: container)

        let clientResult = try await actor.deleteClient(id: clientID)
        let projectResult = try await actor.deleteProject(id: projectID)

        XCTAssertTrue(clientResult.deleted)
        XCTAssertTrue(projectResult.deleted)

        let verification = ModelContext(container)
        XCTAssertEqual(try verification.fetchCount(FetchDescriptor<Client>()), 0)
        XCTAssertEqual(try verification.fetchCount(FetchDescriptor<Project>()), 0)
        XCTAssertNil(try verification.fetch(FetchDescriptor<Job>()).first?.client)
        XCTAssertNil(try verification.fetch(FetchDescriptor<ProjectDeposit>()).first?.project)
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

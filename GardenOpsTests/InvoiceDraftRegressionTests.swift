import SwiftData
import XCTest
@testable import GardenOps

final class InvoiceDraftRegressionTests: XCTestCase {
    @MainActor
    func testDraftSurvivesBackgroundStyleSaveAndFreshContext() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let client = Client(name: "Cliente bozza")
        context.insert(client)
        let draft = try InvoiceService.createManualDraft(allInvoices: [], context: context)

        try InvoiceService.updateManualDraft(
            draft,
            client: client,
            documentType: .invoice,
            documentNumber: "2026/041",
            description: "Potatura e manutenzione",
            amount: 425,
            issuedOn: Date(timeIntervalSince1970: 1_780_000_000),
            dueDays: 30,
            taxRate: 22,
            sourceInvoice: nil,
            notes: "Consegna a mano",
            registerPayment: true,
            paymentDate: Date(timeIntervalSince1970: 1_780_086_400),
            paymentMethod: .bankTransfer,
            context: context
        )

        let restored = try fetchInvoice(id: draft.id, from: ModelContext(container))
        XCTAssertEqual(restored.status, .draft)
        XCTAssertEqual(restored.client?.id, client.id)
        XCTAssertEqual(restored.documentNumber, "2026/041")
        XCTAssertEqual(restored.items.first?.title, "Potatura e manutenzione")
        XCTAssertEqual(restored.items.first?.unitPrice, 425)
        XCTAssertEqual(restored.taxRateSnapshot, 22)
        XCTAssertEqual(restored.notes, "Consegna a mano")
        XCTAssertEqual(restored.payments.first?.method, .bankTransfer)
    }

    @MainActor
    func testDraftReloadsByStableIDAfterEditorRecreation() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let draft = try InvoiceService.createManualDraft(allInvoices: [], context: context)
        let stableID = draft.id
        try InvoiceService.updateManualDraft(
            draft,
            client: nil,
            documentType: .invoice,
            documentNumber: "2026/099",
            description: "Due righe salvate",
            amount: 99,
            issuedOn: .now,
            dueDays: 15,
            taxRate: 10,
            sourceInvoice: nil,
            notes: "Ripristinata",
            registerPayment: false,
            paymentDate: .now,
            paymentMethod: nil,
            context: context
        )

        let recreatedEditorContext = ModelContext(container)
        let restored = try fetchInvoice(id: stableID, from: recreatedEditorContext)
        XCTAssertEqual(restored.id, stableID)
        XCTAssertEqual(restored.items.first?.unitPrice, 99)
        XCTAssertEqual(restored.notes, "Ripristinata")
    }

    @MainActor
    func testContextRefreshDoesNotResetPersistedDraft() throws {
        let container = try makeContainer()
        let editorContext = ModelContext(container)
        let draft = try InvoiceService.createManualDraft(allInvoices: [], context: editorContext)
        try InvoiceService.updateManualDraft(
            draft,
            client: nil,
            documentType: .invoice,
            documentNumber: "2026/007",
            description: "Irrigazione",
            amount: 180,
            issuedOn: .now,
            dueDays: 30,
            taxRate: 22,
            sourceInvoice: nil,
            notes: "Bozza locale",
            registerPayment: false,
            paymentDate: .now,
            paymentMethod: nil,
            context: editorContext
        )

        let importContext = ModelContext(container)
        let importedCopy = try fetchInvoice(id: draft.id, from: importContext)
        importedCopy.notes = "Bozza aggiornata dal datastore"
        try importContext.save()
        editorContext.processPendingChanges()

        let refreshed = try fetchInvoice(id: draft.id, from: ModelContext(container))
        XCTAssertEqual(refreshed.items.first?.title, "Irrigazione")
        XCTAssertEqual(refreshed.items.first?.unitPrice, 180)
        XCTAssertEqual(refreshed.notes, "Bozza aggiornata dal datastore")
    }

    @MainActor
    func testEmptyDraftIsRemovedWithoutOrphanLines() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let draft = try InvoiceService.createManualDraft(allInvoices: [], context: context)

        XCTAssertTrue(try InvoiceService.deleteManualDraft(draft, onlyIfEmpty: true, context: context))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Invoice>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<InvoiceItem>()), 0)
    }

    @MainActor
    func testPopulatedDraftIsRetainedOnNonDestructiveClose() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let draft = try InvoiceService.createManualDraft(allInvoices: [], context: context)
        try InvoiceService.updateManualDraft(
            draft,
            client: nil,
            documentType: .invoice,
            documentNumber: draft.documentNumber,
            description: "Lavoro utile",
            amount: 50,
            issuedOn: .now,
            dueDays: 30,
            taxRate: 22,
            sourceInvoice: nil,
            notes: "",
            registerPayment: false,
            paymentDate: .now,
            paymentMethod: nil,
            context: context
        )

        XCTAssertFalse(try InvoiceService.deleteManualDraft(draft, onlyIfEmpty: true, context: context))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Invoice>()), 1)
    }

    @MainActor
    func testFinalizedInvoiceCannotBeResetOrDeletedAsDraft() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let client = Client(name: "Cliente finale")
        context.insert(client)
        let draft = try InvoiceService.createManualDraft(allInvoices: [], context: context)
        try InvoiceService.updateManualDraft(
            draft,
            client: client,
            documentType: .invoice,
            documentNumber: "2026/001",
            description: "Documento definitivo",
            amount: 300,
            issuedOn: .now,
            dueDays: 30,
            taxRate: 22,
            sourceInvoice: nil,
            notes: "Finale",
            registerPayment: false,
            paymentDate: .now,
            paymentMethod: nil,
            context: context
        )
        try InvoiceService.finalizeManualDraft(draft, context: context)

        try InvoiceService.updateManualDraft(
            draft,
            client: nil,
            documentType: .creditNote,
            documentNumber: "RESET",
            description: "",
            amount: 0,
            issuedOn: .now,
            dueDays: 0,
            taxRate: 0,
            sourceInvoice: nil,
            notes: "",
            registerPayment: false,
            paymentDate: .now,
            paymentMethod: nil,
            context: context
        )

        XCTAssertEqual(draft.status, .issued)
        XCTAssertEqual(draft.documentNumber, "2026/001")
        XCTAssertEqual(draft.client?.id, client.id)
        XCTAssertFalse(try InvoiceService.deleteManualDraft(draft, onlyIfEmpty: false, context: context))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Invoice>()), 1)
    }

    @MainActor
    func testGeneratedDraftKeepsTwoLinesAndFinalizesWithoutDuplication() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let client = Client(name: "Cliente interventi")
        let firstJob = Job(client: client, title: "Potatura", status: .completed, pricingMode: .fixed, fixedPrice: 200)
        let secondJob = Job(client: client, title: "Irrigazione", status: .completed, pricingMode: .fixed, fixedPrice: 150)
        context.insert(client)
        context.insert(firstJob)
        context.insert(secondJob)
        let draft = try InvoiceService.createManualDraft(
            allInvoices: [],
            draftKind: "generated",
            context: context
        )
        try InvoiceService.updateGeneratedInvoiceDraft(
            draft,
            client: client,
            jobs: [firstJob, secondJob],
            amountsByJobID: [firstJob.id: 175, secondJob.id: 125],
            issuedOn: .now,
            dueDays: 30,
            taxRate: 22,
            context: context
        )

        let restored = try fetchInvoice(id: draft.id, from: ModelContext(container))
        XCTAssertEqual(restored.draftKindRaw, "generated")
        XCTAssertEqual(Set(restored.items.compactMap(\.linkedJobID)), Set([firstJob.id, secondJob.id]))
        XCTAssertEqual(restored.items.reduce(0) { $0 + $1.unitPrice }, 300)
        XCTAssertEqual(InvoiceService.billingSnapshot(for: firstJob, allInvoices: [restored]).invoicedAmount, 0)

        let finalized = try InvoiceService.generateBillingInvoice(
            jobs: [firstJob, secondJob],
            amountsByJobID: [firstJob.id: 175, secondJob.id: 125],
            allInvoices: [draft],
            taxRate: 22,
            existingDraft: draft,
            context: context
        )
        XCTAssertEqual(finalized.id, draft.id)
        XCTAssertEqual(finalized.status, .issued)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Invoice>()), 1)
        XCTAssertEqual(finalized.items.count, 2)
    }

    @MainActor
    private func fetchInvoice(id: UUID, from context: ModelContext) throws -> Invoice {
        let descriptor = FetchDescriptor<Invoice>(predicate: #Predicate { $0.id == id })
        return try XCTUnwrap(context.fetch(descriptor).first)
    }

    @MainActor
    private func makeContainer() throws -> ModelContainer {
        let schema = Schema([
            Client.self, Worker.self, ServiceType.self, Job.self, ClientIncasso.self,
            LaborEntry.self, CollaboratorWorkDay.self, Expense.self, Invoice.self,
            InvoiceItem.self, Payment.self, RecurringJob.self, Project.self,
            ProjectDeposit.self, ProjectItem.self, BusinessSettings.self,
            Equipment.self, EquipmentUsage.self, WorkerPayment.self,
            SupplierBill.self, AnnualMaintenancePlan.self,
            AnnualMaintenancePlanItem.self, ContractPricingRule.self
        ])
        return try ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)]
        )
    }
}

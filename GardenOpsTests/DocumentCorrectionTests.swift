import Foundation
import SwiftData
import XCTest
@testable import GardenOps

final class DocumentCorrectionTests: XCTestCase {
    @MainActor
    func testIssuedInvoiceCannotOpenEditableDraftAndCreditNoteDoesNotAlterOriginal() {
        let invoice = Invoice(invoiceNumber: 10, year: 2026, client: nil, dueDate: .now, status: .issued,
                              items: [.init(title: "Intervento", unitPrice: 100)])
        XCTAssertFalse(DocumentCorrectionService.canEditFiscalDraft(invoice))
        XCTAssertTrue(DocumentCorrectionService.canCreditInvoice(invoice, allInvoices: []))
        let credit = Invoice(invoiceNumber: 1, year: 2026, client: nil, dueDate: .now, status: .applied,
                             documentType: .creditNote, sourceInvoice: invoice,
                             items: [.init(title: "Storno", unitPrice: -100)])
        XCTAssertFalse(DocumentCorrectionService.canCreditInvoice(invoice, allInvoices: [credit]))
        XCTAssertEqual(invoice.items.first?.unitPrice, 100)
        invoice.status = .draft
        XCTAssertTrue(DocumentCorrectionService.canEditFiscalDraft(invoice))
        invoice.sentOn = .now
        XCTAssertFalse(DocumentCorrectionService.canEditFiscalDraft(invoice))
    }

    @MainActor
    func testUnpaidAccountCanCorrectAmountWithoutReplacingLinkedLine() throws {
        let context = try makeContext()
        let jobID = UUID()
        let line = InvoiceItem(title: "Voce", unitPrice: 60, linkedJobID: jobID)
        let account = Invoice(invoiceNumber: 3, year: 2026, client: nil, dueDate: .now, status: .issued,
                              documentType: .account, items: [line])
        context.insert(account)
        try context.save()
        let before = try XCTUnwrap(DocumentCorrectionService.accountSnapshot(account, incassi: []))
        XCTAssertTrue(before.canEditAmounts)
        var lines = before.lines
        lines[0].unitPrice = 42
        try DocumentCorrectionService.saveAccount(account, snapshot: before, notes: "Corretto",
                                                  lines: lines, incassi: [], context: context)
        XCTAssertEqual(account.items.first?.id, line.id)
        XCTAssertEqual(account.items.first?.linkedJobID, jobID)
        XCTAssertEqual(InvoiceService.total(account), 42)
        XCTAssertEqual(account.notes, "Corretto")
    }

    @MainActor
    func testLinkedOrCollectedAccountCannotChangeAmounts() throws {
        let context = try makeContext()
        let account = Invoice(invoiceNumber: 3, year: 2026, client: nil, dueDate: .now, status: .issued,
                              documentType: .account, linkedInvoiceIds: [UUID()],
                              items: [.init(title: "Voce", unitPrice: 60)])
        context.insert(account)
        let before = try XCTUnwrap(DocumentCorrectionService.accountSnapshot(account, incassi: []))
        XCTAssertFalse(before.canEditAmounts)
        var lines = before.lines
        lines[0].unitPrice = 42
        XCTAssertThrowsError(try DocumentCorrectionService.saveAccount(
            account, snapshot: before, notes: "Non salvato", lines: lines, incassi: [], context: context
        ))
        XCTAssertEqual(InvoiceService.total(account), 60)
        XCTAssertEqual(account.notes, "")

        lines[0] = before.lines[0]
        lines[0].description = "Nota di riga"
        try DocumentCorrectionService.saveAccount(account, snapshot: before, notes: "Nota conto",
                                                  lines: lines, incassi: [], context: context)
        XCTAssertEqual(InvoiceService.total(account), 60)
        XCTAssertEqual(account.notes, "Nota conto")
    }

    @MainActor
    func testPaymentAddedWhileOpenInvalidatesAccountCorrection() throws {
        let context = try makeContext()
        let account = Invoice(invoiceNumber: 3, year: 2026, client: nil, dueDate: .now, status: .issued,
                              documentType: .account, items: [.init(title: "Voce", unitPrice: 60)])
        context.insert(account)
        let before = try XCTUnwrap(DocumentCorrectionService.accountSnapshot(account, incassi: []))
        let collection = ClientIncasso(job: nil, client: nil, linkedInvoiceID: account.id, amount: 10, method: .cash)
        var lines = before.lines
        lines[0].unitPrice = 42
        XCTAssertThrowsError(try DocumentCorrectionService.saveAccount(
            account, snapshot: before, notes: "", lines: lines, incassi: [collection], context: context
        ))
        XCTAssertEqual(InvoiceService.total(account), 60)
    }

    @MainActor
    private func makeContext() throws -> ModelContext {
        let schema = Schema([
            Client.self, Worker.self, ServiceType.self, Job.self, ClientIncasso.self,
            LaborEntry.self, CollaboratorWorkDay.self, Expense.self, Invoice.self,
            InvoiceItem.self, Payment.self, RecurringJob.self, Project.self,
            ProjectDeposit.self, ProjectItem.self, BusinessSettings.self,
            Equipment.self, EquipmentUsage.self, WorkerPayment.self,
            SupplierBill.self, AnnualMaintenancePlan.self,
            AnnualMaintenancePlanItem.self, ContractPricingRule.self
        ])
        return ModelContext(try ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)]
        ))
    }
}

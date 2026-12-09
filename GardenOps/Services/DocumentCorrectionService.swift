import Foundation
import SwiftData

enum DocumentCorrectionError: LocalizedError {
    case unavailable, changed, invalidLine
    var errorDescription: String? {
        switch self {
        case .unavailable: "Questo documento non è modificabile in questa sezione."
        case .changed: "Il conto è cambiato mentre lo modificavi. Chiudi e riaprilo prima di salvare."
        case .invalidLine: "Inserisci una descrizione e importi validi per le voci del conto."
        }
    }
}

enum DocumentCorrectionService {
    struct Line: Identifiable, Equatable {
        let id: UUID
        var title: String
        var description: String
        let quantity: Decimal
        var unitPrice: Decimal
    }

    struct AccountSnapshot: Identifiable, Equatable {
        let id: UUID
        let notes: String
        let lines: [Line]
        let canEditAmounts: Bool
    }

    static func canEditFiscalDraft(_ document: Invoice) -> Bool {
        document.statusRaw == InvoiceStatus.draft.rawValue
            && document.sentOn == nil
            && InvoiceDocumentType.userSelectableCases.contains(document.documentType)
    }

    static func canCreditInvoice(_ invoice: Invoice, allInvoices: [Invoice]) -> Bool {
        guard invoice.documentType == .invoice,
              [.issued, .partiallyPaid, .paid, .overdue].contains(invoice.status) else { return false }
        let credited = abs(InvoiceService.creditNotesSubtotal(for: invoice, in: allInvoices))
        return InvoiceService.subtotal(invoice) > credited
    }

    static func accountSnapshot(_ account: Invoice, incassi: [ClientIncasso]) -> AccountSnapshot? {
        guard account.documentType == .account, account.status != .cancelled else { return nil }
        let relatedJobs = Set(account.items.compactMap(\.linkedJobID))
        let hasRecordedCollection = incassi.contains { payment in
            payment.linkedInvoiceID == account.id
                || (payment.linkedJobID ?? payment.job?.id).map(relatedJobs.contains) == true
        }
        let canEditAmounts = account.payments.isEmpty
            && ![.paid, .partiallyPaid, .refunded, .applied].contains(account.status)
            && account.sourceInvoice == nil
            && account.linkedInvoiceIds.isEmpty
            && !hasRecordedCollection
        return AccountSnapshot(
            id: account.id, notes: account.notes,
            lines: account.items.map {
                .init(id: $0.id, title: $0.title, description: $0.itemDescription,
                      quantity: $0.quantity, unitPrice: $0.unitPrice)
            }.sorted { $0.id.uuidString < $1.id.uuidString },
            canEditAmounts: canEditAmounts
        )
    }

    static func saveAccount(
        _ account: Invoice, snapshot: AccountSnapshot, notes: String, lines: [Line],
        incassi: [ClientIncasso], context: ModelContext
    ) throws {
        guard let current = accountSnapshot(account, incassi: incassi) else {
            throw DocumentCorrectionError.unavailable
        }
        guard current == snapshot, Set(lines.map(\.id)) == Set(current.lines.map(\.id)),
              lines.count == current.lines.count else { throw DocumentCorrectionError.changed }

        let previousLines = Dictionary(uniqueKeysWithValues: current.lines.map { ($0.id, $0) })
        let edited = Dictionary(uniqueKeysWithValues: lines.map { ($0.id, $0) })
        for line in lines {
            guard let previous = previousLines[line.id], line.quantity == previous.quantity,
                  current.canEditAmounts || line.unitPrice == previous.unitPrice else {
                throw DocumentCorrectionError.changed
            }
            guard (line.title == previous.title || !line.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty),
                  (line.unitPrice == previous.unitPrice || (!line.unitPrice.isNaN && line.unitPrice >= 0)) else {
                throw DocumentCorrectionError.invalidLine
            }
        }
        let amountChanged = lines.contains { $0.unitPrice != previousLines[$0.id]?.unitPrice }
        if amountChanged && lines.reduce(Decimal.zero, { $0 + $1.quantity * $1.unitPrice }) <= 0 {
            throw DocumentCorrectionError.invalidLine
        }

        let previousStatus = account.statusRaw
        account.notes = notes
        for item in account.items {
            guard let line = edited[item.id] else { continue }
            item.title = line.title
            item.itemDescription = line.description
            item.unitPrice = line.unitPrice
        }
        if amountChanged { account.status = InvoiceService.refreshedStatus(for: account) }
        do {
            try context.save()
        } catch {
            account.notes = snapshot.notes
            account.statusRaw = previousStatus
            for item in account.items {
                guard let line = previousLines[item.id] else { continue }
                item.title = line.title
                item.itemDescription = line.description
                item.unitPrice = line.unitPrice
            }
            throw error
        }
    }
}

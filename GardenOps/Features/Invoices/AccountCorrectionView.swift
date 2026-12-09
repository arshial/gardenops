import SwiftData
import SwiftUI

struct AccountCorrectionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var incassi: [ClientIncasso]
    private let account: Invoice
    private let snapshot: DocumentCorrectionService.AccountSnapshot
    @State private var notes: String
    @State private var lines: [DocumentCorrectionService.Line]
    @State private var prices: [UUID: String]
    @State private var error: String?

    init(account: Invoice, snapshot: DocumentCorrectionService.AccountSnapshot) {
        self.account = account
        self.snapshot = snapshot
        _notes = State(initialValue: snapshot.notes)
        _lines = State(initialValue: snapshot.lines)
        _prices = State(initialValue: Dictionary(uniqueKeysWithValues: snapshot.lines.map {
            ($0.id, AppFormat.inputNumber($0.unitPrice))
        }))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(snapshot.canEditAmounts
                         ? "Puoi correggere le voci del conto. Gli interventi collegati non vengono modificati."
                         : "Gli importi restano bloccati perché il conto ha incassi o documenti collegati. Puoi correggere descrizioni e note.")
                        .foregroundStyle(.secondary)
                }
                ForEach($lines) { $line in
                    Section("Voce") {
                        TextField("Titolo", text: $line.title)
                        TextField("Descrizione", text: $line.description, axis: .vertical)
                        if snapshot.canEditAmounts {
                            TextField("Prezzo unitario", text: Binding(
                                get: { prices[line.id, default: ""] },
                                set: { prices[line.id] = $0 }
                            ))
                        }
                    }
                }
                Section("Note del conto") {
                    TextField("Note", text: $notes, axis: .vertical)
                }
                if let error { Section { Text(error).foregroundStyle(.red) } }
            }
            .navigationTitle("Correggi conto")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Salva correzione", action: save) }
            }
        }
    }

    private func save() {
        var edited = lines
        if snapshot.canEditAmounts {
            for index in edited.indices {
                let shownOriginal = AppFormat.inputNumber(edited[index].unitPrice)
                let input = prices[edited[index].id, default: ""].trimmingCharacters(in: .whitespacesAndNewlines)
                guard input != shownOriginal else { continue }
                guard input.range(of: #"^(?:\d+(?:[.,]\d{1,2})?|\d{1,3}(?:\.\d{3})+,\d{1,2})$"#, options: .regularExpression) != nil,
                      let price = AppFormat.decimal(from: input), price >= 0 else {
                    error = "Inserisci un prezzo valido, per esempio 125,50."
                    return
                }
                edited[index].unitPrice = price
            }
        }
        do {
            try DocumentCorrectionService.saveAccount(
                account, snapshot: snapshot, notes: notes, lines: edited, incassi: incassi, context: modelContext
            )
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

import SwiftData
import SwiftUI

struct ExpensesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]
    @State private var searchText = ""
    @State private var category: ExpenseCategory?
    @State private var showingNewExpense = false
    @State private var showingExpensesGuide = false
    @State private var deletionError: String?

    private var filteredExpenses: [Expense] {
        expenses.filter {
            (searchText.isEmpty
                || $0.expenseDescription.localizedCaseInsensitiveContains(searchText)
                || $0.supplier.localizedCaseInsensitiveContains(searchText)
                || ($0.client?.name.localizedCaseInsensitiveContains(searchText) ?? false))
            && (category == nil || $0.category == category)
        }
    }

    var body: some View {
        Group {
            if filteredExpenses.isEmpty {
                EmptyState(
                    title: "Nessuna spesa",
                    message: "Registra materiali, fornitori, trasporti e costi aziendali.",
                    symbol: "creditcard",
                    actionTitle: "Nuova spesa",
                    action: { showingNewExpense = true }
                )
            } else {
                List {
                    Section {
                        LabeledValue(
                            label: "Costo netto",
                            value: AppFormat.currency(filteredExpenses.reduce(0) { $0 + $1.rawCost }),
                            symbol: "arrow.down"
                        )
                        LabeledValue(
                            label: "Addebiti ai clienti",
                            value: AppFormat.currency(filteredExpenses.reduce(0) { $0 + PricingService.expenseCharge($1) }),
                            symbol: "arrow.up"
                        )
                    }
                    ForEach(filteredExpenses) { expense in
                        @Bindable var expense = expense
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                TextField("Descrizione", text: $expense.expenseDescription)
                                    .fontWeight(.medium)
                                TextField("Costo", value: $expense.rawCost, format: .currency(code: AppFormat.currencyCode))
                                    .decimalInputStyle()
                            }
                            HStack {
                                DatePicker("Data", selection: $expense.date, displayedComponents: .date)
                                Toggle("Addebitabile", isOn: $expense.isBillable)
                                if expense.isBillable {
                                    TextField("Ricarico %", value: $expense.markupPercentage, format: .number)
                                        .decimalInputStyle()
                                }
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            Picker("Fonte pagamento", selection: Binding(
                                get: { expense.fundingSource },
                                set: { expense.fundingSource = $0 }
                            )) {
                                ForEach(PaymentFundingSource.allCases) { source in
                                    Label(source.title, systemImage: source.symbol).tag(source)
                                }
                            }
                            .font(.caption)
                        }
                        .padding(.vertical, 4)
                    }
                    .onDelete { offsets in
                        deleteExpenses(offsets.compactMap { filteredExpenses[safe: $0]?.id })
                    }
                }
            }
        }
        .navigationTitle("Spese")
        .searchable(text: $searchText, prompt: "Descrizione, fornitore o cliente")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showingExpensesGuide = true
                } label: {
                    Label("Come funziona Spese", systemImage: "info.circle")
                }

                Menu {
                    Picker("Categoria", selection: $category) {
                        Text("Tutte le categorie").tag(nil as ExpenseCategory?)
                        ForEach(ExpenseCategory.allCases) { item in
                            Text(item.title).tag(item as ExpenseCategory?)
                        }
                    }
                } label: {
                    Label(
                        category?.title ?? "Tutte",
                        systemImage: "line.3.horizontal.decrease.circle"
                    )
                }

                Button {
                    showingNewExpense = true
                } label: {
                    Label("Nuova spesa", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingNewExpense) {
            AddExpenseView()
        }
        .sheet(isPresented: $showingExpensesGuide) {
            ExpensesGuideView()
        }
        .alert("Eliminazione non riuscita", isPresented: Binding(
            get: { deletionError != nil },
            set: { if !$0 { deletionError = nil } }
        )) {
            Button("OK") { deletionError = nil }
        } message: {
            Text(deletionError ?? "")
        }
    }

    private func deleteExpenses(_ ids: [UUID]) {
        guard !ids.isEmpty else { return }
        do {
            try modelContext.save()
        } catch {
            deletionError = "Impossibile preparare l’eliminazione: \(error.localizedDescription)"
            return
        }
        let deletionActor = RecordDeletionActor(modelContainer: modelContext.container)
        Task {
            do {
                for id in ids {
                    _ = try await deletionActor.deleteExpense(id: id)
                }
                modelContext.processPendingChanges()
            } catch {
                deletionError = "Le spese non sono state eliminate: \(error.localizedDescription)"
            }
        }
    }
}

private struct ExpensesGuideView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Guida Spese", systemImage: "creditcard")
                            .font(.headline)
                            .foregroundStyle(Color.accentColor)

                        Text("Qui registri materiali, servizi, trasporti e costi collegati ai clienti o al lavoro aziendale. Ogni spesa puo incidere sul costo interno, sull'importo da addebitare al cliente e sui report.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                ExpensesGuideSection(title: "In alto", rows: [
                    ExpensesGuideRow(
                        title: "Costo netto",
                        explanation: "Somma dei costi reali delle spese visibili dopo ricerca e filtro. Questo valore rappresenta quanto hai speso davvero."
                    ),
                    ExpensesGuideRow(
                        title: "Addebiti ai clienti",
                        explanation: "Totale che verra richiesto ai clienti per le spese addebitabili. Le spese non addebitabili valgono zero in questo totale."
                    ),
                    ExpensesGuideRow(
                        title: "Filtro categoria",
                        explanation: "Il bottone con le linee filtra la lista per Vivaio, Materiali, Servizi esterni, Attrezzi, Trasporto, Spese generali o Altro."
                    ),
                    ExpensesGuideRow(
                        title: "Ricerca",
                        explanation: "Cerca per descrizione, fornitore o nome cliente. I totali in alto si aggiornano sui risultati trovati."
                    )
                ])

                ExpensesGuideSection(title: "Nuova spesa", rows: [
                    ExpensesGuideRow(
                        title: "Data",
                        explanation: "Indica quando la spesa e stata sostenuta. Serve per ordinamento, report e riepiloghi mensili."
                    ),
                    ExpensesGuideRow(
                        title: "Cliente",
                        explanation: "Se scegli un cliente, la spesa resta collegata alla sua scheda. Se lasci Spesa aziendale, viene trattata come costo generale."
                    ),
                    ExpensesGuideRow(
                        title: "Categoria",
                        explanation: "Classifica il tipo di costo. Il ricarico, se la spesa e addebitabile, va inserito manualmente."
                    ),
                    ExpensesGuideRow(
                        title: "Descrizione e fornitore",
                        explanation: "La descrizione spiega cosa hai comprato o pagato; il fornitore aiuta a ritrovare rapidamente la spesa."
                    )
                ])

                ExpensesGuideSection(title: "Prezzo", rows: [
                    ExpensesGuideRow(
                        title: "Costo netto",
                        explanation: "Importo pagato dall'azienda. Questo valore aumenta i costi interni e riduce il margine se non viene recuperato dal cliente."
                    ),
                    ExpensesGuideRow(
                        title: "Fonte pagamento",
                        explanation: "Cassa normale indica soldi ordinari dell'azienda. Incassi da documentare indica che il pagamento e stato coperto con incassi ancora da sistemare con fattura o ricevuta."
                    ),
                    ExpensesGuideRow(
                        title: "Addebitabile al cliente",
                        explanation: "Quando e attivo, la spesa entra nel valore da chiedere al cliente e puo essere inclusa nei conteggi dell'intervento."
                    ),
                    ExpensesGuideRow(
                        title: "Ricarico %",
                        explanation: "Percentuale aggiunta al costo netto. Per esempio, 100 euro con ricarico 20% diventano 120 euro da addebitare."
                    )
                ])

                ExpensesGuideSection(title: "Lista", rows: [
                    ExpensesGuideRow(
                        title: "Modifica rapida",
                        explanation: "Puoi correggere descrizione, costo, data, addebitabile, ricarico e fonte pagamento direttamente dalla riga."
                    ),
                    ExpensesGuideRow(
                        title: "Eliminazione",
                        explanation: "Scorri una riga per cancellarla. Se la spesa era collegata a un cliente o intervento, il collegamento viene rimosso insieme alla spesa."
                    ),
                    ExpensesGuideRow(
                        title: "Impatto sui report",
                        explanation: "Le spese alimentano costo interno, margine, utile del mese, spese da incassi da documentare e riepiloghi cliente/intervento."
                    )
                ])
            }
            .navigationTitle("Guida Spese")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fine") { dismiss() }
                }
            }
        }
    }
}

private struct ExpensesGuideSection: View {
    let title: String
    let rows: [ExpensesGuideRow]

    var body: some View {
        Section(title) {
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 4) {
                    Text(row.title)
                        .font(.subheadline.weight(.semibold))
                    Text(row.explanation)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 3)
            }
        }
    }
}

private struct ExpensesGuideRow: Identifiable {
    let id = UUID()
    let title: String
    let explanation: String
}

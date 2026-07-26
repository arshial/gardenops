import SwiftData
import SwiftUI

struct BusinessCostsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SupplierBill.dueDate) private var bills: [SupplierBill]
    @Query(sort: \Equipment.name) private var equipment: [Equipment]
    @State private var showingBill = false
    @State private var showingEquipment = false
    @State private var showingBusinessCostsGuide = false
    @State private var deletionError: String?

    var body: some View {
        List {
            Section {
                LabeledValue(
                    label: "Fatture da pagare",
                    value: AppFormat.currency(bills.filter { $0.status == .open }.reduce(0) { $0 + $1.amount }),
                    symbol: "doc.text"
                )
                ForEach(bills) { bill in
                    @Bindable var bill = bill
                    VStack(alignment: .leading, spacing: 6) {
                        TextField("Fornitore", text: $bill.supplier)
                            .fontWeight(.medium)
                        TextField("Descrizione", text: $bill.billDescription)
                        HStack {
                            DatePicker("Scadenza", selection: $bill.dueDate, displayedComponents: .date)
                            TextField("Importo", value: $bill.amount, format: .currency(code: AppFormat.currencyCode))
                                .decimalInputStyle()
                        }
                        Picker("Stato", selection: Binding(
                            get: { bill.status },
                            set: {
                                bill.status = $0
                                bill.paidOn = $0 == .paid ? .now : nil
                            }
                        )) {
                            ForEach(BillStatus.allCases) { status in
                                Text(status.title).tag(status)
                            }
                        }
                        .labelsHidden()
                        Picker("Fonte pagamento", selection: Binding(
                            get: { bill.fundingSource },
                            set: { bill.fundingSource = $0 }
                        )) {
                            ForEach(PaymentFundingSource.allCases) { source in
                                Label(source.title, systemImage: source.symbol).tag(source)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .onDelete { offsets in
                    deleteSupplierBills(offsets.compactMap { bills[safe: $0]?.id })
                }
                Button {
                    showingBill = true
                } label: {
                    Label("Nuova fattura fornitore", systemImage: "plus.circle")
                }
            } header: {
                Text("Fornitori")
            }

            Section {
                ForEach(equipment) { item in
                    @Bindable var item = item
                    VStack(alignment: .leading) {
                        TextField("Nome", text: $item.name)
                            .fontWeight(.medium)
                        Picker("Addebito", selection: Binding(
                            get: { item.billingUnit },
                            set: { item.billingUnit = $0 }
                        )) {
                            ForEach(BillingUnit.allCases) { unit in
                                Text(unit.title).tag(unit)
                            }
                        }
                        HStack {
                            TextField("Costo \(item.billingUnit.shortSuffix)", value: $item.internalHourlyCost, format: .currency(code: AppFormat.currencyCode))
                                .decimalInputStyle()
                            TextField("Addebito \(item.billingUnit.shortSuffix)", value: $item.hourlyCharge, format: .currency(code: AppFormat.currencyCode))
                                .decimalInputStyle()
                        }
                        Toggle("Attiva", isOn: $item.isActive)
                    }
                }
                .onDelete { offsets in
                    deleteEquipment(offsets.compactMap { equipment[safe: $0]?.id })
                }
                Button {
                    showingEquipment = true
                } label: {
                    Label("Nuova attrezzatura", systemImage: "plus.circle")
                }
            } header: {
                Text("Attrezzature")
            }
        }
        .navigationTitle("Fornitori e attrezzature")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingBusinessCostsGuide = true
                } label: {
                    Label("Come funziona Fornitori e attrezzature", systemImage: "info.circle")
                }
            }
        }
        .sheet(isPresented: $showingBill) {
            NewSupplierBillView()
        }
        .sheet(isPresented: $showingEquipment) {
            NewEquipmentView()
        }
        .sheet(isPresented: $showingBusinessCostsGuide) {
            BusinessCostsGuideView()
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

    private func deleteSupplierBills(_ ids: [UUID]) {
        deleteRecords(ids) { actor, id in
            try await actor.deleteSupplierBill(id: id)
        }
    }

    private func deleteEquipment(_ ids: [UUID]) {
        deleteRecords(ids) { actor, id in
            try await actor.deleteEquipment(id: id)
        }
    }

    private func deleteRecords(
        _ ids: [UUID],
        operation: @escaping (RecordDeletionActor, UUID) async throws -> RecordDeletionResult
    ) {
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
                    _ = try await operation(deletionActor, id)
                }
                modelContext.processPendingChanges()
            } catch {
                deletionError = "I record non sono stati eliminati: \(error.localizedDescription)"
            }
        }
    }
}

private struct BusinessCostsGuideView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                    Label("Guida Fornitori e attrezzature", systemImage: "wrench.and.screwdriver")
                            .font(.headline)
                            .foregroundStyle(Color.accentColor)

                        Text("Questa sezione separa i costi da pagare ai fornitori dai mezzi e attrezzature che puoi usare negli interventi. Serve per controllare uscite, scadenze, costi interni e addebiti ai clienti.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                BusinessCostsGuideSection(title: "Fornitori", rows: [
                    BusinessCostsGuideRow(
                        title: "Fatture da pagare",
                        explanation: "Mostra il totale delle fatture fornitore ancora in stato Da pagare. Le fatture Pagate o Annullate non entrano in questo totale."
                    ),
                    BusinessCostsGuideRow(
                        title: "Fornitore",
                        explanation: "Nome dell'azienda o persona da pagare. Ti aiuta a riconoscere subito a chi appartiene il costo."
                    ),
                    BusinessCostsGuideRow(
                        title: "Descrizione",
                        explanation: "Spiega cosa riguarda la fattura: materiale, servizio, manutenzione, noleggio o altro costo aziendale."
                    ),
                    BusinessCostsGuideRow(
                        title: "Scadenza",
                        explanation: "Data entro cui pagare. La lista e ordinata per scadenza, cosi le urgenze restano in alto."
                    ),
                    BusinessCostsGuideRow(
                        title: "Importo",
                        explanation: "Totale della fattura fornitore. Quando lo stato e Da pagare viene conteggiato nel totale in alto."
                    )
                ])

                BusinessCostsGuideSection(title: "Stato e cassa", rows: [
                    BusinessCostsGuideRow(
                        title: "Da pagare",
                        explanation: "La fattura e ancora aperta e pesa sul totale Fatture da pagare."
                    ),
                    BusinessCostsGuideRow(
                        title: "Pagata",
                        explanation: "Segna la fattura come chiusa. L'app salva automaticamente la data di pagamento al momento del cambio stato."
                    ),
                    BusinessCostsGuideRow(
                        title: "Annullata",
                        explanation: "Usala quando la fattura non deve piu essere considerata tra gli importi da saldare."
                    ),
                    BusinessCostsGuideRow(
                        title: "Fonte pagamento",
                        explanation: "Cassa normale indica pagamenti ordinari. Incassi da documentare indica che hai usato soldi incassati ma non ancora regolarizzati con documento."
                    )
                ])

                BusinessCostsGuideSection(title: "Attrezzature", rows: [
                    BusinessCostsGuideRow(
                        title: "Nome",
                        explanation: "Nome dell'attrezzatura: furgone, rasaerba, decespugliatore, piattaforma, macchina o strumento."
                    ),
                    BusinessCostsGuideRow(
                        title: "Addebito a ore/giornata",
                        explanation: "Scegli se l'attrezzatura viene conteggiata a ore o a giornata."
                    ),
                    BusinessCostsGuideRow(
                        title: "Costo e addebito",
                        explanation: "Imposta il costo interno e il prezzo da caricare al cliente per l'unita scelta."
                    ),
                    BusinessCostsGuideRow(
                        title: "Attiva",
                        explanation: "Se attiva, l'attrezzatura resta disponibile per essere selezionata nei nuovi interventi. Se disattivata, rimane nello storico ma non e piu proposta come scelta normale."
                    )
                ])

                BusinessCostsGuideSection(title: "Uso negli interventi", rows: [
                    BusinessCostsGuideRow(
                        title: "Aggiungi utilizzo",
                        explanation: "Dentro un intervento puoi scegliere un'attrezzatura e indicare ore o giornate. L'app calcola costo interno e addebito al cliente."
                    ),
                    BusinessCostsGuideRow(
                        title: "Snapshot tariffe",
                        explanation: "Quando registri l'utilizzo, l'app salva unita, costo e addebito del momento. Se cambi la tariffa dopo, gli interventi gia registrati non vengono riscritti."
                    ),
                    BusinessCostsGuideRow(
                        title: "Margine",
                        explanation: "La differenza tra addebito al cliente e costo interno dell'attrezzatura contribuisce al margine dell'intervento e ai report."
                    )
                ])

                BusinessCostsGuideSection(title: "Azioni", rows: [
                    BusinessCostsGuideRow(
                        title: "Nuova fattura fornitore",
                        explanation: "Apre il modulo per inserire fornitore, descrizione, data, scadenza, importo e fonte pagamento."
                    ),
                    BusinessCostsGuideRow(
                        title: "Nuova attrezzatura",
                        explanation: "Apre il modulo per creare una nuova attrezzatura con costo interno e prezzo da addebitare al cliente."
                    ),
                    BusinessCostsGuideRow(
                        title: "Eliminazione",
                        explanation: "Scorri una riga per cancellarla. Prima di eliminare mezzi gia usati, considera che fanno parte dello storico economico degli interventi."
                    )
                ])
            }
            .navigationTitle("Guida")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fine") { dismiss() }
                }
            }
        }
    }
}

private struct BusinessCostsGuideSection: View {
    let title: String
    let rows: [BusinessCostsGuideRow]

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

private struct BusinessCostsGuideRow: Identifiable {
    let id = UUID()
    let title: String
    let explanation: String
}

private struct NewSupplierBillView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var supplier = ""
    @State private var description = ""
    @State private var date = Date.now
    @State private var dueDate = Date.now
    @State private var amount: Decimal?
    @State private var fundingSource: PaymentFundingSource = .standard

    var body: some View {
        NavigationStack {
            Form {
                TextField("Fornitore", text: $supplier)
                TextField("Descrizione", text: $description)
                DatePicker("Data", selection: $date, displayedComponents: .date)
                DatePicker("Scadenza", selection: $dueDate, displayedComponents: .date)
                TextField("Importo", value: $amount, format: .currency(code: AppFormat.currencyCode))
                    .decimalInputStyle()
                Picker("Fonte pagamento", selection: $fundingSource) {
                    ForEach(PaymentFundingSource.allCases) { source in
                        Label(source.title, systemImage: source.symbol).tag(source)
                    }
                }
            }
            .navigationTitle("Fattura fornitore")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        guard !supplier.trimmingCharacters(in: .whitespaces).isEmpty,
                              !description.trimmingCharacters(in: .whitespaces).isEmpty,
                              let amount, amount > 0
                        else { return }
                        modelContext.insert(SupplierBill(
                            supplier: supplier,
                            date: date,
                            dueDate: dueDate,
                            billDescription: description,
                            amount: amount,
                            fundingSource: fundingSource
                        ))
                        dismiss()
                    }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 420, minHeight: 400)
    }
}

private struct NewEquipmentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var internalCost: Decimal?
    @State private var charge: Decimal?
    @State private var billingUnit: BillingUnit = .hourly

    var body: some View {
        NavigationStack {
            Form {
                TextField("Nome", text: $name)
                Picker("Addebito", selection: $billingUnit) {
                    ForEach(BillingUnit.allCases) { unit in
                        Text(unit.title).tag(unit)
                    }
                }
                TextField("Costo interno \(billingUnit.shortSuffix)", value: $internalCost, format: .currency(code: AppFormat.currencyCode))
                    .decimalInputStyle()
                TextField("Addebito al cliente \(billingUnit.shortSuffix)", value: $charge, format: .currency(code: AppFormat.currencyCode))
                    .decimalInputStyle()
            }
            .navigationTitle("Nuova attrezzatura")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        guard !name.trimmingCharacters(in: .whitespaces).isEmpty,
                              let charge, charge >= 0
                        else { return }
                        modelContext.insert(Equipment(
                            name: name,
                            hourlyCharge: charge,
                            internalHourlyCost: internalCost ?? 0,
                            billingUnit: billingUnit
                        ))
                        dismiss()
                    }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 420, minHeight: 330)
    }
}

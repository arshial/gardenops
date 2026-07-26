import SwiftData
import SwiftUI

struct WorkersView: View {
    @Query(sort: \Worker.name) private var workers: [Worker]
    @Query(sort: \Job.date, order: .reverse) private var jobs: [Job]
    @Query(sort: \WorkerPayment.date, order: .reverse) private var payments: [WorkerPayment]
    @Query(sort: \CollaboratorWorkDay.date, order: .reverse) private var workDays: [CollaboratorWorkDay]
    @State private var showingNewWorker = false
    @State private var showingWorkersGuide = false

    var body: some View {
        Group {
            if workers.isEmpty {
                EmptyState(
                    title: "Nessun collaboratore",
                    message: "Aggiungi le tariffe dei collaboratori per calcolare costo e prezzo della manodopera.",
                    symbol: "person.badge.shield.checkmark",
                    actionTitle: "Nuovo collaboratore",
                    action: { showingNewWorker = true }
                )
            } else {
                List(workers) { worker in
                    NavigationLink {
                        WorkerDetailView(worker: worker)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(worker.name).fontWeight(.medium)
                                HStack(spacing: 6) {
                                    Text(worker.role)
                                    Text(worker.isOwner ? "Titolare" : "Collaboratore")
                                        .fontWeight(.semibold)
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing) {
                                Label(worker.isOwner ? "Titolare" : worker.paymentType.title, systemImage: worker.isOwner ? "person.crop.circle" : worker.paymentType.symbol)
                                    .font(.caption.weight(.semibold))
                                Text("Saldo \(AppFormat.currency(accounting(for: worker).balance))")
                                    .font(.caption)
                                    .foregroundStyle(accounting(for: worker).balance > 0 ? .red : .secondary)
                                Text("\(daysThisMonth(for: worker)) gg questo mese")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 5)
                    }
                }
            }
        }
        .navigationTitle("Collaboratori")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showingWorkersGuide = true
                } label: {
                    Label("Come funziona Collaboratori", systemImage: "info.circle")
                }

                Button {
                    showingNewWorker = true
                } label: {
                    Label("Nuovo collaboratore", systemImage: "person.badge.plus")
                }
            }
        }
        .sheet(isPresented: $showingNewWorker) {
            NewWorkerView()
        }
        .sheet(isPresented: $showingWorkersGuide) {
            WorkersGuideView()
        }
    }

    private func accounting(for worker: Worker) -> WorkerAccountingSummary {
        CollaboratorAccountingService.summary(
            for: worker,
            jobs: jobs,
            payments: payments,
            workDays: workDays
        )
    }

    private func daysThisMonth(for worker: Worker) -> Int {
        let calendar = Calendar.current
        return CollaboratorAccountingService.workdays(for: worker, jobs: jobs, workDays: workDays)
            .filter { calendar.isDate($0.date, equalTo: .now, toGranularity: .month) }
            .count
    }
}

private struct WorkersGuideView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Costi e tariffe del team", systemImage: "person.badge.shield.checkmark")
                            .font(.headline)
                            .foregroundStyle(Color.accentColor)

                        Text("Collaboratori serve a tenere le tariffe aggiornate, calcolare la manodopera negli interventi e controllare quanto è maturato o già pagato.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                WorkersGuideSection(
                    title: "Elenco collaboratori",
                    rows: [
                        WorkersGuideRow(
                            title: "Nome e ruolo",
                            explanation: "Identificano chi lavora negli interventi e quale funzione ricopre."
                        ),
                        WorkersGuideRow(
                            title: "Tariffa di vendita",
                            explanation: "È il valore orario addebitato al cliente quando il collaboratore viene inserito in un intervento."
                        ),
                        WorkersGuideRow(
                            title: "Costo interno",
                            explanation: "È il costo orario di fallback. Se imposti un compenso giornaliero, il debito verso il collaboratore viene calcolato a giornata."
                        ),
                        WorkersGuideRow(
                            title: "Compenso giornaliero",
                            explanation: "Conta una sola giornata pagabile per collaboratore e data, anche quando la persona lavora su più interventi. La singola giornata può avere un importo diverso dal compenso standard."
                        ),
                        WorkersGuideRow(
                            title: "Nuovo collaboratore",
                            explanation: "Crea una scheda con nome, ruolo, tipo persona, compenso giornaliero facoltativo e tariffa oraria di vendita."
                        )
                    ]
                )

                WorkersGuideSection(
                    title: "Scheda collaboratore",
                    rows: [
                        WorkersGuideRow(
                            title: "Attivo",
                            explanation: "Un collaboratore attivo compare tra le scelte quando registri nuove ore negli interventi."
                        ),
                        WorkersGuideRow(
                            title: "Tariffe attuali",
                            explanation: "Servono per i nuovi inserimenti. Le ore registrate restano lo storico del lavoro e ripartiscono il compenso giornaliero sugli interventi."
                        ),
                        WorkersGuideRow(
                            title: "Lavoro registrato",
                            explanation: "Mostra quante registrazioni e ore sono collegate al collaboratore, più l’utile generato dalla manodopera dopo la ripartizione del costo."
                        )
                    ]
                )

                WorkersGuideSection(
                    title: "Compensi",
                    rows: [
                        WorkersGuideRow(
                            title: "Maturato",
                            explanation: "Somma le giornate lavorate del collaboratore. Se non c’è un compenso giornaliero, usa il costo orario storico come fallback."
                        ),
                        WorkersGuideRow(
                            title: "Pagato",
                            explanation: "Somma i pagamenti già registrati nella sezione compensi."
                        ),
                        WorkersGuideRow(
                            title: "Da pagare",
                            explanation: "Calcola maturato meno pagato, senza scendere sotto zero."
                        ),
                        WorkersGuideRow(
                            title: "Fonte pagamento",
                            explanation: "Indica se il compenso esce dalla cassa normale o da incassi da documentare."
                        )
                    ]
                )
            }
            .navigationTitle("Guida Collaboratori")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fine") {
                        dismiss()
                    }
                }
            }
        }
    }
}

private struct WorkersGuideSection: View {
    let title: String
    let rows: [WorkersGuideRow]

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

private struct WorkersGuideRow: Identifiable {
    let id = UUID()
    let title: String
    let explanation: String
}

private struct WorkerDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var worker: Worker
    @Query private var jobs: [Job]
    @Query(sort: \WorkerPayment.date, order: .reverse) private var payments: [WorkerPayment]
    @Query(sort: \CollaboratorWorkDay.date, order: .reverse) private var workDays: [CollaboratorWorkDay]
    @State private var showingPayment = false
    @State private var editingWorkDayID: UUID?

    private var workedJobs: [Job] {
        jobs.filter { $0.status != .cancelled }
    }
    private var entries: [LaborEntry] {
        workedJobs.flatMap(\.laborEntries).filter { $0.worker?.id == worker.id }
    }
    private var workerPayments: [WorkerPayment] {
        payments.filter { $0.worker?.id == worker.id }
    }
    private var workdays: [WorkerWorkday] {
        CollaboratorAccountingService.workdays(for: worker, jobs: jobs, workDays: workDays)
    }
    private var accounting: WorkerAccountingSummary {
        CollaboratorAccountingService.summary(for: worker, jobs: jobs, payments: payments, workDays: workDays)
    }
    private var allocatedLaborProfit: Decimal {
        workedJobs.reduce(Decimal(0)) { total, job in
            total + job.laborEntries
                .filter { $0.worker?.id == worker.id }
                .reduce(Decimal(0)) {
                    $0 + PricingService.laborProfit($1, in: job, allJobs: jobs, workDays: workDays)
                }
        }
    }

    var body: some View {
        Form {
            Section("Collaboratore") {
                TextField("Nome", text: $worker.name)
                TextField("Ruolo", text: $worker.role)
                Picker("Tipo persona", selection: Binding(
                    get: { worker.isOwner },
                    set: { isOwner in
                        worker.isOwner = isOwner
                        if isOwner {
                            worker.paymentType = .hourly
                        }
                    }
                )) {
                    Text("Collaboratore").tag(false)
                    Text("Titolare").tag(true)
                }
                .pickerStyle(.segmented)
                Toggle("Attivo", isOn: $worker.isActive)
                Text(worker.isOwner
                    ? "Il titolare non genera un saldo da pagare ai collaboratori. La tariffa vendita indica il valore del suo lavoro diretto."
                    : "Il collaboratore può avere compenso orario o giornaliero e genera un saldo da pagare."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Section("Tariffe attuali") {
                Picker("Tipo pagamento", selection: Binding(
                    get: { worker.isOwner ? .hourly : worker.paymentType },
                    set: { worker.paymentType = $0 }
                )) {
                    ForEach(WorkerPaymentType.allCases) { type in
                        Label(type.title, systemImage: type.symbol).tag(type)
                    }
                }
                .disabled(worker.isOwner)
                if !worker.isOwner, worker.paymentType == .daily {
                    TextField("Compenso giornaliero", value: $worker.dailyRate, format: .currency(code: AppFormat.currencyCode))
                        .decimalInputStyle()
                    if worker.dailyRate <= 0 {
                        ValidationMessage("Un collaboratore pagato a giornata deve avere un compenso giornaliero.")
                    }
                }
                TextField("Costo orario interno", value: $worker.internalHourlyCost, format: .currency(code: AppFormat.currencyCode))
                    .decimalInputStyle()
                TextField("Tariffa oraria di vendita", value: $worker.sellingHourlyRate, format: .currency(code: AppFormat.currencyCode))
                    .decimalInputStyle()
                Text("La tariffa di vendita resta oraria per il cliente. Il tipo pagamento controlla invece il debito verso il collaboratore.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Lavoro registrato") {
                LabeledValue(label: "Registrazioni", value: "\(entries.count)", symbol: "clock")
                LabeledValue(label: "Ore", value: AppFormat.hours(accounting.totalHours))
                LabeledValue(label: "Utile manodopera", value: AppFormat.currency(allocatedLaborProfit))
            }
            Section("Contabilità collaboratore") {
                LabeledValue(label: "Giornate lavorate", value: "\(accounting.workedDays)", symbol: "calendar")
                LabeledValue(label: "Ore totali", value: AppFormat.hours(accounting.totalHours), symbol: "clock")
                LabeledValue(label: "Totale maturato", value: AppFormat.currency(accounting.accrued), symbol: "sum")
                LabeledValue(label: "Pagamenti effettuati", value: AppFormat.currency(accounting.paid), symbol: "checkmark.circle")
                LabeledValue(label: "Saldo da pagare", value: AppFormat.currency(accounting.balance), symbol: "banknote")
                if accounting.credit > 0 {
                    LabeledValue(label: "Anticipo/Credito collaboratore", value: AppFormat.currency(accounting.credit), symbol: "exclamationmark.triangle")
                }
            }
            Section("Giornate lavorate") {
                if workdays.isEmpty {
                    Text("Nessuna giornata registrata.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(workdays.prefix(12))) { day in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(AppFormat.date(day.date))
                                    .fontWeight(.medium)
                                Spacer()
                                Text(AppFormat.currency(day.accrued))
                                    .monospacedDigit()
                            }
                            HStack(spacing: 12) {
                                Label("\(day.jobCount) interventi", systemImage: "leaf")
                                Label(AppFormat.hours(day.hours), systemImage: "clock")
                                Label(day.dayType.title, systemImage: "calendar")
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            if day.allocations.count > 1 {
                                DisclosureGroup {
                                    VStack(alignment: .leading, spacing: 6) {
                                        ForEach(day.allocations) { allocation in
                                            HStack(alignment: .firstTextBaseline) {
                                                Text(allocation.jobTitle)
                                                    .lineLimit(1)
                                                Spacer()
                                                Text(AppFormat.hours(allocation.hours))
                                                    .foregroundStyle(.secondary)
                                                Text(AppFormat.currency(allocation.amount))
                                                    .monospacedDigit()
                                            }
                                        }
                                    }
                                    .font(.caption)
                                    .padding(.top, 4)
                                } label: {
                                    Text("Ripartizione sugli interventi")
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                            if !day.notes.isEmpty {
                                Text(day.notes)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            if canEditWorkDay(day) {
                                Button {
                                    editWorkDay(day)
                                } label: {
                                    Label("Modifica compenso", systemImage: "pencil")
                                }
                                .font(.caption.weight(.semibold))
                                .buttonStyle(.borderless)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
            Section("Pagamenti") {
                ForEach(workerPayments.prefix(5)) { payment in
                    @Bindable var payment = payment
                    VStack {
                        DatePicker("Data", selection: $payment.date, displayedComponents: .date)
                        TextField("Importo", value: $payment.amount, format: .currency(code: AppFormat.currencyCode))
                            .decimalInputStyle()
                        Picker("Fonte pagamento", selection: Binding(
                            get: { payment.fundingSource },
                            set: { payment.fundingSource = $0 }
                        )) {
                            ForEach(PaymentFundingSource.allCases) { source in
                                Label(source.title, systemImage: source.symbol).tag(source)
                            }
                        }
                        Picker("Metodo", selection: Binding(
                            get: { payment.method },
                            set: { payment.method = $0 }
                        )) {
                            ForEach(PaymentMethod.allCases) { method in
                                Text(method.title).tag(method)
                            }
                        }
                        if let periodFrom = payment.periodFrom, let periodTo = payment.periodTo {
                            Text("Periodo \(AppFormat.date(periodFrom)) - \(AppFormat.date(periodTo))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        TextField("Note", text: $payment.notes)
                    }
                }
                .onDelete { offsets in
                    let visible = Array(workerPayments.prefix(5))
                    let paymentsToDelete = offsets.compactMap { visible[safe: $0] }
                    for payment in paymentsToDelete {
                        modelContext.delete(payment)
                    }
                }
                Button {
                    showingPayment = true
                } label: {
                    Label("Registra pagamento", systemImage: "plus.circle")
                }
            }
            Section("Note") {
                TextField("Note", text: $worker.notes, axis: .vertical)
                    .lineLimit(3...8)
            }
        }
        .navigationTitle(worker.name)
        .onAppear {
            CollaboratorAccountingService.synchronize(
                workDays: workDays,
                jobs: jobs,
                context: modelContext
            )
        }
        .sheet(isPresented: $showingPayment) {
            AddWorkerPaymentView(worker: worker)
        }
        .sheet(isPresented: Binding(
            get: { editingWorkDayID != nil },
            set: { if !$0 { editingWorkDayID = nil } }
        )) {
            if let workDay = editingWorkDayID.flatMap({ id in workDays.first { $0.id == id } }) {
                EditCollaboratorWorkDayView(
                    workDay: workDay,
                    worker: worker,
                    hours: workdaySummary(for: workDay)?.hours ?? workDay.totalHoursFromJobs,
                    jobCount: workdaySummary(for: workDay)?.jobCount ?? 0
                )
            }
        }
    }

    private func canEditWorkDay(_ day: WorkerWorkday) -> Bool {
        guard !worker.isOwner else { return false }
        return worker.paymentType == .daily || persistedWorkDay(for: day) != nil
    }

    private func editWorkDay(_ day: WorkerWorkday) {
        if let workDay = persistedWorkDay(for: day) {
            editingWorkDayID = workDay.id
            return
        }
        let workDay = CollaboratorAccountingService.ensureWorkDay(
            for: worker,
            on: day.date,
            jobs: jobs,
            workDays: workDays,
            context: modelContext
        )
        editingWorkDayID = workDay?.id
    }

    private func persistedWorkDay(for day: WorkerWorkday) -> CollaboratorWorkDay? {
        workDays.first {
            $0.worker?.id == worker.id && Calendar.current.isDate($0.date, inSameDayAs: day.date)
        }
    }

    private func workdaySummary(for workDay: CollaboratorWorkDay) -> WorkerWorkday? {
        workdays.first {
            Calendar.current.isDate($0.date, inSameDayAs: workDay.date)
        }
    }
}

private struct EditCollaboratorWorkDayView: View {
    @Environment(\.dismiss) private var dismiss
    let workDay: CollaboratorWorkDay
    let worker: Worker
    let hours: Decimal
    let jobCount: Int
    @State private var dayType: WorkDayType
    @State private var dailyAmount: Decimal?
    @State private var notes: String
    @State private var attemptedSave = false

    init(
        workDay: CollaboratorWorkDay,
        worker: Worker,
        hours: Decimal,
        jobCount: Int
    ) {
        self.workDay = workDay
        self.worker = worker
        self.hours = hours
        self.jobCount = jobCount
        _dayType = State(initialValue: workDay.dayType)
        _dailyAmount = State(initialValue: workDay.dailyAmount)
        _notes = State(initialValue: workDay.notes)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Giornata") {
                    LabeledValue(label: "Data", value: AppFormat.date(workDay.date), symbol: "calendar")
                    LabeledValue(label: "Ore registrate", value: AppFormat.hours(hours), symbol: "clock")
                    LabeledValue(label: "Interventi", value: "\(jobCount)", symbol: "leaf")
                }
                Section("Compenso") {
                    Picker("Tipo giornata", selection: $dayType) {
                        ForEach(WorkDayType.allCases) { type in
                            Text(type.title).tag(type)
                        }
                    }
                    .onChange(of: dayType) {
                        guard dayType != .custom else { return }
                        dailyAmount = CollaboratorAccountingService.standardDailyAmount(
                            for: worker,
                            dayType: dayType,
                            dailyRateOverride: worker.dailyRate
                        )
                    }
                    TextField("Importo da maturare", value: $dailyAmount, format: .currency(code: AppFormat.currencyCode))
                        .decimalInputStyle()
                    if worker.dailyRate > 0 {
                        Button {
                            dailyAmount = worker.dailyRate
                        } label: {
                            Label("Usa compenso standard \(AppFormat.currency(worker.dailyRate))", systemImage: "arrow.uturn.backward.circle")
                        }
                    }
                    if attemptedSave && dailyAmount.map({ $0 > 0 }) != true {
                        ValidationMessage("Inserisci un importo maggiore di zero.")
                    }
                }
                Section("Note") {
                    TextField("Note", text: $notes, axis: .vertical)
                        .lineLimit(3...8)
                }
            }
            .navigationTitle("Compenso giornata")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") { save() }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 420, minHeight: 420)
    }

    private func save() {
        attemptedSave = true
        guard let dailyAmount, dailyAmount > 0 else { return }
        workDay.dayType = dayType
        workDay.dailyAmount = dailyAmount
        workDay.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        dismiss()
    }
}

private struct AddWorkerPaymentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var jobs: [Job]
    @Query(sort: \WorkerPayment.date, order: .reverse) private var payments: [WorkerPayment]
    @Query(sort: \CollaboratorWorkDay.date, order: .reverse) private var workDays: [CollaboratorWorkDay]
    let worker: Worker
    @State private var amount: Decimal?
    @State private var date = Date.now
    @State private var method: PaymentMethod = .bankTransfer
    @State private var notes = ""
    @State private var coversPeriod = false
    @State private var periodFrom = Date.now
    @State private var periodTo = Date.now
    @State private var fundingSource: PaymentFundingSource = .standard
    @State private var showingOverpaymentConfirmation = false

    private var currentBalance: Decimal {
        CollaboratorAccountingService.summary(for: worker, jobs: jobs, payments: payments, workDays: workDays).balance
    }

    private var pendingOverpayment: Decimal {
        guard let amount else { return 0 }
        return max(0, amount - currentBalance)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Importo", value: $amount, format: .currency(code: AppFormat.currencyCode))
                    .decimalInputStyle()
                if pendingOverpayment > 0 {
                    ValidationMessage("L'importo supera il saldo aperto di \(AppFormat.currency(currentBalance)) e crea un anticipo di \(AppFormat.currency(pendingOverpayment)).")
                }
                DatePicker("Data", selection: $date, displayedComponents: .date)
                Picker("Metodo", selection: $method) {
                    ForEach(PaymentMethod.allCases) { method in
                        Text(method.title).tag(method)
                    }
                }
                Picker("Fonte pagamento", selection: $fundingSource) {
                    ForEach(PaymentFundingSource.allCases) { source in
                        Label(source.title, systemImage: source.symbol).tag(source)
                    }
                }
                Toggle("Periodo coperto", isOn: $coversPeriod)
                if coversPeriod {
                    DatePicker("Da", selection: $periodFrom, displayedComponents: .date)
                    DatePicker("A", selection: $periodTo, displayedComponents: .date)
                    if periodTo < periodFrom {
                        ValidationMessage("La data finale non può essere precedente alla data iniziale.")
                    }
                }
                TextField("Note", text: $notes, axis: .vertical)
            }
            .navigationTitle("Pagamento collaboratore")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        save()
                    }
                }
            }
        }
        .alert("Pagamento superiore al maturato", isPresented: $showingOverpaymentConfirmation) {
            Button("Annulla", role: .cancel) {}
            Button("Conferma anticipo", role: .destructive) {
                save(allowOverpayment: true)
            }
        } message: {
            Text("Questo pagamento crea un anticipo/credito collaboratore di \(AppFormat.currency(pendingOverpayment)).")
        }
        .adaptiveSheetFrame(minWidth: 430, minHeight: 430)
    }

    private func save(allowOverpayment: Bool = false) {
        guard let amount, amount > 0, !coversPeriod || periodTo >= periodFrom else { return }
        if pendingOverpayment > 0, !allowOverpayment {
            showingOverpaymentConfirmation = true
            return
        }
        let payment = WorkerPayment(
            worker: worker,
            date: date,
            amount: amount,
            method: method,
            notes: notes,
            periodFrom: coversPeriod ? periodFrom : nil,
            periodTo: coversPeriod ? periodTo : nil,
            fundingSource: fundingSource
        )
        modelContext.insert(payment)
        dismiss()
    }
}

private struct NewWorkerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var role = ""
    @State private var isOwner = false
    @State private var paymentType: WorkerPaymentType = .hourly
    @State private var dailyRate: Decimal?
    @State private var internalCost: Decimal?
    @State private var sellingRate: Decimal?
    @State private var attemptedSave = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Collaboratore") {
                    TextField("Nome", text: $name)
                    TextField("Ruolo", text: $role)
                    Picker("Tipo persona", selection: $isOwner) {
                        Text("Collaboratore").tag(false)
                        Text("Titolare").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: isOwner) {
                        if isOwner {
                            paymentType = .hourly
                        }
                    }
                    Text(isOwner
                        ? "Il titolare non genera un saldo da pagare ai collaboratori. La tariffa vendita indica il valore del suo lavoro diretto."
                        : "Il collaboratore può essere pagato a ore o a giornata."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Section("Tariffe") {
                    Picker("Tipo pagamento", selection: $paymentType) {
                        ForEach(WorkerPaymentType.allCases) { type in
                            Label(type.title, systemImage: type.symbol).tag(type)
                        }
                    }
                    .disabled(isOwner)
                    if !isOwner, paymentType == .daily {
                        TextField("Compenso giornaliero", value: $dailyRate, format: .currency(code: AppFormat.currencyCode))
                            .decimalInputStyle()
                    }
                    TextField("Costo orario interno (fallback)", value: $internalCost, format: .currency(code: AppFormat.currencyCode))
                        .decimalInputStyle()
                    TextField("Tariffa oraria di vendita", value: $sellingRate, format: .currency(code: AppFormat.currencyCode))
                        .decimalInputStyle()
                    if attemptedSave && !isValid {
                        ValidationMessage("Compila nome, ruolo e tariffa di vendita. Se il pagamento è giornaliero, inserisci un compenso giornaliero.")
                    }
                }
            }
            .navigationTitle("Nuovo collaboratore")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") { save() }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 400, minHeight: 320)
    }

    private func save() {
        attemptedSave = true
        guard
            !name.trimmingCharacters(in: .whitespaces).isEmpty,
            !role.trimmingCharacters(in: .whitespaces).isEmpty,
            isOwner || paymentType == .hourly || dailyRate.map({ $0 > 0 }) == true,
            (internalCost ?? 0) >= 0,
            let sellingRate,
            sellingRate > 0
        else { return }
        modelContext.insert(Worker(
            name: name.trimmingCharacters(in: .whitespaces),
            role: role.trimmingCharacters(in: .whitespaces),
            isOwner: isOwner,
            paymentType: isOwner ? .hourly : paymentType,
            dailyRate: dailyRate ?? 0,
            internalHourlyCost: internalCost ?? 0,
            sellingHourlyRate: sellingRate
        ))
        dismiss()
    }

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && !role.trimmingCharacters(in: .whitespaces).isEmpty
            && (isOwner || paymentType == .hourly || dailyRate.map({ $0 > 0 }) == true)
            && (internalCost ?? 0) >= 0
            && sellingRate.map { $0 > 0 } == true
    }
}

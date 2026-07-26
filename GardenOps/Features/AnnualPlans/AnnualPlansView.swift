import SwiftData
import SwiftUI

struct AnnualPlansView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Query(sort: \AnnualMaintenancePlan.year, order: .reverse) private var plans: [AnnualMaintenancePlan]
    @Query(sort: \AnnualMaintenancePlanItem.date) private var planItems: [AnnualMaintenancePlanItem]
    @Query(sort: \ContractPricingRule.serviceName) private var pricingRules: [ContractPricingRule]
    @Query(sort: \Client.name) private var clients: [Client]
    @Query(sort: \ServiceType.name) private var services: [ServiceType]
    @Query(sort: \Job.date) private var jobs: [Job]

    @State private var viewMode: AnnualPlanViewMode = .list
    @State private var selectedYear = Calendar.current.component(.year, from: .now)
    @State private var selectedMonth = 0
    @State private var selectedClientID: UUID?
    @State private var selectedServiceName = ""
    @State private var showingNewPlan = false
    @State private var showingNewItem = false
    @State private var showingImport = false
    @State private var showingGenerator = false
    @State private var showingPricingRule = false
    @State private var editingItemID: UUID?
    @State private var defaultItemClientID: UUID?
    @State private var defaultItemDate = Date()
    @State private var message: String?

    private var yearItems: [AnnualMaintenancePlanItem] {
        planItems.filter { Calendar.current.component(.year, from: $0.date) == selectedYear }
    }

    private var filteredItems: [AnnualMaintenancePlanItem] {
        yearItems
            .filter { item in
                selectedMonth == 0 || Calendar.current.component(.month, from: item.date) == selectedMonth
            }
            .filter { item in
                selectedClientID == nil || item.client?.id == selectedClientID
            }
            .filter { item in
                let cleanService = selectedServiceName.trimmingCharacters(in: .whitespacesAndNewlines)
                return cleanService.isEmpty || item.displayServiceName.caseInsensitiveCompare(cleanService) == .orderedSame
            }
            .sorted { $0.date < $1.date }
    }

    private var upcomingItems: [AnnualMaintenancePlanItem] {
        planItems
            .filter { item in
                item.date >= Calendar.current.startOfDay(for: .now)
                    && (item.status == .planned || item.isGeneratedJobMissing)
            }
            .sorted { $0.date < $1.date }
    }

    private var availableServiceNames: [String] {
        Array(Set(services.map(\.name) + planItems.map(\.displayServiceName)))
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    var body: some View {
        List {
            summarySection
            filtersSection

            Picker("Vista", selection: $viewMode) {
                ForEach(AnnualPlanViewMode.allCases) { mode in
                    Label(mode.title, systemImage: mode.symbol).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            switch viewMode {
            case .list:
                plansSection
                upcomingSection
                pricingRulesSection
            case .matrix:
                matrixSection
            }
        }
        .navigationTitle("Piani annuali")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showingGenerator = true
                } label: {
                    Label("Genera interventi pianificati", systemImage: "calendar.badge.plus")
                }
                .disabled(planItems.isEmpty)

                Menu {
                    Button {
                        showingNewPlan = true
                    } label: {
                        Label("Nuovo piano", systemImage: "folder.badge.plus")
                    }
                    Button {
                        prepareNewItem()
                    } label: {
                        Label("Nuovo lavoro programmato", systemImage: "plus")
                    }
                    Button {
                        showingPricingRule = true
                    } label: {
                        Label("Nuova regola prezzo", systemImage: "tag")
                    }
                    Button {
                        showingImport = true
                    } label: {
                        Label("Importa programma da tabella", systemImage: "tablecells")
                    }
                    Button {
                        seedSamplePlan()
                    } label: {
                        Label("Crea esempio PDF", systemImage: "sparkles")
                    }
                } label: {
                    Label("Azioni", systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showingNewPlan) {
            AnnualPlanEditorView(clients: clients, selectedYear: selectedYear)
        }
        .sheet(isPresented: $showingNewItem) {
            AnnualPlanItemEditorView(
                item: nil,
                plans: plans,
                clients: clients,
                services: services,
                defaultClient: defaultItemClientID.flatMap { id in clients.first { $0.id == id } },
                defaultDate: defaultItemDate,
                selectedYear: selectedYear
            )
        }
        .sheet(isPresented: Binding(
            get: { editingItemID != nil },
            set: { if !$0 { editingItemID = nil } }
        )) {
            if let item = editingItemID.flatMap({ id in planItems.first { $0.id == id } }) {
                AnnualPlanItemEditorView(
                    item: item,
                    plans: plans,
                    clients: clients,
                    services: services,
                    defaultClient: item.client,
                    defaultDate: item.date,
                    selectedYear: selectedYear
                )
            }
        }
        .sheet(isPresented: $showingImport) {
            AnnualPlanImportView(
                selectedYear: selectedYear,
                clients: clients,
                services: services,
                existingPlans: plans
            )
        }
        .sheet(isPresented: $showingGenerator) {
            GeneratePlanJobsView(
                items: planItems,
                clients: clients,
                selectedYear: selectedYear,
                selectedMonth: selectedMonth == 0 ? Calendar.current.component(.month, from: .now) : selectedMonth
            )
        }
        .sheet(isPresented: $showingPricingRule) {
            ContractPricingRuleEditorView(clients: clients, services: services)
        }
        .alert("Piani annuali", isPresented: Binding(
            get: { message != nil },
            set: { if !$0 { message = nil } }
        )) {
            Button("OK") { message = nil }
        } message: {
            Text(message ?? "")
        }
    }

    private var summarySection: some View {
        Section {
            HStack {
                Label("\(plans.count) piani", systemImage: "folder")
                Spacer()
                Label("\(yearItems.count) lavori \(String(selectedYear))", systemImage: "calendar")
            }
            .foregroundStyle(.secondary)
            .font(.subheadline)

            if plans.isEmpty {
                EmptyState(
                    title: "Nessun piano annuale",
                    message: "Crea un piano o importa righe dalla vecchia tabella: cliente; data; servizio; note; prezzo; importo.",
                    symbol: "calendar.badge.clock",
                    actionTitle: "Nuovo piano",
                    action: { showingNewPlan = true }
                )
                .frame(minHeight: 170)
            }
        }
    }

    private var filtersSection: some View {
        Section("Filtri") {
            Stepper("Anno \(selectedYear)", value: $selectedYear, in: 2020...2100)

            Picker("Mese", selection: $selectedMonth) {
                Text("Tutti").tag(0)
                ForEach(1...12, id: \.self) { month in
                    Text(Self.monthName(month)).tag(month)
                }
            }

            Picker("Cliente", selection: $selectedClientID) {
                Text("Tutti").tag(Optional<UUID>.none)
                ForEach(clients) { client in
                    Text(client.name).tag(Optional(client.id))
                }
            }

            Picker("Servizio", selection: $selectedServiceName) {
                Text("Tutti").tag("")
                ForEach(availableServiceNames, id: \.self) { name in
                    Text(name).tag(name)
                }
            }
        }
    }

    private var plansSection: some View {
        Section("Piani") {
            ForEach(plans.filter { $0.year == selectedYear || selectedMonth == 0 }) { plan in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(plan.name)
                            .font(.headline)
                        Spacer()
                        Text(String(plan.year))
                            .foregroundStyle(.secondary)
                    }
                    Text(plan.client?.name ?? "Cliente non disponibile")
                        .foregroundStyle(.secondary)
                    if !plan.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(plan.notes)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Label(plan.isActive ? "Attivo" : "Non attivo", systemImage: plan.isActive ? "checkmark.circle" : "pause.circle")
                        Spacer()
                        Text("\(plan.items.count) lavori")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
        }
    }

    private var upcomingSection: some View {
        Section("Prossimi lavori programmati") {
            if filteredItems.isEmpty {
                Text("Nessun lavoro programmato con questi filtri.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(groupedDates, id: \.self) { date in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(AppFormat.completeDate(date))
                            .font(.subheadline.weight(.semibold))
                        ForEach(groupedItems[date] ?? []) { item in
                            AnnualPlanItemRow(item: item)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    editingItemID = item.id
                                }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private var pricingRulesSection: some View {
        Section("Contratti e prezzi") {
            if pricingRules.isEmpty {
                Text("Nessuna regola prezzo. Puoi registrare accordi a volta, mensili, annuali o inclusi.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(pricingRules) { rule in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(rule.serviceName)
                                .fontWeight(.medium)
                            Text(rule.client?.name ?? "Cliente non disponibile")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if !rule.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text(rule.notes)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 4) {
                            Text(rule.pricingType.title)
                                .font(.caption.weight(.medium))
                            if rule.amount > 0 {
                                Text(AppFormat.currency(rule.amount))
                                    .monospacedDigit()
                            }
                        }
                    }
                    .padding(.vertical, 3)
                }
            }
        }
    }

    private var matrixSection: some View {
        Section("Matrice annuale") {
            ScrollView(.horizontal) {
                Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 8) {
                    GridRow {
                        Text("Cliente")
                            .font(.caption.weight(.semibold))
                            .frame(width: 150, alignment: .leading)
                        ForEach(Self.matrixColumns(for: selectedYear), id: \.self) { date in
                            Text(Self.shortDate(date))
                                .font(.caption.weight(.semibold))
                                .frame(width: 92)
                        }
                    }

                    ForEach(matrixClients) { client in
                        GridRow {
                            Text(client.name)
                                .font(.caption)
                                .lineLimit(2)
                                .frame(width: 150, alignment: .leading)
                            ForEach(Self.matrixColumns(for: selectedYear), id: \.self) { date in
                                matrixCell(client: client, date: date)
                            }
                        }
                    }
                }
                .padding(.vertical, 6)
            }
        }
    }

    private var groupedItems: [Date: [AnnualMaintenancePlanItem]] {
        Dictionary(grouping: filteredItems) { Calendar.current.startOfDay(for: $0.date) }
    }

    private var groupedDates: [Date] {
        groupedItems.keys.sorted()
    }

    private var matrixClients: [Client] {
        let clientIDs = Set(yearItems.compactMap { $0.client?.id })
        let planClientIDs = Set(plans.filter { $0.year == selectedYear }.compactMap { $0.client?.id })
        let selected = clients.filter { selectedClientID == nil || $0.id == selectedClientID }
        let rows = selected.filter { clientIDs.contains($0.id) || planClientIDs.contains($0.id) }
        return rows.isEmpty ? selected.filter(\.isActive) : rows
    }

    private func matrixCell(client: Client, date: Date) -> some View {
        let items = yearItems.filter { item in
            item.client?.id == client.id && Calendar.current.isDate(item.date, inSameDayAs: date)
        }
        return Button {
            if let first = items.first {
                editingItemID = first.id
            } else {
                defaultItemClientID = client.id
                defaultItemDate = date
                showingNewItem = true
            }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                if items.isEmpty {
                    Image(systemName: "plus")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 30)
                } else {
                    ForEach(items.prefix(2)) { item in
                        Text(item.displayServiceName)
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                            .foregroundStyle(Self.color(for: item.displayServiceName))
                    }
                    if items.count > 2 {
                        Text("+\(items.count - 2)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(width: 92, alignment: .leading)
            .frame(minHeight: 42)
            .padding(6)
            .background(Color.secondary.opacity(items.isEmpty ? 0.04 : 0.09), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    private func prepareNewItem() {
        defaultItemClientID = selectedClientID
        defaultItemDate = Calendar.current.date(from: DateComponents(year: selectedYear, month: max(selectedMonth, 1), day: 1)) ?? .now
        showingNewItem = true
    }

    private func seedSamplePlan() {
        let year = selectedYear
        let sampleClients = [
            "COND. SALETTO",
            "COND. BOTTICELLI",
            "COND. ZAMBECCARI",
            "cond.pistelli",
            "com. Stef16 casa",
            "Com Stef uff"
        ]
        let sampleServices = ["Taglio", "Siepi", "Diserbo", "Trattamento", "Concime", "Potatura", "Vangatura", "Cespugli varie", "Rose potatura"]
        let clientMap = clients.reduce(into: [String: Client]()) { result, client in
            result[client.name.lowercased()] = result[client.name.lowercased()] ?? client
        }
        let serviceMap = services.reduce(into: [String: ServiceType]()) { result, service in
            result[service.name.lowercased()] = result[service.name.lowercased()] ?? service
        }
        var imported = 0

        func existingOrNewClient(_ name: String) -> Client {
            if let existing = clientMap[name.lowercased()] { return existing }
            let client = Client(name: name)
            modelContext.insert(client)
            return client
        }

        func existingOrNewService(_ name: String) -> ServiceType {
            if let existing = serviceMap[name.lowercased()] { return existing }
            let service = ServiceType(name: name, category: "Programma annuale", billingUnit: .hourly)
            modelContext.insert(service)
            return service
        }

        let serviceObjects = Dictionary(uniqueKeysWithValues: sampleServices.map { ($0, existingOrNewService($0)) })
        for (index, clientName) in sampleClients.enumerated() {
            let client = existingOrNewClient(clientName)
            let plan: AnnualMaintenancePlan
            if let existingPlan = plans.first(where: { $0.client?.id == client.id && $0.year == year }) {
                plan = existingPlan
            } else {
                let newPlan = AnnualMaintenancePlan(client: client, year: year, name: "Programma \(year) - \(client.name)")
                plan = newPlan
                modelContext.insert(plan)
            }

            let firstService = index.isMultiple(of: 2) ? "Taglio" : "Siepi"
            let secondService = index.isMultiple(of: 3) ? "Diserbo" : "Concime"
            for month in 3...10 {
                for day in [1, 15] {
                    guard let date = Calendar.current.date(from: DateComponents(year: year, month: month, day: day)) else { continue }
                    let serviceName = day == 1 ? firstService : secondService
                    let duplicate = planItems.contains {
                        $0.client?.id == client.id
                            && Calendar.current.isDate($0.date, inSameDayAs: date)
                            && $0.displayServiceName.caseInsensitiveCompare(serviceName) == .orderedSame
                    }
                    guard !duplicate else { continue }
                    let priceMode: AnnualPlanPriceMode = day == 1 ? .perWork : .monthlyIncluded
                    let amount: Decimal = day == 1 ? Decimal(84 + index * 28) : 0
                    let item = AnnualMaintenancePlanItem(
                        plan: plan,
                        client: client,
                        date: date,
                        serviceNameSnapshot: serviceName,
                        serviceType: serviceObjects[serviceName],
                        itemDescription: serviceName,
                        colorTag: serviceName,
                        priceMode: priceMode,
                        amount: amount,
                        recurrenceNote: day == 1 ? "A volta" : "al mese"
                    )
                    modelContext.insert(item)
                    plan.items.append(item)
                    imported += 1
                }
            }

            let ruleExists = pricingRules.contains { $0.client?.id == client.id && $0.serviceName.caseInsensitiveCompare(firstService) == .orderedSame }
            if !ruleExists {
                modelContext.insert(ContractPricingRule(
                    client: client,
                    serviceName: firstService,
                    pricingType: .perWork,
                    amount: Decimal(84 + index * 28),
                    notes: "Esempio importato dalla tabella annuale"
                ))
            }
        }

        do {
            try modelContext.save()
            message = imported == 0 ? "Esempio già presente per l'anno selezionato." : "Creati \(imported) lavori programmati di esempio."
        } catch {
            message = error.localizedDescription
        }
    }

    static func monthName(_ month: Int) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        let symbols = formatter.monthSymbols ?? []
        return symbols[safe: month - 1]?.capitalized ?? "\(month)"
    }

    private static func matrixColumns(for year: Int) -> [Date] {
        (1...12).flatMap { month in
            [1, 15].compactMap { day in
                Calendar.current.date(from: DateComponents(year: year, month: month, day: day))
            }
        }
    }

    private static func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).locale(AppFormat.italianLocale))
    }

    static func color(for service: String) -> Color {
        let value = service.lowercased()
        if value.contains("taglio") { return .green }
        if value.contains("siepi") { return .mint }
        if value.contains("diserbo") { return .orange }
        if value.contains("tratt") { return .blue }
        if value.contains("concime") { return .brown }
        if value.contains("pota") || value.contains("potatura") { return .purple }
        if value.contains("vangatura") { return .teal }
        return .secondary
    }
}

private enum AnnualPlanViewMode: String, CaseIterable, Identifiable {
    case list, matrix

    var id: String { rawValue }
    var title: String {
        switch self {
        case .list: "Lista"
        case .matrix: "Matrice"
        }
    }
    var symbol: String {
        switch self {
        case .list: "list.bullet"
        case .matrix: "tablecells"
        }
    }
}

private struct AnnualPlanItemRow: View {
    let item: AnnualMaintenancePlanItem

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(AnnualPlansView.color(for: item.displayServiceName))
                .frame(width: 10, height: 10)
                .padding(.top, 6)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.displayServiceName)
                    .fontWeight(.medium)
                Text([
                    item.client?.name ?? "Cliente non disponibile",
                    AppFormat.date(item.date)
                ].joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(.secondary)
                if !item.itemDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(item.itemDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if item.isGeneratedJobMissing {
                    Label("Intervento eliminato: puoi generarlo di nuovo", systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 5) {
                StatusBadge(status: item.status, title: item.isGeneratedJobMissing ? "Eliminato" : nil)
                if item.amount > 0 {
                    Text(item.priceMode == .monthlyIncluded ? "Compreso" : AppFormat.currency(item.amount))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                } else {
                    Text(item.priceMode.title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

private struct AnnualPlanEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let clients: [Client]
    @State private var clientID: UUID?
    @State private var year: Int
    @State private var name = ""
    @State private var notes = ""
    @State private var validationMessage: String?

    init(clients: [Client], selectedYear: Int) {
        self.clients = clients
        _year = State(initialValue: selectedYear)
        _clientID = State(initialValue: clients.first?.id)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Piano") {
                    Picker("Cliente", selection: $clientID) {
                        ForEach(clients) { client in
                            Text(client.name).tag(Optional(client.id))
                        }
                    }
                    Stepper("Anno \(year)", value: $year, in: 2020...2100)
                    TextField("Nome piano", text: $name)
                    TextField("Note", text: $notes, axis: .vertical)
                }
                if let validationMessage {
                    ValidationMessage(validationMessage)
                }
            }
            .navigationTitle("Nuovo piano")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva", action: save)
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 480, minHeight: 360)
    }

    private func save() {
        guard let client = clientID.flatMap({ id in clients.first { $0.id == id } }) else {
            validationMessage = "Seleziona un cliente."
            return
        }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let planName = cleanName.isEmpty ? "Programma \(year) - \(client.name)" : cleanName
        modelContext.insert(AnnualMaintenancePlan(client: client, year: year, name: planName, notes: notes))
        try? modelContext.save()
        dismiss()
    }
}

private struct AnnualPlanItemEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let item: AnnualMaintenancePlanItem?
    let plans: [AnnualMaintenancePlan]
    let clients: [Client]
    let services: [ServiceType]
    let selectedYear: Int

    @State private var planID: UUID?
    @State private var clientID: UUID?
    @State private var date: Date
    @State private var serviceID: UUID?
    @State private var serviceName: String
    @State private var descriptionText: String
    @State private var status: AnnualPlanItemStatus
    @State private var priceMode: AnnualPlanPriceMode
    @State private var amountText: String
    @State private var recurrenceNote: String
    @State private var colorTag: String
    @State private var validationMessage: String?

    init(
        item: AnnualMaintenancePlanItem?,
        plans: [AnnualMaintenancePlan],
        clients: [Client],
        services: [ServiceType],
        defaultClient: Client?,
        defaultDate: Date,
        selectedYear: Int
    ) {
        self.item = item
        self.plans = plans
        self.clients = clients
        self.services = services
        self.selectedYear = selectedYear
        _planID = State(initialValue: item?.plan?.id)
        _clientID = State(initialValue: item?.client?.id ?? defaultClient?.id ?? clients.first?.id)
        _date = State(initialValue: item?.date ?? defaultDate)
        _serviceID = State(initialValue: item?.serviceType?.id)
        _serviceName = State(initialValue: item?.displayServiceName ?? services.first?.name ?? "")
        _descriptionText = State(initialValue: item?.itemDescription ?? "")
        _status = State(initialValue: item?.status ?? .planned)
        _priceMode = State(initialValue: item?.priceMode ?? .none)
        _amountText = State(initialValue: item.map { AppFormat.inputNumber($0.amount) } ?? "")
        _recurrenceNote = State(initialValue: item?.recurrenceNote ?? "")
        _colorTag = State(initialValue: item?.colorTag ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Lavoro programmato") {
                    Picker("Cliente", selection: $clientID) {
                        ForEach(clients) { client in
                            Text(client.name).tag(Optional(client.id))
                        }
                    }
                    Picker("Piano", selection: $planID) {
                        Text("Crea/usa piano automatico").tag(Optional<UUID>.none)
                        ForEach(availablePlans) { plan in
                            Text(plan.name).tag(Optional(plan.id))
                        }
                    }
                    DatePicker("Data", selection: $date, displayedComponents: .date)
                    Picker("Servizio catalogo", selection: $serviceID) {
                        Text("Nessun servizio").tag(Optional<UUID>.none)
                        ForEach(services) { service in
                            Text(service.name).tag(Optional(service.id))
                        }
                    }
                    .onChange(of: serviceID) {
                        if let service = serviceID.flatMap({ id in services.first { $0.id == id } }) {
                            serviceName = service.name
                            if descriptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                descriptionText = service.serviceDescription
                            }
                        }
                    }
                    TextField("Nome servizio / attività", text: $serviceName)
                    TextField("Descrizione", text: $descriptionText, axis: .vertical)
                    Picker("Stato", selection: $status) {
                        ForEach(AnnualPlanItemStatus.allCases) { status in
                            Text(status.title).tag(status)
                        }
                    }
                }

                Section("Prezzo e note") {
                    Picker("Prezzo", selection: $priceMode) {
                        ForEach(AnnualPlanPriceMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    TextField("Importo", text: $amountText)
                    TextField("Nota ricorrenza", text: $recurrenceNote)
                    TextField("Colore/etichetta", text: $colorTag)
                }

                if let validationMessage {
                    ValidationMessage(validationMessage)
                }
            }
            .navigationTitle(item == nil ? "Nuovo lavoro" : "Modifica lavoro")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva", action: save)
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 520, minHeight: 580)
    }

    private var availablePlans: [AnnualMaintenancePlan] {
        plans.filter { plan in
            plan.year == Calendar.current.component(.year, from: date)
                && (clientID == nil || plan.client?.id == clientID)
        }
    }

    private func save() {
        guard let client = clientID.flatMap({ id in clients.first { $0.id == id } }) else {
            validationMessage = "Seleziona un cliente."
            return
        }
        let cleanServiceName = serviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanServiceName.isEmpty else {
            validationMessage = "Inserisci servizio o attività."
            return
        }
        let amount = AppFormat.decimal(from: amountText) ?? 0
        guard amount >= 0 else {
            validationMessage = "L'importo deve essere maggiore o uguale a zero."
            return
        }

        let year = Calendar.current.component(.year, from: date)
        let plan: AnnualMaintenancePlan
        if let selectedPlan = planID.flatMap({ id in plans.first { $0.id == id } }) {
            plan = selectedPlan
        } else if let existingPlan = plans.first(where: { $0.year == year && $0.client?.id == client.id }) {
            plan = existingPlan
        } else {
            let newPlan = AnnualMaintenancePlan(client: client, year: year, name: "Programma \(year) - \(client.name)")
            plan = newPlan
            modelContext.insert(plan)
        }

        if let item {
            item.plan = plan
            item.client = client
            item.date = date
            item.serviceType = serviceID.flatMap { id in services.first { $0.id == id } }
            item.serviceNameSnapshot = cleanServiceName
            item.itemDescription = descriptionText
            item.status = status
            item.priceMode = priceMode
            item.amount = amount
            item.recurrenceNote = recurrenceNote
            item.colorTag = colorTag
            item.updatedAt = .now
        } else {
            let newItem = AnnualMaintenancePlanItem(
                plan: plan,
                client: client,
                date: date,
                serviceNameSnapshot: cleanServiceName,
                serviceType: serviceID.flatMap { id in services.first { $0.id == id } },
                itemDescription: descriptionText,
                status: status,
                colorTag: colorTag,
                priceMode: priceMode,
                amount: amount,
                recurrenceNote: recurrenceNote
            )
            modelContext.insert(newItem)
            plan.items.append(newItem)
        }
        plan.updatedAt = .now
        try? modelContext.save()
        dismiss()
    }
}

private struct ContractPricingRuleEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let clients: [Client]
    let services: [ServiceType]
    @State private var clientID: UUID?
    @State private var serviceName = ""
    @State private var pricingType: ContractPricingType = .perWork
    @State private var amountText = ""
    @State private var notes = ""
    @State private var validationMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Regola prezzo") {
                    Picker("Cliente", selection: $clientID) {
                        ForEach(clients) { client in
                            Text(client.name).tag(Optional(client.id))
                        }
                    }
                    Picker("Servizio", selection: $serviceName) {
                        Text("Scrivi manualmente").tag("")
                        ForEach(services) { service in
                            Text(service.name).tag(service.name)
                        }
                    }
                    TextField("Nome servizio", text: $serviceName)
                    Picker("Tipo prezzo", selection: $pricingType) {
                        ForEach(ContractPricingType.allCases) { type in
                            Text(type.title).tag(type)
                        }
                    }
                    TextField("Importo", text: $amountText)
                    TextField("Note", text: $notes, axis: .vertical)
                }
                if let validationMessage {
                    ValidationMessage(validationMessage)
                }
            }
            .navigationTitle("Nuova regola prezzo")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva", action: save)
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 480, minHeight: 420)
        .onAppear {
            clientID = clientID ?? clients.first?.id
        }
    }

    private func save() {
        guard let client = clientID.flatMap({ id in clients.first { $0.id == id } }) else {
            validationMessage = "Seleziona un cliente."
            return
        }
        let cleanServiceName = serviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanServiceName.isEmpty else {
            validationMessage = "Inserisci il servizio."
            return
        }
        let amount = AppFormat.decimal(from: amountText) ?? 0
        guard amount >= 0 else {
            validationMessage = "L'importo deve essere maggiore o uguale a zero."
            return
        }
        modelContext.insert(ContractPricingRule(
            client: client,
            serviceName: cleanServiceName,
            pricingType: pricingType,
            amount: amount,
            notes: notes
        ))
        try? modelContext.save()
        dismiss()
    }
}

private struct AnnualPlanImportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let selectedYear: Int
    let clients: [Client]
    let services: [ServiceType]
    let existingPlans: [AnnualMaintenancePlan]
    @State private var pastedRows = ""
    @State private var importMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Formato: cliente; data; servizio; note; priceMode; amount")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $pastedRows)
                        .frame(minHeight: 220)
                } header: {
                    Text("Importa programma da tabella")
                }
                if let importMessage {
                    Text(importMessage)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Importa programma")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Importa", action: importRows)
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 620, minHeight: 520)
    }

    private func importRows() {
        let lines = pastedRows
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else {
            importMessage = "Incolla almeno una riga."
            return
        }

        var clientMap = clients.reduce(into: [String: Client]()) { result, client in
            result[client.name.lowercased()] = result[client.name.lowercased()] ?? client
        }
        var serviceMap = services.reduce(into: [String: ServiceType]()) { result, service in
            result[service.name.lowercased()] = result[service.name.lowercased()] ?? service
        }
        var planMap = existingPlans.reduce(into: [String: AnnualMaintenancePlan]()) { result, plan in
            guard let clientID = plan.client?.id else { return }
            let key = "\(clientID.uuidString)-\(plan.year)"
            result[key] = result[key] ?? plan
        }
        var imported = 0
        var skipped = 0

        for line in lines {
            let parts = line.split(separator: ";", omittingEmptySubsequences: false)
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            guard parts.count >= 3, let date = Self.parseDate(parts[1], selectedYear: selectedYear) else {
                skipped += 1
                continue
            }

            let clientName = parts[0]
            let serviceName = parts[2]
            guard !clientName.isEmpty, !serviceName.isEmpty else {
                skipped += 1
                continue
            }

            let client = clientMap[clientName.lowercased()] ?? {
                let newClient = Client(name: clientName)
                modelContext.insert(newClient)
                clientMap[clientName.lowercased()] = newClient
                return newClient
            }()
            let service = serviceMap[serviceName.lowercased()] ?? {
                let newService = ServiceType(name: serviceName, category: "Programma annuale")
                modelContext.insert(newService)
                serviceMap[serviceName.lowercased()] = newService
                return newService
            }()
            let year = Calendar.current.component(.year, from: date)
            let planKey = "\(client.id.uuidString)-\(year)"
            let plan = planMap[planKey] ?? {
                let newPlan = AnnualMaintenancePlan(client: client, year: year, name: "Programma \(year) - \(client.name)")
                modelContext.insert(newPlan)
                planMap[planKey] = newPlan
                return newPlan
            }()
            let note = parts[safe: 3] ?? ""
            let priceMode = Self.parsePriceMode(parts[safe: 4] ?? "")
            let amount = AppFormat.decimal(from: parts[safe: 5] ?? "") ?? 0
            let item = AnnualMaintenancePlanItem(
                plan: plan,
                client: client,
                date: date,
                serviceNameSnapshot: serviceName,
                serviceType: service,
                itemDescription: note,
                colorTag: serviceName,
                priceMode: priceMode,
                amount: amount,
                recurrenceNote: parts[safe: 4] ?? ""
            )
            modelContext.insert(item)
            plan.items.append(item)
            imported += 1
        }

        do {
            try modelContext.save()
            importMessage = "Importate \(imported) righe. Saltate \(skipped)."
        } catch {
            importMessage = error.localizedDescription
        }
    }

    private static func parseDate(_ text: String, selectedYear: Int) -> Date? {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let iso = ISO8601DateFormatter()
        if let date = iso.date(from: clean) { return date }

        let formats = ["yyyy-MM-dd", "dd/MM/yyyy", "d/M/yyyy", "dd-MM-yyyy", "d-M-yyyy"]
        for format in formats {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "it_IT")
            formatter.dateFormat = format
            if let date = formatter.date(from: clean) { return date }
        }
        let shortFormats = ["dd/MM", "d/M", "dd-MM", "d-M"]
        for format in shortFormats {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "it_IT")
            formatter.dateFormat = format
            if let partial = formatter.date(from: clean) {
                let comps = Calendar.current.dateComponents([.day, .month], from: partial)
                return Calendar.current.date(from: DateComponents(year: selectedYear, month: comps.month, day: comps.day))
            }
        }
        return nil
    }

    private static func parsePriceMode(_ text: String) -> AnnualPlanPriceMode {
        let value = text.lowercased()
        if value.contains("mese") { return .monthlyIncluded }
        if value.contains("volta") { return .perWork }
        if value.contains("custom") || value.contains("personal") { return .custom }
        return .none
    }
}

private struct GeneratePlanJobsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let items: [AnnualMaintenancePlanItem]
    let clients: [Client]
    let selectedYear: Int
    @State private var scope: GenerateScope = .month
    @State private var month: Int
    @State private var clientID: UUID?
    @State private var resultMessage: String?

    init(items: [AnnualMaintenancePlanItem], clients: [Client], selectedYear: Int, selectedMonth: Int) {
        self.items = items
        self.clients = clients
        self.selectedYear = selectedYear
        _month = State(initialValue: selectedMonth)
        _clientID = State(initialValue: clients.first?.id)
    }

    private var candidates: [AnnualMaintenancePlanItem] {
        items
            .filter { item in
                Calendar.current.component(.year, from: item.date) == selectedYear
            }
            .filter { item in
                item.status == .planned || item.isGeneratedJobMissing
            }
            .filter { item in
                switch scope {
                case .month:
                    return Calendar.current.component(.month, from: item.date) == month
                case .client:
                    return item.client?.id == clientID
                case .allRemaining:
                    return true
                }
            }
            .sorted { $0.date < $1.date }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Cosa generare") {
                    Picker("Selezione", selection: $scope) {
                        ForEach(GenerateScope.allCases) { scope in
                            Text(scope.title).tag(scope)
                        }
                    }
                    Picker("Mese", selection: $month) {
                        ForEach(1...12, id: \.self) { month in
                            Text(AnnualPlansView.monthName(month)).tag(month)
                        }
                    }
                    .disabled(scope != .month)
                    Picker("Cliente", selection: $clientID) {
                        ForEach(clients) { client in
                            Text(client.name).tag(Optional(client.id))
                        }
                    }
                    .disabled(scope != .client)
                }

                Section("Anteprima") {
                    if candidates.isEmpty {
                        Text("Nessun lavoro da generare.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(candidates.prefix(20)) { item in
                            AnnualPlanItemRow(item: item)
                        }
                        if candidates.count > 20 {
                            Text("+\(candidates.count - 20) altri lavori")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if let resultMessage {
                    Text(resultMessage)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Genera interventi")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Genera", action: generate)
                        .disabled(candidates.isEmpty)
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 620, minHeight: 560)
    }

    private func generate() {
        var generated = 0
        var skipped = 0
        for item in candidates {
            if item.generatedJob != nil {
                skipped += 1
                continue
            }
            guard let client = item.client else {
                skipped += 1
                continue
            }

            let fixedPrice: Decimal
            let pricingMode: JobPricingMode
            if [.perWork, .custom].contains(item.priceMode), item.amount > 0 {
                fixedPrice = item.amount
                pricingMode = .fixed
            } else {
                fixedPrice = 0
                pricingMode = .calculated
            }

            let job = Job(
                client: client,
                date: item.date,
                title: item.displayServiceName,
                jobDescription: item.itemDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? item.displayServiceName
                    : item.itemDescription,
                serviceType: item.serviceType,
                status: .scheduled,
                notes: item.recurrenceNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "Generato dal piano annuale."
                    : "Generato dal piano annuale. \(item.recurrenceNote)",
                pricingMode: pricingMode,
                fixedPrice: fixedPrice,
                paymentStatus: .unpaid
            )
            modelContext.insert(job)
            item.generatedJob = job
            item.status = .generated
            item.updatedAt = .now
            generated += 1
        }

        do {
            try modelContext.save()
            resultMessage = "Creati \(generated) interventi. Saltati \(skipped) già collegati o incompleti."
        } catch {
            resultMessage = error.localizedDescription
        }
    }
}

private enum GenerateScope: String, CaseIterable, Identifiable {
    case month, client, allRemaining

    var id: String { rawValue }
    var title: String {
        switch self {
        case .month: "Mese selezionato"
        case .client: "Cliente selezionato"
        case .allRemaining: "Tutti i rimanenti"
        }
    }
}

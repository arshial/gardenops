import SwiftData
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#endif

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var storedSettings: [BusinessSettings]
    @Query(sort: \Worker.name) private var workers: [Worker]
    @Query(sort: \ServiceType.name) private var services: [ServiceType]
    @State private var showingNewService = false
    @State private var showingSettingsGuide = false

    var body: some View {
        Group {
            if let settings = storedSettings.first {
                SettingsForm(
                    settings: settings,
                    workers: workers,
                    services: services,
                    showingNewService: $showingNewService
                )
            } else {
                ProgressView()
                    .task {
                        modelContext.insert(BusinessSettings())
                        try? modelContext.save()
                    }
            }
        }
        .navigationTitle("Impostazioni")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingSettingsGuide = true
                } label: {
                    Label("Come funziona Impostazioni", systemImage: "info.circle")
                }
            }
        }
        .sheet(isPresented: $showingNewService) {
            NewServiceView()
        }
        .sheet(isPresented: $showingSettingsGuide) {
            SettingsGuideView()
        }
    }
}

private struct SettingsGuideView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Guida Impostazioni", systemImage: "gearshape")
                            .font(.headline)
                            .foregroundStyle(Color.accentColor)

                        Text("Da qui configuri i dati aziendali, le regole economiche, le notifiche, il catalogo servizi e la gestione dell'archivio. Le modifiche vengono usate nelle altre sezioni dell'app.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                SettingsGuideSection(title: "Informazioni aziendali", rows: [
                    SettingsGuideRow(
                        title: "Ragione sociale",
                        explanation: "Nome dell'attivita mostrato nei dati aziendali e usato come riferimento nei documenti."
                    ),
                    SettingsGuideRow(
                        title: "Email, telefono e indirizzo",
                        explanation: "Contatti dell'azienda. Servono per tenere coerenti anagrafica e documenti generati."
                    ),
                    SettingsGuideRow(
                        title: "Codice valuta",
                        explanation: "Codice a tre lettere, per esempio EUR. Quando lo cambi, l'app aggiorna il formato valuta usato nelle schermate."
                    )
                ])

                SettingsGuideSection(title: "Ricarichi di riferimento", rows: [
                    SettingsGuideRow(
                        title: "Materiali %",
                        explanation: "Ricarico di riferimento per materiali. Nelle spese e nei materiali il campo resta vuoto e va compilato a mano."
                    ),
                    SettingsGuideRow(
                        title: "Vivaio %",
                        explanation: "Ricarico di riferimento per vivaio, piante e forniture simili."
                    ),
                    SettingsGuideRow(
                        title: "Servizi esterni %",
                        explanation: "Ricarico di riferimento per servizi di terzi, subappalti o lavorazioni esterne."
                    ),
                    SettingsGuideRow(
                        title: "Manodopera %",
                        explanation: "Campo facoltativo per impostare un ricarico di riferimento sulla manodopera."
                    )
                ])

                SettingsGuideSection(title: "Regole fatture", rows: [
                    SettingsGuideRow(
                        title: "Scadenza predefinita",
                        explanation: "Numero di giorni aggiunti alla data di emissione per calcolare la scadenza delle nuove fatture."
                    ),
                    SettingsGuideRow(
                        title: "Aliquota fiscale %",
                        explanation: "Percentuale fiscale usata come aliquota predefinita nelle fatture. Le ricevute occasionali non applicano IVA."
                    ),
                    SettingsGuideRow(
                        title: "Numerazione",
                        explanation: "I numeri documento vengono generati in sequenza e ripartono ogni anno solare."
                    )
                ])

                SettingsGuideSection(title: "Barra di navigazione", rows: [
                    SettingsGuideRow(
                        title: "Sezioni visibili",
                        explanation: "Scegli quali aree mostrare nel menu principale dell'app."
                    ),
                    SettingsGuideRow(
                        title: "iPhone",
                        explanation: "Le prime cinque sezioni attive compaiono nella barra in basso; le altre restano nel menu Sezioni in alto."
                    ),
                    SettingsGuideRow(
                        title: "Impostazioni",
                        explanation: "Impostazioni non occupa spazio nella navigazione: resta sempre disponibile dal bottone con ingranaggio in alto."
                    )
                ])

                SettingsGuideSection(title: "Notifiche", rows: [
                    SettingsGuideRow(
                        title: "Promemoria fatture",
                        explanation: "Attiva notifiche per fatture in scadenza e fatture scadute con importo ancora da riscuotere."
                    ),
                    SettingsGuideRow(
                        title: "Avvisa prima",
                        explanation: "Quando i promemoria sono attivi, scegli quanti giorni prima della scadenza ricevere l'avviso."
                    ),
                    SettingsGuideRow(
                        title: "Permesso notifiche",
                        explanation: "Mostra se il sistema ha concesso a GardenOps il permesso di inviare notifiche."
                    ),
                    SettingsGuideRow(
                        title: "Orario",
                        explanation: "I promemoria vengono programmati alle 09:00 e continuano per le fatture scadute finche resta un residuo."
                    )
                ])

                SettingsGuideSection(title: "Collaboratori", rows: [
                    SettingsGuideRow(
                        title: "Tariffe collaboratori",
                        explanation: "Apre la scheda tariffa di ogni collaboratore."
                    ),
                    SettingsGuideRow(
                        title: "Tipo pagamento",
                        explanation: "Scegli se il debito verso il collaboratore matura a ore o a giornata."
                    ),
                    SettingsGuideRow(
                        title: "Costo orario interno",
                        explanation: "Costo di fallback usato quando il collaboratore non ha un compenso giornaliero impostato."
                    ),
                    SettingsGuideRow(
                        title: "Compenso giornaliero",
                        explanation: "Importo maturato per ogni giornata lavorata dal collaboratore, conteggiata una sola volta anche su piu interventi."
                    ),
                    SettingsGuideRow(
                        title: "Tariffa oraria di vendita",
                        explanation: "Quanto viene addebitato al cliente per un'ora del collaboratore."
                    ),
                    SettingsGuideRow(
                        title: "Tariffe storiche",
                        explanation: "Le ore gia registrate mantengono le tariffe salvate sull'intervento. Gli archivi vecchi senza snapshot giornaliero usano il compenso attuale come fallback."
                    )
                ])

                SettingsGuideSection(title: "Servizi e tariffe", rows: [
                    SettingsGuideRow(
                        title: "Tipi di servizio",
                        explanation: "Mantengono coerenti nomi, categorie e prezzi predefiniti degli interventi."
                    ),
                    SettingsGuideRow(
                        title: "Addebito suggerito",
                        explanation: "Indica se la tariffa del servizio e pensata a ore o a giornata."
                    ),
                    SettingsGuideRow(
                        title: "Ricarico predefinito %",
                        explanation: "Percentuale di riferimento associata al servizio."
                    ),
                    SettingsGuideRow(
                        title: "Attivo",
                        explanation: "Un servizio inattivo resta nello storico, ma viene segnalato come non piu disponibile."
                    ),
                    SettingsGuideRow(
                        title: "Nuovo tipo di servizio",
                        explanation: "Crea una nuova voce del catalogo con nome, categoria, tariffa e ricarico."
                    )
                ])

                SettingsGuideSection(title: "Categorie di spesa", rows: [
                    SettingsGuideRow(
                        title: "Elenco categorie",
                        explanation: "Mostra le categorie usate nelle spese: Vivaio, Materiali, Servizi esterni, Attrezzi, Trasporto, Spese generali e Altro."
                    ),
                    SettingsGuideRow(
                        title: "Uso nei report",
                        explanation: "Le categorie alimentano la struttura dei costi nel Report e aiutano a leggere dove vengono impiegate risorse."
                    )
                ])

                SettingsGuideSection(title: "Trasferimento iPhone e iPad", rows: [
                    SettingsGuideRow(
                        title: "Sincronizzazione automatica Wi-Fi",
                        explanation: "Quando e attiva, GardenOps prova a sincronizzare dispositivi aperti sulla stessa rete Wi-Fi."
                    ),
                    SettingsGuideRow(
                        title: "Stato",
                        explanation: "Mostra se la sincronizzazione e attiva, disattivata o l'ultimo stato comunicato dal servizio locale."
                    ),
                    SettingsGuideRow(
                        title: "Ultima sincronizzazione",
                        explanation: "Data dell'ultimo archivio applicato da un altro dispositivo."
                    ),
                    SettingsGuideRow(
                        title: "Invia dati ora",
                        explanation: "Invia subito e senza domande le modifiche ai dispositivi GardenOps collegati sulla stessa rete Wi-Fi."
                    ),
                    SettingsGuideRow(
                        title: "Ricevi dati su questo dispositivo",
                        explanation: "Sostituisce l'archivio locale con un archivio ricevuto. Prima dell'applicazione viene creato un backup di sicurezza."
                    )
                ])

                SettingsGuideSection(title: "Dati", rows: [
                    SettingsGuideRow(
                        title: "Sincronizzazione CloudKit",
                        explanation: "Indica che CloudKit e disattivato finche l'archivio SwiftData non viene reso compatibile."
                    ),
                    SettingsGuideRow(
                        title: "Archivio SwiftData",
                        explanation: "Mostra che i dati locali dell'app sono salvati con SwiftData."
                    ),
                    SettingsGuideRow(
                        title: "Crea backup completo",
                        explanation: "Esporta un backup JSON completo con clienti, collaboratori, servizi, interventi, spese, documenti, ricorrenze, progetti, fornitori, mezzi, pagamenti e impostazioni."
                    ),
                    SettingsGuideRow(
                        title: "Importa archivio CSV",
                        explanation: "Importa fogli esportati da Numbers in CSV. Puoi selezionare piu file CSV, per esempio Clienti, Lavori e Fatture."
                    ),
                    SettingsGuideRow(
                        title: "Ripristino o import additivo",
                        explanation: "Scegli se sostituire tutto l'archivio con il backup oppure aggiungere al database esistente solo i record mancanti."
                    ),
                    SettingsGuideRow(
                        title: "Importazione in corso",
                        explanation: "Quando compare, l'app sta leggendo e applicando i dati scelti."
                    )
                ])
            }
            .navigationTitle("Guida Impostazioni")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fine") { dismiss() }
                }
            }
        }
    }
}

private struct SettingsGuideSection: View {
    let title: String
    let rows: [SettingsGuideRow]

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

private struct SettingsGuideRow: Identifiable {
    let id = UUID()
    let title: String
    let explanation: String
}

private struct SettingsForm: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.resetModelBoundViews) private var resetModelBoundViews
    @Query private var invoices: [Invoice]
    @Query private var clients: [Client]
    @Query private var jobs: [Job]
    @Query private var clientIncassi: [ClientIncasso]
    @Query private var expenses: [Expense]
    @Query private var recurringJobs: [RecurringJob]
    @Query private var projects: [Project]
    @Query private var supplierBills: [SupplierBill]
    @Query private var equipment: [Equipment]
    @Query private var workerPayments: [WorkerPayment]
    @Query private var workDays: [CollaboratorWorkDay]
    @Query private var annualPlans: [AnnualMaintenancePlan]
    @Query private var annualPlanItems: [AnnualMaintenancePlanItem]
    @Query private var contractPricingRules: [ContractPricingRule]
    @AppStorage(InvoiceReminderPreferences.enabledKey) private var invoiceRemindersEnabled = false
    @AppStorage(InvoiceReminderPreferences.daysBeforeKey) private var invoiceReminderDays = 3
    @AppStorage("gardenops.wifiSync.enabled") private var wifiSyncEnabled = false
    @AppStorage("gardenops.sync.status") private var wifiSyncStatus = "Non connesso"
    @AppStorage("gardenops.sync.lastDate") private var lastSyncDate: Double = 0
    @AppStorage("gardenops.sync.manualRequest") private var manualSyncRequest: Double = 0
    @AppStorage("gardenops.sync.remoteDeviceStatus") private var remoteDeviceStatusData = ""
    @AppStorage(AppRoute.navigationStorageKey) private var visibleRouteStorage = ""
    @Bindable var settings: BusinessSettings
    let workers: [Worker]
    let services: [ServiceType]
    @Binding var showingNewService: Bool
    @StateObject private var archiveOperations = ArchiveOperationCoordinator.shared
    @State private var notificationPermission = InvoiceNotificationPermission.unknown
    @State private var notificationMessage: String?
    @State private var sharingURL: URL?
    @State private var showingShareSheet = false
    @State private var isPreparingArchive = false
    @State private var importKind = DataImportKind.legacyCSV
    @State private var showingDataImporter = false
    @State private var isImportingData = false
    @State private var showingDeviceTransferReplaceWarning = false
    @State private var showingBackupReplaceWarning = false
    @State private var showingNewEquipment = false
    @State private var pendingReplacementBackupURL: URL?
    @State private var pendingAdvancedSyncAction: AdvancedSyncAction?
    @State private var dataMessage: String?
    #if os(iOS)
    @State private var navigationEditMode: EditMode = .active
    #endif

    var body: some View {
        Form {
            Section("Informazioni aziendali") {
                TextField("Ragione sociale", text: $settings.businessName)
                TextField("Email", text: $settings.businessEmail)
                    .emailInputStyle()
                TextField("Telefono", text: $settings.businessPhone)
                    .phoneInputStyle()
                TextField("Indirizzo", text: $settings.businessAddress, axis: .vertical)
                TextField("Codice valuta", text: $settings.currencyCode)
                    .currencyCodeInputStyle()
                    .onChange(of: settings.currencyCode) {
                        AppFormat.currencyCode = settings.currencyCode.uppercased()
                    }
            }

            Section("Ricarichi di riferimento") {
                TextField("Materiali %", value: $settings.defaultMaterialMarkup, format: .number)
                    .decimalInputStyle()
                TextField("Vivaio %", value: $settings.defaultNurseryMarkup, format: .number)
                    .decimalInputStyle()
                TextField("Servizi esterni %", value: $settings.defaultExternalServiceMarkup, format: .number)
                    .decimalInputStyle()
                TextField("Manodopera % (facoltativo)", value: $settings.defaultLaborMarkup, format: .number)
                    .decimalInputStyle()
            }

            Section("Regole fatture") {
                Stepper("Scadenza predefinita: \(settings.invoiceDueDays) giorni", value: $settings.invoiceDueDays, in: 0...120)
                TextField("Aliquota fiscale %", value: $settings.taxRate, format: .number)
                    .decimalInputStyle()
                Text("I numeri di fattura vengono generati in sequenza e ripartono ogni anno solare.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                ForEach(navigationActiveRoutes) { route in
                    HStack(spacing: 10) {
                        Image(systemName: "line.3.horizontal")
                            .foregroundStyle(.secondary)
                            .frame(width: 22)
                            .accessibilityLabel("Trascina per spostare")
                        Label(route.title, systemImage: route.symbol)
                        Spacer(minLength: 0)
                        Toggle("Mostra \(route.title)", isOn: navigationRouteBinding(for: route))
                            .labelsHidden()
                            .disabled(!canHideNavigationRoute(route))
                    }
                }
                .onMove(perform: moveNavigationRoutes)
                #if os(iOS)
                .environment(\.editMode, $navigationEditMode)
                #endif

                if !navigationInactiveRoutes.isEmpty {
                    Text("Sezioni nascoste")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    ForEach(navigationInactiveRoutes) { route in
                        Toggle(isOn: navigationRouteBinding(for: route)) {
                            Label(route.title, systemImage: route.symbol)
                        }
                    }
                }

                Button {
                    visibleRouteStorage = AppRoute.storageValue(for: AppRoute.defaultVisibleRoutes)
                } label: {
                    Label("Ripristina ordine e sezioni", systemImage: "arrow.counterclockwise")
                }
                .disabled(navigationRoutes == AppRoute.defaultVisibleRoutes)
            } header: {
                Text("Barra di navigazione")
            } footer: {
                Text("Il simbolo con tre linee indica le sezioni trascinabili: spostale sopra o sotto per cambiare ordine. Impostazioni resta nel bottone in alto a sinistra; su iPhone le prime cinque sezioni attive finiscono nella barra in basso, le altre nel menu Sezioni in alto.")
            }

            Section {
                Toggle("Promemoria fatture", isOn: Binding(
                    get: { invoiceRemindersEnabled },
                    set: { isEnabled in
                        if isEnabled {
                            enableInvoiceReminders()
                        } else {
                            invoiceRemindersEnabled = false
                            Task {
                                await InvoiceNotificationService.cancelAllInvoiceReminders()
                            }
                        }
                    }
                ))

                if invoiceRemindersEnabled {
                    Stepper(
                        "Avvisa \(invoiceReminderDays) \(invoiceReminderDays == 1 ? "giorno" : "giorni") prima",
                        value: $invoiceReminderDays,
                        in: 1...14
                    )
                    .onChange(of: invoiceReminderDays) {
                        Task {
                            await InvoiceNotificationService.synchronize(invoices: invoices)
                        }
                    }
                }

                LabeledContent("Permesso notifiche", value: notificationPermissionTitle)
            } header: {
                Text("Notifiche")
            } footer: {
                Text("GardenOps ricorda le fatture in scadenza alle 09:00 e continua a segnalare quelle scadute finché resta un importo da riscuotere.")
            }

            Section("Tariffe collaboratori") {
                ForEach(workers) { worker in
                    NavigationLink {
                        WorkerRateSettingsView(worker: worker)
                    } label: {
                        HStack {
                            Text(worker.name)
                            Spacer()
                            Text(workerRateSummary(worker))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section {
                ForEach(services) { service in
                    NavigationLink {
                        ServiceSettingsView(service: service)
                    } label: {
                        HStack {
                            Label(service.name, systemImage: "leaf")
                            Spacer()
                            if service.defaultRate > 0 {
                                Text("\(AppFormat.currency(service.defaultRate))\(service.billingUnit.shortSuffix)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            if !service.isActive {
                                Text("Inattivo")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Button {
                    showingNewService = true
                } label: {
                    Label("Nuovo tipo di servizio", systemImage: "plus")
                }
            } header: {
                Text("Servizi e tariffe")
            } footer: {
                Text("I servizi mantengono coerenti nomi e tariffe suggerite.")
            }

            Section {
                if equipment.isEmpty {
                    Text("Nessuna attrezzatura configurata.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(equipment) { item in
                        NavigationLink {
                            EquipmentSettingsDestination(equipmentID: item.id)
                        } label: {
                            HStack {
                                Label(item.name, systemImage: "wrench.and.screwdriver")
                                Spacer()
                                Text("\(AppFormat.currency(item.hourlyCharge))\(item.billingUnit.shortSuffix)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if !item.isActive {
                                    Text("Inattiva")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .onDelete { offsets in
                        deleteEquipment(offsets.compactMap { equipment[safe: $0]?.id })
                    }
                }
                Button {
                    showingNewEquipment = true
                } label: {
                    Label("Nuova attrezzatura", systemImage: "plus")
                }
            } header: {
                Text("Attrezzature")
            } footer: {
                Text("Queste attrezzature sono disponibili negli interventi con addebito a ore o a giornata.")
            }

            Section("Categorie di spesa") {
                ForEach(ExpenseCategory.allCases) { category in
                    Label(category.title, systemImage: category.symbol)
                }
            }

            Section {
                Label("Unisci dati — consigliato", systemImage: "arrow.triangle.2.circlepath")
                    .font(.headline)
                Toggle("Sincronizzazione automatica Wi‑Fi", isOn: $wifiSyncEnabled)
                LabeledContent("Stato", value: wifiSyncEnabled ? wifiSyncStatus : "Disattivata")
                if lastSyncDate > 0 {
                    LabeledContent("Ultima sincronizzazione", value: AppFormat.date(Date(timeIntervalSince1970: lastSyncDate)))
                }
                Text("La sincronizzazione unisce i dati dei due dispositivi. Se una fattura esiste solo su iPad, viene copiata su iPhone. Se una fattura esiste solo su iPhone, viene copiata su iPad. I dati non vengono cancellati solo perché mancano su un dispositivo.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button {
                    wifiSyncEnabled = true
                    wifiSyncStatus = "Invio dati in corso…"
                    manualSyncRequest = Date.now.timeIntervalSince1970
                } label: {
                    Label("Invia dati ora", systemImage: "arrow.up.arrow.down.circle")
                }
                .disabled(archiveOperations.isBusy || isImportingData || isPreparingArchive)
            } header: {
                Text("Trasferimento iPhone ↔ iPad")
            } footer: {
                Text("GardenOps confronta e unisce automaticamente ogni record senza chiedere conferme. In caso di modifica simultanea usa la versione più recente e crea sempre un backup locale prima di applicarla.")
            }

            Section("Stato dispositivi") {
                syncDeviceStatusCard(
                    name: SyncDeviceIdentity.name,
                    lastChange: RecordSyncService.lastLocalChangeAt,
                    lastSync: lastSyncDate > 0 ? Date(timeIntervalSince1970: lastSyncDate) : nil,
                    clients: clients.count,
                    invoices: invoices.count,
                    payments: clientIncassi.count + invoices.reduce(0) { $0 + $1.payments.count },
                    jobs: jobs.count
                )
                if let remote = remoteDeviceStatus {
                    syncDeviceStatusCard(
                        name: remote.deviceName,
                        lastChange: remote.lastLocalChangeAt,
                        lastSync: remote.lastSyncAt,
                        clients: remote.clientCount,
                        invoices: remote.invoiceCount,
                        payments: remote.paymentCount,
                        jobs: remote.jobCount
                    )
                }
            }

            Section {
                Button(role: .destructive) {
                    pendingAdvancedSyncAction = .ipadToIphone
                } label: {
                    Label("Copia archivio completo da iPad a iPhone", systemImage: "ipad.and.iphone")
                }
                Button(role: .destructive) {
                    pendingAdvancedSyncAction = .iphoneToIpad
                } label: {
                    Label("Copia archivio completo da iPhone a iPad", systemImage: "iphone.and.arrow.forward")
                }
                Button(role: .destructive) {
                    pendingAdvancedSyncAction = .replaceArchive
                } label: {
                    Label("Sostituisci i dati di questo dispositivo", systemImage: "externaldrive.badge.xmark")
                }
            } header: {
                Text("Azioni avanzate")
            } footer: {
                Text("Attenzione: queste operazioni possono sovrascrivere dati. GardenOps crea un backup automatico, mostra un avviso e richiede conferma esplicita.")
                    .foregroundStyle(.red)
            }

            Section("Dati") {
                LabeledContent(
                    "Sincronizzazione CloudKit",
                    value: "Disattivata"
                )
                LabeledContent("Archivio", value: "SwiftData")
                Button {
                    Task {
                        await shareBackup()
                    }
                } label: {
                    if isPreparingArchive {
                        Label("Creazione backup…", systemImage: "hourglass")
                    } else {
                        Label("Crea backup completo", systemImage: "externaldrive.badge.plus")
                    }
                }
                .disabled(isPreparingArchive || archiveOperations.isBusy)
                Button {
                    presentImporter(.legacyCSV)
                } label: {
                    Label("Importa archivio CSV", systemImage: "square.and.arrow.down")
                }
                Text("Puoi esportare da Numbers i fogli Clienti, Lavori o Fatture in formato CSV e importarli qui.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                #if os(macOS)
                Button {
                    presentImporter(.numbers)
                } label: {
                    Label("Importa direttamente .numbers", systemImage: "tablecells")
                }
                #endif
                Button(role: .destructive) {
                    presentImporter(.backupReplaceAll)
                } label: {
                    Label("Ripristina sostituendo tutto", systemImage: "arrow.counterclockwise")
                }
                Button {
                    presentImporter(.backupAdditive)
                } label: {
                    Label("Importa aggiungendo ai dati esistenti", systemImage: "square.and.arrow.down.on.square")
                }
                if isImportingData {
                    ProgressView("Importazione in corso…")
                }
            }
        }
        .task {
            notificationPermission = await InvoiceNotificationService.permissionStatus()
        }
        .alert("Promemoria fatture", isPresented: Binding(
            get: { notificationMessage != nil },
            set: { if !$0 { notificationMessage = nil } }
        )) {
            Button("OK") { notificationMessage = nil }
        } message: {
            Text(notificationMessage ?? "")
        }
        .alert("Sostituire tutti i dati?", isPresented: $showingDeviceTransferReplaceWarning) {
            Button("Annulla", role: .cancel) {}
            Button("Scegli archivio e sostituisci", role: .destructive) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    presentImporter(.deviceTransfer)
                }
            }
        } message: {
            Text("Clienti, lavori, fatture e impostazioni presenti su questo dispositivo saranno sostituiti dai dati ricevuti.")
        }
        .sheet(item: $pendingAdvancedSyncAction) { action in
            AdvancedSyncWarningSheet(action: action) {
                confirmAdvancedSyncAction(action)
            } cancel: {
                pendingAdvancedSyncAction = nil
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .fileImporter(
            isPresented: $showingDataImporter,
            allowedContentTypes: importKind.allowedContentTypes,
            allowsMultipleSelection: importKind.allowsMultipleSelection
        ) { result in
            Task {
                await handleImport(result, kind: importKind)
            }
        }
        .sheet(isPresented: $showingShareSheet, onDismiss: {
            sharingURL = nil
        }) {
            if let sharingURL {
                SystemShareSheet(items: [sharingURL])
            }
        }
        .sheet(isPresented: $showingNewEquipment) {
            SettingsNewEquipmentView()
        }
        .alert("Importazione dati", isPresented: Binding(
            get: { dataMessage != nil },
            set: { if !$0 { dataMessage = nil } }
        )) {
            Button("OK") { dataMessage = nil }
        } message: {
            Text(dataMessage ?? "")
        }
        .alert("Ripristina sostituendo tutto", isPresented: $showingBackupReplaceWarning) {
            Button("Annulla", role: .cancel) {
                pendingReplacementBackupURL = nil
            }
            Button("Ripristina sostituendo tutto", role: .destructive) {
                Task {
                    await replaceWithPendingBackup()
                }
            }
        } message: {
            Text("Questo sostituirà tutti i dati attuali con quelli del backup.")
        }
    }

    private func presentImporter(_ kind: DataImportKind) {
        guard !isImportingData else { return }
        importKind = kind
        showingDataImporter = true
    }

    private func confirmAdvancedSyncAction(_ action: AdvancedSyncAction) {
        pendingAdvancedSyncAction = nil

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            switch action {
            case .ipadToIphone, .iphoneToIpad:
                if action.exportsFromCurrentDevice {
                    Task {
                        await shareBackup(createSafetyBackup: true)
                    }
                } else {
                    presentImporter(.deviceTransfer)
                }
            case .replaceArchive:
                presentImporter(.backupReplaceAll)
            }
        }
    }

    private var navigationRoutes: [AppRoute] {
        AppRoute.visibleRoutes(from: visibleRouteStorage)
    }

    private var navigationActiveRoutes: [AppRoute] {
        navigationRoutes.filter { $0 != .settings }
    }

    private var navigationInactiveRoutes: [AppRoute] {
        AppRoute.configurableRoutes.filter { !navigationActiveRoutes.contains($0) }
    }

    private func navigationRouteBinding(for route: AppRoute) -> Binding<Bool> {
        Binding(
            get: { navigationRoutes.contains(route) },
            set: { setNavigationRoute(route, isVisible: $0) }
        )
    }

    private func setNavigationRoute(_ route: AppRoute, isVisible: Bool) {
        var routes = navigationRoutes.filter { $0 != .settings }

        if isVisible {
            if !routes.contains(route) {
                routes.append(route)
            }
        } else if canHideNavigationRoute(route) {
            routes.removeAll { $0 == route }
        }

        visibleRouteStorage = AppRoute.storageValue(for: routes)
    }

    private func moveNavigationRoutes(from source: IndexSet, to destination: Int) {
        var routes = navigationActiveRoutes
        routes.move(fromOffsets: source, toOffset: destination)
        visibleRouteStorage = AppRoute.storageValue(for: routes)
    }

    private func deleteEquipment(_ ids: [UUID]) {
        guard !ids.isEmpty else { return }
        do {
            try modelContext.save()
        } catch {
            dataMessage = "Impossibile preparare l’eliminazione: \(error.localizedDescription)"
            return
        }
        let deletionActor = RecordDeletionActor(modelContainer: modelContext.container)
        Task {
            do {
                for id in ids {
                    _ = try await deletionActor.deleteEquipment(id: id)
                }
                modelContext.processPendingChanges()
            } catch {
                dataMessage = "Le attrezzature non sono state eliminate: \(error.localizedDescription)"
            }
        }
    }

    private func canHideNavigationRoute(_ route: AppRoute) -> Bool {
        guard route != .settings, navigationRoutes.contains(route) else {
            return true
        }

        return navigationRoutes.filter { $0 != .settings }.count > 1
    }

    private func handleImport(_ result: Result<[URL], Error>, kind: DataImportKind) async {
        guard let operationID = archiveOperations.begin(.importData) else {
            dataMessage = "Attendi il completamento dell’operazione archivio in corso."
            return
        }
        isImportingData = true
        defer {
            isImportingData = false
            archiveOperations.finish(operationID)
        }

        do {
            let urls = try result.get()
            guard !urls.isEmpty else { return }
            try modelContext.save()
            let importContext = ModelContext(modelContext.container)
            GardenOpsLog.importData.info("Manual import start operation=\(operationID.uuidString, privacy: .public) kind=\(String(describing: kind), privacy: .public)")

            switch kind {
            case .legacyCSV:
                var totals = LegacyImportResult()
                for url in urls {
                    let imported = try LegacyCSVImportService.importFile(at: url, context: importContext)
                    totals.clients += imported.clients
                    totals.jobs += imported.jobs
                    totals.invoices += imported.invoices
                }
                dataMessage = totals.message
            case .backupAdditive:
                dataMessage = try DataRestoreService.restore(from: urls[0], context: importContext)
            case .backupReplaceAll:
                pendingReplacementBackupURL = urls[0]
                showingBackupReplaceWarning = true
            case .deviceTransfer:
                try await createPreReplacementBackup(
                    reason: "Backup prima della copia direzionale",
                    operationID: operationID
                )
                resetModelBoundViews()
                try? await Task.sleep(for: .milliseconds(150))
                dataMessage = try DataRestoreService.replaceAll(from: urls[0], context: importContext)
                sharingURL = nil
            case .numbers:
                dataMessage = try await NumbersImportService.importDocument(at: urls[0], context: importContext).message
            }
            modelContext.processPendingChanges()
            if kind == .deviceTransfer {
                resetModelBoundViews()
            }
            GardenOpsLog.importData.info("Manual import complete operation=\(operationID.uuidString, privacy: .public)")
        } catch {
            dataMessage = error.localizedDescription
            GardenOpsLog.importData.error("Manual import failed operation=\(operationID.uuidString, privacy: .public) error=\(error.localizedDescription, privacy: .public)")
        }
    }

    private func replaceWithPendingBackup() async {
        guard let url = pendingReplacementBackupURL else { return }
        pendingReplacementBackupURL = nil
        guard let operationID = archiveOperations.begin(.destructiveRestore) else {
            dataMessage = "Attendi il completamento dell’operazione archivio in corso."
            return
        }
        isImportingData = true
        defer {
            isImportingData = false
            archiveOperations.finish(operationID)
        }

        do {
            try modelContext.save()
            try await createPreReplacementBackup(
                reason: "Backup prima della sostituzione archivio",
                operationID: operationID
            )
            resetModelBoundViews()
            try? await Task.sleep(for: .milliseconds(150))
            let importContext = ModelContext(modelContext.container)
            GardenOpsLog.importData.info("Destructive restore start operation=\(operationID.uuidString, privacy: .public)")
            dataMessage = try DataRestoreService.replaceAll(
                from: url,
                context: importContext,
                completionMessage: "Ripristino completato. I dati attuali sono stati sostituiti con quelli del backup."
            )
            sharingURL = nil
            modelContext.processPendingChanges()
            resetModelBoundViews()
            GardenOpsLog.importData.info("Destructive restore complete operation=\(operationID.uuidString, privacy: .public)")
        } catch {
            dataMessage = error.localizedDescription
            GardenOpsLog.importData.error("Destructive restore failed operation=\(operationID.uuidString, privacy: .public) error=\(error.localizedDescription, privacy: .public)")
        }
    }

    private var notificationPermissionTitle: String {
        switch notificationPermission {
        case .allowed: "Consentito"
        case .denied: "Non consentito"
        case .unknown: "Non richiesto"
        }
    }

    private func shareBackup(createSafetyBackup: Bool = false) async {
        guard !isPreparingArchive else { return }
        guard let operationID = archiveOperations.begin(.export) else {
            dataMessage = "Attendi il completamento dell’operazione archivio in corso."
            return
        }
        isPreparingArchive = true
        defer {
            isPreparingArchive = false
            archiveOperations.finish(operationID)
        }
        do {
            try modelContext.save()
            let snapshotActor = BackupSnapshotActor(modelContainer: modelContext.container)
            let snapshot = try await snapshotActor.makeSnapshot(operationID: operationID)
            sharingURL = try DataExportService.makeBackup(from: snapshot)
            if createSafetyBackup, let sharingURL {
                try DataExportService.saveAutomaticSafetyBackup(
                    Data(contentsOf: sharingURL),
                    reason: "Backup prima della copia direzionale"
                )
            }
            showingShareSheet = true
        } catch {
            dataMessage = error.localizedDescription
        }
    }

    private func createPreReplacementBackup(reason: String, operationID: UUID) async throws {
        try modelContext.save()
        let snapshotActor = BackupSnapshotActor(modelContainer: modelContext.container)
        let snapshot = try await snapshotActor.makeSnapshot(operationID: operationID)
        let data = try DataExportService.makeBackupData(from: snapshot)
        try DataExportService.saveAutomaticSafetyBackup(data, reason: reason)
    }

    private func workerRateSummary(_ worker: Worker) -> String {
        if !worker.isOwner, worker.paymentType == .daily {
            return "\(AppFormat.currency(worker.dailyRate))/giorno"
        }
        return "\(AppFormat.currency(worker.sellingHourlyRate))/h"
    }

    private func enableInvoiceReminders() {
        Task {
            let allowed = await InvoiceNotificationService.requestPermission()
            notificationPermission = await InvoiceNotificationService.permissionStatus()

            guard allowed else {
                invoiceRemindersEnabled = false
                notificationMessage = "Le notifiche non sono consentite. Puoi abilitarle nelle impostazioni di sistema di GardenOps."
                return
            }

            invoiceRemindersEnabled = true
            if invoiceReminderDays == 0 {
                invoiceReminderDays = 3
            }
            await InvoiceNotificationService.synchronize(invoices: invoices)
        }
    }

    private var remoteDeviceStatus: SyncDeviceStatus? {
        guard let data = Data(base64Encoded: remoteDeviceStatusData) else { return nil }
        return try? JSONDecoder().decode(SyncDeviceStatus.self, from: data)
    }

    @ViewBuilder
    private func syncDeviceStatusCard(
        name: String,
        lastChange: Date?,
        lastSync: Date?,
        clients: Int,
        invoices: Int,
        payments: Int,
        jobs: Int
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(name, systemImage: "iphone.gen3")
                .font(.headline)
            LabeledContent(
                "Ultima modifica locale",
                value: lastChange.map(AppFormat.date) ?? "Non disponibile"
            )
            LabeledContent(
                "Ultima sincronizzazione",
                value: lastSync.map(AppFormat.date) ?? "Mai"
            )
            Text("\(clients) clienti · \(invoices) documenti · \(payments) incassi · \(jobs) interventi")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private enum AdvancedSyncAction: Identifiable {
    case ipadToIphone
    case iphoneToIpad
    case replaceArchive

    var id: Self { self }

    var title: String {
        switch self {
        case .ipadToIphone: "Copia archivio completo da iPad a iPhone"
        case .iphoneToIpad: "Copia archivio completo da iPhone a iPad"
        case .replaceArchive: "Sostituisci i dati di questo dispositivo"
        }
    }

    var exportsFromCurrentDevice: Bool {
        #if os(iOS)
        switch self {
        case .ipadToIphone:
            UIDevice.current.userInterfaceIdiom == .pad
        case .iphoneToIpad:
            UIDevice.current.userInterfaceIdiom == .phone
        case .replaceArchive:
            false
        }
        #else
        true
        #endif
    }
}

private struct AdvancedSyncWarningSheet: View {
    let action: AdvancedSyncAction
    let confirm: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title2)
                    .foregroundStyle(.orange)
                    .frame(width: 30)

                VStack(alignment: .leading, spacing: 5) {
                    Text("Azione avanzata")
                        .font(.headline)
                    Text(action.title)
                        .font(.title3.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("La modalità consigliata è “Unisci dati”.")
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Questa operazione può sostituire record sul dispositivo di destinazione. GardenOps crea prima un backup locale, ma controlla bene la direzione della copia.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Label("Backup automatico prima della modifica", systemImage: "externaldrive.badge.plus")
                    Label("Possibile perdita di dati se scegli la direzione sbagliata", systemImage: "arrow.triangle.2.circlepath")
                }
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(spacing: 10) {
                Button(role: .destructive) {
                    confirm()
                } label: {
                    Text("Ho capito, continua")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)

                Button(role: .cancel) {
                    cancel()
                } label: {
                    Text("Annulla")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 18)
    }
}

private enum DataImportKind {
    case legacyCSV
    case backupReplaceAll
    case backupAdditive
    case deviceTransfer
    case numbers

    var allowedContentTypes: [UTType] {
        switch self {
        case .legacyCSV:
            [.commaSeparatedText, .plainText]
        case .backupReplaceAll, .backupAdditive, .deviceTransfer:
            [.json]
        case .numbers:
            [UTType(filenameExtension: "numbers") ?? .data]
        }
    }

    var allowsMultipleSelection: Bool {
        self == .legacyCSV
    }
}

private struct WorkerRateSettingsView: View {
    @Bindable var worker: Worker

    var body: some View {
        Form {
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
                    ValidationMessage("Un collaboratore giornaliero deve avere un compenso giornaliero.")
                }
            }
            TextField("Costo orario interno", value: $worker.internalHourlyCost, format: .currency(code: AppFormat.currencyCode))
                .decimalInputStyle()
            TextField("Tariffa oraria di vendita", value: $worker.sellingHourlyRate, format: .currency(code: AppFormat.currencyCode))
                .decimalInputStyle()
            Toggle("Attivo", isOn: $worker.isActive)
            Text(worker.isOwner
                ? "Il titolare non genera un saldo da pagare ai collaboratori. La tariffa vendita indica il valore del suo lavoro diretto."
                : "Il collaboratore può essere pagato a ore o a giornata."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            Text("La tariffa di vendita resta oraria per il cliente. Il tipo pagamento controlla invece la contabilità collaboratore.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .navigationTitle(worker.name)
    }
}

private struct ServiceSettingsView: View {
    @Bindable var service: ServiceType

    var body: some View {
        Form {
            TextField("Nome", text: $service.name)
            TextField("Categoria", text: $service.category)
            TextField("Descrizione", text: $service.serviceDescription, axis: .vertical)
            Picker("Addebito suggerito", selection: Binding(
                get: { service.billingUnit },
                set: { service.billingUnit = $0 }
            )) {
                ForEach(BillingUnit.allCases) { unit in
                    Text(unit.title).tag(unit)
                }
            }
            TextField("Tariffa predefinita \(service.billingUnit.shortSuffix)", value: $service.defaultRate, format: .currency(code: AppFormat.currencyCode))
                .decimalInputStyle()
            TextField("Ricarico predefinito %", value: $service.defaultMarkup, format: .number)
                .decimalInputStyle()
            Toggle("Attivo", isOn: $service.isActive)
        }
        .navigationTitle(service.name)
    }
}

private struct EquipmentSettingsDestination: View {
    @Query private var equipment: [Equipment]

    init(equipmentID: UUID) {
        _equipment = Query(filter: #Predicate<Equipment> { $0.id == equipmentID })
    }

    var body: some View {
        if let equipment = equipment.first {
            EquipmentSettingsView(equipment: equipment)
        } else {
            ContentUnavailableView(
                "Attrezzatura non disponibile",
                systemImage: "wrench.and.screwdriver",
                description: Text("L’attrezzatura non è più presente nell’archivio locale.")
            )
        }
    }
}

private struct EquipmentSettingsView: View {
    @Bindable var equipment: Equipment

    var body: some View {
        Form {
            TextField("Nome", text: $equipment.name)
            Picker("Addebito", selection: Binding(
                get: { equipment.billingUnit },
                set: { equipment.billingUnit = $0 }
            )) {
                ForEach(BillingUnit.allCases) { unit in
                    Text(unit.title).tag(unit)
                }
            }
            TextField("Costo interno \(equipment.billingUnit.shortSuffix)", value: $equipment.internalHourlyCost, format: .currency(code: AppFormat.currencyCode))
                .decimalInputStyle()
            TextField("Addebito al cliente \(equipment.billingUnit.shortSuffix)", value: $equipment.hourlyCharge, format: .currency(code: AppFormat.currencyCode))
                .decimalInputStyle()
            Toggle("Attiva", isOn: $equipment.isActive)
            TextField("Note", text: $equipment.notes, axis: .vertical)
                .lineLimit(2...4)
        }
        .navigationTitle(equipment.name)
    }
}

private struct SettingsNewEquipmentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var internalCost: Decimal?
    @State private var charge: Decimal?
    @State private var billingUnit: BillingUnit = .hourly
    @State private var notes = ""
    @State private var attemptedSave = false

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && charge.map { $0 >= 0 } == true
            && internalCost.map { $0 >= 0 } != false
    }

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
                TextField("Note", text: $notes, axis: .vertical)
                    .lineLimit(2...4)
                if attemptedSave && !isValid {
                    ValidationMessage("Inserisci nome e addebito con valori validi.")
                }
            }
            .navigationTitle("Nuova attrezzatura")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        attemptedSave = true
                        guard isValid, let charge else { return }
                        modelContext.insert(Equipment(
                            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                            hourlyCharge: charge,
                            internalHourlyCost: internalCost ?? 0,
                            billingUnit: billingUnit,
                            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines)
                        ))
                        dismiss()
                    }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 420, minHeight: 360)
    }
}

private struct NewServiceView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var category = ""
    @State private var rate: Decimal?
    @State private var markup: Decimal?
    @State private var billingUnit: BillingUnit = .hourly
    @State private var attemptedSave = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("Nome", text: $name)
                TextField("Categoria (opzionale)", text: $category)
                Picker("Tipo tariffa", selection: $billingUnit) {
                    ForEach(BillingUnit.allCases) { unit in
                        Text(unit.title).tag(unit)
                    }
                }
                TextField("Tariffa suggerita \(billingUnit.shortSuffix)", value: $rate, format: .currency(code: AppFormat.currencyCode))
                    .decimalInputStyle()
                TextField("Ricarico predefinito % (opzionale)", value: $markup, format: .number)
                    .decimalInputStyle()
                if attemptedSave && !isValid {
                    ValidationMessage("Compila tutti i campi con valori validi.")
                }
            }
            .navigationTitle("Nuovo servizio")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        attemptedSave = true
                        guard
                            !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                            let rate,
                            rate >= 0,
                            markup.map({ $0 >= 0 }) ?? true
                        else { return }
                        modelContext.insert(ServiceType(
                            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                            defaultRate: rate,
                            defaultMarkup: markup ?? 0,
                            category: category.trimmingCharacters(in: .whitespacesAndNewlines),
                            billingUnit: billingUnit
                        ))
                        dismiss()
                    }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 400, minHeight: 330)
    }

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && rate.map { $0 >= 0 } == true
            && (markup.map { $0 >= 0 } ?? true)
    }
}

import SwiftData
import SwiftUI
import CryptoKit

private struct ResetModelBoundViewsKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    var resetModelBoundViews: () -> Void {
        get { self[ResetModelBoundViewsKey.self] }
        set { self[ResetModelBoundViewsKey.self] = newValue }
    }
}

enum AppRoute: String, CaseIterable, Identifiable, Hashable {
    case calendar, dashboard, recurring, clients, workers, jobs, projects, expenses, businessCosts, invoices, receivables, annualPlans, reports, settings

    var id: String { rawValue }

    static let navigationStorageKey = "gardenops.navigation.visibleRoutes"

    static var configurableRoutes: [AppRoute] {
        allCases.filter { $0 != .settings }
    }

    static var defaultVisibleRoutes: [AppRoute] {
        normalizedRoutes(allCases)
    }

    static func visibleRoutes(from storedValue: String) -> [AppRoute] {
        let storedRoutes = storedValue
            .split(separator: ",")
            .compactMap { AppRoute(rawValue: String($0)) }

        guard !storedRoutes.isEmpty else {
            return defaultVisibleRoutes
        }

        return normalizedRoutes(storedRoutes)
    }

    static func storageValue(for routes: [AppRoute]) -> String {
        normalizedRoutes(routes)
            .map(\.rawValue)
            .joined(separator: ",")
    }

    static var debugInitialRoute: AppRoute? {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard
            let index = arguments.firstIndex(of: "--gardenops-route"),
            arguments.indices.contains(index + 1)
        else {
            return nil
        }

        return AppRoute(rawValue: arguments[index + 1])
        #else
        nil
        #endif
    }

    private static func normalizedRoutes(_ routes: [AppRoute]) -> [AppRoute] {
        var seen = Set<AppRoute>()
        var normalized = routes.reduce(into: [AppRoute]()) { result, route in
            guard route != .settings, !seen.contains(route) else { return }
            seen.insert(route)
            result.append(route)
        }

        if normalized.isEmpty {
            normalized = [.calendar]
        }

        return normalized
    }

    var title: String {
        switch self {
        case .dashboard: "Panoramica"
        case .calendar: "Calendario"
        case .annualPlans: "Piani annuali"
        case .recurring: "Ricorrenze"
        case .clients: "Clienti"
        case .workers: "Collaboratori"
        case .jobs: "Interventi"
        case .projects: "Progetti"
        case .expenses: "Spese"
        case .businessCosts: "Fornitori e attrezzature"
        case .invoices: "Fatture"
        case .receivables: "Da riscuotere"
        case .reports: "Report"
        case .settings: "Impostazioni"
        }
    }
    var symbol: String {
        switch self {
        case .dashboard: "square.grid.2x2"
        case .calendar: "calendar"
        case .annualPlans: "calendar.badge.clock"
        case .recurring: "arrow.triangle.2.circlepath"
        case .clients: "person.2"
        case .workers: "person.badge.shield.checkmark"
        case .jobs: "leaf"
        case .projects: "hammer"
        case .expenses: "creditcard"
        case .businessCosts: "wrench.and.screwdriver"
        case .invoices: "doc.text"
        case .receivables: "banknote"
        case .reports: "chart.bar"
        case .settings: "gearshape"
        }
    }
}

struct AppShellView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Query private var invoices: [Invoice]
    @AppStorage(InvoiceReminderPreferences.enabledKey) private var invoiceRemindersEnabled = false
    @AppStorage("gardenops.wifiSync.enabled") private var wifiSyncEnabled = false
    @AppStorage("gardenops.wifiSync.safetyDefaultApplied.v1") private var wifiSyncSafetyDefaultApplied = false
    @AppStorage("gardenops.sync.revision") private var syncRevision: Double = 0
    @AppStorage("gardenops.sync.fingerprint") private var syncFingerprint = ""
    @AppStorage("gardenops.sync.lastDate") private var lastSyncDate: Double = 0
    @AppStorage("gardenops.sync.manualRequest") private var manualSyncRequest: Double = 0
    @AppStorage(AppRoute.navigationStorageKey) private var visibleRouteStorage = ""
    @StateObject private var localTransfer = LocalNetworkTransferService()
    @StateObject private var archiveOperations = ArchiveOperationCoordinator.shared
    @State private var selection: AppRoute? = AppRoute.debugInitialRoute ?? .calendar
    @State private var phoneSelection: PhoneTab = .route(AppRoute.debugInitialRoute ?? .calendar)
    @State private var showingNewJob = false
    @State private var showingSettings = false
    @State private var startupError: String?
    @State private var syncMessage: String?
    @State private var applyingRemoteArchive = false
    @State private var lastReceivedArchiveHash = ""
    @State private var modelBoundViewsID = UUID()

    var body: some View {
        Group {
            #if os(iOS)
            if horizontalSizeClass == .compact {
                PhoneTabView(
                    selection: $phoneSelection,
                    showingNewJob: $showingNewJob,
                    showingSettings: $showingSettings,
                    resetID: modelBoundViewsID,
                    visibleRoutes: visibleRoutes
                )
            } else {
                SidebarShell(
                    selection: $selection,
                    showingNewJob: $showingNewJob,
                    showingSettings: $showingSettings,
                    resetID: modelBoundViewsID,
                    visibleRoutes: visibleRoutes
                )
            }
            #else
            SidebarShell(
                selection: $selection,
                showingNewJob: $showingNewJob,
                showingSettings: $showingSettings,
                resetID: modelBoundViewsID,
                visibleRoutes: visibleRoutes
            )
            #endif
        }
        .environment(\.resetModelBoundViews, resetModelBoundViews)
        .sheet(isPresented: $showingNewJob) {
            NewJobView()
        }
        .sheet(isPresented: $showingSettings) {
            SettingsSheetView()
        }
        .alert("Preparazione archivio", isPresented: .constant(startupError != nil)) {
            Button("OK") { startupError = nil }
        } message: {
            Text(startupError ?? "")
        }
        .alert("Sincronizzazione Wi‑Fi", isPresented: Binding(
            get: { syncMessage != nil },
            set: { if !$0 { syncMessage = nil } }
        )) {
            Button("OK") { syncMessage = nil }
        } message: {
            Text(syncMessage ?? "")
        }
        .task {
            do {
                var freshSettings = try modelContext.fetch(FetchDescriptor<BusinessSettings>())
                if freshSettings.isEmpty {
                    let newSettings = BusinessSettings()
                    modelContext.insert(newSettings)
                    try modelContext.save()
                    freshSettings = [newSettings]
                }
                configureLocalSync()
                if let code = freshSettings.first?.currencyCode {
                    AppFormat.currencyCode = code
                }
            } catch {
                startupError = error.localizedDescription
            }
            await Task.yield()
            await runStartupDataMaintenanceAfterLaunch()
        }
        .task(id: wifiSyncEnabled) {
            configureLocalSync()
            guard wifiSyncEnabled else { return }
            while !Task.isCancelled {
                await synchronizeCurrentArchive()
                try? await Task.sleep(for: .seconds(5))
            }
        }
        .onChange(of: localTransfer.receivedEnvelope?.revision) {
            Task {
                await applyReceivedArchiveAutomatically()
            }
        }
        .onChange(of: manualSyncRequest) {
            configureLocalSync()
            Task {
                await synchronizeCurrentArchive()
            }
        }
        .onChange(of: localTransfer.errorMessage) {
            if let message = localTransfer.errorMessage {
                syncMessage = message
            }
        }
        .onChange(of: invoiceNotificationFingerprint) {
            guard invoiceRemindersEnabled else { return }
            Task {
                await InvoiceNotificationService.synchronize(invoices: invoices)
            }
        }
    }

    private var invoiceNotificationFingerprint: String {
        invoices
            .sorted { $0.id.uuidString < $1.id.uuidString }
            .map {
                "\($0.id.uuidString)|\($0.dueDate.timeIntervalSinceReferenceDate)|\($0.statusRaw)|\($0.sourceInvoice?.id.uuidString ?? "")|\(InvoiceService.remainingAmount($0, allInvoices: invoices))"
            }
            .joined(separator: ";")
    }

    private var visibleRoutes: [AppRoute] {
        AppRoute.visibleRoutes(from: visibleRouteStorage)
    }

    private func configureLocalSync() {
        applyWifiSyncSafetyDefaultIfNeeded()
        guard wifiSyncEnabled else {
            localTransfer.stop()
            return
        }
        localTransfer.start()
    }

    private func applyWifiSyncSafetyDefaultIfNeeded() {
        guard !wifiSyncSafetyDefaultApplied else { return }
        wifiSyncEnabled = false
        wifiSyncSafetyDefaultApplied = true
    }

    @MainActor
    private func runStartupDataMaintenanceAfterLaunch() async {
        var failures: [String] = []
        var didChangePersistentLinks = false

        let incassoOperationID = UUID()
        do {
            let migrationActor = LegacyIncassoMigrationActor(modelContainer: modelContext.container)
            let result = try await migrationActor.runIfNeeded(operationID: incassoOperationID)
            if !result.alreadyCompleted, result.migratedCount > 0 {
                didChangePersistentLinks = true
            }
        } catch {
            failures.append("aggiornamento incassi: \(error.localizedDescription)")
            GardenOpsLog.swiftData.error(
                "Legacy incasso migration failed operation=\(incassoOperationID.uuidString, privacy: .public) error=\(error.localizedDescription, privacy: .public)"
            )
        }

        let invoiceOperationID = UUID()
        do {
            let migrationActor = InvoiceItemLinkMigrationActor(modelContainer: modelContext.container)
            let result = try await migrationActor.runIfNeeded(operationID: invoiceOperationID)
            if !result.alreadyCompleted {
                didChangePersistentLinks = true
            }
        } catch {
            failures.append("aggiornamento collegamenti fatture: \(error.localizedDescription)")
            GardenOpsLog.swiftData.error(
                "Invoice item link migration failed operation=\(invoiceOperationID.uuidString, privacy: .public) error=\(error.localizedDescription, privacy: .public)"
            )
        }

        do {
            let provenanceActor = InterventionProvenanceMigrationActor(modelContainer: modelContext.container)
            if try await provenanceActor.run() > 0 {
                didChangePersistentLinks = true
            }
        } catch {
            failures.append("aggiornamento provenienza interventi: \(error.localizedDescription)")
            GardenOpsLog.swiftData.error(
                "Intervention provenance migration failed error=\(error.localizedDescription, privacy: .public)"
            )
        }

        do {
            // Startup maintenance uses a new context; no retained @Query model is
            // passed into reconciliation after a delete or synchronization.
            let maintenanceContext = ModelContext(modelContext.container)
            let freshJobs = try maintenanceContext.fetch(FetchDescriptor<Job>())
            let freshWorkDays = try maintenanceContext.fetch(FetchDescriptor<CollaboratorWorkDay>())
            CollaboratorAccountingService.synchronize(
                workDays: freshWorkDays,
                jobs: freshJobs,
                context: maintenanceContext
            )
            try maintenanceContext.save()

            if invoiceRemindersEnabled {
                let freshInvoices = try maintenanceContext.fetch(FetchDescriptor<Invoice>())
                await InvoiceNotificationService.synchronize(invoices: freshInvoices)
            }
        } catch {
            failures.append("riconciliazione iniziale: \(error.localizedDescription)")
        }

        if didChangePersistentLinks {
            modelContext.processPendingChanges()
            resetModelBoundViews()
        }
        if !failures.isEmpty {
            startupError = "GardenOps resta utilizzabile, ma non è stato possibile completare: \(failures.joined(separator: "; "))."
        }
    }

    @MainActor
    private func synchronizeCurrentArchive() async {
        guard wifiSyncEnabled, !applyingRemoteArchive else { return }
        let importWasActive = archiveOperations.isImportOrRestoreActive
        let exportWasActive = archiveOperations.activeOperation == .export
        guard let operationID = archiveOperations.begin(.synchronization) else {
            GardenOpsLog.sync.info(
                "Sync skipped device=\(localTransfer.deviceID, privacy: .public) importActive=\(importWasActive) exportActive=\(exportWasActive)"
            )
            return
        }
        GardenOpsLog.sync.info(
            "Sync start operation=\(operationID.uuidString, privacy: .public) device=\(localTransfer.deviceID, privacy: .public) schema=\(BackupArchiveDTO.schemaVersion) lastLocalModification=\(String(describing: RecordSyncService.lastLocalChangeAt), privacy: .public) importActive=\(importWasActive) exportActive=\(exportWasActive)"
        )
        defer {
            archiveOperations.finish(operationID)
            GardenOpsLog.sync.info("Sync snapshot/send complete operation=\(operationID.uuidString, privacy: .public)")
        }
        do {
            let rawData = try await makeFreshRawArchive(operationID: operationID)
            let data = try RecordSyncService.prepareArchive(
                rawData,
                deviceId: localTransfer.deviceID,
                deviceName: localTransfer.deviceName
            )
            let status = RecordSyncService.deviceStatus(from: data)
            localTransfer.send(SyncEnvelope(
                protocolVersion: 2,
                sourceDeviceID: localTransfer.deviceID,
                sourceName: localTransfer.deviceName,
                revision: Int64(Date.now.timeIntervalSince1970 * 1_000),
                deviceStatus: status,
                archive: data
            ))
        } catch {
            syncMessage = error.localizedDescription
        }
    }

    @MainActor
    private func applyReceivedArchiveAutomatically() async {
        guard wifiSyncEnabled, !applyingRemoteArchive else { return }
        guard let operationID = archiveOperations.begin(.synchronization) else { return }
        guard let envelope = localTransfer.consumeReceivedEnvelope() else {
            archiveOperations.finish(operationID)
            return
        }
        GardenOpsLog.sync.info(
            "Merge receive start operation=\(operationID.uuidString, privacy: .public) device=\(localTransfer.deviceID, privacy: .public) remoteDevice=\(envelope.sourceDeviceID, privacy: .public) schema=\(BackupArchiveDTO.schemaVersion)"
        )
        defer {
            archiveOperations.finish(operationID)
            if localTransfer.receivedEnvelope != nil {
                Task { @MainActor in
                    await applyReceivedArchiveAutomatically()
                }
            }
        }
        do {
            let remoteHash = archiveFingerprint(envelope.archive)
            guard remoteHash != lastReceivedArchiveHash else { return }
            lastReceivedArchiveHash = remoteHash
            if let status = envelope.deviceStatus,
               let encoded = try? JSONEncoder().encode(status) {
                UserDefaults.standard.set(encoded.base64EncodedString(), forKey: "gardenops.sync.remoteDeviceStatus")
            }
            let rawData = try await makeFreshRawArchive(operationID: operationID)
            let localData = try RecordSyncService.prepareArchive(
                rawData,
                deviceId: localTransfer.deviceID,
                deviceName: localTransfer.deviceName
            )
            let session = try RecordSyncService.makePreview(
                localData: localData,
                remoteData: envelope.archive,
                remoteDeviceId: envelope.sourceDeviceID,
                remoteDeviceName: envelope.sourceName
            )
            guard session.summary.hasChanges else {
                let metadataOnlyMerge = try RecordSyncService.mergedArchive(
                    for: session,
                    decisions: [:]
                )
                try RecordSyncService.acceptMergedArchive(metadataOnlyMerge)
                lastSyncDate = Date.now.timeIntervalSince1970
                UserDefaults.standard.set(
                    "Metadati sincronizzati con \(envelope.sourceName)",
                    forKey: "gardenops.sync.status"
                )
                return
            }
            await applyMergedArchive(
                session,
                operationID: operationID,
                rebroadcast: envelope.isMergedArchive != true
            )
        } catch {
            syncMessage = error.localizedDescription
            GardenOpsLog.sync.error("Merge receive failed operation=\(operationID.uuidString, privacy: .public) error=\(error.localizedDescription, privacy: .public)")
        }
    }

    @MainActor
    private func applyMergedArchive(
        _ initialSession: SyncPreviewSession,
        operationID: UUID,
        rebroadcast: Bool = true
    ) async {
        do {
            var session = initialSession
            let latestLocal = try RecordSyncService.prepareArchive(
                await makeFreshRawArchive(operationID: operationID),
                deviceId: localTransfer.deviceID,
                deviceName: localTransfer.deviceName
            )
            if archiveFingerprint(latestLocal) != archiveFingerprint(session.localArchive) {
                session = try RecordSyncService.makePreview(
                    localData: latestLocal,
                    remoteData: session.remoteArchive,
                    remoteDeviceId: session.remoteDeviceId,
                    remoteDeviceName: session.remoteDeviceName
                )
            }
            // This immutable local archive is persisted before any merge mutation.
            try DataExportService.saveAutomaticSafetyBackup(
                session.localArchive,
                deviceId: localTransfer.deviceID,
                deviceName: localTransfer.deviceName,
                reason: "Backup prima della sincronizzazione"
            )
            let decisions = RecordSyncService.automaticConflictResolutions(for: session)
            let mergedData = try RecordSyncService.mergedArchive(for: session, decisions: decisions)
            applyingRemoteArchive = true
            defer {
                applyingRemoteArchive = false
            }
            GardenOpsLog.importData.info("Merge import start operation=\(operationID.uuidString, privacy: .public)")
            let importContext = ModelContext(modelContext.container)
            _ = try DataRestoreService.applyMergedArchive(from: mergedData, context: importContext)
            try RecordSyncService.acceptMergedArchive(mergedData)
            modelContext.processPendingChanges()
            GardenOpsLog.swiftData.debug("ModelContext refreshed after merge without resetting navigation")
            lastSyncDate = Date.now.timeIntervalSince1970
            UserDefaults.standard.set(
                "Dati uniti con \(session.remoteDeviceName)",
                forKey: "gardenops.sync.status"
            )
            if !session.conflicts.isEmpty {
                syncMessage = "Sincronizzazione completata: risolti \(session.conflicts.count) conflitti conservando, per ogni record, la versione modificata più di recente. È disponibile il backup automatico precedente all’unione."
            }
            syncFingerprint = archiveFingerprint(mergedData)
            syncRevision = Date.now.timeIntervalSince1970
            if rebroadcast {
                localTransfer.send(SyncEnvelope(
                    protocolVersion: 2,
                    sourceDeviceID: localTransfer.deviceID,
                    sourceName: localTransfer.deviceName,
                    revision: Int64(Date.now.timeIntervalSince1970 * 1_000),
                    deviceStatus: RecordSyncService.deviceStatus(from: mergedData),
                    archive: mergedData,
                    isMergedArchive: true
                ))
            }
            GardenOpsLog.importData.info("Merge import complete operation=\(operationID.uuidString, privacy: .public)")
        } catch {
            syncMessage = error.localizedDescription
            GardenOpsLog.importData.error("Merge import failed operation=\(operationID.uuidString, privacy: .public) error=\(error.localizedDescription, privacy: .public)")
        }
    }

    @MainActor
    private func makeFreshRawArchive(operationID: UUID) async throws -> Data {
        try modelContext.save()
        GardenOpsLog.swiftData.debug("Saved UI context before snapshot operation=\(operationID.uuidString, privacy: .public)")
        let snapshotActor = BackupSnapshotActor(modelContainer: modelContext.container)
        let snapshot = try await snapshotActor.makeSnapshot(operationID: operationID)
        return try DataExportService.makeBackupData(from: snapshot)
    }

    private func archiveFingerprint(_ data: Data) -> String {
        var payload = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        payload.removeValue(forKey: "exportedAt")
        payload.removeValue(forKey: "deviceStatus")
        guard let stableData = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]) else {
            return UUID().uuidString
        }
        return SHA256.hash(data: stableData).map { String(format: "%02x", $0) }.joined()
    }

    private func resetModelBoundViews() {
        showingNewJob = false
        showingSettings = false
        modelBoundViewsID = UUID()
    }
}

private enum PhoneTab: Hashable {
    case route(AppRoute)
}

private struct PhoneTabView: View {
    @Binding var selection: PhoneTab
    @Binding var showingNewJob: Bool
    @Binding var showingSettings: Bool
    let resetID: UUID
    let visibleRoutes: [AppRoute]

    var body: some View {
        TabView(selection: $selection) {
            ForEach(primaryRoutes) { route in
                NavigationStack {
                    RouteView(route: route, showingNewJob: $showingNewJob)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                SettingsToolbarButton(showingSettings: $showingSettings)
                            }
                            phoneOverflowToolbar
                        }
                }
                .id("\(route.rawValue)-\(resetID.uuidString)")
                .tabItem { Label(route.title, systemImage: route.symbol) }
                .tag(PhoneTab.route(route))
            }
        }
        .onAppear(perform: normalizeSelection)
        .onChange(of: routeFingerprint) {
            normalizeSelection()
        }
    }

    private var primaryRoutes: [AppRoute] {
        Array(visibleRoutes.filter { $0 != .settings }.prefix(5))
    }

    private var overflowRoutes: [AppRoute] {
        visibleRoutes.filter { route in
            !primaryRoutes.contains(route)
        }
    }

    private var validTabs: [PhoneTab] {
        primaryRoutes.map { .route($0) }
    }

    @ToolbarContentBuilder
    private var phoneOverflowToolbar: some ToolbarContent {
        if !overflowRoutes.isEmpty {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    ForEach(overflowRoutes) { route in
                        NavigationLink {
                            RouteView(route: route, showingNewJob: $showingNewJob)
                        } label: {
                            Label(route.title, systemImage: route.symbol)
                        }
                    }
                } label: {
                    Label("Sezioni", systemImage: "line.3.horizontal")
                }
                .accessibilityLabel("Apri sezioni")
            }
        }
    }

    private var routeFingerprint: String {
        visibleRoutes.map(\.rawValue).joined(separator: ",")
    }

    private func normalizeSelection() {
        if !validTabs.contains(selection) {
            selection = validTabs.first ?? .route(.calendar)
        }
    }
}

private struct SidebarShell: View {
    @Binding var selection: AppRoute?
    @Binding var showingNewJob: Bool
    @Binding var showingSettings: Bool
    let resetID: UUID
    let visibleRoutes: [AppRoute]

    var body: some View {
        NavigationSplitView {
            List(sidebarRoutes, selection: $selection) { route in
                Label(route.title, systemImage: route.symbol)
                    .tag(route)
            }
                .navigationTitle("GardenOps")
        } detail: {
            NavigationStack {
                RouteView(route: selection ?? fallbackRoute, showingNewJob: $showingNewJob)
            }
            .id(resetID)
        }
        .onAppear(perform: normalizeSelection)
        .onChange(of: routeFingerprint) {
            normalizeSelection()
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                SettingsToolbarButton(showingSettings: $showingSettings)
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingNewJob = true
                } label: {
                    Label("Nuovo intervento", systemImage: "plus")
                }
                .keyboardShortcut("n", modifiers: .command)
            }
        }
    }

    private var sidebarRoutes: [AppRoute] {
        visibleRoutes.contains(.settings) ? visibleRoutes : visibleRoutes + [.settings]
    }

    private var fallbackRoute: AppRoute {
        visibleRoutes.first ?? .calendar
    }

    private var routeFingerprint: String {
        sidebarRoutes.map(\.rawValue).joined(separator: ",")
    }

    private func normalizeSelection() {
        if let selection, sidebarRoutes.contains(selection) {
            return
        }

        selection = fallbackRoute
    }
}

private struct SettingsToolbarButton: View {
    @Binding var showingSettings: Bool

    var body: some View {
        Button {
            showingSettings = true
        } label: {
            Label("Impostazioni", systemImage: "gearshape")
        }
        .accessibilityLabel("Impostazioni")
    }
}

private struct SettingsSheetView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            SettingsView()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Chiudi") {
                            dismiss()
                        }
                    }
                }
        }
        .adaptiveSheetFrame(minWidth: 620, minHeight: 520)
    }
}

private struct RouteView: View {
    let route: AppRoute
    @Binding var showingNewJob: Bool

    @ViewBuilder
    var body: some View {
        switch route {
        case .dashboard: DashboardView(showingNewJob: $showingNewJob)
        case .calendar: CalendarView()
        case .annualPlans: AnnualPlansView()
        case .recurring: RecurringJobsView()
        case .clients: ClientsView()
        case .workers: WorkersView()
        case .jobs: JobsView(showingNewJob: $showingNewJob)
        case .projects: ProjectsView()
        case .expenses: ExpensesView()
        case .businessCosts: BusinessCostsView()
        case .invoices: InvoicesView(receivablesOnly: false)
        case .receivables: InvoicesView(receivablesOnly: true)
        case .reports: ReportsView()
        case .settings: SettingsView()
        }
    }
}

private struct MoreView: View {
    let routes: [AppRoute]
    @Binding var showingNewJob: Bool

    var body: some View {
        List {
            ForEach(routes) { route in
                NavigationLink {
                    RouteView(route: route, showingNewJob: $showingNewJob)
                } label: {
                    Label(route.title, systemImage: route.symbol)
                }
            }
        }
        .navigationTitle("Altro")
    }
}

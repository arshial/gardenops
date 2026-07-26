import SwiftUI

struct SyncPreviewView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let session: SyncPreviewSession
    let onCancel: () -> Void
    let onApply: ([String: SyncConflictResolution]) -> Void

    @State private var decisions: [String: SyncConflictChoice] = [:]
    @State private var manualRecordText: [String: String] = [:]
    @State private var manualMergeError: String?

    var body: some View {
        NavigationStack {
            contentList
            .navigationTitle("Anteprima sincronizzazione")
            #if os(iOS)
            .navigationBarTitleDisplayMode(horizontalSizeClass == .compact ? .inline : .large)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(applyButtonTitle) {
                        apply()
                    }
                    .disabled(unresolvedConflictCount > 0)
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 520, minHeight: 620)
        .alert("Unione manuale", isPresented: Binding(
            get: { manualMergeError != nil },
            set: { if !$0 { manualMergeError = nil } }
        )) {
            Button("OK") { manualMergeError = nil }
        } message: {
            Text(manualMergeError ?? "")
        }
    }

    private var applyButtonTitle: String {
        horizontalSizeClass == .compact ? "Unisci" : "Unisci dati — consigliato"
    }

    private var contentList: some View {
        List {
            introSection
            summarySection
            changeSections
            conflictSection
            deletionProtectionSection
        }
    }

    private var introSection: some View {
        Section {
            Label("Unisci dati — consigliato", systemImage: "arrow.triangle.2.circlepath")
                .font(.headline)
            Text("La sincronizzazione unisce i dati dei due dispositivi.\nSe una fattura esiste solo su iPad, viene copiata su iPhone.\nSe una fattura esiste solo su iPhone, viene copiata su iPad.\nI dati non vengono cancellati solo perché mancano su un dispositivo.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var summarySection: some View {
        Section("Anteprima") {
            previewRow("Aggiunti a questo dispositivo", session.summary.additionsToLocal.count, "plus.circle", .green)
            previewRow("Aggiunti a \(session.remoteDeviceName)", session.summary.additionsToRemote.count, "plus.circle", .green)
            previewRow("Aggiornati su questo dispositivo", session.summary.updatesToLocal.count, "arrow.clockwise.circle", .blue)
            previewRow("Aggiornati su \(session.remoteDeviceName)", session.summary.updatesToRemote.count, "arrow.clockwise.circle", .blue)
            previewRow("Record invariati", session.summary.skips, "equal.circle", .secondary)
            previewRow("Conflitti", session.summary.conflicts, "exclamationmark.triangle", .orange)
            previewRow("Eliminazioni su questo dispositivo", session.summary.deletionsFromLocal.count, "trash.circle", .red)
            previewRow("Eliminazioni su \(session.remoteDeviceName)", session.summary.deletionsFromRemote.count, "trash.circle", .red)
        }
    }

    @ViewBuilder
    private var changeSections: some View {
        previewChanges("Da copiare su questo dispositivo", session.summary.additionsToLocal)
        previewChanges("Da copiare su \(session.remoteDeviceName)", session.summary.additionsToRemote)
        previewChanges("Aggiornamenti su questo dispositivo", session.summary.updatesToLocal)
        previewChanges("Aggiornamenti su \(session.remoteDeviceName)", session.summary.updatesToRemote)

        if !session.summary.deletionsFromLocal.isEmpty || !session.summary.deletionsFromRemote.isEmpty {
            previewChanges("Eliminazioni con tombstone su questo dispositivo", session.summary.deletionsFromLocal)
            previewChanges("Eliminazioni con tombstone su \(session.remoteDeviceName)", session.summary.deletionsFromRemote)
        }
    }

    @ViewBuilder
    private var conflictSection: some View {
        if !session.conflicts.isEmpty {
            Section {
                ForEach(session.conflicts) { conflict in
                    conflictRow(conflict)
                }
            } header: {
                Text("Risoluzione conflitti")
            } footer: {
                Text("Scegli esplicitamente una versione per ogni record. GardenOps non sovrascrive mai un conflitto in silenzio.")
            }
        }
    }

    @ViewBuilder
    private var deletionProtectionSection: some View {
        if session.summary.deletions > 0 {
            Section {
                Label(
                    "Le eliminazioni vengono applicate solo quando il tombstone è più recente dell’ultima modifica del record.",
                    systemImage: "shield.checkered"
                )
                .foregroundStyle(.secondary)
            } header: {
                Text("Protezione eliminazioni")
            }
        }
    }

    private func conflictRow(_ conflict: SyncConflict) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(
                "\(conflict.recordType): \(conflict.recordName)",
                systemImage: "exclamationmark.triangle.fill"
            )
            .font(.headline)
            .foregroundStyle(.orange)

            Text(conflict.reason)
                .font(.caption)
                .foregroundStyle(.secondary)

            Picker(
                "Versione da conservare",
                selection: choiceBinding(for: conflict.id)
            ) {
                Text("Mantieni questo dispositivo").tag(SyncConflictChoice.local as SyncConflictChoice?)
                Text("Mantieni \(session.remoteDeviceName)").tag(SyncConflictChoice.remote as SyncConflictChoice?)
                Text("Unisci manualmente").tag(SyncConflictChoice.manual as SyncConflictChoice?)
            }
            .pickerStyle(.segmented)

            if decisions[conflict.id] == .manual {
                TextEditor(text: manualRecordBinding(for: conflict))
                    .font(.system(.caption, design: .monospaced))
                    .frame(minHeight: 160)
                    .autocorrectionDisabled()
                Text("Modifica il JSON del record risolto. L’id resta stabile; GardenOps aggiorna i metadati di sincronizzazione quando applichi.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Text(AppFormat.date(conflict.localUpdatedAt))
                Spacer()
                Text(AppFormat.date(conflict.remoteUpdatedAt))
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private var unresolvedConflictCount: Int {
        session.conflicts.filter { decisions[$0.id] == nil }.count
    }

    private func choiceBinding(for id: String) -> Binding<SyncConflictChoice?> {
        Binding(
            get: { decisions[id] },
            set: { decisions[id] = $0 }
        )
    }

    private func manualRecordBinding(for conflict: SyncConflict) -> Binding<String> {
        Binding(
            get: {
                if let existing = manualRecordText[conflict.id] { return existing }
                return prettyJSON(conflict.localRecord)
            },
            set: { manualRecordText[conflict.id] = $0 }
        )
    }

    private func apply() {
        var resolutions: [String: SyncConflictResolution] = [:]
        for conflict in session.conflicts {
            guard let choice = decisions[conflict.id] else { continue }
            if choice == .manual {
                let source = manualRecordText[conflict.id] ?? prettyJSON(conflict.localRecord)
                guard let record = parseManualRecord(source) else {
                    manualMergeError = "Il JSON dell’unione manuale per \(conflict.recordName) non è valido."
                    return
                }
                guard (record["id"] as? String) == (conflict.localRecord["id"] as? String) else {
                    manualMergeError = "L’id del record manuale deve restare uguale per evitare duplicati."
                    return
                }
                resolutions[conflict.id] = SyncConflictResolution(choice: choice, manualRecord: record)
            } else {
                resolutions[conflict.id] = SyncConflictResolution(choice: choice, manualRecord: nil)
            }
        }
        onApply(resolutions)
    }

    private func prettyJSON(_ record: [String: Any]) -> String {
        guard JSONSerialization.isValidJSONObject(record),
              let data = try? JSONSerialization.data(withJSONObject: record, options: [.prettyPrinted, .sortedKeys]),
              let string = String(data: data, encoding: .utf8)
        else { return "{}" }
        return string
    }

    private func parseManualRecord(_ text: String) -> [String: Any]? {
        guard let data = text.data(using: .utf8),
              let record = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return record
    }

    private func previewRow(
        _ title: String,
        _ count: Int,
        _ symbol: String,
        _ color: Color
    ) -> some View {
        HStack {
            Label(title, systemImage: symbol)
                .foregroundStyle(color)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Text(count.formatted())
                .monospacedDigit()
                .fontWeight(.semibold)
        }
    }

    @ViewBuilder
    private func previewChanges(_ title: String, _ changes: [SyncPreviewChange]) -> some View {
        if !changes.isEmpty {
            Section(title) {
                ForEach(changes.prefix(8)) { change in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(change.recordName)
                            .font(.body)
                        Text(change.recordType)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                if changes.count > 8 {
                    Text("+ \(changes.count - 8) altri record")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

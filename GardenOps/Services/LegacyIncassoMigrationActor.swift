import Foundation
import SwiftData

struct LegacyIncassoMigrationResult: Sendable, Equatable {
    let migratedCount: Int
    let skippedCount: Int
    let warningCount: Int
    let alreadyCompleted: Bool
}

@ModelActor
actor LegacyIncassoMigrationActor {
    static let requiredVersion = 1

    func runIfNeeded(
        operationID: UUID = UUID(),
        backupWriter: @Sendable (Data) throws -> Void = { data in
            try DataExportService.saveAutomaticSafetyBackup(
                data,
                reason: "Backup prima della migrazione incassi legacy"
            )
        }
    ) async throws -> LegacyIncassoMigrationResult {
        let settingsRecords = try modelContext.fetch(FetchDescriptor<BusinessSettings>())
        let completedVersion = settingsRecords
            .map(\.legacyIncassoMigrationVersion)
            .max() ?? 0
        if completedVersion >= Self.requiredVersion {
            GardenOpsLog.swiftData.info(
                "Legacy incasso migration already complete operation=\(operationID.uuidString, privacy: .public) version=\(completedVersion)"
            )
            return LegacyIncassoMigrationResult(
                migratedCount: 0,
                skippedCount: 0,
                warningCount: 0,
                alreadyCompleted: true
            )
        }

        GardenOpsLog.swiftData.info(
            "Legacy incasso migration start operation=\(operationID.uuidString, privacy: .public) version=\(Self.requiredVersion)"
        )

        // Nothing is mutated until an immutable, restorable snapshot is safely persisted.
        let snapshotActor = BackupSnapshotActor(modelContainer: modelContainer)
        let snapshot = try await snapshotActor.makeSnapshot(operationID: operationID)
        let backupData = try DataExportService.makeBackupData(from: snapshot)
        try backupWriter(backupData)

        let jobs = try modelContext.fetch(FetchDescriptor<Job>())
        let clients = try modelContext.fetch(FetchDescriptor<Client>())
        let invoices = try modelContext.fetch(FetchDescriptor<Invoice>())
        var incassi = try modelContext.fetch(FetchDescriptor<ClientIncasso>())
        var touchedIncassoIDs = Set<UUID>()

        // Resolve old relationships by object identity inside this one fresh context.
        // No relationship model's persisted id is ever dereferenced.
        for job in jobs {
            let jobID = job.id
            for incasso in incassi where incasso.linkedJobID == nil {
                if let relatedJob = incasso.job, relatedJob === job {
                    incasso.linkedJobID = jobID
                    touchedIncassoIDs.insert(incasso.id)
                }
            }
        }

        for client in clients {
            let clientID = client.id
            for incasso in incassi where incasso.linkedClientID == nil {
                if let relatedClient = incasso.client, relatedClient === client {
                    incasso.linkedClientID = clientID
                    touchedIncassoIDs.insert(incasso.id)
                }
            }
        }

        var incassoByID = Dictionary(uniqueKeysWithValues: incassi.map { ($0.id, $0) })
        for invoice in invoices {
            let invoiceID = invoice.id
            for payment in invoice.payments {
                guard
                    let originPaymentID = payment.originPaymentID,
                    let incasso = incassoByID[originPaymentID],
                    incasso.linkedInvoiceID == nil
                else { continue }
                incasso.linkedInvoiceID = invoiceID
                touchedIncassoIDs.insert(incasso.id)
            }
        }

        let jobByID = Dictionary(uniqueKeysWithValues: jobs.map { ($0.id, $0) })
        for incasso in incassi where incasso.linkedClientID == nil {
            guard
                let linkedJobID = incasso.linkedJobID,
                let job = jobByID[linkedJobID],
                let relatedClient = job.client,
                let clientID = clients.first(where: { $0 === relatedClient })?.id
            else { continue }
            incasso.linkedClientID = clientID
            touchedIncassoIDs.insert(incasso.id)
        }

        var linkedJobIDs = Set(incassi.compactMap(\.linkedJobID))
        var skippedCount = 0
        var insertedCount = 0
        for job in jobs {
            let jobID = job.id
            guard job.paidAmount > 0 else {
                skippedCount += 1
                continue
            }
            guard !linkedJobIDs.contains(jobID) else {
                skippedCount += 1
                continue
            }

            let relatedClient = job.client
            let linkedClientID = relatedClient.flatMap { relationship in
                clients.first(where: { $0 === relationship })?.id
            }
            let incasso = ClientIncasso(
                job: job,
                client: relatedClient,
                linkedJobID: jobID,
                linkedClientID: linkedClientID,
                date: job.paymentDate ?? job.date,
                amount: job.paidAmount,
                method: job.paymentMethod ?? .other,
                notes: job.paymentNotes.isEmpty
                    ? "Incasso importato dallo storico intervento."
                    : job.paymentNotes,
                sourceType: .imported,
                createdAt: job.updatedAt
            )
            modelContext.insert(incasso)
            incassi.append(incasso)
            incassoByID[incasso.id] = incasso
            linkedJobIDs.insert(jobID)
            insertedCount += 1
        }

        let warningCount = incassi.reduce(into: 0) { result, incasso in
            if incasso.linkedJobID == nil { result += 1 }
        }
        if settingsRecords.isEmpty {
            let settings = BusinessSettings(
                legacyIncassoMigrationVersion: Self.requiredVersion
            )
            modelContext.insert(settings)
        } else {
            for settings in settingsRecords {
                settings.legacyIncassoMigrationVersion = Self.requiredVersion
            }
        }
        try modelContext.save()

        let result = LegacyIncassoMigrationResult(
            migratedCount: touchedIncassoIDs.count + insertedCount,
            skippedCount: skippedCount,
            warningCount: warningCount,
            alreadyCompleted: false
        )
        GardenOpsLog.swiftData.info(
            "Legacy incasso migration complete operation=\(operationID.uuidString, privacy: .public) migrated=\(result.migratedCount) skipped=\(result.skippedCount) warnings=\(result.warningCount)"
        )
        return result
    }
}

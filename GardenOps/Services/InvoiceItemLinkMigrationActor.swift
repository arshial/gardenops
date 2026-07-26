import Foundation
import SwiftData

struct InvoiceItemLinkMigrationResult: Sendable, Equatable {
    let backfilledCount: Int
    let repairedRelationshipCount: Int
    let warningCount: Int
    let alreadyCompleted: Bool
}

/// Repairs invoice-to-job links in an isolated, freshly fetched context.
/// SwiftData relationships are used only for object-identity matching; their
/// properties are never read, so deleted/replaced backing data cannot crash the
/// migration.
@ModelActor
actor InvoiceItemLinkMigrationActor {
    static let requiredVersion = 1

    func runIfNeeded(
        operationID: UUID = UUID(),
        backupWriter: @Sendable (Data) throws -> Void = { data in
            try DataExportService.saveAutomaticSafetyBackup(
                data,
                reason: "Backup prima della migrazione collegamenti fatture"
            )
        }
    ) async throws -> InvoiceItemLinkMigrationResult {
        let settingsRecords = try modelContext.fetch(FetchDescriptor<BusinessSettings>())
        let completedVersion = settingsRecords
            .map(\.invoiceItemLinkMigrationVersion)
            .max() ?? 0
        let jobs = try modelContext.fetch(FetchDescriptor<Job>())
        let invoices = try modelContext.fetch(FetchDescriptor<Invoice>())
        let items = try modelContext.fetch(FetchDescriptor<InvoiceItem>())

        let jobIDByIdentity = Dictionary(
            uniqueKeysWithValues: jobs.map { (ObjectIdentifier($0), $0.id) }
        )
        let jobByID = Dictionary(uniqueKeysWithValues: jobs.map { ($0.id, $0) })

        var linksToBackfill: [(InvoiceItem, UUID)] = []
        var relationshipsToRepair: [(InvoiceItem, Job?)] = []
        var warningCount = 0

        for item in items {
            let relatedJob = item.job
            let relationshipJobID = relatedJob.flatMap { jobIDByIdentity[ObjectIdentifier($0)] }

            if let linkedJobID = item.linkedJobID {
                if relationshipJobID != linkedJobID {
                    relationshipsToRepair.append((item, jobByID[linkedJobID]))
                }
            } else if let relationshipJobID {
                linksToBackfill.append((item, relationshipJobID))
            } else {
                if relatedJob != nil {
                    relationshipsToRepair.append((item, nil))
                }
                warningCount += 1
            }
        }

        let needsVersionUpdate = completedVersion < Self.requiredVersion
        guard needsVersionUpdate || !linksToBackfill.isEmpty || !relationshipsToRepair.isEmpty else {
            GardenOpsLog.swiftData.info(
                "Invoice item link migration already complete operation=\(operationID.uuidString, privacy: .public) version=\(completedVersion)"
            )
            return InvoiceItemLinkMigrationResult(
                backfilledCount: 0,
                repairedRelationshipCount: 0,
                warningCount: warningCount,
                alreadyCompleted: true
            )
        }

        GardenOpsLog.swiftData.info(
            "Invoice item link migration start operation=\(operationID.uuidString, privacy: .public) version=\(Self.requiredVersion)"
        )

        // Persist a restorable snapshot before changing links or derived totals.
        let snapshotActor = BackupSnapshotActor(modelContainer: modelContainer)
        let snapshot = try await snapshotActor.makeSnapshot(operationID: operationID)
        let backupData = try DataExportService.makeBackupData(from: snapshot)
        try backupWriter(backupData)

        for (item, linkedJobID) in linksToBackfill {
            item.linkedJobID = linkedJobID
        }
        for (item, job) in relationshipsToRepair {
            item.job = job
        }

        // Reconciliation now consumes only scalar InvoiceItem IDs and therefore
        // cannot dereference a deleted Job backing object.
        InvoiceService.reconcileBilling(jobs: jobs, allInvoices: invoices)

        if settingsRecords.isEmpty {
            modelContext.insert(BusinessSettings(
                invoiceItemLinkMigrationVersion: Self.requiredVersion
            ))
        } else {
            for settings in settingsRecords {
                settings.invoiceItemLinkMigrationVersion = Self.requiredVersion
            }
        }
        try modelContext.save()

        let result = InvoiceItemLinkMigrationResult(
            backfilledCount: linksToBackfill.count,
            repairedRelationshipCount: relationshipsToRepair.count,
            warningCount: warningCount,
            alreadyCompleted: false
        )
        GardenOpsLog.swiftData.info(
            "Invoice item link migration complete operation=\(operationID.uuidString, privacy: .public) backfilled=\(result.backfilledCount) repaired=\(result.repairedRelationshipCount) warnings=\(result.warningCount)"
        )
        return result
    }
}

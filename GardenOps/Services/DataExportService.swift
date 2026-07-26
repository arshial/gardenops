import Foundation

enum DataExportService {
    static func makeBackupData(from snapshot: BackupArchiveDTO) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(snapshot)
    }

    static func makeBackup(from snapshot: BackupArchiveDTO) throws -> URL {
        let data = try makeBackupData(from: snapshot)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("GardenOps-backup-\(safeTimestamp()).json")
        try data.write(to: url, options: .atomic)
        return url
    }

    static func saveAutomaticSafetyBackup(
        _ data: Data,
        deviceId: String = SyncDeviceIdentity.id,
        deviceName: String = SyncDeviceIdentity.name,
        reason: String = "Backup prima della sincronizzazione"
    ) throws {
        let root = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ).appendingPathComponent("GardenOps/SyncBackups", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let stamp = safeTimestamp()
        var backupData = data
        if var payload = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
            payload["backup"] = [
                "backupId": UUID().uuidString,
                "date": ISO8601DateFormatter().string(from: .now),
                "deviceId": deviceId,
                "deviceName": deviceName,
                "reason": reason,
                "recordCounts": recordCounts(from: payload)
            ]
            backupData = try JSONSerialization.data(
                withJSONObject: payload,
                options: [.prettyPrinted, .sortedKeys]
            )
        }
        try backupData.write(
            to: root.appendingPathComponent("backup-\(stamp).json"),
            options: .atomic
        )

        let backups = try FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )
        .filter { $0.pathExtension.lowercased() == "json" }
        .sorted {
            let lhs = try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            let rhs = try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            return (lhs ?? .distantPast) > (rhs ?? .distantPast)
        }
        for oldBackup in backups.dropFirst(20) {
            try? FileManager.default.removeItem(at: oldBackup)
        }
    }

    private static func safeTimestamp() -> String {
        ISO8601DateFormatter().string(from: .now)
            .replacingOccurrences(of: ":", with: "-")
    }

    private static func recordCounts(from payload: [String: Any]) -> [String: Int] {
        var counts: [String: Int] = [:]
        for key in [
            "clients", "workers", "services", "jobs", "clientIncassi", "expenses",
            "invoices", "recurringJobs", "projects", "supplierBills", "equipment",
            "workerPayments", "collaboratorWorkDays", "annualMaintenancePlans",
            "annualMaintenancePlanItems", "contractPricingRules"
        ] {
            counts[key] = (payload[key] as? [Any])?.count ?? 0
        }
        counts["invoicePayments"] = ((payload["invoices"] as? [[String: Any]]) ?? []).reduce(0) {
            $0 + (($1["payments"] as? [Any])?.count ?? 0)
        }
        counts["invoiceItems"] = ((payload["invoices"] as? [[String: Any]]) ?? []).reduce(0) {
            $0 + (($1["items"] as? [Any])?.count ?? 0)
        }
        counts["laborEntries"] = ((payload["jobs"] as? [[String: Any]]) ?? []).reduce(0) {
            $0 + (($1["laborEntries"] as? [Any])?.count ?? 0)
        }
        counts["equipmentUsages"] = ((payload["jobs"] as? [[String: Any]]) ?? []).reduce(0) {
            $0 + (($1["equipmentUsages"] as? [Any])?.count ?? 0)
        }
        return counts
    }
}

import CryptoKit
import Foundation
#if os(iOS)
import UIKit
#endif

enum SyncDeviceIdentity {
    static let id: String = {
        let defaults = UserDefaults.standard
        let key = "gardenops.sync.deviceID"
        if let value = defaults.string(forKey: key) { return value }
        let value = UUID().uuidString
        defaults.set(value, forKey: key)
        return value
    }()

    static let name: String = {
        #if os(iOS)
        String(UIDevice.current.name.prefix(50))
        #else
        String((Host.current().localizedName ?? "Mac").prefix(50))
        #endif
    }()
}

struct SyncDeviceStatus: Codable, Identifiable {
    var id: String { deviceId }
    let deviceId: String
    let deviceName: String
    let lastLocalChangeAt: Date?
    let lastSyncAt: Date?
    let clientCount: Int
    let invoiceCount: Int
    let paymentCount: Int
    let jobCount: Int
}

enum SyncConflictChoice: String, CaseIterable, Identifiable {
    case local
    case remote
    case manual

    var id: String { rawValue }
}

struct SyncConflictResolution {
    let choice: SyncConflictChoice
    let manualRecord: [String: Any]?
}

struct SyncConflict: Identifiable {
    let id: String
    let recordType: String
    let recordName: String
    let localDeviceName: String
    let remoteDeviceName: String
    let localUpdatedAt: Date
    let remoteUpdatedAt: Date
    let reason: String
    let localRecord: [String: Any]
    let remoteRecord: [String: Any]
}

struct SyncPreviewChange: Identifiable {
    let id: String
    let recordType: String
    let recordName: String
}

struct SyncPreviewSummary {
    var additionsToLocal: [SyncPreviewChange] = []
    var additionsToRemote: [SyncPreviewChange] = []
    var updatesToLocal: [SyncPreviewChange] = []
    var updatesToRemote: [SyncPreviewChange] = []
    var deletionsFromLocal: [SyncPreviewChange] = []
    var deletionsFromRemote: [SyncPreviewChange] = []
    var skips = 0
    var conflicts = 0

    var additions: Int { additionsToLocal.count + additionsToRemote.count }
    var updates: Int { updatesToLocal.count + updatesToRemote.count }
    var deletions: Int { deletionsFromLocal.count + deletionsFromRemote.count }

    var hasChanges: Bool {
        additions + updates + deletions + conflicts > 0
    }

    mutating func addToLocal(_ row: [String: Any], spec: RecordSyncService.CollectionSpec) {
        additionsToLocal.append(change(row, spec: spec))
    }

    mutating func addToRemote(_ row: [String: Any], spec: RecordSyncService.CollectionSpec) {
        additionsToRemote.append(change(row, spec: spec))
    }

    mutating func updateLocal(_ row: [String: Any], spec: RecordSyncService.CollectionSpec) {
        updatesToLocal.append(change(row, spec: spec))
    }

    mutating func updateRemote(_ row: [String: Any], spec: RecordSyncService.CollectionSpec) {
        updatesToRemote.append(change(row, spec: spec))
    }

    mutating func deleteLocal(_ row: [String: Any], spec: RecordSyncService.CollectionSpec) {
        deletionsFromLocal.append(change(row, spec: spec))
    }

    mutating func deleteRemote(_ row: [String: Any], spec: RecordSyncService.CollectionSpec) {
        deletionsFromRemote.append(change(row, spec: spec))
    }

    private func change(_ row: [String: Any], spec: RecordSyncService.CollectionSpec) -> SyncPreviewChange {
        let id = row["id"] as? String ?? UUID().uuidString
        return SyncPreviewChange(
            id: "\(spec.type)|\(id)",
            recordType: RecordSyncService.displayType(spec.type),
            recordName: RecordSyncService.displayName(row, fallback: id)
        )
    }
}

struct SyncPreviewSession: Identifiable {
    let id = UUID()
    let remoteDeviceId: String
    let remoteDeviceName: String
    let localArchive: Data
    let remoteArchive: Data
    let summary: SyncPreviewSummary
    let conflicts: [SyncConflict]
}

enum RecordSyncError: LocalizedError {
    case invalidArchive
    case unresolvedConflicts

    var errorDescription: String? {
        switch self {
        case .invalidArchive:
            "L’archivio di sincronizzazione non è valido."
        case .unresolvedConflicts:
            "Scegli quale versione conservare per ogni conflitto."
        }
    }
}

enum RecordSyncService {
    private struct RecordState: Codable {
        var recordType: String
        var recordId: String
        var contentHash: String
        var createdAt: Date
        var updatedAt: Date
        var deviceId: String
        var lastModifiedByDeviceId: String?
        var syncVersion: Int64
        var deletedAt: Date?
        var lastSyncedAt: Date?
        var changeVector: [String: Int64]
    }

    private struct Ledger: Codable {
        var counter: Int64 = 0
        var records: [String: RecordState] = [:]
    }

    struct CollectionSpec {
        let key: String
        let type: String
        let children: [CollectionSpec]
    }

    private enum Selection {
        case local
        case remote
        case conflict
        case skip
        case deleteLocal
        case deleteRemote
    }

    static let metadataKeys: Set<String> = [
        "deviceId", "lastModifiedByDeviceId", "syncVersion", "deletedAt", "lastSyncedAt", "changeVector"
    ]

    static let specs: [CollectionSpec] = [
        .init(key: "clients", type: "client", children: []),
        .init(key: "workers", type: "worker", children: []),
        .init(key: "services", type: "service", children: []),
        .init(key: "jobs", type: "job", children: [
            .init(key: "laborEntries", type: "laborEntry", children: []),
            .init(key: "equipmentUsages", type: "equipmentUsage", children: [])
        ]),
        .init(key: "clientIncassi", type: "clientPayment", children: []),
        .init(key: "expenses", type: "expense", children: []),
        .init(key: "invoices", type: "invoice", children: [
            .init(key: "items", type: "invoiceItem", children: []),
            .init(key: "payments", type: "payment", children: [])
        ]),
        .init(key: "recurringJobs", type: "recurringJob", children: []),
        .init(key: "projects", type: "project", children: [
            .init(key: "items", type: "projectItem", children: []),
            .init(key: "deposits", type: "projectDeposit", children: [])
        ]),
        .init(key: "supplierBills", type: "supplierBill", children: []),
        .init(key: "equipment", type: "equipment", children: []),
        .init(key: "workerPayments", type: "workerPayment", children: []),
        .init(key: "collaboratorWorkDays", type: "collaboratorWorkDay", children: []),
        .init(key: "annualMaintenancePlans", type: "annualPlan", children: []),
        .init(key: "annualMaintenancePlanItems", type: "annualPlanItem", children: []),
        .init(key: "contractPricingRules", type: "contractPricingRule", children: [])
    ]

    static func prepareArchive(
        _ rawData: Data,
        deviceId: String,
        deviceName: String
    ) throws -> Data {
        guard var root = try JSONSerialization.jsonObject(with: rawData) as? [String: Any] else {
            throw RecordSyncError.invalidArchive
        }
        var ledger = loadLedger()
        var seen = Set<String>()
        var latestChange: Date?

        for spec in specs {
            var rows = root[spec.key] as? [[String: Any]] ?? []
            rows = try rows.map {
                try enrich(
                    row: $0,
                    spec: spec,
                    deviceId: deviceId,
                    ledger: &ledger,
                    seen: &seen,
                    latestChange: &latestChange
                )
            }
            root[spec.key] = rows
        }

        if var settings = root["settings"] as? [String: Any], !settings.isEmpty {
            if settings["id"] == nil { settings["id"] = "business-settings" }
            let spec = CollectionSpec(key: "settings", type: "settings", children: [])
            settings = try enrich(
                row: settings,
                spec: spec,
                deviceId: deviceId,
                ledger: &ledger,
                seen: &seen,
                latestChange: &latestChange
            )
            root["settings"] = settings
        }

        let now = Date()
        for key in ledger.records.keys.sorted() where !seen.contains(key) {
            guard var state = ledger.records[key], state.deletedAt == nil else { continue }
            ledger.counter += 1
            state.updatedAt = now
            state.deletedAt = now
            state.lastModifiedByDeviceId = deviceId
            state.syncVersion = ledger.counter
            state.changeVector[deviceId] = ledger.counter
            ledger.records[key] = state
            latestChange = max(latestChange ?? .distantPast, now)
        }

        root["syncProtocolVersion"] = 2
        root["syncDevice"] = [
            "deviceId": deviceId,
            "deviceName": deviceName
        ]
        root["tombstones"] = ledger.records.values
            .filter { $0.deletedAt != nil }
            .map(metadataDictionary)
        root["deviceStatus"] = statusDictionary(
            root: root,
            deviceId: deviceId,
            deviceName: deviceName,
            lastLocalChangeAt: latestChange ?? ledger.records.values.map(\.updatedAt).max(),
            lastSyncAt: UserDefaults.standard.double(forKey: "gardenops.sync.lastDate").nonZeroDate
        )
        try saveLedger(ledger)
        return try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    }

    static func makePreview(
        localData: Data,
        remoteData: Data,
        remoteDeviceId: String,
        remoteDeviceName: String
    ) throws -> SyncPreviewSession {
        guard let local = try JSONSerialization.jsonObject(with: localData) as? [String: Any],
              let remote = try JSONSerialization.jsonObject(with: remoteData) as? [String: Any]
        else { throw RecordSyncError.invalidArchive }

        var summary = SyncPreviewSummary()
        var conflicts: [SyncConflict] = []
        _ = try mergeRoots(
            local: local,
            remote: remote,
            decisions: [:],
            previewOnly: true,
            summary: &summary,
            conflicts: &conflicts,
            remoteDeviceName: remoteDeviceName
        )
        summary.conflicts = conflicts.count
        return SyncPreviewSession(
            remoteDeviceId: remoteDeviceId,
            remoteDeviceName: remoteDeviceName,
            localArchive: localData,
            remoteArchive: remoteData,
            summary: summary,
            conflicts: conflicts
        )
    }

    static func mergedArchive(
        for session: SyncPreviewSession,
        decisions: [String: SyncConflictResolution]
    ) throws -> Data {
        guard session.conflicts.allSatisfy({ decisions[$0.id] != nil }) else {
            throw RecordSyncError.unresolvedConflicts
        }
        guard let local = try JSONSerialization.jsonObject(with: session.localArchive) as? [String: Any],
              let remote = try JSONSerialization.jsonObject(with: session.remoteArchive) as? [String: Any]
        else { throw RecordSyncError.invalidArchive }
        var summary = SyncPreviewSummary()
        var conflicts: [SyncConflict] = []
        var merged = try mergeRoots(
            local: local,
            remote: remote,
            decisions: decisions,
            previewOnly: false,
            summary: &summary,
            conflicts: &conflicts,
            remoteDeviceName: session.remoteDeviceName
        )
        merged["exportedAt"] = ISO8601DateFormatter().string(from: .now)
        return try JSONSerialization.data(withJSONObject: merged, options: [.prettyPrinted, .sortedKeys])
    }

    static func automaticConflictResolutions(
        for session: SyncPreviewSession
    ) -> [String: SyncConflictResolution] {
        Dictionary(uniqueKeysWithValues: session.conflicts.map { conflict in
            let choice: SyncConflictChoice
            if conflict.localUpdatedAt > conflict.remoteUpdatedAt {
                choice = .local
            } else if conflict.remoteUpdatedAt > conflict.localUpdatedAt {
                choice = .remote
            } else {
                let localKey = canonicalRecordKey(conflict.localRecord)
                let remoteKey = canonicalRecordKey(conflict.remoteRecord)
                choice = localKey >= remoteKey ? .local : .remote
            }
            return (
                conflict.id,
                SyncConflictResolution(choice: choice, manualRecord: nil)
            )
        })
    }

    static func acceptMergedArchive(_ data: Data) throws {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw RecordSyncError.invalidArchive
        }
        var ledger = loadLedger()
        var seen = Set<String>()
        for spec in specs {
            for row in root[spec.key] as? [[String: Any]] ?? [] {
                accept(row: row, spec: spec, ledger: &ledger, seen: &seen)
            }
        }
        if let settings = root["settings"] as? [String: Any], !settings.isEmpty {
            accept(
                row: settings,
                spec: .init(key: "settings", type: "settings", children: []),
                ledger: &ledger,
                seen: &seen
            )
        }
        for row in root["tombstones"] as? [[String: Any]] ?? [] {
            guard let state = state(from: row) else { continue }
            ledger.records[stateKey(type: state.recordType, id: state.recordId)] = state
            ledger.counter = max(ledger.counter, state.changeVector[SyncDeviceIdentity.id] ?? 0)
        }
        let syncedAt = Date()
        for key in ledger.records.keys {
            ledger.records[key]?.lastSyncedAt = syncedAt
        }
        try saveLedger(ledger)
    }

    static func deviceStatus(from archive: Data) -> SyncDeviceStatus? {
        guard let root = try? JSONSerialization.jsonObject(with: archive) as? [String: Any],
              let row = root["deviceStatus"] as? [String: Any]
        else { return nil }
        return decodeStatus(row)
    }

    static var lastLocalChangeAt: Date? {
        loadLedger().records.values
            .filter { ($0.lastModifiedByDeviceId ?? $0.deviceId) == SyncDeviceIdentity.id }
            .map(\.updatedAt)
            .max()
    }

    private static func enrich(
        row original: [String: Any],
        spec: CollectionSpec,
        deviceId: String,
        ledger: inout Ledger,
        seen: inout Set<String>,
        latestChange: inout Date?
    ) throws -> [String: Any] {
        var row = original
        guard let id = row["id"] as? String, !id.isEmpty else { return row }
        let key = stateKey(type: spec.type, id: id)
        seen.insert(key)

        for child in spec.children {
            row[child.key] = try (row[child.key] as? [[String: Any]] ?? []).map {
                try enrich(
                    row: $0,
                    spec: child,
                    deviceId: deviceId,
                    ledger: &ledger,
                    seen: &seen,
                    latestChange: &latestChange
                )
            }
        }

        let hash = try contentHash(row, childKeys: Set(spec.children.map(\.key)))
        let now = Date()
        var state = ledger.records[key]
        if state == nil || state?.contentHash != hash || state?.deletedAt != nil {
            ledger.counter += 1
            let created = state?.createdAt
                ?? parseDate(row["createdAt"])
                ?? now
            var vector = state?.changeVector ?? [:]
            vector[deviceId] = ledger.counter
            state = RecordState(
                recordType: spec.type,
                recordId: id,
                contentHash: hash,
                createdAt: created,
                updatedAt: now,
                deviceId: state?.deviceId
                    ?? row["deviceId"] as? String
                    ?? deviceId,
                lastModifiedByDeviceId: deviceId,
                syncVersion: ledger.counter,
                deletedAt: nil,
                lastSyncedAt: state?.lastSyncedAt,
                changeVector: vector
            )
            latestChange = max(latestChange ?? .distantPast, now)
        }
        guard let state else { return row }
        ledger.records[key] = state
        apply(state, to: &row)
        return row
    }

    private static func mergeRoots(
        local: [String: Any],
        remote: [String: Any],
        decisions: [String: SyncConflictResolution],
        previewOnly: Bool,
        summary: inout SyncPreviewSummary,
        conflicts: inout [SyncConflict],
        remoteDeviceName: String
    ) throws -> [String: Any] {
        var merged = local
        let localTombstones = tombstoneMap(local)
        let remoteTombstones = tombstoneMap(remote)
        var mergedTombstones = localTombstones
        remoteTombstones.forEach { key, value in
            if let current = mergedTombstones[key] {
                mergedTombstones[key] = newerMetadata(current, value)
            } else {
                mergedTombstones[key] = value
            }
        }

        for spec in specs {
            merged[spec.key] = try mergeRows(
                local[spec.key] as? [[String: Any]] ?? [],
                remote[spec.key] as? [[String: Any]] ?? [],
                spec: spec,
                localTombstones: localTombstones,
                remoteTombstones: remoteTombstones,
                decisions: decisions,
                summary: &summary,
                conflicts: &conflicts,
                remoteDeviceName: remoteDeviceName
            )
        }

        let settingsSpec = CollectionSpec(key: "settings", type: "settings", children: [])
        let localSettings = local["settings"] as? [String: Any]
        let remoteSettings = remote["settings"] as? [String: Any]
        if localSettings != nil || remoteSettings != nil {
            let rows = try mergeRows(
                localSettings.map { [$0] } ?? [],
                remoteSettings.map { [$0] } ?? [],
                spec: settingsSpec,
                localTombstones: localTombstones,
                remoteTombstones: remoteTombstones,
                decisions: decisions,
                summary: &summary,
                conflicts: &conflicts,
                remoteDeviceName: remoteDeviceName
            )
            merged["settings"] = rows.first ?? [:]
        }

        var activeKeys = Set<String>()
        for spec in specs {
            collectActiveKeys(
                rows: merged[spec.key] as? [[String: Any]] ?? [],
                spec: spec,
                into: &activeKeys
            )
        }
        if let row = merged["settings"] as? [String: Any],
           let id = row["id"] as? String {
            activeKeys.insert(stateKey(type: "settings", id: id))
        }
        for key in activeKeys { mergedTombstones.removeValue(forKey: key) }
        merged["tombstones"] = Array(mergedTombstones.values)
        merged["syncProtocolVersion"] = 2
        if !previewOnly {
            merged["syncDevice"] = [
                "deviceId": SyncDeviceIdentity.id,
                "deviceName": SyncDeviceIdentity.name
            ]
        }
        return merged
    }

    private static func mergeRows(
        _ localRows: [[String: Any]],
        _ remoteRows: [[String: Any]],
        spec: CollectionSpec,
        localTombstones: [String: [String: Any]],
        remoteTombstones: [String: [String: Any]],
        decisions: [String: SyncConflictResolution],
        summary: inout SyncPreviewSummary,
        conflicts: inout [SyncConflict],
        remoteDeviceName: String
    ) throws -> [[String: Any]] {
        let localMap = Dictionary(uniqueKeysWithValues: localRows.compactMap { row in
            (row["id"] as? String).map { ($0, row) }
        })
        let remoteMap = Dictionary(uniqueKeysWithValues: remoteRows.compactMap { row in
            (row["id"] as? String).map { ($0, row) }
        })
        var result: [[String: Any]] = []

        for id in Set(localMap.keys).union(remoteMap.keys).sorted() {
            let key = stateKey(type: spec.type, id: id)
            let local = localMap[id]
            let remote = remoteMap[id]
            let localDelete = localTombstones[key]
            let remoteDelete = remoteTombstones[key]

            if local == nil, let remote {
                if let localDelete {
                    let selection = choose(local: localDelete, remote: remote, localIsDelete: true, remoteIsDelete: false)
                    if selection == .deleteLocal {
                        summary.deleteRemote(remote, spec: spec)
                        continue
                    }
                    if selection == .conflict {
                        appendConflict(
                            key: key, spec: spec, local: localDelete, remote: remote,
                            remoteDeviceName: remoteDeviceName, decisions: decisions,
                            conflicts: &conflicts
                        )
                        if decisions[key]?.choice == .local { continue }
                    }
                }
                summary.addToLocal(remote, spec: spec)
                result.append(decisions[key]?.manualRecord ?? remote)
                continue
            }

            if remote == nil, let local {
                if let remoteDelete {
                    let selection = choose(local: local, remote: remoteDelete, localIsDelete: false, remoteIsDelete: true)
                    if selection == .deleteRemote {
                        summary.deleteLocal(local, spec: spec)
                        continue
                    }
                    if selection == .conflict {
                        appendConflict(
                            key: key, spec: spec, local: local, remote: remoteDelete,
                            remoteDeviceName: remoteDeviceName, decisions: decisions,
                            conflicts: &conflicts
                        )
                        if decisions[key]?.choice == .remote {
                            summary.deleteLocal(local, spec: spec)
                            continue
                        }
                    }
                }
                summary.addToRemote(local, spec: spec)
                result.append(decisions[key]?.manualRecord ?? local)
                continue
            }

            guard let local, let remote else { continue }
            let selection = choose(
                local: local,
                remote: remote,
                localIsDelete: false,
                remoteIsDelete: false,
                childKeys: Set(spec.children.map(\.key))
            )
            var selected: [String: Any]
            switch selection {
            case .skip:
                summary.skips += 1
                selected = mergeEquivalentMetadata(local, remote)
            case .local:
                summary.updateRemote(local, spec: spec)
                selected = local
            case .remote:
                summary.updateLocal(remote, spec: spec)
                selected = remote
            case .conflict:
                appendConflict(
                    key: key, spec: spec, local: local, remote: remote,
                    remoteDeviceName: remoteDeviceName, decisions: decisions,
                    conflicts: &conflicts
                )
                if decisions[key]?.choice == .manual, let manual = decisions[key]?.manualRecord {
                    selected = resolvedConflictMetadata(selected: manual, other: local, additionalOther: remote)
                } else if decisions[key]?.choice == .remote {
                    selected = resolvedConflictMetadata(selected: remote, other: local)
                } else {
                    selected = resolvedConflictMetadata(selected: local, other: remote)
                }
            case .deleteLocal, .deleteRemote:
                continue
            }

            for child in spec.children {
                selected[child.key] = try mergeRows(
                    local[child.key] as? [[String: Any]] ?? [],
                    remote[child.key] as? [[String: Any]] ?? [],
                    spec: child,
                    localTombstones: localTombstones,
                    remoteTombstones: remoteTombstones,
                    decisions: decisions,
                    summary: &summary,
                    conflicts: &conflicts,
                    remoteDeviceName: remoteDeviceName
                )
            }
            result.append(selected)
        }
        return result
    }

    private static func choose(
        local: [String: Any],
        remote: [String: Any],
        localIsDelete: Bool,
        remoteIsDelete: Bool,
        childKeys: Set<String> = []
    ) -> Selection {
        if !localIsDelete, !remoteIsDelete,
           (try? contentHash(local, childKeys: childKeys)) == (try? contentHash(remote, childKeys: childKeys)) {
            return .skip
        }
        let localVector = vector(local)
        let remoteVector = vector(remote)
        if dominates(localVector, remoteVector) {
            return localIsDelete ? .deleteLocal : .local
        }
        if dominates(remoteVector, localVector) {
            return remoteIsDelete ? .deleteRemote : .remote
        }
        if localVector == remoteVector {
            let localDate = parseDate(local[localIsDelete ? "deletedAt" : "updatedAt"]) ?? .distantPast
            let remoteDate = parseDate(remote[remoteIsDelete ? "deletedAt" : "updatedAt"]) ?? .distantPast
            if abs(localDate.timeIntervalSince(remoteDate)) > 60 * 60 * 24 * 30 {
                return .conflict
            }
            if localDate == remoteDate { return .conflict }
            if localDate > remoteDate {
                return localIsDelete ? .deleteLocal : .local
            }
            return remoteIsDelete ? .deleteRemote : .remote
        }
        return .conflict
    }

    private static func dominates(_ lhs: [String: Int64], _ rhs: [String: Int64]) -> Bool {
        guard !lhs.isEmpty || !rhs.isEmpty else { return false }
        var strictlyGreater = false
        for device in Set(lhs.keys).union(rhs.keys) {
            let left = lhs[device] ?? 0
            let right = rhs[device] ?? 0
            if left < right { return false }
            if left > right { strictlyGreater = true }
        }
        return strictlyGreater
    }

    private static func appendConflict(
        key: String,
        spec: CollectionSpec,
        local: [String: Any],
        remote: [String: Any],
        remoteDeviceName: String,
        decisions: [String: SyncConflictResolution],
        conflicts: inout [SyncConflict]
    ) {
        guard decisions[key] == nil, !conflicts.contains(where: { $0.id == key }) else { return }
        let localModifier = local["lastModifiedByDeviceId"] as? String
            ?? local["deviceId"] as? String
        conflicts.append(SyncConflict(
            id: key,
            recordType: displayType(spec.type),
            recordName: displayName(local, fallback: displayName(remote, fallback: key)),
            localDeviceName: localModifier == SyncDeviceIdentity.id
                ? SyncDeviceIdentity.name
                : (localModifier ?? "Questo dispositivo"),
            remoteDeviceName: remoteDeviceName,
            localUpdatedAt: parseDate(local["deletedAt"]) ?? parseDate(local["updatedAt"]) ?? .distantPast,
            remoteUpdatedAt: parseDate(remote["deletedAt"]) ?? parseDate(remote["updatedAt"]) ?? .distantPast,
            reason: "Questo \(displayType(spec.type).lowercased()) è stato modificato su entrambi i dispositivi.",
            localRecord: local,
            remoteRecord: remote
        ))
    }

    private static func accept(
        row: [String: Any],
        spec: CollectionSpec,
        ledger: inout Ledger,
        seen: inout Set<String>
    ) {
        guard let state = state(from: row) else { return }
        let key = stateKey(type: spec.type, id: state.recordId)
        ledger.records[key] = state
        seen.insert(key)
        ledger.counter = max(ledger.counter, state.changeVector[SyncDeviceIdentity.id] ?? 0)
        for child in spec.children {
            for childRow in row[child.key] as? [[String: Any]] ?? [] {
                accept(row: childRow, spec: child, ledger: &ledger, seen: &seen)
            }
        }
    }

    private static func collectActiveKeys(
        rows: [[String: Any]],
        spec: CollectionSpec,
        into keys: inout Set<String>
    ) {
        for row in rows {
            if let id = row["id"] as? String {
                keys.insert(stateKey(type: spec.type, id: id))
            }
            for child in spec.children {
                collectActiveKeys(
                    rows: row[child.key] as? [[String: Any]] ?? [],
                    spec: child,
                    into: &keys
                )
            }
        }
    }

    private static func state(from row: [String: Any]) -> RecordState? {
        guard let id = row["id"] as? String,
              let type = row["recordType"] as? String ?? row["_recordType"] as? String,
              let created = parseDate(row["createdAt"]),
              let updated = parseDate(row["updatedAt"])
        else { return nil }
        return RecordState(
            recordType: type,
            recordId: id,
            contentHash: row["contentHash"] as? String ?? "",
            createdAt: created,
            updatedAt: updated,
            deviceId: row["deviceId"] as? String ?? "",
            lastModifiedByDeviceId: row["lastModifiedByDeviceId"] as? String
                ?? row["deviceId"] as? String,
            syncVersion: (row["syncVersion"] as? NSNumber)?.int64Value ?? 0,
            deletedAt: parseDate(row["deletedAt"]),
            lastSyncedAt: parseDate(row["lastSyncedAt"]),
            changeVector: vector(row)
        )
    }

    private static func apply(_ state: RecordState, to row: inout [String: Any]) {
        row["createdAt"] = iso(state.createdAt)
        row["updatedAt"] = iso(state.updatedAt)
        row["deviceId"] = state.deviceId
        row["lastModifiedByDeviceId"] = state.lastModifiedByDeviceId ?? state.deviceId
        row["syncVersion"] = state.syncVersion
        row["changeVector"] = state.changeVector
        row["_recordType"] = state.recordType
        row["contentHash"] = state.contentHash
        if let date = state.deletedAt { row["deletedAt"] = iso(date) }
        if let date = state.lastSyncedAt { row["lastSyncedAt"] = iso(date) }
    }

    private static func metadataDictionary(_ state: RecordState) -> [String: Any] {
        var row: [String: Any] = [
            "id": state.recordId,
            "recordType": state.recordType,
            "contentHash": state.contentHash,
            "createdAt": iso(state.createdAt),
            "updatedAt": iso(state.updatedAt),
            "deviceId": state.deviceId,
            "lastModifiedByDeviceId": state.lastModifiedByDeviceId ?? state.deviceId,
            "syncVersion": state.syncVersion,
            "changeVector": state.changeVector
        ]
        if let value = state.deletedAt { row["deletedAt"] = iso(value) }
        if let value = state.lastSyncedAt { row["lastSyncedAt"] = iso(value) }
        return row
    }

    private static func tombstoneMap(_ root: [String: Any]) -> [String: [String: Any]] {
        Dictionary(uniqueKeysWithValues: (root["tombstones"] as? [[String: Any]] ?? []).compactMap { row in
            guard let type = row["recordType"] as? String, let id = row["id"] as? String else { return nil }
            return (stateKey(type: type, id: id), row)
        })
    }

    private static func newerMetadata(_ lhs: [String: Any], _ rhs: [String: Any]) -> [String: Any] {
        let selection = choose(local: lhs, remote: rhs, localIsDelete: true, remoteIsDelete: true)
        return selection == .deleteRemote ? rhs : lhs
    }

    private static func mergeEquivalentMetadata(
        _ lhs: [String: Any],
        _ rhs: [String: Any]
    ) -> [String: Any] {
        var merged = lhs
        var combined = vector(lhs)
        vector(rhs).forEach { combined[$0.key] = max(combined[$0.key] ?? 0, $0.value) }
        merged["changeVector"] = combined
        if let localDate = parseDate(lhs["updatedAt"]),
           let remoteDate = parseDate(rhs["updatedAt"]),
           remoteDate > localDate {
            for key in metadataKeys.union(["updatedAt", "createdAt"]) {
                if let value = rhs[key] { merged[key] = value }
            }
        }
        return merged
    }

    private static func resolvedConflictMetadata(
        selected: [String: Any],
        other: [String: Any],
        additionalOther: [String: Any]? = nil
    ) -> [String: Any] {
        var resolved = selected
        var combined = vector(selected)
        vector(other).forEach { combined[$0.key] = max(combined[$0.key] ?? 0, $0.value) }
        if let additionalOther {
            vector(additionalOther).forEach { combined[$0.key] = max(combined[$0.key] ?? 0, $0.value) }
        }
        let next = max(combined[SyncDeviceIdentity.id] ?? 0, combined.values.max() ?? 0) + 1
        combined[SyncDeviceIdentity.id] = next
        resolved["changeVector"] = combined
        if resolved["deviceId"] == nil {
            resolved["deviceId"] = selected["deviceId"] ?? SyncDeviceIdentity.id
        }
        resolved["lastModifiedByDeviceId"] = SyncDeviceIdentity.id
        resolved["syncVersion"] = next
        resolved["updatedAt"] = iso(.now)
        resolved.removeValue(forKey: "deletedAt")
        return resolved
    }

    private static func contentHash(_ row: [String: Any], childKeys: Set<String>) throws -> String {
        var copy = row
        for key in metadataKeys.union([
            "_recordType", "contentHash", "recordType", "createdAt", "updatedAt"
        ]) {
            copy.removeValue(forKey: key)
        }
        for key in childKeys { copy.removeValue(forKey: key) }
        let data = try JSONSerialization.data(withJSONObject: copy, options: [.sortedKeys])
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func canonicalRecordKey(_ row: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]) else {
            return ""
        }
        return data.base64EncodedString()
    }

    private static func vector(_ row: [String: Any]) -> [String: Int64] {
        guard let raw = row["changeVector"] as? [String: Any] else {
            if let device = row["lastModifiedByDeviceId"] as? String ?? row["deviceId"] as? String {
                let version = (row["syncVersion"] as? NSNumber)?.int64Value ?? 0
                return version > 0 ? [device: version] : [:]
            }
            return [:]
        }
        return raw.reduce(into: [:]) { result, item in
            if let number = item.value as? NSNumber { result[item.key] = number.int64Value }
            else if let number = item.value as? Int64 { result[item.key] = number }
        }
    }

    static func displayName(_ row: [String: Any], fallback: String) -> String {
        for key in ["name", "title", "documentNumber", "description", "supplier"] {
            if let value = row[key] as? String, !value.isEmpty { return value }
        }
        return fallback
    }

    static func displayType(_ type: String) -> String {
        [
            "client": "Cliente", "worker": "Collaboratore", "service": "Servizio",
            "job": "Intervento", "clientPayment": "Incasso", "expense": "Spesa/materiale",
            "invoice": "Documento", "payment": "Pagamento", "laborEntry": "Lavoro collaboratore",
            "workerPayment": "Pagamento collaboratore", "equipment": "Attrezzatura",
            "equipmentUsage": "Utilizzo attrezzatura", "settings": "Impostazioni"
        ][type] ?? type
    }

    private static func statusDictionary(
        root: [String: Any],
        deviceId: String,
        deviceName: String,
        lastLocalChangeAt: Date?,
        lastSyncAt: Date?
    ) -> [String: Any] {
        let paymentCount = (root["clientIncassi"] as? [Any])?.count ?? 0
            + ((root["invoices"] as? [[String: Any]]) ?? []).reduce(0) {
                $0 + (($1["payments"] as? [Any])?.count ?? 0)
            }
        var result: [String: Any] = [
            "deviceId": deviceId,
            "deviceName": deviceName,
            "clientCount": (root["clients"] as? [Any])?.count ?? 0,
            "invoiceCount": (root["invoices"] as? [Any])?.count ?? 0,
            "paymentCount": paymentCount,
            "jobCount": (root["jobs"] as? [Any])?.count ?? 0
        ]
        if let value = lastLocalChangeAt { result["lastLocalChangeAt"] = iso(value) }
        if let value = lastSyncAt { result["lastSyncAt"] = iso(value) }
        return result
    }

    private static func decodeStatus(_ row: [String: Any]) -> SyncDeviceStatus? {
        guard let id = row["deviceId"] as? String, let name = row["deviceName"] as? String else { return nil }
        return SyncDeviceStatus(
            deviceId: id,
            deviceName: name,
            lastLocalChangeAt: parseDate(row["lastLocalChangeAt"]),
            lastSyncAt: parseDate(row["lastSyncAt"]),
            clientCount: (row["clientCount"] as? NSNumber)?.intValue ?? 0,
            invoiceCount: (row["invoiceCount"] as? NSNumber)?.intValue ?? 0,
            paymentCount: (row["paymentCount"] as? NSNumber)?.intValue ?? 0,
            jobCount: (row["jobCount"] as? NSNumber)?.intValue ?? 0
        )
    }

    private static func stateKey(type: String, id: String) -> String { "\(type)|\(id)" }
    private static func iso(_ date: Date) -> String { ISO8601DateFormatter().string(from: date) }
    private static func parseDate(_ value: Any?) -> Date? {
        guard let string = value as? String, !string.isEmpty else { return nil }
        return ISO8601DateFormatter().date(from: string)
    }

    private static func ledgerURL() throws -> URL {
        let root = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ).appendingPathComponent("GardenOps", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root.appendingPathComponent("record-sync-ledger.json")
    }

    private static func loadLedger() -> Ledger {
        guard let url = try? ledgerURL(),
              let data = try? Data(contentsOf: url),
              let ledger = try? ledgerDecoder().decode(Ledger.self, from: data)
        else { return Ledger() }
        return ledger
    }

    private static func ledgerDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    private static func saveLedger(_ ledger: Ledger) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(ledger).write(to: ledgerURL(), options: .atomic)
    }
}

private extension Double {
    var nonZeroDate: Date? { self > 0 ? Date(timeIntervalSince1970: self) : nil }
}

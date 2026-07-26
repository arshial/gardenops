import Foundation
import os
import SwiftUI

enum GardenOpsLog {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "GardenOps"

    static let sync = Logger(subsystem: subsystem, category: "Sync")
    static let snapshot = Logger(subsystem: subsystem, category: "Snapshot")
    static let importData = Logger(subsystem: subsystem, category: "Import")
    static let swiftData = Logger(subsystem: subsystem, category: "SwiftData")
}

@MainActor
final class ArchiveOperationCoordinator: ObservableObject {
    enum Operation: String {
        case synchronization
        case export
        case importData
        case destructiveRestore
    }

    static let shared = ArchiveOperationCoordinator()

    @Published private(set) var activeOperation: Operation?
    @Published private(set) var operationID: UUID?

    var isBusy: Bool { activeOperation != nil }
    var isSynchronizing: Bool { activeOperation == .synchronization }
    var isImportOrRestoreActive: Bool {
        activeOperation == .importData || activeOperation == .destructiveRestore
    }

    func begin(_ operation: Operation) -> UUID? {
        guard activeOperation == nil else { return nil }
        let id = UUID()
        activeOperation = operation
        operationID = id
        return id
    }

    func finish(_ id: UUID) {
        guard operationID == id else { return }
        activeOperation = nil
        operationID = nil
    }

    private init() {}
}

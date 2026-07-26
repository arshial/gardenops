import Foundation
import SwiftData

@MainActor
enum NumbersImportService {
    static func importDocument(at url: URL, context: ModelContext) async throws -> LegacyImportResult {
        #if os(macOS)
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let output = FileManager.default.temporaryDirectory
            .appendingPathComponent("GardenOps-Numbers-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: output) }
        let script = """
        with timeout of 300 seconds
            tell application id "com.apple.iWork.Numbers"
                set sourceDocument to open POSIX file "\(escaped(url.path))"
                export sourceDocument to POSIX file "\(escaped(output.path))" as CSV
                close sourceDocument saving no
            end tell
        end timeout
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        let errorPipe = Pipe()
        process.standardError = errorPipe
        let terminationStatus = try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { completedProcess in
                continuation.resume(returning: completedProcess.terminationStatus)
            }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
        guard terminationStatus == 0 else {
            let message = String(data: errorPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "Esportazione Numbers non riuscita."
            throw NSError(domain: "GardenOps.NumbersImport", code: Int(terminationStatus), userInfo: [NSLocalizedDescriptionKey: message])
        }

        let csvFiles = try FileManager.default.subpathsOfDirectory(atPath: output.path)
            .filter { $0.lowercased().hasSuffix(".csv") }
            .map { output.appendingPathComponent($0) }
        guard !csvFiles.isEmpty else {
            throw NSError(domain: "GardenOps.NumbersImport", code: 1, userInfo: [NSLocalizedDescriptionKey: "Numbers non ha prodotto fogli CSV leggibili."])
        }
        var total = LegacyImportResult()
        for csv in csvFiles {
            let result = try LegacyCSVImportService.importFile(at: csv, context: context)
            total.clients += result.clients
            total.jobs += result.jobs
            total.invoices += result.invoices
        }
        return total
        #else
        throw NSError(domain: "GardenOps.NumbersImport", code: 2, userInfo: [NSLocalizedDescriptionKey: "L’importazione diretta dei file Numbers è disponibile su Mac. Su iPhone/iPad esporta i fogli come CSV."])
        #endif
    }

    private static func escaped(_ value: String) -> String {
        value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }
}

import Foundation
import SwiftData

struct LegacyImportResult {
    var clients = 0
    var jobs = 0
    var invoices = 0

    var message: String {
        "Importati \(clients) clienti, \(jobs) interventi e \(invoices) fatture."
    }
}

@MainActor
enum LegacyCSVImportService {
    static func importFile(at url: URL, context: ModelContext) throws -> LegacyImportResult {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }

        let text = try readTextFile(at: url)
        let rows = parseCSV(text, delimiter: detectDelimiter(in: text))
        guard let header = rows.first else { return LegacyImportResult() }
        let normalizedHeader = header.map(normalize)
        let records = rows.dropFirst().filter { $0.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) }

        var clients = try context.fetch(FetchDescriptor<Client>())
        var invoices = try context.fetch(FetchDescriptor<Invoice>())
        var result = LegacyImportResult()

        func value(_ row: [String], names: [String]) -> String {
            guard let index = normalizedHeader.firstIndex(where: { names.contains($0) }), index < row.count else { return "" }
            return row[index].trimmingCharacters(in: .whitespacesAndNewlines)
        }

        func client(named name: String) -> Client? {
            let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { return nil }
            if let existing = clients.first(where: { $0.name.compare(clean, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) {
                return existing
            }
            let newClient = Client(name: clean)
            context.insert(newClient)
            clients.append(newClient)
            result.clients += 1
            return newClient
        }

        if normalizedHeader.contains("CLIENTI") || (normalizedHeader.contains("CLIENTE") && normalizedHeader.contains("TELEFONO")) {
            for row in records {
                let name = value(row, names: ["CLIENTI", "CLIENTE"])
                guard let item = client(named: name) else { continue }
                item.notes = value(row, names: ["NOTE", "NOTA"])
                item.phone = value(row, names: ["TELEFONO", "TEL"])
                item.address = value(row, names: ["INDIRIZZO"])
                item.email = value(row, names: ["EMAIL", "E-MAIL"])
            }
        } else if normalizedHeader.contains("IMPONIBILE") || normalizedHeader.contains("FATTURE") {
            for row in records {
                let clientName = value(row, names: ["CLIENTE", "CLIENTI"])
                guard let linkedClient = client(named: clientName),
                      let amount = parseDecimal(value(row, names: ["IMPONIBILE", "FATTURE", "IMPORTO"])),
                      amount != 0
                else { continue }
                let issued = parseDate(value(row, names: ["DATA"])) ?? .now
                let year = Calendar.current.component(.year, from: issued)
                let invoice = Invoice(
                    invoiceNumber: InvoiceService.nextNumber(for: year, invoices: invoices),
                    year: year,
                    client: linkedClient,
                    dateIssued: issued,
                    dueDate: Calendar.current.date(byAdding: .day, value: 30, to: issued) ?? issued,
                    status: .issued,
                    notes: value(row, names: ["DESCRIZIONE", "DESCRIIONE", "OGGETTO"]),
                    items: [InvoiceItem(title: value(row, names: ["DESCRIZIONE", "DESCRIIONE", "OGGETTO"]).nilIfEmpty ?? "Lavori", unitPrice: amount)]
                )
                if let paidDate = parseDate(value(row, names: ["PAGATA IL", "PAGATO IL"])) {
                    let payment = Payment(invoice: invoice, client: linkedClient, date: paidDate, amount: InvoiceService.total(invoice), method: .bankTransfer, notes: "Importato da archivio")
                    context.insert(payment)
                    invoice.payments.append(payment)
                    invoice.status = .paid
                }
                context.insert(invoice)
                invoices.append(invoice)
                result.invoices += 1
            }
        } else if normalizedHeader.contains("LAVORO") || normalizedHeader.contains("DESCRIZIONE") {
            for row in records {
                let clientName = value(row, names: ["CLIENTE", "CLIENTI"])
                let title = value(row, names: ["LAVORO", "DESCRIZIONE", "OGGETTO"])
                guard let linkedClient = client(named: clientName) else { continue }
                let job = Job(
                    client: linkedClient,
                    date: parseDate(value(row, names: ["DATA"])) ?? .now,
                    title: title.isEmpty ? linkedClient.name : title,
                    status: .completed,
                    notes: "Importato da archivio CSV"
                )
                context.insert(job)
                result.jobs += 1
            }
        } else {
            throw NSError(
                domain: "GardenOps.LegacyCSVImport",
                code: 1,
                userInfo: [
                    NSLocalizedDescriptionKey: "Il CSV non contiene colonne riconosciute. Esporta un foglio Clienti, Lavori o Fatture mantenendo la riga delle intestazioni."
                ]
            )
        }

        try context.save()
        return result
    }

    private static func normalize(_ value: String) -> String {
        value.replacingOccurrences(of: "\u{feff}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .uppercased()
    }

    private static func parseDecimal(_ input: String) -> Decimal? {
        let clean = input
            .replacingOccurrences(of: "€", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ".", with: "")
            .replacingOccurrences(of: ",", with: ".")
        return Decimal(string: clean, locale: Locale(identifier: "en_US_POSIX"))
    }

    private static func parseDate(_ input: String) -> Date? {
        guard !input.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.locale = AppFormat.italianLocale
        for format in ["d/M/yyyy", "dd/MM/yy", "d/M/yy", "d MMM yyyy", "d MMMM yyyy"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: input) { return date }
        }
        return nil
    }

    private static func readTextFile(at url: URL) throws -> String {
        if let text = try? String(contentsOf: url, encoding: .utf8) {
            return text
        }
        if let text = try? String(contentsOf: url, encoding: .utf16) {
            return text
        }
        if let text = try? String(contentsOf: url, encoding: .isoLatin1) {
            return text
        }
        return try String(contentsOf: url)
    }

    private static func detectDelimiter(in text: String) -> Character {
        let candidates: [Character] = [";", ",", "\t"]
        var counts = Dictionary(uniqueKeysWithValues: candidates.map { ($0, 0) })
        var quoted = false
        var index = text.startIndex

        while index < text.endIndex {
            let character = text[index]
            if character == "\"" {
                let next = text.index(after: index)
                if quoted, next < text.endIndex, text[next] == "\"" {
                    index = next
                } else {
                    quoted.toggle()
                }
            } else if !quoted, character == "\n" || character == "\r" {
                break
            } else if !quoted, candidates.contains(character) {
                counts[character, default: 0] += 1
            }
            index = text.index(after: index)
        }

        return counts.max { lhs, rhs in
            if lhs.value == rhs.value {
                return candidates.firstIndex(of: lhs.key)! > candidates.firstIndex(of: rhs.key)!
            }
            return lhs.value < rhs.value
        }?.key ?? ","
    }

    private static func parseCSV(_ text: String, delimiter: Character) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        var index = text.startIndex

        while index < text.endIndex {
            let character = text[index]
            if character == "\"" {
                let next = text.index(after: index)
                if quoted, next < text.endIndex, text[next] == "\"" {
                    field.append("\"")
                    index = next
                } else {
                    quoted.toggle()
                }
            } else if character == delimiter && !quoted {
                row.append(field)
                field = ""
            } else if (character == "\n" || character == "\r") && !quoted {
                if character == "\r" {
                    let next = text.index(after: index)
                    if next < text.endIndex, text[next] == "\n" { index = next }
                }
                row.append(field)
                rows.append(row)
                row = []
                field = ""
            } else {
                field.append(character)
            }
            index = text.index(after: index)
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            rows.append(row)
        }
        return rows
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

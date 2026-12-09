import Foundation

enum RecordOrdering {
    private static let italian = Locale(identifier: "it_IT")

    enum InvoiceDirection: String, CaseIterable, Identifiable {
        case descending
        case ascending

        var id: String { rawValue }

        var label: String {
            switch self {
            case .descending: "Numero decrescente"
            case .ascending: "Numero crescente"
            }
        }
    }

    struct InvoiceKey {
        let year: Int
        let sequence: Int
        let displayNumber: String
        let issuedOn: Date
        let id: UUID

        init(year: Int, storedSequence: Int, displayNumber: String, issuedOn: Date, id: UUID) {
            self.year = year
            self.displayNumber = displayNumber
            self.issuedOn = issuedOn
            self.id = id

            let numberGroups = displayNumber.split { !$0.isNumber }
            // The generated format is year/sequence. Also handle manual sequence/year
            // and letter prefixes without treating the year as the sequence.
            let parts = numberGroups.map { Int($0) }
            if parts.count > 1, (parts.last ?? nil) == year, (parts.first ?? nil) != year {
                sequence = parts.dropLast().last.flatMap { $0 } ?? storedSequence
            } else {
                sequence = parts.last.flatMap { $0 } ?? storedSequence
            }
        }

        func precedes(_ other: InvoiceKey, direction: InvoiceDirection) -> Bool {
            if year != other.year {
                return direction == .ascending ? year < other.year : year > other.year
            }
            if sequence != other.sequence {
                return direction == .ascending ? sequence < other.sequence : sequence > other.sequence
            }
            let displayOrder = displayNumber.compare(
                other.displayNumber,
                options: [.numeric, .caseInsensitive, .diacriticInsensitive],
                locale: RecordOrdering.italian
            )
            if displayOrder != .orderedSame {
                return direction == .ascending ? displayOrder == .orderedAscending : displayOrder == .orderedDescending
            }
            if issuedOn != other.issuedOn { return issuedOn > other.issuedOn }
            return id.uuidString < other.id.uuidString
        }
    }

    static func clientsAlphabetically<T>(
        _ clients: [T],
        name: KeyPath<T, String>,
        id: KeyPath<T, UUID>
    ) -> [T] {
        let keyed = clients.map {
            ($0[keyPath: name].trimmingCharacters(in: .whitespacesAndNewlines), $0[keyPath: id], $0)
        }
        return keyed.sorted { lhs, rhs in
            if lhs.0.isEmpty != rhs.0.isEmpty { return !lhs.0.isEmpty }
            let comparison = lhs.0.compare(
                rhs.0,
                options: [.caseInsensitive, .diacriticInsensitive, .numeric],
                locale: italian
            )
            if comparison != .orderedSame { return comparison == .orderedAscending }
            return lhs.1.uuidString < rhs.1.uuidString
        }.map { $0.2 }
    }
}

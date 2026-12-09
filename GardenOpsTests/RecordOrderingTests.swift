import Foundation
import XCTest
@testable import GardenOps

final class RecordOrderingTests: XCTestCase {
    func testInvoiceNumbersAcrossManualFormatsAndYearBoundary() {
        let documents = [
            key("2026/010", year: 2026),
            key("FAT 2/2026", year: 2026, stored: 2026),
            key("NC-003", year: 2026),
            key("2025/100", year: 2025),
            key("2026/001", year: 2026)
        ]
        XCTAssertEqual(
            documents.sorted { $0.precedes($1, direction: .descending) }.map(\.displayNumber),
            ["2026/010", "NC-003", "FAT 2/2026", "2026/001", "2025/100"]
        )
        XCTAssertEqual(
            documents.sorted { $0.precedes($1, direction: .ascending) }.map(\.displayNumber),
            ["2025/100", "2026/001", "FAT 2/2026", "NC-003", "2026/010"]
        )
    }

    func testUnnumberedDocumentUsesStoredSequenceAndTiesAreDeterministic() {
        let first = key("MANUALE", year: 2026, stored: 5, idEnding: "1")
        let second = key("MANUALE", year: 2026, stored: 5, idEnding: "2")
        XCTAssertEqual(first.sequence, 5)
        XCTAssertTrue(first.precedes(second, direction: .descending))
        XCTAssertFalse(second.precedes(first, direction: .descending))
    }

    func testItalianClientSortHandlesCaseAccentsWhitespaceAndNaturalNumbers() {
        struct Client {
            let name: String
            let id: UUID
        }
        let incoming = ["Zanetti", "ditta 10", " Élia", "ditta 2", "Bianchi", "àlfa", ""]
            .map { Client(name: $0, id: UUID()) }
        let result = RecordOrdering.clientsAlphabetically(incoming, name: \.name, id: \.id)
        XCTAssertEqual(result.map(\.name), ["àlfa", "Bianchi", "ditta 2", "ditta 10", " Élia", "Zanetti", ""])
    }

    private func key(
        _ displayNumber: String, year: Int, stored: Int = 0, idEnding: String = "1"
    ) -> RecordOrdering.InvoiceKey {
        .init(
            year: year,
            storedSequence: stored,
            displayNumber: displayNumber,
            issuedOn: Date(timeIntervalSince1970: 0),
            id: UUID(uuidString: "00000000-0000-0000-0000-00000000000" + idEnding)!
        )
    }
}

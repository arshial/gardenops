import Foundation

enum AppFormat {
    static var currencyCode = "EUR"
    static let italianLocale = Locale(identifier: "it_IT")

    static func currency(_ value: Decimal, code: String = currencyCode) -> String {
        value.formatted(.currency(code: code).precision(.fractionLength(2)).locale(italianLocale))
    }

    static func hours(_ value: Decimal) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).locale(italianLocale)) + " h"
    }

    static func date(_ value: Date) -> String {
        value.formatted(.dateTime.day().month(.abbreviated).year().locale(italianLocale))
    }

    static func completeDate(_ value: Date) -> String {
        value.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(italianLocale))
    }

    static func number(_ value: Decimal) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).locale(italianLocale))
    }

    static func decimal(from text: String) -> Decimal? {
        let clean = text
            .replacingOccurrences(of: "€", with: "")
            .replacingOccurrences(of: currencyCode, with: "", options: .caseInsensitive)
            .unicodeScalars
            .filter { !CharacterSet.whitespacesAndNewlines.contains($0) }
            .map(String.init)
            .joined()
        guard !clean.isEmpty else { return nil }

        let normalized: String
        if clean.contains(",") {
            normalized = clean
                .replacingOccurrences(of: ".", with: "")
                .replacingOccurrences(of: ",", with: ".")
        } else {
            normalized = clean
        }
        return Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX"))
    }

    static func inputNumber(_ value: Decimal) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).locale(italianLocale))
    }

    static func currencyInput(_ value: Decimal) -> String {
        currency(value)
    }
}

enum JobDisplay {
    static func title(for job: Job) -> String {
        if let description = firstNonEmpty(job.jobDescription) {
            return description
        }
        if let clientName = firstNonEmpty(job.client?.name) {
            return clientName
        }
        return "Intervento"
    }

    static func subtitle(for job: Job) -> String {
        [
            firstNonEmpty(job.client?.name) ?? "Nessun cliente",
            AppFormat.date(job.date)
        ].joined(separator: " · ")
    }

    static func refreshStoredTitleIfNeeded(_ job: Job) {
        let storedTitle = normalized(job.title)
        guard !storedTitle.isEmpty, isGeneratedTitle(storedTitle, for: job) else { return }
        let refreshedTitle = generatedTitle(for: job, storedTitle: storedTitle)
        if storedTitle != refreshedTitle {
            job.title = refreshedTitle
        }
    }

    private static func generatedTitle(for job: Job, storedTitle: String) -> String {
        let parsed = parsedGeneratedTitle(storedTitle)
        let serviceName = normalized(job.serviceType?.name ?? parsed?.service ?? "Intervento")
        let clientName = normalized(job.client?.name ?? parsed?.client ?? "Cliente")
        return "\(serviceName) - \(clientName) - \(AppFormat.date(job.date))"
    }

    private static func isGeneratedTitle(_ title: String, for job: Job) -> Bool {
        if title == generatedTitle(for: job, storedTitle: title) {
            return true
        }
        guard let parsed = parsedGeneratedTitle(title) else { return false }
        let serviceMatches = job.serviceType?.name.caseInsensitiveCompare(parsed.service) == .orderedSame
        let clientMatches = job.client?.name.caseInsensitiveCompare(parsed.client) == .orderedSame
        return serviceMatches || clientMatches
    }

    private static func parsedGeneratedTitle(_ title: String) -> (service: String, client: String)? {
        let parts = title
            .components(separatedBy: " - ")
            .map(normalized)
            .filter { !$0.isEmpty }
        guard parts.count >= 3, looksLikeDisplayDate(parts.last ?? "") else { return nil }
        return (parts[0], parts[1])
    }

    private static func looksLikeDisplayDate(_ value: String) -> Bool {
        value.range(
            of: #"^\d{1,2}\s+\S+\s+\d{4}$"#,
            options: .regularExpression
        ) != nil
    }

    private static func normalized(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func firstNonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let normalized = normalized(value)
        return normalized.isEmpty ? nil : normalized
    }
}

extension Collection {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

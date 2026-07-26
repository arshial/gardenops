import CoreGraphics
import CoreText
import Foundation

enum InvoicePDFService {
    static func makePDF(invoice: Invoice, settings: BusinessSettings?, jobs: [Job] = []) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("GardenOps-\(invoice.displayNumber.replacingOccurrences(of: "/", with: "-")).pdf")
        var mediaBox = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let consumer = CGDataConsumer(url: url as CFURL),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil)
        else {
            throw CocoaError(.fileWriteUnknown)
        }

        context.beginPDFPage(nil)
        context.textMatrix = .identity

        var y: CGFloat = 790
        draw(settings?.businessName ?? "GardenOps Gestionale", size: 22, weight: .bold, at: CGPoint(x: 42, y: y), context: context)
        y -= 34
        draw("\(invoice.documentType.pdfTitle) \(invoice.displayNumber)", size: 17, weight: .bold, at: CGPoint(x: 42, y: y), context: context)
        y -= 26
        if invoice.documentType == .account {
            draw("Documento non fiscale / Conto di cortesia", size: 12, weight: .bold, color: CGColor(red: 0.70, green: 0.22, blue: 0.12, alpha: 1), at: CGPoint(x: 42, y: y), context: context)
            y -= 20
        }
        draw("Cliente: \(invoice.client?.name ?? "Cliente")", size: 12, at: CGPoint(x: 42, y: y), context: context)
        y -= 18
        if invoice.documentType == .occasionalReceipt, let paymentDate = invoice.payments.first?.date {
            draw("Emissione: \(AppFormat.date(invoice.dateIssued))   Pagamento ricevuto: \(AppFormat.date(paymentDate))", size: 11, at: CGPoint(x: 42, y: y), context: context)
        } else {
            draw("Emissione: \(AppFormat.date(invoice.dateIssued))   Scadenza: \(AppFormat.date(invoice.dueDate))", size: 11, at: CGPoint(x: 42, y: y), context: context)
        }
        y -= 32

        y = drawItemsTable(
            printableItems(for: invoice, jobs: jobs),
            fallbackClientName: invoice.client?.name,
            startY: y,
            context: context
        )

        if invoice.documentType == .account {
            y = drawReceivedPayments(invoice, title: "Acconti già ricevuti", startY: y, context: context)
            if y < 130 {
                y = beginNewPage(context: context)
            }
            y = drawAccountSummary(invoice, startY: y, context: context)
        } else {
            y = drawReceivedPayments(
                invoice,
                title: "Pagamenti / acconti già ricevuti",
                startY: y,
                context: context
            )
            if y < 170 {
                y = beginNewPage(context: context)
            }

            draw("Imponibile", size: 11, at: CGPoint(x: 340, y: y), context: context)
            draw(AppFormat.currency(InvoiceService.subtotal(invoice)), size: 11, at: CGPoint(x: 455, y: y), context: context)
            y -= 20
            if !invoice.documentType.appliesTax {
                draw("IVA", size: 11, at: CGPoint(x: 340, y: y), context: context)
                draw("Non applicata", size: 11, at: CGPoint(x: 430, y: y), context: context)
                y -= 24
            } else {
                draw("IVA \(AppFormat.number(invoice.taxRateSnapshot))%", size: 11, at: CGPoint(x: 340, y: y), context: context)
                draw(AppFormat.currency(InvoiceService.taxAmount(invoice)), size: 11, at: CGPoint(x: 455, y: y), context: context)
                y -= 24
            }
            draw(invoice.isCreditNote ? "TOTALE" : "TOTALE INTERVENTI", size: 13, weight: .bold, at: CGPoint(x: 340, y: y), context: context)
            draw(AppFormat.currency(InvoiceService.total(invoice)), size: 13, weight: .bold, at: CGPoint(x: 455, y: y), context: context)
            if !invoice.isCreditNote {
                y -= 22
                draw("Pagamenti già ricevuti", size: 11, at: CGPoint(x: 340, y: y), context: context)
                draw(AppFormat.currency(InvoiceService.paidAmount(invoice)), size: 11, at: CGPoint(x: 455, y: y), context: context)
                y -= 22
                draw("RESIDUO DA PAGARE", size: 12, weight: .bold, at: CGPoint(x: 340, y: y), context: context)
                draw(AppFormat.currency(InvoiceService.remainingAmount(invoice)), size: 12, weight: .bold, at: CGPoint(x: 455, y: y), context: context)
            }
        }

        if !invoice.notes.isEmpty {
            y -= 42
            let noteLines = wrappedLines("Note: \(invoice.notes)", size: 10, weight: .regular, maxWidth: 500)
            for line in noteLines {
                if y < 70 {
                    y = beginNewPage(context: context)
                }
                draw(line, size: 10, at: CGPoint(x: 42, y: y), context: context)
                y -= 13
            }
        }

        context.endPDFPage()
        context.closePDF()
        return url
    }

    private enum FontWeight {
        case regular, semibold, bold
    }

    private static func printableItems(for invoice: Invoice, jobs: [Job]) -> [InvoiceItem] {
        let jobsByID = Dictionary(uniqueKeysWithValues: jobs.map { ($0.id, $0) })
        let groupedByJob = Dictionary(
            grouping: invoice.items.compactMap { item -> (UUID, InvoiceItem)? in
                guard let jobID = item.linkedJobID else { return nil }
                return (jobID, item)
            },
            by: { $0.0 }
        )
        .mapValues { $0.map(\.1) }

        var result: [InvoiceItem] = []
        var expandedJobIDs = Set<UUID>()

        for item in invoice.items {
            guard let jobID = item.linkedJobID else {
                result.append(item)
                continue
            }
            guard !expandedJobIDs.contains(jobID) else { continue }

            let group = groupedByJob[jobID] ?? [item]
            if let job = jobsByID[jobID], shouldExpandLegacyGeneratedItems(group, for: job) {
                result.append(contentsOf: InvoiceService.customerCostItems(for: job))
            } else {
                result.append(contentsOf: group)
            }
            expandedJobIDs.insert(jobID)
        }

        return result
    }

    private static func drawReceivedPayments(
        _ invoice: Invoice,
        title: String,
        startY: CGFloat,
        context: CGContext
    ) -> CGFloat {
        let payments = invoice.payments.sorted {
            if $0.date == $1.date { return $0.id.uuidString < $1.id.uuidString }
            return $0.date < $1.date
        }
        guard !payments.isEmpty else { return startY }

        var y = startY
        if y < 160 {
            y = beginNewPage(context: context)
        }

        draw(title, size: 12, weight: .bold, at: CGPoint(x: 42, y: y), context: context)
        y -= 18

        for payment in payments {
            if y < 82 {
                y = beginNewPage(context: context)
                draw(title, size: 12, weight: .bold, at: CGPoint(x: 42, y: y), context: context)
                y -= 18
            }
            draw("\(AppFormat.date(payment.date)) - \(payment.method.title)", size: 10, at: CGPoint(x: 54, y: y), context: context)
            drawRight("-\(AppFormat.currency(payment.amount))", size: 10, weight: .semibold, rightX: 553, y: y, context: context)
            y -= 15
        }

        return y - 12
    }

    private static func drawAccountSummary(_ invoice: Invoice, startY: CGFloat, context: CGContext) -> CGFloat {
        var y = startY
        let total = InvoiceService.total(invoice)
        let paid = InvoiceService.paidAmount(invoice)
        let remaining = InvoiceService.remainingAmount(invoice)

        draw("Totale lavori / interventi", size: 11, at: CGPoint(x: 340, y: y), context: context)
        drawRight(AppFormat.currency(total), size: 11, rightX: 553, y: y, context: context)
        y -= 20

        draw("Acconti già ricevuti", size: 11, at: CGPoint(x: 340, y: y), context: context)
        drawRight(paid > 0 ? "-\(AppFormat.currency(paid))" : AppFormat.currency(0), size: 11, rightX: 553, y: y, context: context)
        y -= 24

        draw("RESIDUO DA PAGARE", size: 13, weight: .bold, at: CGPoint(x: 340, y: y), context: context)
        drawRight(AppFormat.currency(remaining), size: 13, weight: .bold, rightX: 553, y: y, context: context)
        return y
    }

    private static func shouldExpandLegacyGeneratedItems(_ items: [InvoiceItem], for job: Job) -> Bool {
        let storedTotal = items.reduce(Decimal(0)) { $0 + ($1.quantity * $1.unitPrice) }
        guard storedTotal == PricingService.financials(for: job).sellingPrice else { return false }

        let jobTitle = JobDisplay.title(for: job)
        let legacyTitles = Set(["Manodopera", "Spese/materiali", "Attrezzatura"])
        return items.allSatisfy { item in
            let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
            return title == jobTitle || legacyTitles.contains(title)
        }
    }

    private struct TableColumn {
        let x: CGFloat
        let width: CGFloat

        var right: CGFloat { x + width }
    }

    private static func drawItemsTable(
        _ items: [InvoiceItem],
        fallbackClientName: String?,
        startY: CGFloat,
        context: CGContext
    ) -> CGFloat {
        let description = TableColumn(x: 42, width: 292)
        let quantity = TableColumn(x: 334, width: 54)
        let unitPrice = TableColumn(x: 388, width: 82)
        let total = TableColumn(x: 470, width: 83)
        let columns = [description, quantity, unitPrice, total]
        let bottomY: CGFloat = 96
        let headerHeight: CGFloat = 23
        var y = startY

        func drawGrid(top: CGFloat, height: CGFloat) {
            context.saveGState()
            context.setStrokeColor(CGColor(gray: 0.78, alpha: 1))
            context.setLineWidth(0.6)
            let left = columns.first?.x ?? 42
            let right = columns.last?.right ?? 553
            let bottom = top - height
            context.move(to: CGPoint(x: left, y: top))
            context.addLine(to: CGPoint(x: right, y: top))
            context.move(to: CGPoint(x: left, y: bottom))
            context.addLine(to: CGPoint(x: right, y: bottom))
            for column in columns {
                context.move(to: CGPoint(x: column.x, y: top))
                context.addLine(to: CGPoint(x: column.x, y: bottom))
            }
            context.move(to: CGPoint(x: right, y: top))
            context.addLine(to: CGPoint(x: right, y: bottom))
            context.strokePath()
            context.restoreGState()
        }

        func drawHeader() {
            drawGrid(top: y, height: headerHeight)
            let baseline = y - 15
            draw("Voce", size: 9, weight: .bold, at: CGPoint(x: description.x + 5, y: baseline), context: context)
            drawRight("Qta", size: 9, weight: .bold, rightX: quantity.right - 5, y: baseline, context: context)
            drawRight("Prezzo", size: 9, weight: .bold, rightX: unitPrice.right - 5, y: baseline, context: context)
            drawRight("Totale", size: 9, weight: .bold, rightX: total.right - 5, y: baseline, context: context)
            y -= headerHeight
        }

        func startNewTablePage() {
            y = beginNewPage(context: context)
            drawHeader()
        }

        drawHeader()

        for item in items {
            let storedTitle = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let displayTitle = if !storedTitle.isEmpty {
                storedTitle
            } else {
                fallbackClientName ?? "Voce"
            }
            let titleLines = wrappedLines(displayTitle, size: 9.5, weight: .semibold, maxWidth: description.width - 10)
            let descriptionLines = item.itemDescription
                .components(separatedBy: .newlines)
                .flatMap {
                    wrappedLines(
                        $0.trimmingCharacters(in: .whitespacesAndNewlines),
                        size: 8.5,
                        weight: .regular,
                        maxWidth: description.width - 10
                    )
                }
                .filter { !$0.isEmpty }
            let textHeight = CGFloat(titleLines.count) * 12 + CGFloat(descriptionLines.count) * 10
            let rowHeight = max(28, textHeight + 11)

            if y - rowHeight < bottomY {
                startNewTablePage()
            }

            let top = y
            drawGrid(top: top, height: rowHeight)
            var textY = top - 14
            for line in titleLines {
                draw(line, size: 9.5, weight: .semibold, at: CGPoint(x: description.x + 5, y: textY), context: context)
                textY -= 12
            }
            for line in descriptionLines {
                draw(line, size: 8.5, color: CGColor(gray: 0.35, alpha: 1), at: CGPoint(x: description.x + 5, y: textY), context: context)
                textY -= 10
            }

            let amountY = top - 14
            drawRight(AppFormat.number(item.quantity), size: 9, rightX: quantity.right - 5, y: amountY, context: context)
            drawRight(AppFormat.currency(item.unitPrice), size: 9, rightX: unitPrice.right - 5, y: amountY, context: context)
            drawRight(AppFormat.currency(item.quantity * item.unitPrice), size: 9, weight: .semibold, rightX: total.right - 5, y: amountY, context: context)
            y -= rowHeight
        }

        return y - 18
    }

    private static func beginNewPage(context: CGContext) -> CGFloat {
        context.endPDFPage()
        context.beginPDFPage(nil)
        context.textMatrix = .identity
        return 790
    }

    private static func draw(
        _ text: String,
        size: CGFloat,
        weight: FontWeight = .regular,
        color: CGColor = CGColor(gray: 0.08, alpha: 1),
        at point: CGPoint,
        context: CGContext
    ) {
        let fontName: String = switch weight {
        case .regular: "Helvetica"
        case .semibold: "Helvetica-Bold"
        case .bold: "Helvetica-Bold"
        }
        let font = CTFontCreateWithName(fontName as CFString, size, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        context.textPosition = point
        CTLineDraw(line, context)
    }

    private static func drawRight(
        _ text: String,
        size: CGFloat,
        weight: FontWeight = .regular,
        color: CGColor = CGColor(gray: 0.08, alpha: 1),
        rightX: CGFloat,
        y: CGFloat,
        context: CGContext
    ) {
        let line = textLine(text, size: size, weight: weight, color: color)
        let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        context.textPosition = CGPoint(x: rightX - width, y: y)
        CTLineDraw(line, context)
    }

    private static func wrappedLines(
        _ text: String,
        size: CGFloat,
        weight: FontWeight,
        maxWidth: CGFloat
    ) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let words = trimmed.split(separator: " ").map(String.init)
        var lines: [String] = []
        var current = ""

        for word in words {
            let candidate = current.isEmpty ? word : "\(current) \(word)"
            if textWidth(candidate, size: size, weight: weight) <= maxWidth {
                current = candidate
            } else {
                if !current.isEmpty {
                    lines.append(current)
                }
                current = word
            }
        }

        if !current.isEmpty {
            lines.append(current)
        }
        return lines
    }

    private static func textWidth(_ text: String, size: CGFloat, weight: FontWeight) -> CGFloat {
        CGFloat(CTLineGetTypographicBounds(textLine(text, size: size, weight: weight), nil, nil, nil))
    }

    private static func textLine(
        _ text: String,
        size: CGFloat,
        weight: FontWeight,
        color: CGColor = CGColor(gray: 0.08, alpha: 1)
    ) -> CTLine {
        let fontName: String = switch weight {
        case .regular: "Helvetica"
        case .semibold: "Helvetica-Bold"
        case .bold: "Helvetica-Bold"
        }
        let font = CTFontCreateWithName(fontName as CFString, size, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ]
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
    }
}

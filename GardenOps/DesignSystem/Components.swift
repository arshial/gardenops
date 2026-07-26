import SwiftUI

struct MetricCard: View {
    let title: String
    let value: String
    let symbol: String
    var tint: Color = .accentColor
    var caption: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                    .frame(width: 30, height: 30)
                    .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)

                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)

                Spacer(minLength: 0)
            }

            Text(value)
                .font(.title2.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .contentTransition(.numericText())

            if let caption {
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
        .padding(14)
        .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.secondary.opacity(0.08), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
}

struct StatusBadge<Status: DisplayableStatus>: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let status: Status
    var title: String?
    var showsSymbol = true

    var body: some View {
        HStack(spacing: 5) {
            if showsSymbol {
                Image(systemName: status.symbol)
                    .accessibilityHidden(true)
            }
            Text(displayedTitle)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .frame(maxWidth: horizontalSizeClass == .compact ? 118 : 160)
        .background(tint.opacity(0.14), in: Capsule())
        .foregroundStyle(tint)
        .accessibilityLabel("Stato: \(status.title)")
    }

    private var displayedTitle: String {
        if let title { return title }
        guard horizontalSizeClass == .compact else { return status.title }

        switch status.title {
        case "Parzialmente pagata":
            return "Parziale"
        case "Da documentare":
            return "Da doc."
        default:
            return status.title
        }
    }

    private var tint: Color {
        switch status.title {
        case "Pagato", "Pagata", "Chiuso", "Completato", "Incassato", "Applicata": .green
        case "Scaduta", "Annullato", "Annullata": .red
        case "Parzialmente pagata", "Incasso parziale", "Non incassato", "Da documentare", "In corso": .orange
        case "Emessa", "Fatturato", "Pianificato": .blue
        case "Rimborsata": .teal
        default: .secondary
        }
    }
}

struct EmptyState: View {
    let title: String
    let message: String
    let symbol: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            Text(message)
        } actions: {
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}

struct ValidationMessage: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Label(text, systemImage: "exclamationmark.circle")
            .font(.caption)
            .foregroundStyle(.red)
            .accessibilityElement(children: .combine)
    }
}

struct FinancialSummaryView: View {
    let cost: Decimal
    let charged: Decimal
    let profit: Decimal

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 8) {
            GridRow {
                Text("Costo interno").foregroundStyle(.secondary)
                Text(AppFormat.currency(cost))
            }
            GridRow {
                Text("Prezzo al cliente").foregroundStyle(.secondary)
                Text(AppFormat.currency(charged))
            }
            Divider()
            GridRow {
                Text("Utile").fontWeight(.semibold)
                Text(AppFormat.currency(profit))
                    .fontWeight(.semibold)
                    .foregroundStyle(profit >= 0 ? .green : .red)
            }
        }
        .monospacedDigit()
    }
}

struct LabeledValue: View {
    let label: String
    let value: String
    var symbol: String?

    var body: some View {
        HStack {
            if let symbol {
                Image(systemName: symbol)
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
            }
            Text(label)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Spacer()
            Text(value)
                .multilineTextAlignment(.trailing)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

extension View {
    @ViewBuilder
    func adaptiveSheetFrame(minWidth: CGFloat, minHeight: CGFloat) -> some View {
        #if os(macOS)
        frame(minWidth: minWidth, minHeight: minHeight)
        #else
        keyboardDismissOnScroll()
        #endif
    }

    @ViewBuilder
    func keyboardDismissOnScroll() -> some View {
        #if os(iOS)
        scrollDismissesKeyboard(.interactively)
        #else
        self
        #endif
    }

    @ViewBuilder
    func emailInputStyle() -> some View {
        #if os(iOS)
        keyboardType(.emailAddress)
            .textContentType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        #else
        self
        #endif
    }

    @ViewBuilder
    func phoneInputStyle() -> some View {
        #if os(iOS)
        keyboardType(.phonePad)
            .textContentType(.telephoneNumber)
        #else
        self
        #endif
    }

    @ViewBuilder
    func decimalInputStyle() -> some View {
        #if os(iOS)
        keyboardType(.decimalPad)
        #else
        self
        #endif
    }

    @ViewBuilder
    func currencyCodeInputStyle() -> some View {
        #if os(iOS)
        textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
        #else
        self
        #endif
    }
}

import Foundation
import UserNotifications

enum InvoiceReminderPreferences {
    static let enabledKey = "invoiceRemindersEnabled"
    static let daysBeforeKey = "invoiceReminderDaysBefore"

    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: enabledKey)
    }

    static var daysBefore: Int {
        let storedValue = UserDefaults.standard.integer(forKey: daysBeforeKey)
        return storedValue == 0 ? 3 : storedValue
    }
}

enum InvoiceNotificationPermission {
    case unknown
    case allowed
    case denied
}

@MainActor
enum InvoiceNotificationService {
    private static let center = UNUserNotificationCenter.current()
    private static let identifierPrefix = "gardenops.invoice."

    static func permissionStatus() async -> InvoiceNotificationPermission {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return .allowed
        case .denied:
            return .denied
        case .notDetermined:
            return .unknown
        @unknown default:
            return .unknown
        }
    }

    static func requestPermission() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    static func synchronize(invoices: [Invoice]) async {
        guard InvoiceReminderPreferences.isEnabled else {
            await cancelAllInvoiceReminders()
            return
        }

        guard await permissionStatus() == .allowed else { return }

        let invoicesNeedingReminders = invoices
            .filter { invoice in
                let remaining = InvoiceService.remainingAmount(invoice, allInvoices: invoices)
                let status = InvoiceService.refreshedStatus(for: invoice, allInvoices: invoices)
                return remaining > 0 && ![.paid, .cancelled, .draft].contains(status)
            }
            .sorted { $0.dueDate < $1.dueDate }
            .prefix(20)

        await removePendingInvoiceReminders()
        for invoice in invoicesNeedingReminders {
            await scheduleReminders(for: invoice, allInvoices: invoices, daysBefore: InvoiceReminderPreferences.daysBefore)
        }
    }

    static func refresh(invoice: Invoice) async {
        cancelReminders(for: invoice.id)

        guard InvoiceReminderPreferences.isEnabled,
              await permissionStatus() == .allowed
        else { return }

        await scheduleReminders(for: invoice, allInvoices: [invoice], daysBefore: InvoiceReminderPreferences.daysBefore)
    }

    static func cancelAllInvoiceReminders() async {
        await removePendingInvoiceReminders()
    }

    private static func removePendingInvoiceReminders() async {
        let requests = await center.pendingNotificationRequests()
        let identifiers = requests
            .map(\.identifier)
            .filter { $0.hasPrefix(identifierPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    private static func scheduleReminders(for invoice: Invoice, allInvoices: [Invoice], daysBefore: Int) async {
        let remaining = InvoiceService.remainingAmount(invoice, allInvoices: allInvoices)
        let status = InvoiceService.refreshedStatus(for: invoice, allInvoices: allInvoices)
        guard remaining > 0, ![.paid, .cancelled, .draft].contains(status) else { return }

        let snapshot = InvoiceReminderSnapshot(
            id: invoice.id,
            displayNumber: invoice.displayNumber,
            clientName: invoice.client?.name ?? "Cliente",
            dueDate: invoice.dueDate,
            remaining: remaining
        )

        let calendar = Calendar.current
        let now = Date.now

        if invoice.dueDate >= now {
            if let reminderDate = calendar.date(byAdding: .day, value: -max(1, daysBefore), to: invoice.dueDate) {
                let scheduledReminder = dateAtNine(reminderDate)
                if scheduledReminder > now {
                    await addNotification(
                        identifier: identifier(for: snapshot.id, kind: "preavviso"),
                        title: "Fattura in scadenza",
                        body: "\(snapshot.clientName) · Fattura \(snapshot.displayNumber) · \(AppFormat.currency(snapshot.remaining)) da riscuotere.",
                        date: scheduledReminder,
                        invoiceID: snapshot.id
                    )
                }
            }

            let dueReminder = dateAtNine(invoice.dueDate)
            if dueReminder > now {
                await addNotification(
                    identifier: identifier(for: snapshot.id, kind: "scadenza"),
                    title: "Fattura in scadenza oggi",
                    body: "La fattura \(snapshot.displayNumber) di \(snapshot.clientName) ha ancora \(AppFormat.currency(snapshot.remaining)) da riscuotere.",
                    date: dueReminder,
                    invoiceID: snapshot.id
                )
            }

            if let dayAfterDue = calendar.date(byAdding: .day, value: 1, to: invoice.dueDate) {
                let overdueReminder = dateAtNine(dayAfterDue)
                if overdueReminder > now {
                    await addNotification(
                        identifier: identifier(for: snapshot.id, kind: "scaduta"),
                        title: "Fattura scaduta",
                        body: "Controlla la fattura \(snapshot.displayNumber) di \(snapshot.clientName): restano \(AppFormat.currency(snapshot.remaining)).",
                        date: overdueReminder,
                        invoiceID: snapshot.id
                    )
                }
            }
        } else {
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86_400)
            await addNotification(
                identifier: identifier(for: snapshot.id, kind: "scaduta"),
                title: "Fattura ancora da riscuotere",
                body: "\(snapshot.clientName) · Fattura \(snapshot.displayNumber) · Residuo \(AppFormat.currency(snapshot.remaining)).",
                date: dateAtNine(tomorrow),
                invoiceID: snapshot.id
            )
        }
    }

    private static func addNotification(
        identifier: String,
        title: String,
        body: String,
        date: Date,
        invoiceID: UUID
    ) async {
        guard date > .now else { return }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = ["invoiceID": invoiceID.uuidString]

        let components = Calendar.current.dateComponents(
            [.calendar, .timeZone, .year, .month, .day, .hour, .minute],
            from: date
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        try? await center.add(request)
    }

    private static func cancelReminders(for invoiceID: UUID) {
        let identifiers = [
            identifier(for: invoiceID, kind: "preavviso"),
            identifier(for: invoiceID, kind: "scadenza"),
            identifier(for: invoiceID, kind: "scaduta")
        ]
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    private static func identifier(for invoiceID: UUID, kind: String) -> String {
        "\(identifierPrefix)\(invoiceID.uuidString).\(kind)"
    }

    private static func dateAtNine(_ date: Date) -> Date {
        Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: date) ?? date
    }
}

private struct InvoiceReminderSnapshot {
    let id: UUID
    let displayNumber: String
    let clientName: String
    let dueDate: Date
    let remaining: Decimal
}

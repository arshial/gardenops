import SwiftData
import SwiftUI

@main
struct GardenOpsManagerApp: App {
    private let container: ModelContainer = {
        let schema = Schema([
            Client.self,
            Worker.self,
            ServiceType.self,
            Job.self,
            ClientIncasso.self,
            LaborEntry.self,
            CollaboratorWorkDay.self,
            Expense.self,
            Invoice.self,
            InvoiceItem.self,
            Payment.self,
            RecurringJob.self,
            Project.self,
            ProjectDeposit.self,
            ProjectItem.self,
            BusinessSettings.self,
            Equipment.self,
            EquipmentUsage.self,
            WorkerPayment.self,
            SupplierBill.self,
            AnnualMaintenancePlan.self,
            AnnualMaintenancePlanItem.self,
            ContractPricingRule.self
        ])
        do {
            // Keep CloudKit off until the SwiftData schema is made CloudKit-compatible.
            let localConfiguration = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: false,
                cloudKitDatabase: .none
            )
            return try ModelContainer(for: schema, configurations: [localConfiguration])
        } catch {
            fatalError("Impossibile creare l'archivio dati locale di GardenOps: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            AppShellView()
                .environment(\.locale, Locale(identifier: "it_IT"))
                .keyboardDismissOnScroll()
        }
        .modelContainer(container)

        #if os(macOS)
        Settings {
            SettingsView()
                .frame(minWidth: 620, minHeight: 520)
                .environment(\.locale, Locale(identifier: "it_IT"))
        }
        #endif
    }
}

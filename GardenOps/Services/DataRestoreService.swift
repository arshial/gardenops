import Foundation
import SwiftData

@MainActor
enum DataRestoreService {
    static func replaceAll(from data: Data, context: ModelContext) throws -> String {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("GardenOps-sync-\(UUID().uuidString).json")
        try data.write(to: url, options: .atomic)
        defer { try? FileManager.default.removeItem(at: url) }
        return try replaceAll(from: url, context: context)
    }

    static func replaceAll(
        from url: URL,
        context: ModelContext,
        completionMessage: String = "Trasferimento completato. I dati di questo dispositivo sono stati sostituiti con l’archivio ricevuto."
    ) throws -> String {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["version"] != nil,
              root["clients"] is [[String: Any]]
        else {
            throw NSError(
                domain: "GardenOps.DataTransfer",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Il file selezionato non è un archivio GardenOps valido."]
            )
        }

        try deleteAllData(context: context)

        let result = try restore(from: url, context: context)
        return "\(completionMessage) \(result)"
    }

    static func restore(from url: URL, context: ModelContext) throws -> String {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let iso = ISO8601DateFormatter()
        func rows(_ key: String) -> [[String: Any]] { root[key] as? [[String: Any]] ?? [] }
        func id(_ row: [String: Any]) -> UUID? { (row["id"] as? String).flatMap(UUID.init(uuidString:)) }
        func decimal(_ row: [String: Any], _ key: String) -> Decimal {
            decimalIfPresent(row, key) ?? 0
        }
        func decimalIfPresent(_ row: [String: Any], _ key: String) -> Decimal? {
            if let value = row[key] as? String {
                let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !clean.isEmpty else { return nil }
                return Decimal(string: clean, locale: Locale(identifier: "en_US_POSIX"))
            }
            if let number = row[key] as? NSNumber {
                return number.decimalValue
            }
            return nil
        }
        func intIfPresent(_ row: [String: Any], _ key: String) -> Int? {
            if let value = row[key] as? Int { return value }
            if let number = row[key] as? NSNumber { return number.intValue }
            if let value = row[key] as? String {
                return Int(value.trimmingCharacters(in: .whitespacesAndNewlines))
            }
            return nil
        }
        func date(_ row: [String: Any], _ key: String) -> Date {
            (row[key] as? String).flatMap(iso.date(from:)) ?? .now
        }

        var clients = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Client>()).map { ($0.id, $0) })
        var workers = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Worker>()).map { ($0.id, $0) })
        var services = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<ServiceType>()).map { ($0.id, $0) })
        var equipment = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Equipment>()).map { ($0.id, $0) })
        var jobs = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Job>()).map { ($0.id, $0) })
        var invoices = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Invoice>()).map { ($0.id, $0) })
        var projects = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Project>()).map { ($0.id, $0) })
        var annualPlans = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<AnnualMaintenancePlan>()).map { ($0.id, $0) })
        var imported = 0

        for row in rows("clients") {
            guard let uuid = id(row), clients[uuid] == nil else { continue }
            let item = Client(
                id: uuid,
                name: row["name"] as? String ?? "Cliente",
                phone: row["phone"] as? String ?? "",
                email: row["email"] as? String ?? "",
                address: row["address"] as? String ?? "",
                notes: row["notes"] as? String ?? "",
                isActive: row["active"] as? Bool ?? true,
                createdAt: (row["createdAt"] as? String).flatMap { iso.date(from: $0) } ?? .now,
                updatedAt: (row["updatedAt"] as? String).flatMap { iso.date(from: $0) } ?? .now
            )
            context.insert(item); clients[uuid] = item; imported += 1
        }
        for row in rows("workers") {
            guard let uuid = id(row), workers[uuid] == nil else { continue }
            let item = Worker(
                id: uuid,
                name: row["name"] as? String ?? "Collaboratore",
                role: row["role"] as? String ?? "",
                isOwner: row["isOwner"] as? Bool ?? false,
                paymentType: WorkerPaymentType(rawValue: row["paymentType"] as? String ?? ""),
                dailyRate: decimal(row, "dailyRate"),
                internalHourlyCost: decimal(row, "internalHourlyCost"),
                sellingHourlyRate: decimal(row, "sellingHourlyRate"),
                isActive: row["active"] as? Bool ?? true,
                notes: row["notes"] as? String ?? ""
            )
            context.insert(item); workers[uuid] = item; imported += 1
        }
        for row in rows("services") {
            guard let uuid = id(row), services[uuid] == nil else { continue }
            let item = ServiceType(
                id: uuid,
                name: row["name"] as? String ?? "Servizio",
                serviceDescription: row["description"] as? String ?? "",
                defaultRate: decimal(row, "defaultRate"),
                defaultMarkup: decimal(row, "defaultMarkup"),
                category: row["category"] as? String ?? "Altro",
                billingUnit: BillingUnit(rawValue: row["billingUnit"] as? String ?? "") ?? .hourly,
                isActive: row["active"] as? Bool ?? true
            )
            context.insert(item); services[uuid] = item; imported += 1
        }
        for row in rows("equipment") {
            guard let uuid = id(row), equipment[uuid] == nil else { continue }
            let item = Equipment(
                id: uuid,
                name: row["name"] as? String ?? "Attrezzatura",
                hourlyCharge: decimal(row, "hourlyCharge"),
                internalHourlyCost: decimal(row, "internalHourlyCost"),
                billingUnit: BillingUnit(rawValue: row["billingUnit"] as? String ?? "") ?? .hourly,
                isActive: row["active"] as? Bool ?? true,
                notes: row["notes"] as? String ?? ""
            )
            context.insert(item); equipment[uuid] = item; imported += 1
        }

        let existingPricingRules = Set(try context.fetch(FetchDescriptor<ContractPricingRule>()).map(\.id))
        for row in rows("contractPricingRules") {
            guard let uuid = id(row), !existingPricingRules.contains(uuid) else { continue }
            let clientID = (row["clientID"] as? String).flatMap(UUID.init(uuidString:))
            context.insert(ContractPricingRule(
                id: uuid,
                client: clientID.flatMap { clients[$0] },
                serviceName: row["serviceName"] as? String ?? "Servizio",
                pricingType: ContractPricingType(rawValue: row["pricingType"] as? String ?? "") ?? .custom,
                amount: decimal(row, "amount"),
                notes: row["notes"] as? String ?? "",
                isActive: row["active"] as? Bool ?? true
            ))
            imported += 1
        }

        for row in rows("annualMaintenancePlans") {
            guard let uuid = id(row), annualPlans[uuid] == nil else { continue }
            let clientID = (row["clientID"] as? String).flatMap(UUID.init(uuidString:))
            let plan = AnnualMaintenancePlan(
                id: uuid,
                client: clientID.flatMap { clients[$0] },
                year: intIfPresent(row, "year") ?? Calendar.current.component(.year, from: .now),
                name: row["name"] as? String ?? "Programma annuale",
                notes: row["notes"] as? String ?? "",
                isActive: row["active"] as? Bool ?? true,
                createdAt: (row["createdAt"] as? String).flatMap { iso.date(from: $0) } ?? .now,
                updatedAt: (row["updatedAt"] as? String).flatMap { iso.date(from: $0) } ?? .now
            )
            context.insert(plan); annualPlans[uuid] = plan; imported += 1
        }

        for row in rows("jobs") {
            guard let uuid = id(row), jobs[uuid] == nil else { continue }
            let clientID = (row["clientID"] as? String).flatMap(UUID.init(uuidString:))
            let serviceID = (row["serviceID"] as? String).flatMap(UUID.init(uuidString:))
            let item = Job(
                id: uuid,
                client: clientID.flatMap { clients[$0] },
                date: date(row, "date"),
                title: row["title"] as? String ?? "Intervento",
                jobDescription: row["description"] as? String ?? "",
                serviceType: serviceID.flatMap { services[$0] },
                status: JobStatus(rawValue: row["status"] as? String ?? "") ?? .completed,
                notes: row["notes"] as? String ?? "",
                pricingMode: JobPricingMode(rawValue: row["pricingMode"] as? String ?? "") ?? .calculated,
                fixedPrice: decimal(row, "fixedPrice"),
                source: InterventionSource(rawValue: row["source"] as? String ?? "") ?? .manual,
                annualPlanID: (row["annualPlanID"] as? String).flatMap(UUID.init(uuidString:)),
                annualPlanItemID: (row["annualPlanItemID"] as? String).flatMap(UUID.init(uuidString:)),
                recurrenceID: (row["recurrenceID"] as? String).flatMap(UUID.init(uuidString:)),
                sourceOccurrenceDate: (row["sourceOccurrenceDate"] as? String).flatMap { iso.date(from: $0) },
                paymentStatus: JobPaymentStatus(rawValue: row["paymentStatus"] as? String ?? "") ?? .unpaid,
                paymentMethod: PaymentMethod(rawValue: row["paymentMethod"] as? String ?? ""),
                paidAmount: decimal(row, "paidAmount"),
                paymentDate: (row["paymentDate"] as? String).flatMap { iso.date(from: $0) },
                paymentNotes: row["paymentNotes"] as? String ?? "",
                totalAmount: decimal(row, "totalAmount"),
                invoicedAmount: decimal(row, "invoicedAmount"),
                billingStatus: BillingStatus(rawValue: row["billingStatus"] as? String ?? "") ?? .daFatturare,
                billingOwner: BillingOwner(rawValue: row["billingOwner"] as? String ?? "") ?? .titolare,
                linkedInvoiceIds: (row["linkedInvoiceIds"] as? [String] ?? []).compactMap(UUID.init(uuidString:)),
                createdAt: (row["createdAt"] as? String).flatMap { iso.date(from: $0) } ?? .now,
                updatedAt: (row["updatedAt"] as? String).flatMap { iso.date(from: $0) } ?? .now
            )
            context.insert(item); jobs[uuid] = item; imported += 1

            for labor in row["laborEntries"] as? [[String: Any]] ?? [] {
                guard let laborID = id(labor) else { continue }
                let workerID = (labor["workerID"] as? String).flatMap(UUID.init(uuidString:))
                let entry = LaborEntry(
                    id: laborID,
                    worker: workerID.flatMap { workers[$0] },
                    hours: decimal(labor, "hours"),
                    paymentTypeSnapshot: WorkerPaymentType(rawValue: labor["paymentType"] as? String ?? ""),
                    dailyRateSnapshot: decimal(labor, "dailyRate"),
                    internalHourlyCostSnapshot: decimal(labor, "internalRate"),
                    sellingHourlyRateSnapshot: decimal(labor, "sellingRate"),
                    collaboratorCostSnapshot: decimalIfPresent(labor, "collaboratorCost"),
                    clientChargeSnapshot: decimalIfPresent(labor, "clientCharge")
                )
                context.insert(entry); item.laborEntries.append(entry)
            }
            for usageRow in row["equipmentUsages"] as? [[String: Any]] ?? [] {
                guard let usageID = id(usageRow) else { continue }
                let equipmentID = (usageRow["equipmentID"] as? String).flatMap(UUID.init(uuidString:))
                let usage = EquipmentUsage(
                    id: usageID,
                    job: item,
                    equipment: equipmentID.flatMap { equipment[$0] },
                    equipmentNameSnapshot: usageRow["equipmentName"] as? String ?? equipmentID.flatMap { equipment[$0]?.name } ?? "",
                    hours: decimal(usageRow, "hours"),
                    hourlyChargeSnapshot: decimal(usageRow, "sellingRate"),
                    internalHourlyCostSnapshot: decimal(usageRow, "internalRate"),
                    billingUnitSnapshot: BillingUnit(rawValue: usageRow["billingUnit"] as? String ?? "") ?? equipmentID.flatMap { equipment[$0]?.billingUnit } ?? .hourly,
                    notes: usageRow["notes"] as? String ?? ""
                )
                context.insert(usage); item.equipmentUsages.append(usage)
            }
        }

        let existingAnnualPlanItems = Set(try context.fetch(FetchDescriptor<AnnualMaintenancePlanItem>()).map(\.id))
        for row in rows("annualMaintenancePlanItems") {
            guard let uuid = id(row), !existingAnnualPlanItems.contains(uuid) else { continue }
            let planID = (row["planID"] as? String).flatMap(UUID.init(uuidString:))
            let clientID = (row["clientID"] as? String).flatMap(UUID.init(uuidString:))
            let serviceID = (row["serviceID"] as? String).flatMap(UUID.init(uuidString:))
            let generatedJobID = (row["generatedJobID"] as? String).flatMap(UUID.init(uuidString:))
            let linkedPlan = planID.flatMap { annualPlans[$0] }
            let item = AnnualMaintenancePlanItem(
                id: uuid,
                plan: linkedPlan,
                client: clientID.flatMap { clients[$0] } ?? linkedPlan?.client,
                date: date(row, "date"),
                serviceNameSnapshot: row["serviceName"] as? String ?? "",
                serviceType: serviceID.flatMap { services[$0] },
                itemDescription: row["description"] as? String ?? "",
                status: AnnualPlanItemStatus(rawValue: row["status"] as? String ?? "") ?? .planned,
                colorTag: row["colorTag"] as? String ?? "",
                priceMode: AnnualPlanPriceMode(rawValue: row["priceMode"] as? String ?? "") ?? .none,
                amount: decimal(row, "amount"),
                recurrenceNote: row["recurrenceNote"] as? String ?? "",
                generatedJob: generatedJobID.flatMap { jobs[$0] },
                createdAt: (row["createdAt"] as? String).flatMap { iso.date(from: $0) } ?? .now,
                updatedAt: (row["updatedAt"] as? String).flatMap { iso.date(from: $0) } ?? .now
            )
            context.insert(item)
            linkedPlan?.items.append(item)
            imported += 1
        }

        let existingExpenses = Set(try context.fetch(FetchDescriptor<Expense>()).map(\.id))
        for row in rows("expenses") {
            guard let uuid = id(row), !existingExpenses.contains(uuid) else { continue }
            let clientID = (row["clientID"] as? String).flatMap(UUID.init(uuidString:))
            let jobID = (row["jobID"] as? String).flatMap(UUID.init(uuidString:))
            let expense = Expense(
                id: uuid,
                date: date(row, "date"),
                client: clientID.flatMap { clients[$0] },
                job: jobID.flatMap { jobs[$0] },
                category: ExpenseCategory(rawValue: row["category"] as? String ?? "") ?? .other,
                supplier: row["supplier"] as? String ?? "",
                expenseDescription: row["description"] as? String ?? "",
                rawCost: decimal(row, "rawCost"),
                markupPercentage: decimal(row, "markup"),
                isBillable: row["billable"] as? Bool ?? false,
                fundingSource: PaymentFundingSource(rawValue: row["fundingSource"] as? String ?? "") ?? .standard
            )
            context.insert(expense)
            jobID.flatMap { jobs[$0] }?.expenses.append(expense)
            imported += 1
        }

        let existingClientIncassi = Set(try context.fetch(FetchDescriptor<ClientIncasso>()).map(\.id))
        var restoredClientIncassoJobIDs = Set<UUID>()
        for row in rows("clientIncassi") {
            guard let uuid = id(row), !existingClientIncassi.contains(uuid) else { continue }
            let jobID = (row["jobID"] as? String).flatMap(UUID.init(uuidString:))
            let clientID = (row["clientID"] as? String).flatMap(UUID.init(uuidString:))
            let linkedJob = jobID.flatMap { jobs[$0] }
            let incasso = ClientIncasso(
                id: uuid,
                job: linkedJob,
                client: clientID.flatMap { clients[$0] } ?? linkedJob?.client,
                linkedJobID: jobID,
                linkedInvoiceID: (row["invoiceID"] as? String).flatMap(UUID.init(uuidString:)),
                linkedClientID: clientID,
                date: date(row, "date"),
                amount: decimal(row, "amount"),
                method: PaymentMethod(rawValue: row["method"] as? String ?? "") ?? .other,
                notes: row["notes"] as? String ?? "",
                sourceType: AccountingMovementSourceType(rawValue: row["sourceType"] as? String ?? "") ?? .clientIncasso,
                originPaymentID: (row["originPaymentID"] as? String).flatMap(UUID.init(uuidString:)),
                createdAt: (row["createdAt"] as? String).flatMap { iso.date(from: $0) } ?? date(row, "date")
            )
            context.insert(incasso)
            if let jobID { restoredClientIncassoJobIDs.insert(jobID) }
            imported += 1
        }

        // Backup precedenti alla lista incassi: conserva il vecchio importo singolo come primo incasso cliente.
        for job in jobs.values where job.paidAmount > 0 && !restoredClientIncassoJobIDs.contains(job.id) {
            let linkedClientID = job.client.flatMap { relatedClient in
                clients.first(where: { $0.value === relatedClient })?.key
            }
            let incasso = ClientIncasso(
                job: job,
                client: job.client,
                linkedJobID: job.id,
                linkedClientID: linkedClientID,
                date: job.paymentDate ?? job.date,
                amount: job.paidAmount,
                method: job.paymentMethod ?? .other,
                notes: job.paymentNotes.isEmpty ? "Incasso importato dallo storico intervento." : job.paymentNotes,
                createdAt: job.updatedAt
            )
            context.insert(incasso)
            restoredClientIncassoJobIDs.insert(job.id)
            imported += 1
        }

        var pendingInvoiceSourceLinks: [(invoiceID: UUID, sourceID: UUID)] = []
        for row in rows("invoices") {
            guard let uuid = id(row), invoices[uuid] == nil else { continue }
            let clientID = (row["clientID"] as? String).flatMap(UUID.init(uuidString:))
            let numberParts = (row["number"] as? String ?? "").split(separator: "/")
            let year = intIfPresent(row, "year") ?? Int(numberParts.first ?? "") ?? Calendar.current.component(.year, from: date(row, "issued"))
            let number = intIfPresent(row, "sequenceNumber") ?? Int(numberParts.last ?? "") ?? 1
            let documentType = InvoiceDocumentType(rawValue: row["documentType"] as? String ?? "")
                ?? ((row["creditNote"] as? Bool ?? false) ? .creditNote : .invoice)
            let invoice = Invoice(
                id: uuid,
                invoiceNumber: number,
                year: year,
                documentNumber: row["documentNumber"] as? String ?? "",
                client: clientID.flatMap { clients[$0] },
                dateIssued: date(row, "issued"),
                dueDate: date(row, "due"),
                status: InvoiceStatus(rawValue: row["status"] as? String ?? "") ?? .issued,
                draftKind: row["draftKind"] as? String ?? "",
                notes: row["notes"] as? String ?? "",
                documentType: documentType,
                taxRateSnapshot: decimal(row, "taxRate"),
                isCreditNote: row["creditNote"] as? Bool ?? false,
                sentOn: (row["sentOn"] as? String).flatMap(iso.date(from:)),
                linkedInvoiceIds: (row["linkedInvoiceIds"] as? [String] ?? []).compactMap(UUID.init(uuidString:))
            )
            context.insert(invoice); invoices[uuid] = invoice; imported += 1
            if let sourceID = (row["sourceInvoiceID"] as? String).flatMap(UUID.init(uuidString:)) {
                pendingInvoiceSourceLinks.append((uuid, sourceID))
            }
            for itemRow in row["items"] as? [[String: Any]] ?? [] {
                guard let itemID = id(itemRow) else { continue }
                let jobID = (itemRow["jobID"] as? String).flatMap(UUID.init(uuidString:))
                let item = InvoiceItem(
                    id: itemID,
                    title: itemRow["title"] as? String ?? "Voce",
                    itemDescription: itemRow["description"] as? String ?? "",
                    quantity: decimal(itemRow, "quantity"),
                    unitPrice: decimal(itemRow, "unitPrice"),
                    job: jobID.flatMap { jobs[$0] },
                    linkedJobID: jobID
                )
                context.insert(item); invoice.items.append(item)
                if let linkedJob = jobID.flatMap({ jobs[$0] }) {
                    linkedJob.invoice = invoice
                    linkedJob.status = .invoiced
                }
            }
            for paymentRow in row["payments"] as? [[String: Any]] ?? [] {
                guard let paymentID = id(paymentRow) else { continue }
                let payment = Payment(
                    id: paymentID,
                    invoice: invoice,
                    client: invoice.client,
                    date: date(paymentRow, "date"),
                    amount: decimal(paymentRow, "amount"),
                    method: PaymentMethod(rawValue: paymentRow["method"] as? String ?? "") ?? .other,
                    notes: paymentRow["notes"] as? String ?? "",
                    sourceType: AccountingMovementSourceType(rawValue: paymentRow["sourceType"] as? String ?? "") ?? .invoicePayment,
                    originPaymentID: (paymentRow["originPaymentID"] as? String).flatMap(UUID.init(uuidString:))
                )
                context.insert(payment); invoice.payments.append(payment)
            }
        }
        for link in pendingInvoiceSourceLinks {
            invoices[link.invoiceID]?.sourceInvoice = invoices[link.sourceID]
        }

        InvoiceService.reconcileBilling(
            jobs: Array(jobs.values),
            allInvoices: Array(invoices.values)
        )

        for row in rows("projects") {
            guard let uuid = id(row), projects[uuid] == nil else { continue }
            let clientID = (row["clientID"] as? String).flatMap(UUID.init(uuidString:))
            let project = Project(
                id: uuid,
                client: clientID.flatMap { clients[$0] },
                title: row["title"] as? String ?? "Progetto",
                projectDescription: row["description"] as? String ?? "",
                status: ProjectStatus(rawValue: row["status"] as? String ?? "") ?? .planned,
                startDate: date(row, "startDate"),
                endDate: (row["endDate"] as? String).flatMap(iso.date(from:))
            )
            context.insert(project); projects[uuid] = project; imported += 1
            for itemRow in row["items"] as? [[String: Any]] ?? [] {
                guard let itemID = id(itemRow) else { continue }
                let item = ProjectItem(
                    id: itemID,
                    title: itemRow["title"] as? String ?? "Voce",
                    itemDescription: itemRow["description"] as? String ?? "",
                    estimatedCost: decimal(itemRow, "estimatedCost"),
                    realCost: decimal(itemRow, "realCost"),
                    chargedAmount: decimal(itemRow, "chargedAmount"),
                    status: ProjectStatus(rawValue: itemRow["status"] as? String ?? "") ?? .planned,
                    notes: itemRow["notes"] as? String ?? ""
                )
                context.insert(item); project.items.append(item)
            }
            for depositRow in row["deposits"] as? [[String: Any]] ?? [] {
                guard let depositID = id(depositRow) else { continue }
                let deposit = ProjectDeposit(id: depositID, project: project, date: date(depositRow, "date"), amount: decimal(depositRow, "amount"), notes: depositRow["notes"] as? String ?? "")
                context.insert(deposit); project.deposits.append(deposit)
            }
        }

        let existingRecurring = Set(try context.fetch(FetchDescriptor<RecurringJob>()).map(\.id))
        for row in rows("recurringJobs") {
            guard let uuid = id(row), !existingRecurring.contains(uuid) else { continue }
            let clientID = (row["clientID"] as? String).flatMap(UUID.init(uuidString:))
            let serviceID = (row["serviceID"] as? String).flatMap(UUID.init(uuidString:))
            context.insert(RecurringJob(
                id: uuid,
                client: clientID.flatMap { clients[$0] },
                serviceType: serviceID.flatMap { services[$0] },
                title: row["title"] as? String ?? "Ricorrenza",
                frequency: RecurrenceFrequency(rawValue: row["frequency"] as? String ?? "") ?? .monthly,
                nextDate: date(row, "nextDate"),
                isActive: row["active"] as? Bool ?? true,
                notes: row["notes"] as? String ?? ""
            ))
            imported += 1
        }

        let existingBills = Set(try context.fetch(FetchDescriptor<SupplierBill>()).map(\.id))
        for row in rows("supplierBills") {
            guard let uuid = id(row), !existingBills.contains(uuid) else { continue }
            context.insert(SupplierBill(
                id: uuid,
                supplier: row["supplier"] as? String ?? "Fornitore",
                date: date(row, "date"),
                dueDate: date(row, "dueDate"),
                billDescription: row["description"] as? String ?? "",
                amount: decimal(row, "amount"),
                status: BillStatus(rawValue: row["status"] as? String ?? "") ?? .open,
                paidOn: (row["paidOn"] as? String).flatMap { iso.date(from: $0) },
                notes: row["notes"] as? String ?? "",
                fundingSource: PaymentFundingSource(rawValue: row["fundingSource"] as? String ?? "") ?? .standard
            ))
            imported += 1
        }
        let existingWorkDays = Set(try context.fetch(FetchDescriptor<CollaboratorWorkDay>()).map(\.id))
        for row in rows("collaboratorWorkDays") {
            guard let uuid = id(row), !existingWorkDays.contains(uuid) else { continue }
            let workerID = (row["workerID"] as? String).flatMap(UUID.init(uuidString:))
            context.insert(CollaboratorWorkDay(
                id: uuid,
                worker: workerID.flatMap { workers[$0] },
                date: date(row, "date"),
                dayType: WorkDayType(rawValue: row["dayType"] as? String ?? "") ?? .fullDay,
                dailyAmount: decimal(row, "dailyAmount"),
                totalHoursFromJobs: decimal(row, "totalHoursFromJobs"),
                notes: row["notes"] as? String ?? ""
            ))
            imported += 1
        }
        let existingWorkerPayments = Set(try context.fetch(FetchDescriptor<WorkerPayment>()).map(\.id))
        for row in rows("workerPayments") {
            guard let uuid = id(row), !existingWorkerPayments.contains(uuid) else { continue }
            let workerID = (row["workerID"] as? String).flatMap(UUID.init(uuidString:))
            context.insert(WorkerPayment(
                id: uuid,
                worker: workerID.flatMap { workers[$0] },
                date: date(row, "date"),
                amount: decimal(row, "amount"),
                method: PaymentMethod(rawValue: row["method"] as? String ?? "") ?? .bankTransfer,
                notes: row["notes"] as? String ?? "",
                periodFrom: (row["periodFrom"] as? String).flatMap { iso.date(from: $0) },
                periodTo: (row["periodTo"] as? String).flatMap { iso.date(from: $0) },
                fundingSource: PaymentFundingSource(rawValue: row["fundingSource"] as? String ?? "") ?? .standard
            ))
            imported += 1
        }

        if let settingsRow = root["settings"] as? [String: Any] {
            let existingSettings = try context.fetch(FetchDescriptor<BusinessSettings>()).first
            let settings = existingSettings ?? BusinessSettings()
            if existingSettings == nil { context.insert(settings) }
            settings.businessName = settingsRow["businessName"] as? String ?? settings.businessName
            settings.businessEmail = settingsRow["businessEmail"] as? String ?? settings.businessEmail
            settings.businessPhone = settingsRow["businessPhone"] as? String ?? settings.businessPhone
            settings.businessAddress = settingsRow["businessAddress"] as? String ?? settings.businessAddress
            settings.currencyCode = settingsRow["currencyCode"] as? String ?? settings.currencyCode
            settings.defaultMaterialMarkup = decimalIfPresent(settingsRow, "materialMarkup") ?? settings.defaultMaterialMarkup
            settings.defaultNurseryMarkup = decimalIfPresent(settingsRow, "nurseryMarkup") ?? settings.defaultNurseryMarkup
            settings.defaultExternalServiceMarkup = decimalIfPresent(settingsRow, "externalMarkup") ?? settings.defaultExternalServiceMarkup
            settings.defaultLaborMarkup = decimalIfPresent(settingsRow, "laborMarkup") ?? settings.defaultLaborMarkup
            settings.invoiceDueDays = intIfPresent(settingsRow, "invoiceDueDays") ?? settings.invoiceDueDays
            settings.taxRate = decimalIfPresent(settingsRow, "taxRate") ?? settings.taxRate
            settings.legacyIncassoMigrationVersion = intIfPresent(settingsRow, "legacyIncassoMigrationVersion")
                ?? settings.legacyIncassoMigrationVersion
            settings.invoiceItemLinkMigrationVersion = intIfPresent(settingsRow, "invoiceItemLinkMigrationVersion")
                ?? settings.invoiceItemLinkMigrationVersion
        } else if try context.fetch(FetchDescriptor<BusinessSettings>()).isEmpty {
            context.insert(BusinessSettings())
        }
        CollaboratorAccountingService.synchronize(
            workDays: try context.fetch(FetchDescriptor<CollaboratorWorkDay>()),
            jobs: try context.fetch(FetchDescriptor<Job>()),
            context: context
        )
        try context.save()
        return "Ripristino completato: \(imported) record aggiunti."
    }

    static func applyMergedArchive(from data: Data, context: ModelContext) throws -> String {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["version"] != nil,
              root["clients"] is [[String: Any]]
        else {
            throw NSError(
                domain: "GardenOps.DataTransfer",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Il file selezionato non è un archivio GardenOps valido."]
            )
        }

        let iso = ISO8601DateFormatter()
        func rows(_ key: String) -> [[String: Any]] { root[key] as? [[String: Any]] ?? [] }
        func id(_ row: [String: Any]) -> UUID? { (row["id"] as? String).flatMap(UUID.init(uuidString:)) }
        func idString(_ row: [String: Any]) -> String? { row["id"] as? String }
        func uuidValue(_ value: Any?) -> UUID? { (value as? String).flatMap(UUID.init(uuidString:)) }
        func decimal(_ row: [String: Any], _ key: String) -> Decimal {
            decimalIfPresent(row, key) ?? 0
        }
        func decimalIfPresent(_ row: [String: Any], _ key: String) -> Decimal? {
            if let value = row[key] as? String {
                let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !clean.isEmpty else { return nil }
                return Decimal(string: clean, locale: Locale(identifier: "en_US_POSIX"))
            }
            if let number = row[key] as? NSNumber {
                return number.decimalValue
            }
            return nil
        }
        func intIfPresent(_ row: [String: Any], _ key: String) -> Int? {
            if let value = row[key] as? Int { return value }
            if let number = row[key] as? NSNumber { return number.intValue }
            if let value = row[key] as? String {
                return Int(value.trimmingCharacters(in: .whitespacesAndNewlines))
            }
            return nil
        }
        func date(_ row: [String: Any], _ key: String) -> Date {
            (row[key] as? String).flatMap(iso.date(from:)) ?? .now
        }
        func optionalDate(_ row: [String: Any], _ key: String) -> Date? {
            guard let value = row[key] as? String, !value.isEmpty else { return nil }
            return iso.date(from: value)
        }
        func activeKey(type: String, id: String) -> String { "\(type)|\(id)" }
        func appendUnique<T: PersistentModel & AnyObject>(_ item: T, to array: inout [T]) {
            if !array.contains(where: { $0 === item }) {
                array.append(item)
            }
        }

        var clients = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Client>()).map { ($0.id, $0) })
        var workers = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Worker>()).map { ($0.id, $0) })
        var services = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<ServiceType>()).map { ($0.id, $0) })
        var equipment = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Equipment>()).map { ($0.id, $0) })
        var jobs = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Job>()).map { ($0.id, $0) })
        var laborEntries = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<LaborEntry>()).map { ($0.id, $0) })
        var equipmentUsages = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<EquipmentUsage>()).map { ($0.id, $0) })
        var clientIncassi = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<ClientIncasso>()).map { ($0.id, $0) })
        var expenses = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Expense>()).map { ($0.id, $0) })
        var invoices = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Invoice>()).map { ($0.id, $0) })
        var invoiceItems = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<InvoiceItem>()).map { ($0.id, $0) })
        var payments = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Payment>()).map { ($0.id, $0) })
        var recurringJobs = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<RecurringJob>()).map { ($0.id, $0) })
        var projects = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Project>()).map { ($0.id, $0) })
        var projectItems = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<ProjectItem>()).map { ($0.id, $0) })
        var projectDeposits = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<ProjectDeposit>()).map { ($0.id, $0) })
        var supplierBills = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<SupplierBill>()).map { ($0.id, $0) })
        var workerPayments = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<WorkerPayment>()).map { ($0.id, $0) })
        var workDays = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<CollaboratorWorkDay>()).map { ($0.id, $0) })
        var annualPlans = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<AnnualMaintenancePlan>()).map { ($0.id, $0) })
        var annualPlanItems = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<AnnualMaintenancePlanItem>()).map { ($0.id, $0) })
        var contractRules = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<ContractPricingRule>()).map { ($0.id, $0) })
        var inserted = 0
        var updated = 0

        func noteExisting(_ existed: Bool) {
            if existed { updated += 1 } else { inserted += 1 }
        }

        for row in rows("clients") {
            guard let uuid = id(row) else { continue }
            let existed = clients[uuid] != nil
            let item = clients[uuid] ?? Client(name: row["name"] as? String ?? "Cliente")
            if !existed { item.id = uuid; context.insert(item); clients[uuid] = item }
            item.name = row["name"] as? String ?? item.name
            item.phone = row["phone"] as? String ?? ""
            item.email = row["email"] as? String ?? ""
            item.address = row["address"] as? String ?? ""
            item.notes = row["notes"] as? String ?? ""
            item.isActive = row["active"] as? Bool ?? true
            item.createdAt = optionalDate(row, "createdAt") ?? item.createdAt
            item.updatedAt = optionalDate(row, "updatedAt") ?? item.updatedAt
            noteExisting(existed)
        }

        for row in rows("workers") {
            guard let uuid = id(row) else { continue }
            let existed = workers[uuid] != nil
            let item = workers[uuid] ?? Worker(name: row["name"] as? String ?? "Collaboratore", role: "", internalHourlyCost: 0, sellingHourlyRate: 0)
            if !existed { item.id = uuid; context.insert(item); workers[uuid] = item }
            item.name = row["name"] as? String ?? item.name
            item.role = row["role"] as? String ?? ""
            item.isOwner = row["isOwner"] as? Bool ?? false
            item.paymentTypeRaw = WorkerPaymentType(rawValue: row["paymentType"] as? String ?? "")?.rawValue ?? item.paymentTypeRaw
            item.dailyRate = decimal(row, "dailyRate")
            item.internalHourlyCost = decimal(row, "internalHourlyCost")
            item.sellingHourlyRate = decimal(row, "sellingHourlyRate")
            item.isActive = row["active"] as? Bool ?? true
            item.notes = row["notes"] as? String ?? ""
            noteExisting(existed)
        }

        for row in rows("services") {
            guard let uuid = id(row) else { continue }
            let existed = services[uuid] != nil
            let item = services[uuid] ?? ServiceType(name: row["name"] as? String ?? "Servizio")
            if !existed { item.id = uuid; context.insert(item); services[uuid] = item }
            item.name = row["name"] as? String ?? item.name
            item.serviceDescription = row["description"] as? String ?? ""
            item.defaultRate = decimal(row, "defaultRate")
            item.defaultMarkup = decimal(row, "defaultMarkup")
            item.category = row["category"] as? String ?? "Altro"
            item.billingUnit = BillingUnit(rawValue: row["billingUnit"] as? String ?? "") ?? .hourly
            item.isActive = row["active"] as? Bool ?? true
            noteExisting(existed)
        }

        for row in rows("equipment") {
            guard let uuid = id(row) else { continue }
            let existed = equipment[uuid] != nil
            let item = equipment[uuid] ?? Equipment(name: row["name"] as? String ?? "Attrezzatura", hourlyCharge: 0)
            if !existed { item.id = uuid; context.insert(item); equipment[uuid] = item }
            item.name = row["name"] as? String ?? item.name
            item.hourlyCharge = decimal(row, "hourlyCharge")
            item.internalHourlyCost = decimal(row, "internalHourlyCost")
            item.billingUnit = BillingUnit(rawValue: row["billingUnit"] as? String ?? "") ?? .hourly
            item.isActive = row["active"] as? Bool ?? true
            item.notes = row["notes"] as? String ?? ""
            noteExisting(existed)
        }

        for row in rows("contractPricingRules") {
            guard let uuid = id(row) else { continue }
            let clientID = uuidValue(row["clientID"])
            let existed = contractRules[uuid] != nil
            let item = contractRules[uuid] ?? ContractPricingRule(
                client: clientID.flatMap { clients[$0] },
                serviceName: row["serviceName"] as? String ?? "Servizio",
                pricingType: ContractPricingType(rawValue: row["pricingType"] as? String ?? "") ?? .custom
            )
            if !existed { item.id = uuid; context.insert(item); contractRules[uuid] = item }
            item.client = clientID.flatMap { clients[$0] }
            item.serviceName = row["serviceName"] as? String ?? "Servizio"
            item.pricingType = ContractPricingType(rawValue: row["pricingType"] as? String ?? "") ?? .custom
            item.amount = decimal(row, "amount")
            item.notes = row["notes"] as? String ?? ""
            item.isActive = row["active"] as? Bool ?? true
            noteExisting(existed)
        }

        for row in rows("annualMaintenancePlans") {
            guard let uuid = id(row) else { continue }
            let clientID = uuidValue(row["clientID"])
            let existed = annualPlans[uuid] != nil
            let item = annualPlans[uuid] ?? AnnualMaintenancePlan(
                client: clientID.flatMap { clients[$0] },
                year: Calendar.current.component(.year, from: .now),
                name: row["name"] as? String ?? "Programma annuale"
            )
            if !existed { item.id = uuid; context.insert(item); annualPlans[uuid] = item }
            item.client = clientID.flatMap { clients[$0] }
            item.year = intIfPresent(row, "year") ?? item.year
            item.name = row["name"] as? String ?? item.name
            item.notes = row["notes"] as? String ?? ""
            item.isActive = row["active"] as? Bool ?? true
            item.createdAt = optionalDate(row, "createdAt") ?? item.createdAt
            item.updatedAt = optionalDate(row, "updatedAt") ?? item.updatedAt
            noteExisting(existed)
        }

        func upsertLaborEntry(_ row: [String: Any]) -> LaborEntry? {
            guard let uuid = id(row) else { return nil }
            let workerID = uuidValue(row["workerID"])
            let existed = laborEntries[uuid] != nil
            let item = laborEntries[uuid] ?? LaborEntry(worker: workerID.flatMap { workers[$0] }, hours: 0, internalHourlyCostSnapshot: 0, sellingHourlyRateSnapshot: 0)
            if !existed { item.id = uuid; context.insert(item); laborEntries[uuid] = item }
            item.worker = workerID.flatMap { workers[$0] }
            item.hours = decimal(row, "hours")
            item.paymentTypeSnapshot = WorkerPaymentType(rawValue: row["paymentType"] as? String ?? "") ?? .hourly
            item.dailyRateSnapshot = decimal(row, "dailyRate")
            item.internalHourlyCostSnapshot = decimal(row, "internalRate")
            item.sellingHourlyRateSnapshot = decimal(row, "sellingRate")
            if let value = decimalIfPresent(row, "collaboratorCost") {
                item.collaboratorCostSnapshot = value
                item.hasCollaboratorCostSnapshot = true
            }
            if let value = decimalIfPresent(row, "clientCharge") {
                item.clientChargeSnapshot = value
                item.hasClientChargeSnapshot = true
            }
            noteExisting(existed)
            return item
        }

        func upsertEquipmentUsage(_ row: [String: Any], job: Job) -> EquipmentUsage? {
            guard let uuid = id(row) else { return nil }
            let equipmentID = uuidValue(row["equipmentID"])
            let linkedEquipment = equipmentID.flatMap { equipment[$0] }
            let existed = equipmentUsages[uuid] != nil
            let item = equipmentUsages[uuid] ?? EquipmentUsage(job: job, equipment: linkedEquipment, hours: 0, hourlyChargeSnapshot: 0, internalHourlyCostSnapshot: 0)
            if !existed { item.id = uuid; context.insert(item); equipmentUsages[uuid] = item }
            item.job = job
            item.equipment = linkedEquipment
            item.equipmentNameSnapshot = row["equipmentName"] as? String ?? linkedEquipment?.name ?? ""
            item.hours = decimal(row, "hours")
            item.hourlyChargeSnapshot = decimal(row, "sellingRate")
            item.internalHourlyCostSnapshot = decimal(row, "internalRate")
            item.billingUnitSnapshot = BillingUnit(rawValue: row["billingUnit"] as? String ?? "") ?? linkedEquipment?.billingUnit ?? .hourly
            item.notes = row["notes"] as? String ?? ""
            noteExisting(existed)
            return item
        }

        for row in rows("jobs") {
            guard let uuid = id(row) else { continue }
            let clientID = uuidValue(row["clientID"])
            let serviceID = uuidValue(row["serviceID"])
            let existed = jobs[uuid] != nil
            let item = jobs[uuid] ?? Job(title: row["title"] as? String ?? "Intervento")
            if !existed { item.id = uuid; context.insert(item); jobs[uuid] = item }
            item.client = clientID.flatMap { clients[$0] }
            item.date = date(row, "date")
            item.title = row["title"] as? String ?? item.title
            item.jobDescription = row["description"] as? String ?? ""
            item.serviceType = serviceID.flatMap { services[$0] }
            item.status = JobStatus(rawValue: row["status"] as? String ?? "") ?? .completed
            item.notes = row["notes"] as? String ?? ""
            item.pricingMode = JobPricingMode(rawValue: row["pricingMode"] as? String ?? "") ?? .calculated
            item.fixedPrice = decimal(row, "fixedPrice")
            item.source = InterventionSource(rawValue: row["source"] as? String ?? "") ?? .manual
            item.annualPlanID = uuidValue(row["annualPlanID"])
            item.annualPlanItemID = uuidValue(row["annualPlanItemID"])
            item.recurrenceID = uuidValue(row["recurrenceID"])
            item.sourceOccurrenceDate = optionalDate(row, "sourceOccurrenceDate")
            item.paymentStatus = JobPaymentStatus(rawValue: row["paymentStatus"] as? String ?? "") ?? .unpaid
            item.paymentMethod = PaymentMethod(rawValue: row["paymentMethod"] as? String ?? "")
            item.paidAmount = decimal(row, "paidAmount")
            item.paymentDate = optionalDate(row, "paymentDate")
            item.paymentNotes = row["paymentNotes"] as? String ?? ""
            item.totalAmount = decimalIfPresent(row, "totalAmount") ?? item.totalAmount
            item.invoicedAmount = decimalIfPresent(row, "invoicedAmount") ?? item.invoicedAmount
            item.billingStatus = BillingStatus(rawValue: row["billingStatus"] as? String ?? "") ?? item.billingStatus
            item.billingOwner = BillingOwner(rawValue: row["billingOwner"] as? String ?? "") ?? item.billingOwner
            if let linkedIDs = row["linkedInvoiceIds"] as? [String] {
                item.linkedInvoiceIds = linkedIDs.compactMap(UUID.init(uuidString:))
            }
            item.createdAt = optionalDate(row, "createdAt") ?? item.createdAt
            item.updatedAt = optionalDate(row, "updatedAt") ?? item.updatedAt
            item.laborEntries = (row["laborEntries"] as? [[String: Any]] ?? []).compactMap(upsertLaborEntry)
            item.equipmentUsages = (row["equipmentUsages"] as? [[String: Any]] ?? []).compactMap { upsertEquipmentUsage($0, job: item) }
            noteExisting(existed)
        }

        for row in rows("annualMaintenancePlanItems") {
            guard let uuid = id(row) else { continue }
            let planID = uuidValue(row["planID"])
            let clientID = uuidValue(row["clientID"])
            let serviceID = uuidValue(row["serviceID"])
            let generatedJobID = uuidValue(row["generatedJobID"])
            let linkedPlan = planID.flatMap { annualPlans[$0] }
            let existed = annualPlanItems[uuid] != nil
            let item = annualPlanItems[uuid] ?? AnnualMaintenancePlanItem(
                plan: linkedPlan,
                client: clientID.flatMap { clients[$0] } ?? linkedPlan?.client,
                date: date(row, "date"),
                serviceNameSnapshot: row["serviceName"] as? String ?? ""
            )
            if !existed { item.id = uuid; context.insert(item); annualPlanItems[uuid] = item }
            item.plan = linkedPlan
            item.client = clientID.flatMap { clients[$0] } ?? linkedPlan?.client
            item.date = date(row, "date")
            item.serviceNameSnapshot = row["serviceName"] as? String ?? ""
            item.serviceType = serviceID.flatMap { services[$0] }
            item.itemDescription = row["description"] as? String ?? ""
            item.status = AnnualPlanItemStatus(rawValue: row["status"] as? String ?? "") ?? .planned
            item.colorTag = row["colorTag"] as? String ?? ""
            item.priceMode = AnnualPlanPriceMode(rawValue: row["priceMode"] as? String ?? "") ?? .none
            item.amount = decimal(row, "amount")
            item.recurrenceNote = row["recurrenceNote"] as? String ?? ""
            item.generatedJob = generatedJobID.flatMap { jobs[$0] }
            item.createdAt = optionalDate(row, "createdAt") ?? item.createdAt
            item.updatedAt = optionalDate(row, "updatedAt") ?? item.updatedAt
            if let linkedPlan { appendUnique(item, to: &linkedPlan.items) }
            noteExisting(existed)
        }

        for row in rows("expenses") {
            guard let uuid = id(row) else { continue }
            let clientID = uuidValue(row["clientID"])
            let jobID = uuidValue(row["jobID"])
            let existed = expenses[uuid] != nil
            let item = expenses[uuid] ?? Expense(category: .other, expenseDescription: "", rawCost: 0, markupPercentage: 0)
            if !existed { item.id = uuid; context.insert(item); expenses[uuid] = item }
            item.date = date(row, "date")
            item.client = clientID.flatMap { clients[$0] }
            item.job = jobID.flatMap { jobs[$0] }
            item.category = ExpenseCategory(rawValue: row["category"] as? String ?? "") ?? .other
            item.supplier = row["supplier"] as? String ?? ""
            item.expenseDescription = row["description"] as? String ?? ""
            item.rawCost = decimal(row, "rawCost")
            item.markupPercentage = decimal(row, "markup")
            item.isBillable = row["billable"] as? Bool ?? false
            item.fundingSource = PaymentFundingSource(rawValue: row["fundingSource"] as? String ?? "") ?? .standard
            if let job = item.job { appendUnique(item, to: &job.expenses) }
            noteExisting(existed)
        }

        for row in rows("clientIncassi") {
            guard let uuid = id(row) else { continue }
            let jobID = uuidValue(row["jobID"])
            let clientID = uuidValue(row["clientID"])
            let linkedJob = jobID.flatMap { jobs[$0] }
            let existed = clientIncassi[uuid] != nil
            let item = clientIncassi[uuid] ?? ClientIncasso(
                job: linkedJob,
                client: clientID.flatMap { clients[$0] } ?? linkedJob?.client,
                linkedJobID: jobID,
                linkedInvoiceID: uuidValue(row["invoiceID"]),
                linkedClientID: clientID,
                amount: 0,
                method: .other
            )
            if !existed { item.id = uuid; context.insert(item); clientIncassi[uuid] = item }
            item.job = linkedJob
            item.client = clientID.flatMap { clients[$0] } ?? linkedJob?.client
            item.linkedJobID = jobID
            item.linkedInvoiceID = uuidValue(row["invoiceID"])
            item.linkedClientID = clientID
            item.date = date(row, "date")
            item.amount = decimal(row, "amount")
            item.method = PaymentMethod(rawValue: row["method"] as? String ?? "") ?? .other
            item.notes = row["notes"] as? String ?? ""
            item.sourceType = AccountingMovementSourceType(rawValue: row["sourceType"] as? String ?? "") ?? .clientIncasso
            item.originPaymentID = uuidValue(row["originPaymentID"])
            item.createdAt = optionalDate(row, "createdAt") ?? item.createdAt
            noteExisting(existed)
        }

        func upsertInvoiceItem(_ row: [String: Any]) -> InvoiceItem? {
            guard let uuid = id(row) else { return nil }
            let jobID = uuidValue(row["jobID"])
            let existed = invoiceItems[uuid] != nil
            let item = invoiceItems[uuid] ?? InvoiceItem(title: row["title"] as? String ?? "Voce", unitPrice: 0)
            if !existed { item.id = uuid; context.insert(item); invoiceItems[uuid] = item }
            item.title = row["title"] as? String ?? "Voce"
            item.itemDescription = row["description"] as? String ?? ""
            item.quantity = decimal(row, "quantity")
            item.unitPrice = decimal(row, "unitPrice")
            item.job = jobID.flatMap { jobs[$0] }
            item.linkedJobID = jobID
            noteExisting(existed)
            return item
        }

        func upsertPayment(_ row: [String: Any], invoice: Invoice) -> Payment? {
            guard let uuid = id(row) else { return nil }
            let existed = payments[uuid] != nil
            let item = payments[uuid] ?? Payment(invoice: invoice, client: invoice.client, amount: 0, method: .other)
            if !existed { item.id = uuid; context.insert(item); payments[uuid] = item }
            item.invoice = invoice
            item.client = invoice.client
            item.date = date(row, "date")
            item.amount = decimal(row, "amount")
            item.method = PaymentMethod(rawValue: row["method"] as? String ?? "") ?? .other
            item.notes = row["notes"] as? String ?? ""
            item.sourceType = AccountingMovementSourceType(rawValue: row["sourceType"] as? String ?? "") ?? .invoicePayment
            item.originPaymentID = uuidValue(row["originPaymentID"])
            noteExisting(existed)
            return item
        }

        var pendingInvoiceSourceLinks: [(invoiceID: UUID, sourceID: UUID)] = []
        for row in rows("invoices") {
            guard let uuid = id(row) else { continue }
            let clientID = uuidValue(row["clientID"])
            let numberParts = (row["number"] as? String ?? "").split(separator: "/")
            let year = intIfPresent(row, "year") ?? Int(numberParts.first ?? "") ?? Calendar.current.component(.year, from: date(row, "issued"))
            let number = intIfPresent(row, "sequenceNumber") ?? Int(numberParts.last ?? "") ?? 1
            let documentType = InvoiceDocumentType(rawValue: row["documentType"] as? String ?? "")
                ?? ((row["creditNote"] as? Bool ?? false) ? .creditNote : .invoice)
            let existed = invoices[uuid] != nil
            let item = invoices[uuid] ?? Invoice(
                invoiceNumber: number,
                year: year,
                client: clientID.flatMap { clients[$0] },
                dueDate: date(row, "due")
            )
            if !existed { item.id = uuid; context.insert(item); invoices[uuid] = item }
            item.invoiceNumber = number
            item.year = year
            item.documentNumber = row["documentNumber"] as? String ?? ""
            item.client = clientID.flatMap { clients[$0] }
            item.dateIssued = date(row, "issued")
            item.dueDate = date(row, "due")
            item.status = InvoiceStatus(rawValue: row["status"] as? String ?? "") ?? .issued
            item.draftKindRaw = row["draftKind"] as? String ?? ""
            item.notes = row["notes"] as? String ?? ""
            item.documentType = documentType
            item.taxRateSnapshot = decimal(row, "taxRate")
            item.isCreditNote = row["creditNote"] as? Bool ?? (documentType == .creditNote)
            item.sentOn = optionalDate(row, "sentOn")
            if let linkedIDs = row["linkedInvoiceIds"] as? [String] {
                item.linkedInvoiceIds = linkedIDs.compactMap(UUID.init(uuidString:))
            }
            item.items = (row["items"] as? [[String: Any]] ?? []).compactMap(upsertInvoiceItem)
            item.payments = (row["payments"] as? [[String: Any]] ?? []).compactMap { upsertPayment($0, invoice: item) }
            if let sourceID = uuidValue(row["sourceInvoiceID"]) {
                pendingInvoiceSourceLinks.append((uuid, sourceID))
            } else {
                item.sourceInvoice = nil
            }
            for invoiceItem in item.items {
                if let linkedJobID = invoiceItem.linkedJobID,
                   let job = jobs[linkedJobID] {
                    job.invoice = item
                }
            }
            noteExisting(existed)
        }
        for link in pendingInvoiceSourceLinks {
            invoices[link.invoiceID]?.sourceInvoice = invoices[link.sourceID]
        }
        InvoiceService.reconcileBilling(
            jobs: Array(jobs.values),
            allInvoices: Array(invoices.values)
        )

        func upsertProjectItem(_ row: [String: Any]) -> ProjectItem? {
            guard let uuid = id(row) else { return nil }
            let existed = projectItems[uuid] != nil
            let item = projectItems[uuid] ?? ProjectItem(title: row["title"] as? String ?? "Voce")
            if !existed { item.id = uuid; context.insert(item); projectItems[uuid] = item }
            item.title = row["title"] as? String ?? "Voce"
            item.itemDescription = row["description"] as? String ?? ""
            item.estimatedCost = decimal(row, "estimatedCost")
            item.realCost = decimal(row, "realCost")
            item.chargedAmount = decimal(row, "chargedAmount")
            item.status = ProjectStatus(rawValue: row["status"] as? String ?? "") ?? .planned
            item.notes = row["notes"] as? String ?? ""
            noteExisting(existed)
            return item
        }

        func upsertProjectDeposit(_ row: [String: Any], project: Project) -> ProjectDeposit? {
            guard let uuid = id(row) else { return nil }
            let existed = projectDeposits[uuid] != nil
            let item = projectDeposits[uuid] ?? ProjectDeposit(project: project, amount: 0)
            if !existed { item.id = uuid; context.insert(item); projectDeposits[uuid] = item }
            item.project = project
            item.date = date(row, "date")
            item.amount = decimal(row, "amount")
            item.notes = row["notes"] as? String ?? ""
            noteExisting(existed)
            return item
        }

        for row in rows("projects") {
            guard let uuid = id(row) else { continue }
            let clientID = uuidValue(row["clientID"])
            let existed = projects[uuid] != nil
            let item = projects[uuid] ?? Project(client: clientID.flatMap { clients[$0] }, title: row["title"] as? String ?? "Progetto")
            if !existed { item.id = uuid; context.insert(item); projects[uuid] = item }
            item.client = clientID.flatMap { clients[$0] }
            item.title = row["title"] as? String ?? item.title
            item.projectDescription = row["description"] as? String ?? ""
            item.status = ProjectStatus(rawValue: row["status"] as? String ?? "") ?? .planned
            item.startDate = date(row, "startDate")
            item.endDate = optionalDate(row, "endDate")
            item.items = (row["items"] as? [[String: Any]] ?? []).compactMap(upsertProjectItem)
            item.deposits = (row["deposits"] as? [[String: Any]] ?? []).compactMap { upsertProjectDeposit($0, project: item) }
            noteExisting(existed)
        }

        for row in rows("recurringJobs") {
            guard let uuid = id(row) else { continue }
            let clientID = uuidValue(row["clientID"])
            let serviceID = uuidValue(row["serviceID"])
            let existed = recurringJobs[uuid] != nil
            let item = recurringJobs[uuid] ?? RecurringJob(
                client: clientID.flatMap { clients[$0] },
                serviceType: serviceID.flatMap { services[$0] },
                title: row["title"] as? String ?? "Ricorrenza",
                frequency: .monthly,
                nextDate: date(row, "nextDate")
            )
            if !existed { item.id = uuid; context.insert(item); recurringJobs[uuid] = item }
            item.client = clientID.flatMap { clients[$0] }
            item.serviceType = serviceID.flatMap { services[$0] }
            item.title = row["title"] as? String ?? "Ricorrenza"
            item.frequency = RecurrenceFrequency(rawValue: row["frequency"] as? String ?? "") ?? .monthly
            item.nextDate = date(row, "nextDate")
            item.isActive = row["active"] as? Bool ?? true
            item.notes = row["notes"] as? String ?? ""
            noteExisting(existed)
        }

        for row in rows("supplierBills") {
            guard let uuid = id(row) else { continue }
            let existed = supplierBills[uuid] != nil
            let item = supplierBills[uuid] ?? SupplierBill(supplier: row["supplier"] as? String ?? "Fornitore", dueDate: date(row, "dueDate"), billDescription: "", amount: 0)
            if !existed { item.id = uuid; context.insert(item); supplierBills[uuid] = item }
            item.supplier = row["supplier"] as? String ?? "Fornitore"
            item.date = date(row, "date")
            item.dueDate = date(row, "dueDate")
            item.billDescription = row["description"] as? String ?? ""
            item.amount = decimal(row, "amount")
            item.status = BillStatus(rawValue: row["status"] as? String ?? "") ?? .open
            item.paidOn = optionalDate(row, "paidOn")
            item.notes = row["notes"] as? String ?? ""
            item.fundingSource = PaymentFundingSource(rawValue: row["fundingSource"] as? String ?? "") ?? .standard
            noteExisting(existed)
        }

        for row in rows("collaboratorWorkDays") {
            guard let uuid = id(row) else { continue }
            let workerID = uuidValue(row["workerID"])
            let existed = workDays[uuid] != nil
            let item = workDays[uuid] ?? CollaboratorWorkDay(worker: workerID.flatMap { workers[$0] }, dailyAmount: 0)
            if !existed { item.id = uuid; context.insert(item); workDays[uuid] = item }
            item.worker = workerID.flatMap { workers[$0] }
            item.date = date(row, "date")
            item.dayType = WorkDayType(rawValue: row["dayType"] as? String ?? "") ?? .fullDay
            item.dailyAmount = decimal(row, "dailyAmount")
            item.totalHoursFromJobs = decimal(row, "totalHoursFromJobs")
            item.notes = row["notes"] as? String ?? ""
            noteExisting(existed)
        }

        for row in rows("workerPayments") {
            guard let uuid = id(row) else { continue }
            let workerID = uuidValue(row["workerID"])
            let existed = workerPayments[uuid] != nil
            let item = workerPayments[uuid] ?? WorkerPayment(worker: workerID.flatMap { workers[$0] }, amount: 0)
            if !existed { item.id = uuid; context.insert(item); workerPayments[uuid] = item }
            item.worker = workerID.flatMap { workers[$0] }
            item.date = date(row, "date")
            item.amount = decimal(row, "amount")
            item.method = PaymentMethod(rawValue: row["method"] as? String ?? "") ?? .bankTransfer
            item.notes = row["notes"] as? String ?? ""
            item.periodFrom = optionalDate(row, "periodFrom")
            item.periodTo = optionalDate(row, "periodTo")
            item.fundingSource = PaymentFundingSource(rawValue: row["fundingSource"] as? String ?? "") ?? .standard
            noteExisting(existed)
        }

        if let settingsRow = root["settings"] as? [String: Any] {
            let existingSettings = try context.fetch(FetchDescriptor<BusinessSettings>()).first
            let settings = existingSettings ?? BusinessSettings()
            if existingSettings == nil { context.insert(settings); inserted += 1 } else { updated += 1 }
            settings.businessName = settingsRow["businessName"] as? String ?? settings.businessName
            settings.businessEmail = settingsRow["businessEmail"] as? String ?? settings.businessEmail
            settings.businessPhone = settingsRow["businessPhone"] as? String ?? settings.businessPhone
            settings.businessAddress = settingsRow["businessAddress"] as? String ?? settings.businessAddress
            settings.currencyCode = settingsRow["currencyCode"] as? String ?? settings.currencyCode
            settings.defaultMaterialMarkup = decimalIfPresent(settingsRow, "materialMarkup") ?? settings.defaultMaterialMarkup
            settings.defaultNurseryMarkup = decimalIfPresent(settingsRow, "nurseryMarkup") ?? settings.defaultNurseryMarkup
            settings.defaultExternalServiceMarkup = decimalIfPresent(settingsRow, "externalMarkup") ?? settings.defaultExternalServiceMarkup
            settings.defaultLaborMarkup = decimalIfPresent(settingsRow, "laborMarkup") ?? settings.defaultLaborMarkup
            settings.invoiceDueDays = intIfPresent(settingsRow, "invoiceDueDays") ?? settings.invoiceDueDays
            settings.taxRate = decimalIfPresent(settingsRow, "taxRate") ?? settings.taxRate
            settings.legacyIncassoMigrationVersion = intIfPresent(settingsRow, "legacyIncassoMigrationVersion")
                ?? settings.legacyIncassoMigrationVersion
            settings.invoiceItemLinkMigrationVersion = intIfPresent(settingsRow, "invoiceItemLinkMigrationVersion")
                ?? settings.invoiceItemLinkMigrationVersion
        } else if try context.fetch(FetchDescriptor<BusinessSettings>()).isEmpty {
            context.insert(BusinessSettings())
            inserted += 1
        }

        var activeKeys = Set<String>()
        func collectActiveKeys(rows: [[String: Any]], spec: RecordSyncService.CollectionSpec) {
            for row in rows {
                if let rawID = idString(row) {
                    activeKeys.insert(activeKey(type: spec.type, id: rawID))
                }
                for child in spec.children {
                    collectActiveKeys(rows: row[child.key] as? [[String: Any]] ?? [], spec: child)
                }
            }
        }
        for spec in RecordSyncService.specs {
            collectActiveKeys(rows: rows(spec.key), spec: spec)
        }
        if let settingsID = (root["settings"] as? [String: Any])?["id"] as? String {
            activeKeys.insert(activeKey(type: "settings", id: settingsID))
        }

        let tombstones = (root["tombstones"] as? [[String: Any]] ?? [])
            .filter {
                guard let type = $0["recordType"] as? String, let rawID = $0["id"] as? String else { return false }
                return !activeKeys.contains(activeKey(type: type, id: rawID))
            }
        let deleteOrder = [
            "payment", "invoiceItem", "clientPayment", "annualPlanItem", "projectDeposit",
            "projectItem", "equipmentUsage", "laborEntry", "collaboratorWorkDay", "expense",
            "workerPayment", "recurringJob", "invoice", "job", "project", "supplierBill",
            "contractPricingRule", "annualPlan", "equipment", "service", "worker", "client"
        ]
        var deleted = 0
        for type in deleteOrder {
            for tombstone in tombstones where tombstone["recordType"] as? String == type {
                guard let rawID = tombstone["id"] as? String, let uuid = UUID(uuidString: rawID) else { continue }
                switch type {
                case "payment": if let item = payments[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "invoiceItem": if let item = invoiceItems[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "clientPayment": if let item = clientIncassi[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "annualPlanItem": if let item = annualPlanItems[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "projectDeposit": if let item = projectDeposits[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "projectItem": if let item = projectItems[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "equipmentUsage": if let item = equipmentUsages[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "laborEntry": if let item = laborEntries[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "collaboratorWorkDay": if let item = workDays[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "expense": if let item = expenses[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "workerPayment": if let item = workerPayments[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "recurringJob": if let item = recurringJobs[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "invoice": if let item = invoices[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "job": if let item = jobs[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "project": if let item = projects[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "supplierBill": if let item = supplierBills[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "contractPricingRule": if let item = contractRules[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "annualPlan": if let item = annualPlans[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "equipment": if let item = equipment[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "service": if let item = services[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "worker": if let item = workers[uuid] { deleteSafely(item, context: context); deleted += 1 }
                case "client": if let item = clients[uuid] { deleteSafely(item, context: context); deleted += 1 }
                default: break
                }
            }
            if deleted > 0, deleted.isMultiple(of: 200) {
                try context.save()
            }
        }

        let survivingJobs = try context.fetch(FetchDescriptor<Job>())
        let survivingWorkDays = try context.fetch(FetchDescriptor<CollaboratorWorkDay>())
        CollaboratorAccountingService.synchronize(
            workDays: survivingWorkDays,
            jobs: survivingJobs,
            context: context
        )
        let survivingInvoices = try context.fetch(FetchDescriptor<Invoice>())
        InvoiceService.reconcileBilling(jobs: survivingJobs, allInvoices: survivingInvoices)
        try context.save()
        return "Sincronizzazione completata: \(inserted) record aggiunti, \(updated) aggiornati, \(deleted) eliminati da tombstone espliciti."
    }

    private static func deleteAllData(context: ModelContext) throws {
        try deleteAll(Payment.self, context: context)
        try deleteAll(InvoiceItem.self, context: context)
        try deleteAll(ClientIncasso.self, context: context)
        try deleteAll(AnnualMaintenancePlanItem.self, context: context)
        try deleteAll(ProjectDeposit.self, context: context)
        try deleteAll(ProjectItem.self, context: context)
        try deleteAll(EquipmentUsage.self, context: context)
        try deleteAll(LaborEntry.self, context: context)
        try deleteAll(CollaboratorWorkDay.self, context: context)
        try deleteAll(Expense.self, context: context)
        try deleteAll(WorkerPayment.self, context: context)
        try deleteAll(RecurringJob.self, context: context)
        try deleteAll(Invoice.self, context: context)
        try deleteAll(Job.self, context: context)
        try deleteAll(Project.self, context: context)
        try deleteAll(SupplierBill.self, context: context)
        try deleteAll(ContractPricingRule.self, context: context)
        try deleteAll(AnnualMaintenancePlan.self, context: context)
        try deleteAll(Equipment.self, context: context)
        try deleteAll(ServiceType.self, context: context)
        try deleteAll(Worker.self, context: context)
        try deleteAll(Client.self, context: context)
        try deleteAll(BusinessSettings.self, context: context)
    }

    private static func deleteAll<T: PersistentModel>(_ type: T.Type, context: ModelContext) throws {
        try context.delete(model: type)
        try context.save()
    }

    private static func deleteSafely<T: PersistentModel>(_ item: T, context: ModelContext) {
        guard item.modelContext != nil else { return }
        context.delete(item)
    }
}

import Foundation
import SwiftData

struct RecordDeletionResult: Sendable, Equatable {
    let recordID: UUID
    let deleted: Bool
}

/// Deletes top-level records from a fresh context so SwiftUI never has to
/// invalidate the same model instance that its active destination is rendering.
@ModelActor
actor RecordDeletionActor {
    func deleteJob(id jobID: UUID) throws -> RecordDeletionResult {
        guard let job = try modelContext.fetch(FetchDescriptor<Job>())
            .first(where: { $0.id == jobID })
        else {
            return RecordDeletionResult(recordID: jobID, deleted: false)
        }

        // Keep historical records, but remove object relationships that would
        // otherwise become stale when the Job is deleted. Scalar IDs remain as
        // the durable accounting/audit reference.
        for incasso in try modelContext.fetch(FetchDescriptor<ClientIncasso>()) {
            if let relatedJob = incasso.job, relatedJob === job {
                if incasso.linkedJobID == nil {
                    incasso.linkedJobID = jobID
                }
                incasso.job = nil
            }
        }
        for expense in try modelContext.fetch(FetchDescriptor<Expense>()) {
            if let relatedJob = expense.job, relatedJob === job {
                expense.job = nil
            }
        }
        for item in try modelContext.fetch(FetchDescriptor<InvoiceItem>()) {
            if let relatedJob = item.job, relatedJob === job {
                if item.linkedJobID == nil {
                    item.linkedJobID = jobID
                }
                item.job = nil
            }
        }
        for usage in try modelContext.fetch(FetchDescriptor<EquipmentUsage>()) {
            if let relatedJob = usage.job, relatedJob === job {
                usage.job = nil
            }
        }
        for planItem in try modelContext.fetch(FetchDescriptor<AnnualMaintenancePlanItem>()) {
            if let generatedJob = planItem.generatedJob, generatedJob === job {
                planItem.generatedJob = nil
            }
        }

        modelContext.delete(job)
        try modelContext.save()
        return RecordDeletionResult(recordID: jobID, deleted: true)
    }

    func deleteClient(id clientID: UUID) throws -> RecordDeletionResult {
        guard let client = try modelContext.fetch(FetchDescriptor<Client>())
            .first(where: { $0.id == clientID })
        else {
            return RecordDeletionResult(recordID: clientID, deleted: false)
        }

        for job in try modelContext.fetch(FetchDescriptor<Job>()) {
            if let relatedClient = job.client, relatedClient === client { job.client = nil }
        }
        for incasso in try modelContext.fetch(FetchDescriptor<ClientIncasso>()) {
            if let relatedClient = incasso.client, relatedClient === client {
                if incasso.linkedClientID == nil {
                    incasso.linkedClientID = clientID
                }
                incasso.client = nil
            }
        }
        for expense in try modelContext.fetch(FetchDescriptor<Expense>()) {
            if let relatedClient = expense.client, relatedClient === client { expense.client = nil }
        }
        for invoice in try modelContext.fetch(FetchDescriptor<Invoice>()) {
            if let relatedClient = invoice.client, relatedClient === client { invoice.client = nil }
        }
        for payment in try modelContext.fetch(FetchDescriptor<Payment>()) {
            if let relatedClient = payment.client, relatedClient === client { payment.client = nil }
        }
        for recurring in try modelContext.fetch(FetchDescriptor<RecurringJob>()) {
            if let relatedClient = recurring.client, relatedClient === client { recurring.client = nil }
        }
        for project in try modelContext.fetch(FetchDescriptor<Project>()) {
            if let relatedClient = project.client, relatedClient === client { project.client = nil }
        }
        for plan in try modelContext.fetch(FetchDescriptor<AnnualMaintenancePlan>()) {
            if let relatedClient = plan.client, relatedClient === client { plan.client = nil }
        }
        for item in try modelContext.fetch(FetchDescriptor<AnnualMaintenancePlanItem>()) {
            if let relatedClient = item.client, relatedClient === client { item.client = nil }
        }
        for rule in try modelContext.fetch(FetchDescriptor<ContractPricingRule>()) {
            if let relatedClient = rule.client, relatedClient === client { rule.client = nil }
        }

        modelContext.delete(client)
        try modelContext.save()
        return RecordDeletionResult(recordID: clientID, deleted: true)
    }

    func deleteProject(id projectID: UUID) throws -> RecordDeletionResult {
        guard let project = try modelContext.fetch(FetchDescriptor<Project>())
            .first(where: { $0.id == projectID })
        else {
            return RecordDeletionResult(recordID: projectID, deleted: false)
        }

        for deposit in try modelContext.fetch(FetchDescriptor<ProjectDeposit>()) {
            if let relatedProject = deposit.project, relatedProject === project {
                deposit.project = nil
            }
        }
        modelContext.delete(project)
        try modelContext.save()
        return RecordDeletionResult(recordID: projectID, deleted: true)
    }

    func deleteInvoice(id invoiceID: UUID) throws -> RecordDeletionResult {
        let invoices = try modelContext.fetch(FetchDescriptor<Invoice>())
        guard let invoice = invoices.first(where: { $0.id == invoiceID }) else {
            return RecordDeletionResult(recordID: invoiceID, deleted: false)
        }

        let remainingInvoices = invoices.filter { $0 !== invoice }
        let linkedJobIDs = Set(invoice.items.compactMap(\.linkedJobID))
        let clientIncassi = try modelContext.fetch(FetchDescriptor<ClientIncasso>())
        let jobs = try modelContext.fetch(FetchDescriptor<Job>())

        for candidate in remainingInvoices {
            if let sourceInvoice = candidate.sourceInvoice, sourceInvoice === invoice {
                candidate.sourceInvoice = nil
            }
            if candidate.linkedInvoiceIds.contains(invoiceID) {
                candidate.linkedInvoiceIds = candidate.linkedInvoiceIds.filter { $0 != invoiceID }
            }
        }

        for job in jobs where linkedJobIDs.contains(job.id) {
            if let currentInvoice = job.invoice, currentInvoice === invoice {
                let jobID = job.id
                job.invoice = remainingInvoices
                    .filter { candidate in
                        candidate.items.contains { $0.linkedJobID == jobID }
                    }
                    .sorted { $0.dateIssued > $1.dateIssued }
                    .first
                job.paymentStatus = InvoiceService.jobCollectionStatus(job, incassi: clientIncassi)
                job.status = job.paymentStatus == .paid ? .toInvoice : .completed
                job.updatedAt = .now
            }
            InvoiceService.reconcileBilling(for: job, allInvoices: remainingInvoices)
        }

        let items = invoice.items
        let payments = invoice.payments
        invoice.items.removeAll()
        invoice.payments.removeAll()
        for item in items {
            item.job = nil
            modelContext.delete(item)
        }
        for payment in payments {
            payment.invoice = nil
            modelContext.delete(payment)
        }
        modelContext.delete(invoice)
        try modelContext.save()
        return RecordDeletionResult(recordID: invoiceID, deleted: true)
    }

    func deleteExpense(id expenseID: UUID) throws -> RecordDeletionResult {
        guard let expense = try modelContext.fetch(FetchDescriptor<Expense>())
            .first(where: { $0.id == expenseID })
        else {
            return RecordDeletionResult(recordID: expenseID, deleted: false)
        }

        for job in try modelContext.fetch(FetchDescriptor<Job>()) {
            job.expenses.removeAll { $0 === expense }
        }
        expense.job = nil
        expense.client = nil
        modelContext.delete(expense)
        try modelContext.save()
        return RecordDeletionResult(recordID: expenseID, deleted: true)
    }

    func deleteEquipment(id equipmentID: UUID) throws -> RecordDeletionResult {
        guard let equipment = try modelContext.fetch(FetchDescriptor<Equipment>())
            .first(where: { $0.id == equipmentID })
        else {
            return RecordDeletionResult(recordID: equipmentID, deleted: false)
        }

        let equipmentName = equipment.name
        for usage in try modelContext.fetch(FetchDescriptor<EquipmentUsage>()) {
            if let relatedEquipment = usage.equipment, relatedEquipment === equipment {
                if usage.equipmentNameSnapshot.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    usage.equipmentNameSnapshot = equipmentName
                }
                usage.equipment = nil
            }
        }
        modelContext.delete(equipment)
        try modelContext.save()
        return RecordDeletionResult(recordID: equipmentID, deleted: true)
    }

    func deleteRecurringJob(id recurringJobID: UUID) throws -> RecordDeletionResult {
        guard let recurringJob = try modelContext.fetch(FetchDescriptor<RecurringJob>())
            .first(where: { $0.id == recurringJobID })
        else {
            return RecordDeletionResult(recordID: recurringJobID, deleted: false)
        }

        // Generated work is legitimate scheduled work.  Deleting its template
        // must not delete it or leave a dangling recurrence reference: retain
        // it as an explicitly manual intervention instead.
        for job in try modelContext.fetch(FetchDescriptor<Job>()) where job.recurrenceID == recurringJobID {
            job.source = .manual
            job.recurrenceID = nil
            job.sourceOccurrenceDate = nil
            job.updatedAt = .now
        }
        recurringJob.client = nil
        recurringJob.serviceType = nil
        modelContext.delete(recurringJob)
        try modelContext.save()
        return RecordDeletionResult(recordID: recurringJobID, deleted: true)
    }

    func deleteAnnualPlanItem(id planItemID: UUID) throws -> RecordDeletionResult {
        guard let item = try modelContext.fetch(FetchDescriptor<AnnualMaintenancePlanItem>())
            .first(where: { $0.id == planItemID })
        else { return RecordDeletionResult(recordID: planItemID, deleted: false) }

        for job in try modelContext.fetch(FetchDescriptor<Job>()) where job.annualPlanItemID == planItemID {
            job.source = .manual
            job.annualPlanID = nil
            job.annualPlanItemID = nil
            job.sourceOccurrenceDate = nil
            job.updatedAt = .now
        }
        item.plan?.items.removeAll { $0 === item }
        item.generatedJob = nil
        modelContext.delete(item)
        try modelContext.save()
        return RecordDeletionResult(recordID: planItemID, deleted: true)
    }

    func deleteAnnualPlan(id planID: UUID) throws -> RecordDeletionResult {
        guard let plan = try modelContext.fetch(FetchDescriptor<AnnualMaintenancePlan>())
            .first(where: { $0.id == planID })
        else { return RecordDeletionResult(recordID: planID, deleted: false) }

        let itemIDs = Set(plan.items.map(\.id))
        for job in try modelContext.fetch(FetchDescriptor<Job>()) where job.annualPlanID == planID || job.annualPlanItemID.map(itemIDs.contains) == true {
            job.source = .manual
            job.annualPlanID = nil
            job.annualPlanItemID = nil
            job.sourceOccurrenceDate = nil
            job.updatedAt = .now
        }
        for item in plan.items { item.generatedJob = nil; modelContext.delete(item) }
        plan.items.removeAll()
        modelContext.delete(plan)
        try modelContext.save()
        return RecordDeletionResult(recordID: planID, deleted: true)
    }

    func deleteSupplierBill(id supplierBillID: UUID) throws -> RecordDeletionResult {
        guard let supplierBill = try modelContext.fetch(FetchDescriptor<SupplierBill>())
            .first(where: { $0.id == supplierBillID })
        else {
            return RecordDeletionResult(recordID: supplierBillID, deleted: false)
        }

        modelContext.delete(supplierBill)
        try modelContext.save()
        return RecordDeletionResult(recordID: supplierBillID, deleted: true)
    }
}

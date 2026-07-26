import SwiftData
import SwiftUI

struct CalendarView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(sort: \Job.date) private var jobs: [Job]
    @Query(sort: \RecurringJob.nextDate) private var recurringJobs: [RecurringJob]
    @Query(sort: \ClientIncasso.date, order: .reverse) private var clientIncassi: [ClientIncasso]

    @State private var displayedMonth = CalendarView.makeCalendar().startOfDay(for: .now)
    @State private var selectedDate = CalendarView.makeCalendar().startOfDay(for: .now)
    @State private var showingNewJob = false
    @State private var showingCalendarGuide = false

    private let regularColumns = Array(repeating: GridItem(.flexible(), spacing: 1), count: 7)

    private var calendar: Calendar {
        Self.makeCalendar()
    }

    private var usesCompactCells: Bool {
        horizontalSizeClass == .compact || dynamicTypeSize.isAccessibilitySize
    }

    private var selectedJobs: [Job] {
        jobs
            .filter { calendar.isDate($0.date, inSameDayAs: selectedDate) && $0.status != .cancelled }
            .sorted { $0.date < $1.date }
    }

    private var selectedRecurringJobs: [RecurringJob] {
        recurringJobs
            .filter { $0.isActive && calendar.isDate($0.nextDate, inSameDayAs: selectedDate) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    private var jobsInDisplayedMonth: [Job] {
        jobs.filter {
            calendar.isDate($0.date, equalTo: displayedMonth, toGranularity: .month)
                && $0.status != .cancelled
        }
    }

    private var recurringInDisplayedMonth: [RecurringJob] {
        recurringJobs.filter {
            $0.isActive
                && calendar.isDate($0.nextDate, equalTo: displayedMonth, toGranularity: .month)
        }
    }

    private var unfinishedJobsInDisplayedMonth: Int {
        jobsInDisplayedMonth.filter {
            ![.completed, .toInvoice, .invoiced, .paid].contains($0.status)
        }.count
    }

    var body: some View {
        ScrollView {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    monthPane
                        .frame(minWidth: 520)

                    Divider()

                    agendaPane
                        .frame(minWidth: 300, idealWidth: 350, maxWidth: 390)
                }
                .calendarSurface()

                VStack(spacing: 24) {
                    monthPane
                    agendaPane
                }
            }
            .frame(maxWidth: 1180, alignment: .top)
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .navigationTitle("Calendario")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showingCalendarGuide = true
                } label: {
                    Label("Come funziona Calendario", systemImage: "info.circle")
                }

                Button("Oggi") {
                    goToToday()
                }

                Button {
                    showingNewJob = true
                } label: {
                    Label("Nuovo intervento", systemImage: "plus")
                }
                .keyboardShortcut("n", modifiers: .command)
            }
        }
        .sheet(isPresented: $showingNewJob) {
            NewJobView(initialDate: selectedDate)
        }
        .sheet(isPresented: $showingCalendarGuide) {
            CalendarGuideView()
        }
    }

    private var monthPane: some View {
        VStack(spacing: 0) {
            monthHeader
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 14)

            Divider()

            weekdayHeader

            Divider()

            monthGrid

            calendarLegend
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 30)
                .onEnded { value in
                    guard abs(value.translation.width) > abs(value.translation.height),
                          abs(value.translation.width) > 55
                    else { return }
                    changeMonth(by: value.translation.width < 0 ? 1 : -1)
                }
        )
    }

    private var monthHeader: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(monthTitle)
                    .font(.title2.weight(.semibold))
                    .contentTransition(.numericText())

                Text(monthSubtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }

            Spacer(minLength: 8)

            HStack(spacing: 0) {
                Button {
                    changeMonth(by: -1)
                } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: 40, height: 36)
                }
                .accessibilityLabel("Mese precedente")

                Divider()
                    .frame(height: 20)

                Button {
                    changeMonth(by: 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .frame(width: 40, height: 36)
                }
                .accessibilityLabel("Mese successivo")
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.accentColor)
            .background(.quaternary.opacity(0.7), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
    }

    private var weekdayHeader: some View {
        LazyVGrid(columns: regularColumns, spacing: 0) {
            ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, weekday in
                Text(weekday)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .accessibilityHidden(true)
            }
        }
    }

    private var monthGrid: some View {
        LazyVGrid(columns: regularColumns, spacing: 1) {
            ForEach(monthCells) { cell in
                CalendarDayCell(
                    date: cell.date,
                    isInDisplayedMonth: cell.isInDisplayedMonth,
                    isSelected: calendar.isDate(cell.date, inSameDayAs: selectedDate),
                    isToday: calendar.isDateInToday(cell.date),
                    events: events(on: cell.date),
                    usesCompactLayout: usesCompactCells
                ) {
                    select(cell.date)
                }
            }
        }
        .background(Color.secondary.opacity(0.12))
    }

    private var calendarLegend: some View {
        HStack(spacing: 16) {
            CalendarLegendItem(title: "Intervento", color: .green)
            CalendarLegendItem(title: "Ricorrenza", color: .blue)

            Spacer(minLength: 0)

            if unfinishedJobsInDisplayedMonth > 0 {
                Label("\(unfinishedJobsInDisplayedMonth) da completare", systemImage: "clock")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var agendaPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            agendaHeader
                .padding(16)

            Divider()

            if selectedJobs.isEmpty && selectedRecurringJobs.isEmpty {
                ContentUnavailableView {
                    Label("Nessun intervento", systemImage: "calendar.badge.checkmark")
                } description: {
                    Text("La giornata è libera.")
                } actions: {
                    Button("Aggiungi intervento") {
                        showingNewJob = true
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, minHeight: 260)
                .padding()
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(selectedJobs) { job in
                        NavigationLink {
                            JobDetailDestination(jobID: job.id)
                        } label: {
                            CalendarJobRow(job: job, clientIncassi: clientIncassi)
                        }
                        .buttonStyle(.plain)

                        if job.id != selectedJobs.last?.id || !selectedRecurringJobs.isEmpty {
                            Divider()
                                .padding(.leading, 54)
                        }
                    }

                    ForEach(selectedRecurringJobs) { recurring in
                        RecurringCalendarRow(recurring: recurring) {
                            convert(recurring)
                        }

                        if recurring.id != selectedRecurringJobs.last?.id {
                            Divider()
                                .padding(.leading, 54)
                        }
                    }
                }
            }
        }
        .background(.background)
    }

    private var agendaHeader: some View {
        HStack(spacing: 14) {
            VStack(spacing: 0) {
                Text(selectedDate.formatted(.dateTime.weekday(.short).locale(AppFormat.italianLocale)).uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)

                Text(selectedDate.formatted(.dateTime.day().locale(AppFormat.italianLocale)))
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(calendar.isDateInToday(selectedDate) ? Color.accentColor : Color.primary)
            }
            .frame(width: 44, height: 48)
            .background(Color.accentColor.opacity(calendar.isDateInToday(selectedDate) ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 3) {
                Text(selectedDateTitle)
                    .font(.headline)

                Text(selectedActivitySummary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Button {
                showingNewJob = true
            } label: {
                Image(systemName: "plus")
                    .font(.body.weight(.semibold))
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.circle)
            .accessibilityLabel("Aggiungi intervento il \(selectedDateTitle)")
        }
    }

    private var monthTitle: String {
        displayedMonth
            .formatted(.dateTime.month(.wide).year().locale(AppFormat.italianLocale))
            .capitalized
    }

    private var monthSubtitle: String {
        let jobsLabel = jobsInDisplayedMonth.count == 1 ? "1 intervento" : "\(jobsInDisplayedMonth.count) interventi"
        let recurringLabel = recurringInDisplayedMonth.count == 1 ? "1 ricorrenza" : "\(recurringInDisplayedMonth.count) ricorrenze"
        return "\(jobsLabel) · \(recurringLabel)"
    }

    private var selectedDateTitle: String {
        selectedDate
            .formatted(.dateTime.weekday(.wide).day().month(.wide).locale(AppFormat.italianLocale))
            .capitalized
    }

    private var selectedActivitySummary: String {
        let total = selectedJobs.count + selectedRecurringJobs.count
        switch total {
        case 0:
            return "Giornata libera"
        case 1:
            return "1 attività pianificata"
        default:
            return "\(total) attività pianificate"
        }
    }

    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start]).map { $0.uppercased() }
    }

    private var monthCells: [CalendarCell] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: displayedMonth) else { return [] }

        let firstDay = monthInterval.start
        let weekday = calendar.component(.weekday, from: firstDay)
        let leadingDays = (weekday - calendar.firstWeekday + 7) % 7
        guard let gridStart = calendar.date(byAdding: .day, value: -leadingDays, to: firstDay) else { return [] }

        return (0..<42).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: gridStart) else { return nil }
            return CalendarCell(
                date: date,
                isInDisplayedMonth: calendar.isDate(date, equalTo: displayedMonth, toGranularity: .month)
            )
        }
    }

    private func events(on date: Date) -> [CalendarDayEvent] {
        let dayJobs = jobs
            .filter { $0.status != .cancelled && calendar.isDate($0.date, inSameDayAs: date) }
            .map {
                CalendarDayEvent(
                    id: "intervento-\($0.id)",
                    title: monthCellTitle(for: $0),
                    color: .green
                )
            }

        let dayRecurring = recurringJobs
            .filter { $0.isActive && calendar.isDate($0.nextDate, inSameDayAs: date) }
            .map {
                CalendarDayEvent(
                    id: "ricorrenza-\($0.id)",
                    title: trimmed($0.client?.name) ?? "Nessun cliente",
                    color: .blue
                )
            }

        return dayJobs + dayRecurring
    }

    private func monthCellTitle(for job: Job) -> String {
        trimmed(job.client?.name) ?? "Nessun cliente"
    }

    private func trimmed(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func select(_ date: Date) {
        withAnimation(.snappy(duration: 0.22)) {
            selectedDate = calendar.startOfDay(for: date)

            if !calendar.isDate(date, equalTo: displayedMonth, toGranularity: .month) {
                displayedMonth = startOfMonth(for: date)
            }
        }
    }

    private func changeMonth(by amount: Int) {
        guard let newMonth = calendar.date(byAdding: .month, value: amount, to: startOfMonth(for: displayedMonth)) else {
            return
        }

        let selectedDay = calendar.component(.day, from: selectedDate)
        let availableDays = calendar.range(of: .day, in: .month, for: newMonth)?.count ?? 1
        var components = calendar.dateComponents([.year, .month], from: newMonth)
        components.day = min(selectedDay, availableDays)
        let newSelection = calendar.date(from: components) ?? newMonth

        withAnimation(.snappy(duration: 0.25)) {
            displayedMonth = startOfMonth(for: newMonth)
            selectedDate = newSelection
        }
    }

    private func goToToday() {
        let today = calendar.startOfDay(for: .now)
        withAnimation(.snappy(duration: 0.25)) {
            displayedMonth = startOfMonth(for: today)
            selectedDate = today
        }
    }

    private func startOfMonth(for date: Date) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
    }

    private func convert(_ recurring: RecurringJob) {
        let job = Job(
            client: recurring.client,
            date: recurring.nextDate,
            title: recurring.title,
            serviceType: recurring.serviceType,
            status: .scheduled,
            notes: recurring.notes
        )
        modelContext.insert(job)

        switch recurring.frequency {
        case .weekly:
            recurring.nextDate = calendar.date(byAdding: .weekOfYear, value: 1, to: recurring.nextDate) ?? recurring.nextDate
        case .biweekly:
            recurring.nextDate = calendar.date(byAdding: .weekOfYear, value: 2, to: recurring.nextDate) ?? recurring.nextDate
        case .monthly:
            recurring.nextDate = calendar.date(byAdding: .month, value: 1, to: recurring.nextDate) ?? recurring.nextDate
        case .seasonal:
            recurring.nextDate = calendar.date(byAdding: .month, value: 3, to: recurring.nextDate) ?? recurring.nextDate
        case .custom:
            recurring.isActive = false
        }
    }

    private static func makeCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = AppFormat.italianLocale
        calendar.firstWeekday = 2
        return calendar
    }
}

private struct CalendarGuideView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Guida Calendario", systemImage: "calendar")
                            .font(.headline)
                            .foregroundStyle(Color.accentColor)

                        Text("Qui vedi interventi e ricorrenze organizzati per giorno. Il calendario serve per pianificare il mese, aprire i lavori gia fissati e creare rapidamente nuovi interventi nella data selezionata.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                CalendarGuideSection(title: "Barra in alto", rows: [
                    CalendarGuideRow(
                        title: "Oggi",
                        explanation: "Riporta il calendario al mese corrente e seleziona la giornata di oggi."
                    ),
                    CalendarGuideRow(
                        title: "Nuovo intervento",
                        explanation: "Apre il modulo di creazione intervento usando come data iniziale il giorno selezionato nel calendario."
                    ),
                    CalendarGuideRow(
                        title: "Scorciatoia Cmd+N",
                        explanation: "Su tastiera, Command+N apre lo stesso modulo Nuovo intervento."
                    )
                ])

                CalendarGuideSection(title: "Mese", rows: [
                    CalendarGuideRow(
                        title: "Titolo mese",
                        explanation: "Mostra mese e anno attualmente visualizzati."
                    ),
                    CalendarGuideRow(
                        title: "Sottotitolo",
                        explanation: "Riassume quanti interventi e quante ricorrenze attive cadono nel mese visualizzato."
                    ),
                    CalendarGuideRow(
                        title: "Frecce mese",
                        explanation: "Passano al mese precedente o successivo mantenendo, quando possibile, lo stesso giorno selezionato."
                    ),
                    CalendarGuideRow(
                        title: "Swipe orizzontale",
                        explanation: "Trascina il calendario a sinistra o destra per cambiare mese rapidamente."
                    ),
                    CalendarGuideRow(
                        title: "Settimana",
                        explanation: "La griglia parte dal lunedi e usa abbreviazioni italiane per i giorni."
                    )
                ])

                CalendarGuideSection(title: "Giorni", rows: [
                    CalendarGuideRow(
                        title: "Giorno selezionato",
                        explanation: "Il giorno selezionato ha un evidenziatore pieno. L'agenda a destra o sotto mostra solo le attivita di quel giorno."
                    ),
                    CalendarGuideRow(
                        title: "Oggi",
                        explanation: "La data odierna ha un bordo colorato, anche quando non e selezionata."
                    ),
                    CalendarGuideRow(
                        title: "Giorni fuori mese",
                        explanation: "I giorni del mese precedente o successivo appaiono piu leggeri, ma puoi toccarli: il calendario cambia mese e li seleziona."
                    ),
                    CalendarGuideRow(
                        title: "Pallini e righe",
                        explanation: "Su schermi compatti vedi pallini colorati. Su schermi larghi vedi anche i primi titoli degli eventi."
                    ),
                    CalendarGuideRow(
                        title: "Altri eventi",
                        explanation: "Quando ci sono piu attivita di quelle visualizzabili nella cella, il calendario mostra un contatore degli eventi rimanenti."
                    )
                ])

                CalendarGuideSection(title: "Legenda", rows: [
                    CalendarGuideRow(
                        title: "Intervento",
                        explanation: "Il verde indica un intervento reale gia creato. Gli interventi annullati non compaiono nel calendario."
                    ),
                    CalendarGuideRow(
                        title: "Ricorrenza",
                        explanation: "Il blu indica una manutenzione ricorrente attiva nella sua prossima data."
                    ),
                    CalendarGuideRow(
                        title: "Da completare",
                        explanation: "Il contatore mostra gli interventi del mese che non sono ancora completati, da documentare, fatturati o chiusi."
                    )
                ])

                CalendarGuideSection(title: "Agenda del giorno", rows: [
                    CalendarGuideRow(
                        title: "Intestazione giorno",
                        explanation: "Mostra giorno della settimana, numero del giorno e un riepilogo delle attivita pianificate."
                    ),
                    CalendarGuideRow(
                        title: "Giornata libera",
                        explanation: "Se non ci sono interventi o ricorrenze, la sezione mostra un messaggio vuoto e un pulsante per aggiungere un intervento."
                    ),
                    CalendarGuideRow(
                        title: "Interventi",
                        explanation: "Toccando un intervento apri il dettaglio. La riga mostra titolo, cliente e stato del lavoro."
                    ),
                    CalendarGuideRow(
                        title: "Stati intervento",
                        explanation: "Bozza, Pianificato, In corso, Completato, Da documentare, Fatturato e Chiuso hanno colori e icone diversi per distinguere il flusso."
                    )
                ])

                CalendarGuideSection(title: "Ricorrenze", rows: [
                    CalendarGuideRow(
                        title: "Ricorrenze attive",
                        explanation: "Compaiono solo le ricorrenze attive la cui prossima data coincide con il giorno selezionato."
                    ),
                    CalendarGuideRow(
                        title: "Frequenza",
                        explanation: "La riga mostra se la ricorrenza e settimanale, ogni due settimane, mensile, stagionale o personalizzata."
                    ),
                    CalendarGuideRow(
                        title: "Crea intervento",
                        explanation: "Genera un intervento pianificato dalla ricorrenza, copiando cliente, servizio, titolo e note."
                    ),
                    CalendarGuideRow(
                        title: "Prossima data",
                        explanation: "Dopo la creazione, la ricorrenza avanza di 1 settimana, 2 settimane, 1 mese o 3 mesi. Le ricorrenze personalizzate vengono disattivate dopo la conversione."
                    )
                ])

                CalendarGuideSection(title: "Collegamenti", rows: [
                    CalendarGuideRow(
                        title: "Nuovo intervento dal calendario",
                        explanation: "Il pulsante piu usa sempre la data selezionata, cosi puoi scegliere prima il giorno e poi creare il lavoro."
                    ),
                    CalendarGuideRow(
                        title: "Dettaglio intervento",
                        explanation: "Dal dettaglio puoi gestire cliente, stato, manodopera, spese, attrezzature, flusso e fatturazione."
                    ),
                    CalendarGuideRow(
                        title: "Ricorrenze complete",
                        explanation: "Per creare o modificare programmi periodici in modo completo usa anche la sezione Ricorrenze."
                    )
                ])
            }
            .navigationTitle("Guida Calendario")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fine") { dismiss() }
                }
            }
        }
    }
}

private struct CalendarGuideSection: View {
    let title: String
    let rows: [CalendarGuideRow]

    var body: some View {
        Section(title) {
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 4) {
                    Text(row.title)
                        .font(.subheadline.weight(.semibold))
                    Text(row.explanation)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 3)
            }
        }
    }
}

private struct CalendarGuideRow: Identifiable {
    let id = UUID()
    let title: String
    let explanation: String
}

private struct CalendarCell: Identifiable {
    let date: Date
    let isInDisplayedMonth: Bool

    var id: Date { date }
}

private struct CalendarDayEvent: Identifiable {
    let id: String
    let title: String
    let color: Color
}

private struct CalendarDayCell: View {
    let date: Date
    let isInDisplayedMonth: Bool
    let isSelected: Bool
    let isToday: Bool
    let events: [CalendarDayEvent]
    let usesCompactLayout: Bool
    let action: () -> Void

    private var dayNumber: String {
        date.formatted(.dateTime.day().locale(AppFormat.italianLocale))
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: usesCompactLayout ? 4 : 6) {
                HStack(spacing: 4) {
                    Text(dayNumber)
                        .font((usesCompactLayout ? Font.subheadline : Font.body).weight(isSelected || isToday ? .semibold : .regular))
                        .foregroundStyle(dayNumberColor)
                        .frame(
                            width: usesCompactLayout ? 28 : 30,
                            height: usesCompactLayout ? 28 : 30
                        )
                        .background {
                            if isSelected {
                                Circle().fill(Color.accentColor)
                            } else if isToday {
                                Circle().stroke(Color.accentColor, lineWidth: 1.5)
                            }
                        }

                    Spacer(minLength: 0)

                    if usesCompactLayout && events.count > 3 {
                        Text("+\(events.count - 3)")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                }

                if usesCompactLayout {
                    HStack(spacing: 3) {
                        ForEach(Array(events.prefix(3))) { event in
                            Circle()
                                .fill(event.color)
                                .frame(width: 5, height: 5)
                        }
                    }
                    .frame(height: 6)
                    .padding(.leading, 4)
                } else {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(events.prefix(2))) { event in
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(event.color)
                                    .frame(width: 5, height: 5)
                                Text(event.title)
                                    .font(.caption2)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(isInDisplayedMonth ? Color.primary : Color.secondary)
                            .padding(.horizontal, 5)
                            .frame(maxWidth: .infinity, minHeight: 18, alignment: .leading)
                            .background(event.color.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
                        }

                        if events.count > 2 {
                            Text("Altri \(events.count - 2)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .padding(.leading, 5)
                        }
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(usesCompactLayout ? 5 : 7)
            .frame(maxWidth: .infinity, minHeight: usesCompactLayout ? 52 : 92, alignment: .topLeading)
            .background(cellBackground)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityDescription)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var dayNumberColor: Color {
        if isSelected {
            return .white
        }
        if isToday {
            return .accentColor
        }
        return isInDisplayedMonth ? .primary : .secondary.opacity(0.7)
    }

    private var cellBackground: Color {
        if isSelected {
            return Color.accentColor.opacity(0.08)
        }
        if isInDisplayedMonth {
            #if os(macOS)
            return Color(nsColor: .controlBackgroundColor)
            #else
            return Color(uiColor: .systemBackground)
            #endif
        }
        return Color.secondary.opacity(0.035)
    }

    private var accessibilityDescription: String {
        let dateText = date.formatted(
            .dateTime.weekday(.wide).day().month(.wide).year().locale(AppFormat.italianLocale)
        )
        let eventText: String
        switch events.count {
        case 0:
            eventText = "nessuna attività"
        case 1:
            eventText = "1 attività"
        default:
            eventText = "\(events.count) attività"
        }
        return "\(dateText), \(eventText)"
    }
}

private struct CalendarLegendItem: View {
    let title: String
    let color: Color

    var body: some View {
        Label {
            Text(title)
        } icon: {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

private struct CalendarJobRow: View {
    let job: Job
    let clientIncassi: [ClientIncasso]

    private var financials: JobFinancials {
        PricingService.financials(for: job)
    }

    private var totalAmount: Decimal {
        max(0, financials.sellingPrice)
    }

    private var paidAmount: Decimal {
        ClientIncassoService.total(for: job, incassi: clientIncassi)
    }

    private var remainingAmount: Decimal {
        max(0, totalAmount - paidAmount)
    }

    private var collectionStatus: JobPaymentStatus {
        PricingService.paymentStatus(paidAmount: paidAmount, totalAmount: totalAmount)
    }

    private var isPlannedWorkflow: Bool {
        [.draft, .scheduled, .inProgress].contains(job.status)
    }

    private var workflowStatusTitle: String {
        if InvoiceService.isJobReadyToDocument(job, incassi: clientIncassi) {
            return "Da documentare"
        }
        if let invoice = job.invoice {
            return "\(invoice.documentType.shortTitle) \(invoice.displayNumber)"
        }
        return job.status.title
    }

    private var workflowStatusSymbol: String {
        if InvoiceService.isJobReadyToDocument(job, incassi: clientIncassi) {
            return "doc.badge.plus"
        }
        if job.invoice != nil {
            return "doc.text"
        }
        return job.status.symbol
    }

    private var workflowStatusTint: Color {
        if InvoiceService.isJobReadyToDocument(job, incassi: clientIncassi) {
            return .orange
        }
        if job.invoice != nil {
            return .blue
        }
        return job.status.calendarColor
    }

    private var collectionTitle: String {
        if isPlannedWorkflow {
            return totalAmount > 0 ? "Valore previsto \(AppFormat.currency(totalAmount))" : "Valore previsto"
        }
        switch collectionStatus {
        case .paid:
            return "Incassato"
        case .partiallyPaid:
            return "Resta \(AppFormat.currency(remainingAmount))"
        case .unpaid:
            return totalAmount > 0 ? "Da incassare \(AppFormat.currency(totalAmount))" : "Da incassare"
        }
    }

    private var collectionTint: Color {
        if isPlannedWorkflow {
            return .blue
        }
        switch collectionStatus {
        case .paid:
            return .green
        case .partiallyPaid, .unpaid:
            return .orange
        }
    }

    private var priceTitle: String? {
        guard totalAmount > 0 else { return nil }
        if job.pricingMode == .fixed {
            return "\(AppFormat.currency(totalAmount)) concordato"
        }
        return AppFormat.currency(totalAmount)
    }

    private var serviceName: String? {
        trimmed(job.serviceType?.name)
    }

    private var clientName: String {
        trimmed(job.client?.name) ?? "Nessun cliente"
    }

    private var clientAddress: String? {
        trimmed(job.client?.address)
    }

    private var laborHours: Decimal {
        job.laborEntries.reduce(Decimal(0)) { $0 + max(Decimal(0), $1.hours) }
    }

    private var laborTitle: String? {
        laborHours > 0 ? AppFormat.hours(laborHours) : nil
    }

    private var workersTitle: String? {
        let names = uniqueWorkerNames
        guard !names.isEmpty else { return nil }
        let visibleNames = names.prefix(2).joined(separator: ", ")
        return names.count > 2 ? "\(visibleNames) +\(names.count - 2)" : visibleNames
    }

    private var uniqueWorkerNames: [String] {
        var seen: Set<String> = []
        var names: [String] = []
        for entry in job.laborEntries {
            guard let name = trimmed(entry.worker?.name), !seen.contains(name) else { continue }
            seen.insert(name)
            names.append(name)
        }
        return names
    }

    private var resourcesTitle: String? {
        var parts: [String] = []
        if !job.expenses.isEmpty {
            parts.append(job.expenses.count == 1 ? "1 spesa" : "\(job.expenses.count) spese")
        }
        if !job.equipmentUsages.isEmpty {
            parts.append(job.equipmentUsages.count == 1 ? "1 attrezzatura" : "\(job.equipmentUsages.count) attrezzature")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var descriptionText: String? {
        trimmed(job.jobDescription) ?? trimmed(job.notes)
    }

    private var hasPlanningDetails: Bool {
        serviceName != nil || clientAddress != nil || descriptionText != nil
    }

    private var hasCostDetails: Bool {
        priceTitle != nil || laborTitle != nil || resourcesTitle != nil
    }

    private var hasWorkDetails: Bool {
        workersTitle != nil
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: job.status.symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(job.status.calendarColor)
                .frame(width: 30, height: 30)
                .background(job.status.calendarColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 4) {
                Text(clientName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)

                if hasPlanningDetails {
                    VStack(alignment: .leading, spacing: 3) {
                        if let serviceName {
                            rowMeta(serviceName, symbol: "tag", tint: .secondary)
                        }
                        if let clientAddress {
                            rowMeta(clientAddress, symbol: "mappin.and.ellipse", tint: .secondary)
                                .lineLimit(2)
                        }
                        if let descriptionText {
                            rowMeta(descriptionText, symbol: "note.text", tint: .secondary)
                                .lineLimit(2)
                        }
                    }
                    .padding(.top, 2)
                }

                VStack(alignment: .leading, spacing: 5) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 9) {
                            rowMeta(workflowStatusTitle, symbol: workflowStatusSymbol, tint: workflowStatusTint)
                            rowMeta(collectionTitle, symbol: collectionStatus.symbol, tint: collectionTint)
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            rowMeta(workflowStatusTitle, symbol: workflowStatusSymbol, tint: workflowStatusTint)
                            rowMeta(collectionTitle, symbol: collectionStatus.symbol, tint: collectionTint)
                        }
                    }

                    if hasCostDetails {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 9) {
                                if let priceTitle {
                                    rowMeta(priceTitle, symbol: "eurosign.circle", tint: .secondary)
                                }
                                if let laborTitle {
                                    rowMeta(laborTitle, symbol: "clock", tint: .secondary)
                                }
                                if let resourcesTitle {
                                    rowMeta(resourcesTitle, symbol: "shippingbox", tint: .secondary)
                                }
                            }

                            VStack(alignment: .leading, spacing: 5) {
                                if let priceTitle {
                                    rowMeta(priceTitle, symbol: "eurosign.circle", tint: .secondary)
                                }
                                HStack(spacing: 9) {
                                    if let laborTitle {
                                        rowMeta(laborTitle, symbol: "clock", tint: .secondary)
                                    }
                                    if let resourcesTitle {
                                        rowMeta(resourcesTitle, symbol: "shippingbox", tint: .secondary)
                                    }
                                }
                            }
                        }
                    }

                    if hasWorkDetails {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 9) {
                                if let workersTitle {
                                    rowMeta(workersTitle, symbol: "person.2", tint: .secondary)
                                }
                            }

                            VStack(alignment: .leading, spacing: 5) {
                                if let workersTitle {
                                    rowMeta(workersTitle, symbol: "person.2", tint: .secondary)
                                }
                            }
                        }
                    }
                }
                .padding(.top, 3)
            }

            Spacer(minLength: 8)

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
                .padding(.top, 8)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func rowMeta(_ title: String, symbol: String, tint: Color) -> some View {
        Label {
            Text(title)
                .multilineTextAlignment(.leading)
        } icon: {
            Image(systemName: symbol)
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(tint)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private func trimmed(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

private struct RecurringCalendarRow: View {
    let recurring: RecurringJob
    let convert: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.blue)
                .frame(width: 30, height: 30)
                .background(.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 4) {
                Text(recurring.title)
                    .font(.headline)

                Text(recurring.client?.name ?? "Nessun cliente")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Text(recurring.frequency.title)
                    .font(.caption)
                    .foregroundStyle(.blue)
            }

            Spacer(minLength: 8)

            Button("Crea intervento", action: convert)
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .accessibilityElement(children: .contain)
    }
}

private extension View {
    func calendarSurface() -> some View {
        background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.secondary.opacity(0.16), lineWidth: 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private extension JobStatus {
    var calendarColor: Color {
        switch self {
        case .draft:
            .gray
        case .scheduled:
            .blue
        case .inProgress:
            .orange
        case .completed, .paid:
            .green
        case .toInvoice:
            .purple
        case .invoiced:
            .indigo
        case .cancelled:
            .red
        }
    }
}

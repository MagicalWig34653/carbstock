import CarbStockCore
import SwiftData
import SwiftUI

/// Gliederung der Session-Liste (reine Logik, getestet): heute und kommend · zuletzt (28 Tage) · älter.
struct SessionSections: Equatable {
    static let recentDays = 28

    var upcoming: [PlannedSession]
    var recent: [PlannedSession]
    var older: [PlannedSession]

    init(_ sessions: [PlannedSession], today: CalendarDay) {
        upcoming = sessions.filter { $0.day >= today }.sorted { $0.day < $1.day }
        let past = sessions.filter { $0.day < today }.sorted { $0.day > $1.day }
        let cutoff = today.adding(days: -Self.recentDays)
        recent = past.filter { $0.day >= cutoff }
        older = past.filter { $0.day < cutoff }
    }
}

struct TrainingView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \TrainingSession.day) private var sessions: [TrainingSession]
    // Observed so the list follows changes of the weekly template and the rates.
    @Query private var templates: [WeeklyTemplateRecord]
    @Query private var rates: [CarbRateOverride]

    @State private var editing: TrainingSession?
    @State private var adding = false
    @State private var deleting: TrainingSession?
    @State private var errorText: String?

    private var service: TrainingService { TrainingService(context: context) }
    private var today: CalendarDay { Fmt.today() }

    var body: some View {
        let userRates = service.userRates()
        let byID = Dictionary(sessions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let sections = SessionSections(sessions.compactMap(\.info), today: today)
        NavigationStack {
            List {
                if sessions.isEmpty {
                    FoilSection {
                        ContentUnavailableView {
                            FoilEmptyLabel("Noch keine Sessions")
                        } description: {
                            Text("Trag Fahrten ein oder lege eine Wochenvorlage an, damit die Prognose den Bedarf kennt.").font(.foil(.subheadline))
                        } actions: {
                            Button("Session anlegen") { adding = true }.buttonStyle(.foilPrimary)
                        }
                    }
                }
                FoilSection {
                    NavigationLink { WeeklyTemplateView() } label: {
                        Label("Wochenvorlage", systemImage: "calendar")
                    }
                    NavigationLink { CarbRatesView() } label: {
                        Label("Carbs pro Stunde", systemImage: "gauge.with.dots.needle.50percent")
                    }
                    NavigationLink { ActivitiesView() } label: {
                        Label("Fahrten aus Apple Health", systemImage: "heart.text.square")
                    }
                    NavigationLink { PackListsView() } label: {
                        Label("Packlisten", systemImage: "checklist")
                    }
                } footer: {
                    Text("Trainingsdaten bleiben auf diesem Gerät und werden nicht über iCloud abgeglichen.")
                }
                if !sections.upcoming.isEmpty {
                    FoilSection("Heute und kommend") { ForEach(sections.upcoming) { row($0, byID, userRates) } }
                }
                if !sections.recent.isEmpty {
                    FoilSection("Zuletzt") { ForEach(sections.recent) { row($0, byID, userRates) } }
                }
                if !sections.older.isEmpty {
                    FoilSection("Älter") { ForEach(sections.older) { row($0, byID, userRates) } }
                }
            }
            .foilScreen()
            .navigationTitle("Training")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Session hinzufügen", systemImage: "plus") { adding = true }
                }
            }
            .sheet(isPresented: $adding) { SessionFormView(session: nil) }
            .sheet(item: $editing) { SessionFormView(session: $0) }
            .removalAlert($deleting, title: { _ in "Session löschen?" }, button: { _ in "Löschen" },
                          message: { Self.deleteMessage($0) }) { model in run { try service.delete(model) } }
            .alert("Aktion nicht möglich", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(errorText ?? "") }
        }
    }

    @ViewBuilder
    private func row(_ info: PlannedSession, _ byID: [UUID: TrainingSession], _ userRates: [SessionType: Int]) -> some View {
        if let model = byID[info.id] {
            Button { editing = model } label: { SessionRow(model: model, info: info, userRates: userRates) }
                .buttonStyle(.plain)
                .swipeActions(edge: .leading) {
                    if info.status != .done { Button("Erledigt", systemImage: "checkmark") { set(.done, model) }.tint(Color.positiveFill) }
                    if info.status != .planned { Button("Geplant", systemImage: "arrow.uturn.backward") { set(.planned, model) }.tint(Color(hex: FoilColor.blue.baseHex)) }
                }
                .swipeActions(edge: .trailing) {
                    Button("Löschen", systemImage: "trash") { deleting = model }.tint(Color.dangerFill)
                    if info.status != .skipped { Button("Ausgefallen", systemImage: "xmark") { set(.skipped, model) }.tint(Color.actionFill) }
                }
        }
    }

    static func deleteMessage(_ s: TrainingSession) -> String {
        let name = s.title ?? SessionType(rawValue: s.typeRaw)?.title ?? "Session"
        let day = CalendarDay(isoString: s.day).map { " am \(Fmt.date($0))" } ?? ""
        return "„\(name)“\(day) wird gelöscht. Das lässt sich nicht rückgängig machen."
    }

    private func set(_ status: SessionStatus, _ s: TrainingSession) { run { try service.setStatus(status, on: s) } }

    private func run(_ action: () throws -> Void) {
        do { try action() } catch { errorText = "Das hat nicht geklappt. Bitte versuche es noch einmal." }
    }
}

struct SessionRow: View {
    let model: TrainingSession
    let info: PlannedSession
    let userRates: [SessionType: Int]

    var body: some View {
        let demand = DemandCalculator.sessionDemandG(info, userRates: userRates)
        let rate = DemandCalculator.carbsPerHour(type: info.type, sessionOverride: info.carbsPerHourOverride, userRates: userRates)
        HStack(spacing: 12) {
            Image(systemName: info.type.symbol).frame(width: 28).foregroundStyle(.tint).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.title ?? info.type.title).font(.foil(.body)).strikethrough(info.status == .skipped)
                Text("\(Fmt.weekdayDate(info.day)) · \(Fmt.duration(minutes: info.durationMinutes)) · \(rate) g/h"
                     + (info.carbsPerHourOverride != nil ? " (eigener Wert)" : ""))
                    .font(.foil(.footnote)).foregroundStyle(Color.muted)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(info.status == .skipped ? "–" : Fmt.grams(demand)).font(.foil(.body).monospacedDigit())
                if info.status != .planned {
                    Label(info.status.title, systemImage: info.status == .done ? "checkmark.circle.fill" : "xmark.circle")
                        .font(.foil(.caption)).foregroundStyle(info.status == .done ? Color.positive : Color.warning)
                }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct SessionFormView: View {
    let session: TrainingSession?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft = SessionDraft(day: Fmt.today())
    @State private var loaded = false
    @State private var customRate = false
    @State private var errorText: String?
    @State private var status: SessionStatus = .planned
    /// What the form showed when it opened; anything else is input that must not get lost.
    @State private var initial: (draft: SessionDraft, status: SessionStatus)?
    @State private var askDiscard = false
    @State private var confirmDelete = false

    private var service: TrainingService { TrainingService(context: context) }

    private var hasChanges: Bool { initial.map { $0.draft != draft || $0.status != status } ?? false }

    var body: some View {
        let userRates = service.userRates()
        NavigationStack {
            Form {
                FoilSection {
                    DatePicker("Tag", selection: dayBinding, displayedComponents: .date).foilControl()
                    Picker("Art", selection: $draft.type) {
                        ForEach(SessionType.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    Stepper(value: $draft.durationMinutes, in: TrainingLimits.durationMinutes, step: 15) {
                        LabeledContent("Dauer", value: Fmt.duration(minutes: draft.durationMinutes))
                    }.foilControl()
                    if session != nil {
                        Picker("Status", selection: $status) {
                            ForEach(SessionStatus.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                    }
                }
                FoilSection {
                    Toggle("Eigener Wert für diese Session", isOn: $customRate)
                    if customRate {
                        Stepper(value: rateBinding(userRates), in: TrainingLimits.carbsPerHour) {
                            LabeledContent("Carbs pro Stunde", value: "\(draft.carbsPerHourOverride ?? 0) g/h")
                        }.foilControl()
                    } else {
                        LabeledContent("Carbs pro Stunde", value: "\(DemandCalculator.carbsPerHour(type: draft.type, userRates: userRates)) g/h")
                    }
                    LabeledContent("Bedarf der Session", value: Fmt.grams(draft.demandG(userRates: userRates)))
                        .fontWeight(.semibold)
                } header: { SectionTitle("Carbs") } footer: {
                    Text("Der Wert der Art lässt sich unter „Carbs pro Stunde“ ändern. Ein eigener Wert gilt nur für diese Session.")
                }
                FoilSection("Notiz") {
                    LabeledTextField("Titel", prompt: "z. B. So-Langfahrt", text: $draft.title)
                    LabeledTextField("Notiz", prompt: "optional", text: $draft.note, axis: .vertical)
                }
                if session != nil {
                    FoilSection {
                        Button("Session löschen", systemImage: "trash", role: .destructive) { confirmDelete = true }
                            .foregroundStyle(Color.danger)
                    }
                }
                if let errorText { FoilSection { Text(errorText).foregroundStyle(Color.danger) } }
            }
            .keyboardDoneToolbar()
            .foilScreen()
            .navigationTitle(session == nil ? "Neue Session" : "Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { if hasChanges { askDiscard = true } else { dismiss() } }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Sichern", action: save).disabled(!draft.problems.isEmpty) }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let session {
                    draft = SessionDraft(session)
                    status = SessionStatus(rawValue: session.statusRaw) ?? .planned
                }
                customRate = draft.carbsPerHourOverride != nil
                initial = (draft, status)
            }
            .discardGuard(hasChanges, asking: $askDiscard) { dismiss() }
            .alert("Session löschen?", isPresented: $confirmDelete) {
                Button("Löschen", role: .destructive) { delete() }
                Button("Abbrechen", role: .cancel) {}
            } message: { Text("Die Session wird gelöscht. Das lässt sich nicht rückgängig machen.") }
            .onChange(of: customRate) { _, on in
                if !on { draft.carbsPerHourOverride = nil } else if draft.carbsPerHourOverride == nil {
                    draft.carbsPerHourOverride = DemandCalculator.carbsPerHour(type: draft.type, userRates: userRates)
                }
            }
        }
    }

    private var dayBinding: Binding<Date> {
        Binding(get: { Fmt.date(from: draft.day) }, set: { draft.day = CalendarDay($0, in: .current) })
    }

    private func rateBinding(_ userRates: [SessionType: Int]) -> Binding<Int> {
        Binding(get: { draft.carbsPerHourOverride ?? DemandCalculator.carbsPerHour(type: draft.type, userRates: userRates) },
                set: { draft.carbsPerHourOverride = $0 })
    }

    private func save() {
        do {
            if let session {
                try service.update(session, with: draft)
                if status != initial?.status { try service.setStatus(status, on: session) }
            } else {
                try service.addSession(draft)
            }
            dismiss()
        } catch { errorText = "Das Eintragen hat nicht geklappt. Bitte prüfe Dauer und Wert." }
    }

    private func delete() {
        guard let session else { return }
        do {
            try service.delete(session)
            dismiss()
        } catch { errorText = "Löschen hat nicht geklappt." }
    }
}

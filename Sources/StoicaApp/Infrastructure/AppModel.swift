import Foundation
import Combine
import StoicaCore
import WidgetKit

@MainActor
final class AppModel: ObservableObject {
    @Published var planItems: [PlanItem] = []
    @Published var timetable: [TimetableSlot] = []
    @Published var templates: [ViewTemplate] = []
    @Published var settings = AppSettings()
    @Published var restrictionEvents: [RestrictionEvent] = []
    @Published var activeGate: GateSession?
    @Published var selectedPlanSection: ViewComponent = .todo
    @Published var errorMessage: String?

    private let persistence: PersistenceController
    private let shared = SharedStateStore()

    init(persistence: PersistenceController = .shared) {
        self.persistence = persistence
        do {
            planItems = try persistence.load([PlanItem].self, key: "planItems", fallback: [])
            timetable = try persistence.load([TimetableSlot].self, key: "timetable", fallback: [])
            templates = try persistence.load([ViewTemplate].self, key: "templates", fallback: Self.defaultTemplates)
            settings = try persistence.load(AppSettings.self, key: "settings", fallback: AppSettings())
            restrictionEvents = try persistence.load([RestrictionEvent].self, key: "restrictionEvents", fallback: [])
            activeGate = try shared?.load(GateSession.self, forKey: SharedConstants.gateSessionKey)
            pruneAuditEvents()
        } catch { errorMessage = error.localizedDescription }
    }

    var todayItems: [PlanItem] { PlanQueries.today(planItems) }
    var weekItems: [PlanItem] { PlanQueries.week(planItems) }
    var incompleteToday: [PlanItem] { todayItems.filter { !$0.isCompleted } }
    var requiredAuditItems: [PlanItem] { PlanQueries.requiredAudit(planItems) }
    var nextItem: PlanItem? {
        planItems.filter { !$0.isCompleted && ($0.effectiveDate ?? .distantFuture) >= .now }
            .min { ($0.effectiveDate ?? .distantFuture) < ($1.effectiveDate ?? .distantFuture) }
    }

    func upsert(_ item: PlanItem) {
        var item = item
        item.updatedAt = .now
        if let index = planItems.firstIndex(where: { $0.id == item.id }) { planItems[index] = item }
        else { planItems.append(item) }
        persistAll()
    }

    func toggleCompletion(_ id: UUID) {
        guard let index = planItems.firstIndex(where: { $0.id == id }) else { return }
        let completing = !planItems[index].isCompleted
        planItems[index].status = completing ? .completed : .planned
        planItems[index].completedAt = completing ? .now : nil
        planItems[index].updatedAt = .now
        if completing {
            settings.achievement.completedCount += 1
            settings.achievement.humanLevel = max(1, 1 + settings.achievement.completedCount / 5)
        }
        persistAll()
    }

    func removeItems(at offsets: IndexSet, from items: [PlanItem]) {
        let ids = Set(offsets.map { items[$0].id })
        planItems.removeAll { ids.contains($0.id) }
        persistAll()
    }

    func beginGate(target: String = "対象アプリ") {
        let today = todayItems.filter { $0.requirement == .required && !$0.isCompleted }.map(\.id)
        let todaySet = Set(today)
        let ids = today + requiredAuditItems.map(\.id).filter { !todaySet.contains($0) }
        activeGate = GateSession(mode: settings.policy.mode, targetName: target, auditItemIDs: ids)
        record(.gateStarted)
        persistGate()
    }

    func abandonGate() {
        guard activeGate != nil else { return }
        activeGate?.phase = .abandoned
        settings.achievement.returnedToTaskCount += 1
        settings.achievement.savedMinutes += 15
        record(.gateAbandoned)
        activeGate = nil
        persistAll()
        persistGate()
    }

    func completeGate(releaseMinutes: Int) {
        activeGate?.phase = .completed
        activeGate?.releaseUntil = .now.addingTimeInterval(TimeInterval(releaseMinutes * 60))
        try? shared?.save(activeGate?.releaseUntil, forKey: SharedConstants.releaseUntilKey)
        record(.gateCompleted)
        record(.releaseStarted, metadata: ["minutes": "\(releaseMinutes)"])
        persistGate()
    }

    func record(_ kind: RestrictionEventKind, metadata: [String: String] = [:]) {
        restrictionEvents.append(.init(kind: kind, occurredAt: .now, metadata: metadata))
    }

    func reconcileAuthorization(isApproved: Bool) {
        let previous = settings.lastAuthorizationState
        let current = isApproved ? "approved" : "unavailable"
        guard previous != current else { return }
        if previous == "approved" && !isApproved {
            record(.authorizationLost)
            if settings.policy.mode == .strict {
                settings.achievement.streakDays = 0
                settings.policy.strictEscapeCount += 1
            }
        } else if previous == "unavailable" && isApproved {
            record(.authorizationRestored)
        }
        settings.lastAuthorizationState = current
        persistAll()
    }

    func persistAll() {
        do {
            try persistence.save(records: encodedRecords(
                planItems: planItems, timetable: timetable, templates: templates,
                settings: settings, events: restrictionEvents
            ))
            try updateWidgetSnapshot()
        } catch { errorMessage = error.localizedDescription }
    }

    func persistGate() {
        do { try shared?.save(activeGate, forKey: SharedConstants.gateSessionKey) }
        catch { errorMessage = error.localizedDescription }
    }

    func makeExportData() throws -> Data {
        let snapshot = StoicaSnapshot(planItems: planItems, timetable: timetable, templates: templates,
                                      settings: settings, events: restrictionEvents)
        return try JSONEncoder.stoica.encode(snapshot)
    }

    func importData(_ data: Data) throws {
        let snapshot = try JSONDecoder.stoica.decode(StoicaSnapshot.self, from: data)
        try SnapshotValidator.validate(snapshot)
        let records = try encodedRecords(
            planItems: snapshot.planItems, timetable: snapshot.timetable,
            templates: snapshot.templates, settings: snapshot.settings, events: snapshot.events
        )
        try persistence.save(records: records)
        planItems = snapshot.planItems
        timetable = snapshot.timetable
        templates = snapshot.templates
        settings = snapshot.settings
        restrictionEvents = snapshot.events
        try updateWidgetSnapshot()
    }

    func deleteAllData() throws {
        try persistence.deleteAll()
        planItems = []; timetable = []; templates = Self.defaultTemplates
        settings = AppSettings(); restrictionEvents = []; activeGate = nil
        shared?.removeAllStoicaValues()
        persistAll()
    }

    private func updateWidgetSnapshot() throws {
        let snapshot = WidgetSnapshot(
            nextTitle: nextItem?.title, nextDate: nextItem?.effectiveDate,
            todayTitles: Array(incompleteToday.prefix(5).map(\.title)),
            weekIncompleteCount: weekItems.filter { !$0.isCompleted }.count,
            restrictionActive: settings.policy.enabled, updatedAt: .now
        )
        try shared?.save(snapshot, forKey: SharedConstants.widgetSnapshotKey)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func pruneAuditEvents() {
        let cutoff = Calendar.current.date(byAdding: .day, value: -settings.auditRetentionDays, to: .now) ?? .distantPast
        restrictionEvents.removeAll { $0.occurredAt < cutoff }
    }

    private func encodedRecords(planItems: [PlanItem], timetable: [TimetableSlot],
                                templates: [ViewTemplate], settings: AppSettings,
                                events: [RestrictionEvent]) throws -> [String: Data] {
        [
            "planItems": try JSONEncoder.stoica.encode(planItems),
            "timetable": try JSONEncoder.stoica.encode(timetable),
            "templates": try JSONEncoder.stoica.encode(templates),
            "settings": try JSONEncoder.stoica.encode(settings),
            "restrictionEvents": try JSONEncoder.stoica.encode(events)
        ]
    }

    static let defaultTemplates: [ViewTemplate] = [
        .init(name: "学生", icon: "graduationcap", colorHex: "#2E7D32",
              components: [.oneLook, .timetable, .todo, .week], density: .standard, pinned: true),
        .init(name: "試験期間", icon: "book.closed", colorHex: "#C62828",
              components: [.todo, .week, .month], density: .detailed, pinned: true),
        .init(name: "休日", icon: "sun.max", colorHex: "#EF6C00",
              components: [.oneLook, .bucket, .todo], density: .standard, pinned: false),
        .init(name: "最小表示", icon: "rectangle.compress.vertical", colorHex: "#455A64",
              components: [.oneLook, .todo], density: .compact, pinned: false)
    ]
}

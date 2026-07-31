import Foundation

public enum PlanKind: String, Codable, CaseIterable, Sendable { case todo, `class`, event, bucket }
public enum Priority: String, Codable, CaseIterable, Sendable { case low, normal, high, critical }
public enum Requirement: String, Codable, CaseIterable, Sendable { case optional, required }
public enum PlanStatus: String, Codable, CaseIterable, Sendable { case planned, inProgress, completed, skipped, archived }
public enum PlanSource: String, Codable, CaseIterable, Sendable { case stoica, eventKit, ics }
public enum RestrictionMode: String, Codable, CaseIterable, Sendable { case standard, strict, guardian }

public struct PlanItem: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var parentID: UUID?
    public var kind: PlanKind
    public var title: String
    public var summary: String
    public var location: String
    public var url: URL?
    public var startAt: Date?
    public var endAt: Date?
    public var dueAt: Date?
    public var allDay: Bool
    public var priority: Priority
    public var requirement: Requirement
    public var status: PlanStatus
    public var recurrenceRule: String?
    public var category: String?
    public var source: PlanSource
    public var sourceIdentifier: String?
    public var createdAt: Date
    public var updatedAt: Date
    public var completedAt: Date?

    public init(
        id: UUID = UUID(), parentID: UUID? = nil, kind: PlanKind = .todo,
        title: String, summary: String = "", location: String = "", url: URL? = nil,
        startAt: Date? = nil, endAt: Date? = nil, dueAt: Date? = nil, allDay: Bool = false,
        priority: Priority = .normal, requirement: Requirement = .required,
        status: PlanStatus = .planned, recurrenceRule: String? = nil, category: String? = nil,
        source: PlanSource = .stoica, sourceIdentifier: String? = nil,
        createdAt: Date = .now, updatedAt: Date = .now, completedAt: Date? = nil
    ) {
        self.id = id; self.parentID = parentID; self.kind = kind; self.title = title
        self.summary = summary; self.location = location; self.url = url
        self.startAt = startAt; self.endAt = endAt; self.dueAt = dueAt; self.allDay = allDay
        self.priority = priority; self.requirement = requirement; self.status = status
        self.recurrenceRule = recurrenceRule; self.category = category; self.source = source
        self.sourceIdentifier = sourceIdentifier; self.createdAt = createdAt
        self.updatedAt = updatedAt; self.completedAt = completedAt
    }

    public var isCompleted: Bool { status == .completed }
    public var effectiveDate: Date? { startAt ?? dueAt }
}

public struct TimetableSlot: Identifiable, Codable, Hashable, Sendable {
    public var id = UUID()
    public var weekday: Int
    public var period: Int
    public var title: String
    public var instructor = ""
    public var location = ""
    public var url: URL?
    public var notes = ""
    public var startMinutes: Int
    public var endMinutes: Int
    public var validFrom: Date
    public var validUntil: Date
    public var overrides: [Date: SlotOverride] = [:]
    public init(weekday: Int, period: Int, title: String, startMinutes: Int, endMinutes: Int,
                validFrom: Date, validUntil: Date) {
        self.weekday = weekday; self.period = period; self.title = title
        self.startMinutes = startMinutes; self.endMinutes = endMinutes
        self.validFrom = validFrom; self.validUntil = validUntil
    }
}

public struct SlotOverride: Codable, Hashable, Sendable {
    public var cancelled = false
    public var title: String?
    public var location: String?
    public var startMinutes: Int?
    public var endMinutes: Int?
}

public enum ViewComponent: String, Codable, CaseIterable, Sendable {
    case oneLook, todo, day, week, month, timetable, bucket
}
public enum DisplayDensity: String, Codable, CaseIterable, Sendable { case compact, standard, detailed }
public struct ViewTemplate: Identifiable, Codable, Hashable, Sendable {
    public var id = UUID()
    public var name: String
    public var icon: String
    public var colorHex: String
    public var components: [ViewComponent]
    public var density: DisplayDensity
    public var filter: String?
    public var pinned: Bool
    public init(id: UUID = UUID(), name: String, icon: String, colorHex: String,
                components: [ViewComponent], density: DisplayDensity,
                filter: String? = nil, pinned: Bool = false) {
        self.id = id; self.name = name; self.icon = icon; self.colorHex = colorHex
        self.components = components; self.density = density; self.filter = filter; self.pinned = pinned
    }
}

public struct BlockSchedule: Codable, Hashable, Sendable {
    public var startMinutes: Int
    public var endMinutes: Int
    public var weekdays: Set<Int>
    public init(startMinutes: Int = 0, endMinutes: Int = 1440, weekdays: Set<Int> = Set(1...7)) {
        self.startMinutes = startMinutes; self.endMinutes = endMinutes; self.weekdays = weekdays
    }
}

public struct BlockPolicy: Identifiable, Codable, Hashable, Sendable {
    public var id = UUID()
    public var name: String
    public var enabled: Bool
    public var mode: RestrictionMode
    public var schedule: BlockSchedule
    public var releaseMinutes: Int
    public var auditLimit: Int?
    public var strictEscapeCount: Int
    public init(name: String = "メイン制限", enabled: Bool = false, mode: RestrictionMode = .standard,
                schedule: BlockSchedule = .init(), releaseMinutes: Int = 15,
                auditLimit: Int? = 100, strictEscapeCount: Int = 0) {
        self.name = name; self.enabled = enabled; self.mode = mode; self.schedule = schedule
        self.releaseMinutes = releaseMinutes; self.auditLimit = auditLimit
        self.strictEscapeCount = strictEscapeCount
    }
}

public enum GatePhase: String, Codable, Sendable {
    case affirmation, todayAudit, weekAudit, interval, justification, transcription, finalConfirmation, cooling, completed, abandoned
}
public struct GateSession: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var phase: GatePhase
    public var mode: RestrictionMode
    public var targetName: String
    public var auditItemIDs: [UUID]
    public var auditIndex: Int
    public var answers: [AuditAnswer]
    public var rebuttalCount: Int
    public var createdAt: Date
    public var lastObservedAt: Date
    public var elapsedSeconds: TimeInterval
    public var releaseUntil: Date?
    public init(id: UUID = UUID(), mode: RestrictionMode, targetName: String,
                auditItemIDs: [UUID], now: Date = .now) {
        self.id = id; self.phase = .affirmation; self.mode = mode; self.targetName = targetName
        self.auditItemIDs = auditItemIDs; self.auditIndex = 0; self.answers = []
        self.rebuttalCount = 0; self.createdAt = now; self.lastObservedAt = now
        self.elapsedSeconds = 0; self.releaseUntil = nil
    }
}

public struct AuditAnswer: Identifiable, Codable, Hashable, Sendable {
    public var id = UUID()
    public var itemID: UUID
    public var completed: Bool
    public var answeredAt: Date
}

public enum RestrictionEventKind: String, Codable, Sendable {
    case shieldApplied, releaseStarted, releaseEnded, authorizationLost, authorizationRestored,
         gateStarted, gateAbandoned, gateCompleted, emergencyRelease, strictDisabled, growthReset
}
public struct RestrictionEvent: Identifiable, Codable, Hashable, Sendable {
    public var id = UUID()
    public var kind: RestrictionEventKind
    public var occurredAt: Date
    public var metadata: [String: String]
    public init(id: UUID = UUID(), kind: RestrictionEventKind, occurredAt: Date = .now,
                metadata: [String: String] = [:]) {
        self.id = id; self.kind = kind; self.occurredAt = occurredAt; self.metadata = metadata
    }
}

public struct Achievement: Codable, Hashable, Sendable {
    public var humanLevel = 1
    public var completedCount = 0
    public var streakDays = 0
    public var savedMinutes = 0
    public var returnedToTaskCount = 0
    public init(humanLevel: Int = 1, completedCount: Int = 0, streakDays: Int = 0,
                savedMinutes: Int = 0, returnedToTaskCount: Int = 0) {
        self.humanLevel = humanLevel; self.completedCount = completedCount
        self.streakDays = streakDays; self.savedMinutes = savedMinutes
        self.returnedToTaskCount = returnedToTaskCount
    }
}

public struct AppSettings: Codable, Hashable, Sendable {
    public var onboardingStep = 0
    public var onboardingCompleted = false
    public var notificationHour = 20
    public var auditRetentionDays = 365
    public var achievement = Achievement()
    public var policy = BlockPolicy()
    public var lastAuthorizationState = "unknown"
    public var strictDisableStage = 0
    public var strictDisableAuditIDs: [UUID] = []
    public var strictDisableAuditIndex = 0
    public var strictDisableRebuttals = 0
    public var strictDisableCoolingUntil: Date?
    public init() {}
}

public struct StoicaSnapshot: Codable, Sendable {
    public static let schemaVersion = 1
    public var schemaVersion: Int
    public var exportedAt: Date
    public var planItems: [PlanItem]
    public var timetable: [TimetableSlot]
    public var templates: [ViewTemplate]
    public var settings: AppSettings
    public var events: [RestrictionEvent]
    public init(planItems: [PlanItem], timetable: [TimetableSlot], templates: [ViewTemplate],
                settings: AppSettings, events: [RestrictionEvent]) {
        self.schemaVersion = Self.schemaVersion; self.exportedAt = .now
        self.planItems = planItems; self.timetable = timetable; self.templates = templates
        self.settings = settings; self.events = events
    }
}

import Foundation

public enum SharedConstants {
    public static let appGroup = "group.com.aegis.stoica"
    public static let gateSessionKey = "activeGateSession"
    public static let familySelectionKey = "familySelection"
    public static let releaseUntilKey = "releaseUntil"
    public static let widgetSnapshotKey = "widgetSnapshot"
    public static let dailyUsageKey = "dailyUsage"
}

public struct DailyUsageSample: Identifiable, Codable, Hashable, Sendable {
    public var day: Date
    public var seconds: TimeInterval
    public var id: Date { day }

    public init(day: Date, seconds: TimeInterval) {
        self.day = day
        self.seconds = max(0, seconds)
    }
}

public enum UsageIntensityLevel: Int, Codable, CaseIterable, Sendable {
    case none = 0
    case light
    case moderate
    case heavy
    case severe

    public static func classify(seconds: TimeInterval) -> Self {
        switch max(0, seconds) / 60 {
        case 0: .none
        case ...15: .light
        case ...30: .moderate
        case ...60: .heavy
        default: .severe
        }
    }

    public var accessibilityLabel: String {
        switch self {
        case .none: "使用なし"
        case .light: "15分以下"
        case .moderate: "30分以下"
        case .heavy: "60分以下"
        case .severe: "60分超"
        }
    }
}

public struct WidgetSnapshot: Codable, Sendable {
    public var nextTitle: String?
    public var nextDate: Date?
    public var todayTitles: [String]
    public var weekIncompleteCount: Int
    public var restrictionActive: Bool
    public var updatedAt: Date
    public init(nextTitle: String?, nextDate: Date?, todayTitles: [String],
                weekIncompleteCount: Int, restrictionActive: Bool, updatedAt: Date = .now) {
        self.nextTitle = nextTitle; self.nextDate = nextDate; self.todayTitles = todayTitles
        self.weekIncompleteCount = weekIncompleteCount; self.restrictionActive = restrictionActive
        self.updatedAt = updatedAt
    }
}

public struct SharedStateStore: Sendable {
    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    public init?(suiteName: String = SharedConstants.appGroup) {
        guard let defaults = UserDefaults(suiteName: suiteName) else { return nil }
        self.defaults = defaults
    }
    public func save<T: Encodable>(_ value: T?, forKey key: String) throws {
        if let value { defaults.set(try encoder.encode(value), forKey: key) }
        else { defaults.removeObject(forKey: key) }
    }
    public func load<T: Decodable>(_ type: T.Type, forKey key: String) throws -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try decoder.decode(type, from: data)
    }
    public func removeAllStoicaValues() {
        [SharedConstants.gateSessionKey, SharedConstants.familySelectionKey,
         SharedConstants.releaseUntilKey, SharedConstants.widgetSnapshotKey,
         SharedConstants.dailyUsageKey, "extensionRestrictionEvents"].forEach(defaults.removeObject(forKey:))
    }
}

public enum SnapshotValidator {
    public static func validate(_ snapshot: StoicaSnapshot) throws {
        guard snapshot.schemaVersion == StoicaSnapshot.schemaVersion else { throw ImportError.unsupportedSchema }
        guard Set(snapshot.planItems.map(\.id)).count == snapshot.planItems.count else { throw ImportError.duplicateID }
        guard snapshot.planItems.allSatisfy({ !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            throw ImportError.invalidItem
        }
    }
    public enum ImportError: Error { case unsupportedSchema, duplicateID, invalidItem }
}

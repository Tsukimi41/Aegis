import DeviceActivity
import FamilyControls
import ManagedSettings
import StoicaCore

final class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    private let settings = ManagedSettingsStore(named: .init("stoica"))

    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        applyShield()
        record(.shieldApplied)
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        settings.clearAllSettings()
    }

    override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        super.eventDidReachThreshold(event, activity: activity)
        applyShield()
    }

    private func applyShield() {
        guard let defaults = UserDefaults(suiteName: SharedConstants.appGroup),
              let data = defaults.data(forKey: SharedConstants.familySelectionKey),
              let selection = try? PropertyListDecoder().decode(FamilyActivitySelection.self, from: data) else { return }
        settings.shield.applications = selection.applicationTokens.isEmpty ? nil : selection.applicationTokens
        settings.shield.applicationCategories = selection.categoryTokens.isEmpty ? nil : .specific(selection.categoryTokens)
        settings.shield.webDomains = selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
    }

    private func record(_ kind: RestrictionEventKind) {
        let defaults = UserDefaults(suiteName: SharedConstants.appGroup)
        let key = "extensionRestrictionEvents"
        var values = (defaults?.data(forKey: key)).flatMap { try? JSONDecoder().decode([RestrictionEvent].self, from: $0) } ?? []
        values.append(.init(kind: kind, occurredAt: .now, metadata: [:]))
        if values.count > 100 { values.removeFirst(values.count - 100) }
        defaults?.set(try? JSONEncoder().encode(values), forKey: key)
    }
}

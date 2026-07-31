import EventKit
import DeviceActivity
import Combine
import FamilyControls
import Foundation
import LocalAuthentication
import ManagedSettings
import Security
import StoreKit
import StoicaCore
import UserNotifications

@MainActor
final class ScreenTimeService: ObservableObject {
    @Published var selection = FamilyActivitySelection()
    @Published var authorizationStatus = AuthorizationCenter.shared.authorizationStatus
    private let store = ManagedSettingsStore(named: .init("stoica"))
    private let shared = SharedStateStore()

    init() {
        if let data = UserDefaults(suiteName: SharedConstants.appGroup)?.data(forKey: SharedConstants.familySelectionKey),
           let value = try? PropertyListDecoder().decode(FamilyActivitySelection.self, from: data) {
            selection = value
        }
    }

    func requestAuthorization() async throws {
        try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        authorizationStatus = AuthorizationCenter.shared.authorizationStatus
    }
    func saveSelection() throws {
        let data = try PropertyListEncoder().encode(selection)
        UserDefaults(suiteName: SharedConstants.appGroup)?.set(data, forKey: SharedConstants.familySelectionKey)
    }
    func configureSchedule(_ policy: BlockPolicy) throws {
        let center = DeviceActivityCenter()
        let allNames = (1...7).map { DeviceActivityName("stoica.restriction.\($0)") }
        center.stopMonitoring(allNames)
        guard policy.enabled else { return }
        for weekday in policy.schedule.weekdays {
            var start = DateComponents()
            start.weekday = weekday
            start.hour = policy.schedule.startMinutes / 60
            start.minute = policy.schedule.startMinutes % 60
            var end = DateComponents()
            end.weekday = policy.schedule.endMinutes > policy.schedule.startMinutes ? weekday : (weekday % 7) + 1
            end.hour = (policy.schedule.endMinutes % 1440) / 60
            end.minute = policy.schedule.endMinutes % 60
            let schedule = DeviceActivitySchedule(intervalStart: start, intervalEnd: end, repeats: true)
            try center.startMonitoring(DeviceActivityName("stoica.restriction.\(weekday)"), during: schedule)
        }
    }
    func applyShield() {
        store.shield.applications = selection.applicationTokens.isEmpty ? nil : selection.applicationTokens
        store.shield.applicationCategories = selection.categoryTokens.isEmpty ? nil : .specific(selection.categoryTokens)
        store.shield.webDomains = selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
    }
    func clearShieldTemporarily(until: Date) {
        store.clearAllSettings()
        try? shared?.save(until, forKey: SharedConstants.releaseUntilKey)
    }
    func reconcile(now: Date = .now) {
        authorizationStatus = AuthorizationCenter.shared.authorizationStatus
        let release: Date? = try? shared?.load(Date.self, forKey: SharedConstants.releaseUntilKey)
        if release == nil || release! <= now { applyShield() }
    }
    var isAuthorized: Bool {
        authorizationStatus != .denied && authorizationStatus != .notDetermined
    }
}


actor CalendarService {
    private let store = EKEventStore()
    func requestAccess() async throws -> Bool {
        if #available(iOS 17, *) { return try await store.requestFullAccessToEvents() }
        return try await withCheckedThrowingContinuation { continuation in
            store.requestAccess(to: .event) { granted, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: granted) }
            }
        }
    }
    func events(from start: Date, to end: Date) -> [PlanItem] {
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate).map {
            PlanItem(kind: .event, title: $0.title ?? "名称未設定", summary: $0.notes ?? "",
                     location: $0.location ?? "", url: $0.url, startAt: $0.startDate,
                     endAt: $0.endDate, allDay: $0.isAllDay, requirement: .optional,
                     source: .eventKit, sourceIdentifier: $0.eventIdentifier)
        }
    }
}

actor NotificationService {
    func requestAuthorization() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])
    }
    func schedule(identifier: String, title: String, body: String, date: Date, deepLink: String) async throws {
        let content = UNMutableNotificationContent()
        content.title = title; content.body = body; content.sound = .default
        content.userInfo = ["deepLink": deepLink]
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let request = UNNotificationRequest(identifier: identifier, content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
        try await UNUserNotificationCenter.current().add(request)
    }
    func cancelAll() { UNUserNotificationCenter.current().removeAllPendingNotificationRequests() }
    func rebuild(for items: [PlanItem], dailyPlanningHour: Int) async throws {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        let future = items.compactMap { item -> (PlanItem, Date)? in
            guard !item.isCompleted, let due = item.dueAt, due > .now else { return nil }
            return (item, due)
        }.sorted { $0.1 < $1.1 }.prefix(55)
        for (item, due) in future {
            try await schedule(identifier: "due.\(item.id.uuidString)", title: "期限が近づいています",
                               body: item.title, date: due,
                               deepLink: "stoica://task/\(item.id.uuidString)")
        }
        let content = UNMutableNotificationContent()
        content.title = "明日の計画を作成"
        content.body = "未分類タスクを確認し、明日の最優先事項を決めましょう。"
        content.sound = .default
        content.userInfo = ["deepLink": "stoica://today"]
        let trigger = UNCalendarNotificationTrigger(
            dateMatching: DateComponents(hour: dailyPlanningHour, minute: 0), repeats: true
        )
        try await center.add(UNNotificationRequest(identifier: "daily.planning", content: content, trigger: trigger))
    }
}

enum KeychainService {
    static func savePassword(_ password: String) throws {
        let data = Data(password.utf8)
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
    static func verifyPassword(_ password: String) -> Bool {
        var result: CFTypeRef?
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return false }
        return data == Data(password.utf8)
    }
    static func deletePassword() { SecItemDelete(query as CFDictionary) }
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.aegis.stoica.strict",
         kSecAttrAccount as String: "strict-password"]
    }
}

actor PurchaseService {
    enum PurchaseError: Error { case productUnavailable, unverified, pending, cancelled }
    func purchase(productID: String) async throws {
        guard let product = try await Product.products(for: [productID]).first else { throw PurchaseError.productUnavailable }
        switch try await product.purchase() {
        case .success(let verification):
            guard case .verified(let transaction) = verification else { throw PurchaseError.unverified }
            await transaction.finish()
        case .pending: throw PurchaseError.pending
        case .userCancelled: throw PurchaseError.cancelled
        @unknown default: throw PurchaseError.unverified
        }
    }
}

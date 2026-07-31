import XCTest
@testable import StoicaCore

final class PlanQueriesTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .iso8601)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }

    func testTodayUsesDueDateWhenStartIsMissing() {
        let now = date(2026, 7, 31, 12)
        let today = PlanItem(title: "today", dueAt: date(2026, 7, 31, 20))
        let tomorrow = PlanItem(title: "tomorrow", dueAt: date(2026, 8, 1, 8))
        XCTAssertEqual(PlanQueries.today([tomorrow, today], now: now, calendar: calendar).map(\.title), ["today"])
    }

    func testRequiredAuditExcludesOptionalCompletedAndArchived() {
        let now = date(2026, 7, 31, 12)
        let required = PlanItem(title: "required", dueAt: now, requirement: .required)
        let optional = PlanItem(title: "optional", dueAt: now, requirement: .optional)
        let completed = PlanItem(title: "completed", dueAt: now, status: .completed)
        let archived = PlanItem(title: "archived", dueAt: now, status: .archived)
        XCTAssertEqual(PlanQueries.requiredAudit([optional, completed, archived, required], now: now, calendar: calendar).map(\.title), ["required"])
    }

    func testCriticalItemsSortBeforeEarlierNormalItems() {
        let now = date(2026, 7, 31, 12)
        let normal = PlanItem(title: "normal", dueAt: now.addingTimeInterval(-100), priority: .normal)
        let critical = PlanItem(title: "critical", dueAt: now, priority: .critical)
        XCTAssertEqual(PlanQueries.today([normal, critical], now: now, calendar: calendar).map(\.title), ["critical", "normal"])
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }
}

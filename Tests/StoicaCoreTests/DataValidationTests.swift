import XCTest
@testable import StoicaCore

final class DataValidationTests: XCTestCase {
    func testValidSnapshot() throws {
        let snapshot = StoicaSnapshot(planItems: [PlanItem(title: "Valid")], timetable: [],
                                      templates: [], settings: AppSettings(), events: [])
        XCTAssertNoThrow(try SnapshotValidator.validate(snapshot))
    }

    func testDuplicateIDIsRejectedBeforeImport() {
        let id = UUID()
        let snapshot = StoicaSnapshot(planItems: [
            PlanItem(id: id, title: "One"), PlanItem(id: id, title: "Two")
        ], timetable: [], templates: [], settings: AppSettings(), events: [])
        XCTAssertThrowsError(try SnapshotValidator.validate(snapshot))
    }

    func testBlankTitleIsRejectedBeforeImport() {
        let snapshot = StoicaSnapshot(planItems: [PlanItem(title: "  \n")], timetable: [],
                                      templates: [], settings: AppSettings(), events: [])
        XCTAssertThrowsError(try SnapshotValidator.validate(snapshot))
    }

    func testAffirmationCatalogContainsOneHundredUniqueGroundedMessages() {
        let achievement = Achievement(humanLevel: 2, completedCount: 12, streakDays: 3,
                                      savedMinutes: 45, returnedToTaskCount: 8)
        let values = (0..<AffirmationCatalog.count).map {
            AffirmationCatalog.message(index: $0, achievement: achievement)
        }
        XCTAssertEqual(Set(values).count, 100)
        XCTAssertTrue(values.allSatisfy { $0.contains("12") || $0.contains("45") || $0.contains("8") || $0.contains("3") })
    }

    func testDailyUsageNeverStoresNegativeDuration() throws {
        let sample = DailyUsageSample(day: Date(timeIntervalSince1970: 1_000), seconds: -120)
        XCTAssertEqual(sample.seconds, 0)
        let data = try JSONEncoder().encode(sample)
        XCTAssertEqual(try JSONDecoder().decode(DailyUsageSample.self, from: data), sample)
    }

    func testUsageIntensityBoundaries() {
        XCTAssertEqual(UsageIntensityLevel.classify(seconds: 0), .none)
        XCTAssertEqual(UsageIntensityLevel.classify(seconds: 15 * 60), .light)
        XCTAssertEqual(UsageIntensityLevel.classify(seconds: 15 * 60 + 1), .moderate)
        XCTAssertEqual(UsageIntensityLevel.classify(seconds: 30 * 60), .moderate)
        XCTAssertEqual(UsageIntensityLevel.classify(seconds: 60 * 60), .heavy)
        XCTAssertEqual(UsageIntensityLevel.classify(seconds: 60 * 60 + 1), .severe)
    }
}

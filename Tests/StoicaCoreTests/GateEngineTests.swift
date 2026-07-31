import XCTest
@testable import StoicaCore

final class GateEngineTests: XCTestCase {
    func testValidGateProgression() throws {
        let item = UUID()
        let start = Date(timeIntervalSince1970: 1_000)
        var session = GateSession(mode: .standard, targetName: "Test", auditItemIDs: [item], now: start)
        let engine = GateEngine()
        try engine.advance(&session, to: .todayAudit, now: start)
        try engine.recordAnswer(false, itemID: item, in: &session, now: start.addingTimeInterval(1))
        try engine.advance(&session, to: .justification, now: start.addingTimeInterval(2))
        try engine.advance(&session, to: .transcription, now: start.addingTimeInterval(3))
        try engine.advance(&session, to: .finalConfirmation, now: start.addingTimeInterval(4))
        try engine.advance(&session, to: .completed, now: start.addingTimeInterval(5))
        XCTAssertEqual(session.phase, .completed)
        XCTAssertEqual(session.answers.count, 1)
        XCTAssertEqual(session.elapsedSeconds, 5, accuracy: 0.001)
    }

    func testInvalidTransitionIsRejected() {
        var session = GateSession(mode: .standard, targetName: "Test", auditItemIDs: [])
        XCTAssertThrowsError(try GateEngine().advance(&session, to: .completed)) {
            XCTAssertEqual($0 as? GateError, .invalidTransition)
        }
    }

    func testClockRollbackIsRejected() {
        let start = Date(timeIntervalSince1970: 10_000)
        var session = GateSession(mode: .strict, targetName: "Test", auditItemIDs: [], now: start)
        XCTAssertThrowsError(try GateEngine().observe(&session, now: start.addingTimeInterval(-3))) {
            XCTAssertEqual($0 as? GateError, .clockRollback)
        }
    }

    func testAnswerMustMatchCurrentItem() throws {
        let current = UUID()
        var session = GateSession(mode: .standard, targetName: "Test", auditItemIDs: [current])
        try GateEngine().advance(&session, to: .todayAudit)
        XCTAssertThrowsError(try GateEngine().recordAnswer(true, itemID: UUID(), in: &session)) {
            XCTAssertEqual($0 as? GateError, .invalidSession)
        }
    }

    func testStrictnessEscalatesAtEveryBoundary() {
        XCTAssertEqual(Strictness.level(for: 0).coolingSeconds, 15 * 60)
        XCTAssertEqual(Strictness.level(for: 1).rebuttals, 4)
        XCTAssertEqual(Strictness.level(for: 2).transcriptionCharacters, 800)
        XCTAssertEqual(Strictness.level(for: 3).coolingSeconds, 6 * 60 * 60)
        XCTAssertEqual(Strictness.level(for: 4).productID, "strict_release_30000")
    }

    func testReasonRuleRequiresConcreteReason() {
        let weak = ReasonRuleEngine().evaluate(String(repeating: "気分転換したい。", count: 30))
        XCTAssertFalse(weak.accepted)
        let strong = ReasonRuleEngine().evaluate(
            String(repeating: "本日が提出期限で緊急です。PCという代わりの手段はなく、認証のため今すぐ確認します。", count: 8)
        )
        XCTAssertTrue(strong.accepted)
    }
}

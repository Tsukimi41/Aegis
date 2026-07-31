import Foundation

public struct Strictness: Equatable, Sendable {
    public let coolingSeconds: TimeInterval
    public let rebuttals: Int
    public let transcriptionCharacters: Int
    public let productID: String
    public static func level(for escapeCount: Int) -> Strictness {
        switch escapeCount {
        case ..<1: return .init(coolingSeconds: 15 * 60, rebuttals: 3, transcriptionCharacters: 300, productID: "strict_release_500")
        case 1: return .init(coolingSeconds: 30 * 60, rebuttals: 4, transcriptionCharacters: 500, productID: "strict_release_1000")
        case 2: return .init(coolingSeconds: 60 * 60, rebuttals: 5, transcriptionCharacters: 800, productID: "strict_release_5000")
        case 3: return .init(coolingSeconds: 6 * 60 * 60, rebuttals: 7, transcriptionCharacters: 1200, productID: "strict_release_10000")
        default: return .init(coolingSeconds: 24 * 60 * 60, rebuttals: 10, transcriptionCharacters: 2000, productID: "strict_release_30000")
        }
    }
}

public enum GateError: Error, Equatable { case invalidTransition, invalidSession, clockRollback, insufficientInput }

public struct GateEngine: Sendable {
    public init() {}

    public func advance(_ session: inout GateSession, to next: GatePhase, now: Date = .now) throws {
        try observe(&session, now: now)
        let allowed: [GatePhase: Set<GatePhase>] = [
            .affirmation: [.todayAudit, .weekAudit, .abandoned],
            .todayAudit: [.todayAudit, .interval, .weekAudit, .justification, .abandoned],
            .weekAudit: [.weekAudit, .interval, .justification, .abandoned],
            .interval: [.todayAudit, .weekAudit, .abandoned],
            .justification: [.justification, .transcription, .abandoned],
            .transcription: [.finalConfirmation, .abandoned],
            .finalConfirmation: [.cooling, .completed, .abandoned],
            .cooling: [.completed, .abandoned],
            .completed: [], .abandoned: []
        ]
        guard allowed[session.phase, default: []].contains(next) else { throw GateError.invalidTransition }
        session.phase = next
    }

    public func recordAnswer(_ completed: Bool, itemID: UUID, in session: inout GateSession, now: Date = .now) throws {
        try observe(&session, now: now)
        guard session.auditIndex < session.auditItemIDs.count,
              session.auditItemIDs[session.auditIndex] == itemID else { throw GateError.invalidSession }
        session.answers.append(.init(itemID: itemID, completed: completed, answeredAt: now))
        session.auditIndex += 1
    }

    public func validateJustification(_ value: String, minimum: Int = 200) throws {
        guard value.trimmingCharacters(in: .whitespacesAndNewlines).count >= minimum else {
            throw GateError.insufficientInput
        }
    }

    public func validateTranscription(input: String, expected: String) throws {
        guard input == expected else { throw GateError.insufficientInput }
    }

    public func observe(_ session: inout GateSession, now: Date) throws {
        guard now >= session.lastObservedAt.addingTimeInterval(-2) else { throw GateError.clockRollback }
        session.elapsedSeconds += max(0, now.timeIntervalSince(session.lastObservedAt))
        session.lastObservedAt = now
    }
}

public struct ReasonEvaluation: Equatable, Sendable {
    public var accepted: Bool
    public var score: Int
    public var rebuttal: String
}

public struct ReasonRuleEngine: Sendable {
    public init() {}
    public func evaluate(_ text: String, now: Date = .now) -> ReasonEvaluation {
        let normalized = text.lowercased()
        var score = text.count >= 200 ? 1 : 0
        let urgency = ["緊急", "期限", "本日", "今すぐ", "emergency", "deadline"]
        let specificity = ["ため", "連絡", "確認", "提出", "予約", "認証"]
        let alternatives = ["代わり", "他の方法", "pc", "電話", "後で"]
        if urgency.contains(where: normalized.contains) { score += 2 }
        if specificity.contains(where: normalized.contains) { score += 1 }
        if alternatives.contains(where: normalized.contains) { score += 1 }
        let rebuttal: String
        if text.count < 200 { rebuttal = "理由が200文字に達していません。必要性を具体的に説明してください。" }
        else if score < 3 { rebuttal = "その理由には、今でなければならない具体的な根拠がありません。" }
        else { rebuttal = "理由は具体的です。それでも今日の最優先事項との矛盾がないか再確認してください。" }
        return .init(accepted: score >= 3, score: score, rebuttal: rebuttal)
    }
}

public enum PlanQueries {
    public static func today(_ items: [PlanItem], now: Date = .now, calendar: Calendar = .current) -> [PlanItem] {
        items.filter {
            guard $0.status != .archived, let date = $0.effectiveDate else { return false }
            return calendar.isDate(date, inSameDayAs: now)
        }.sorted(by: order)
    }
    public static func week(_ items: [PlanItem], now: Date = .now, calendar: Calendar = .current) -> [PlanItem] {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: now) else { return [] }
        return items.filter {
            guard $0.status != .archived, let date = $0.effectiveDate else { return false }
            return interval.contains(date)
        }.sorted(by: order)
    }
    public static func requiredAudit(_ items: [PlanItem], now: Date = .now, calendar: Calendar = .current) -> [PlanItem] {
        week(items, now: now, calendar: calendar).filter { $0.requirement == .required && !$0.isCompleted }
    }
    private static func order(_ lhs: PlanItem, _ rhs: PlanItem) -> Bool {
        if lhs.priority != rhs.priority {
            let rank: [Priority: Int] = [.critical: 0, .high: 1, .normal: 2, .low: 3]
            return rank[lhs.priority, default: 9] < rank[rhs.priority, default: 9]
        }
        return (lhs.effectiveDate ?? .distantFuture) < (rhs.effectiveDate ?? .distantFuture)
    }
}

public enum AffirmationCatalog {
    private static let subjects = [
        "今ここで戻る選択", "今日の最優先タスクに向き合うこと", "衝動の前で立ち止まること",
        "端末を置く決断", "予定をもう一度確認すること", "小さな一件を終えること",
        "現実の時間を守ること", "明日の自分を助けること", "計画へ戻ること", "短期的快楽を見送ること"
    ]
    private static let outcomes = [
        "自分で時間を選んだ証拠です", "未来の自分への投票です", "確かな自制の成功です",
        "現実の成長へつながります", "今日を取り戻す一歩です", "積み上げとして残ります",
        "長期的な目標を守ります", "終えた実感へ近づきます", "生活の主導権を取り戻します", "次の良い判断を易しくします"
    ]
    public static let count = 100
    public static func message(index: Int, achievement: Achievement) -> String {
        let normalized = ((index % count) + count) % count
        let base = "\(subjects[normalized / 10])は、\(outcomes[normalized % 10])。"
        let evidence: [String] = [
            "これまでに\(achievement.completedCount)件を完了しています。",
            "\(achievement.savedMinutes)分を現実へ戻しています。",
            "\(achievement.returnedToTaskCount)回、タスクへ戻りました。",
            "現在の連続記録は\(achievement.streakDays)日です。"
        ]
        return base + evidence[normalized % evidence.count]
    }
}

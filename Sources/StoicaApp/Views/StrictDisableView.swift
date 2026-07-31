import SwiftUI
import StoicaCore

struct StrictDisableView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var screenTime: ScreenTimeService
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var reason = ""
    @State private var rebuttal = ""
    @State private var resetConfirmation = false
    @State private var purchaseRunning = false
    @State private var now = Date.now
    private let rules = ReasonRuleEngine()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("峻厳モード恒久解除").font(.title2.bold())
                    Spacer()
                    Button("撤回") { dismiss() }.foregroundStyle(.green)
                }
                ProgressView(value: Double(stage), total: 6).tint(.red)
                ScrollView { content.frame(maxWidth: .infinity, alignment: .leading) }
                Button("解除を撤回して制限を維持") { dismiss() }
                    .buttonStyle(.borderedProminent).tint(.green).frame(maxWidth: .infinity)
            }.padding().foregroundStyle(.white)
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled()
        .task {
            while !Task.isCancelled {
                now = .now
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch stage {
        case 0: authentication
        case 1: fullAudit
        case 2: reasonAndRebuttals
        case 3: penalty
        case 4: growthReset
        case 5: cooling
        default: finalConfirmation
        }
    }

    private var authentication: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("1. 専用パスワード").font(.largeTitle.bold())
            Text("パスワードを忘れても、以降の関門は省略されません。")
                .foregroundStyle(.secondary)
            SecureField("専用パスワード", text: $password)
                .textFieldStyle(.roundedBorder).foregroundStyle(.black)
            Button("検証して全件監査へ") {
                guard KeychainService.verifyPassword(password) else {
                    model.errorMessage = "パスワードが一致しません。"
                    return
                }
                let calendar = Calendar.current
                let start = calendar.date(byAdding: .day, value: -7, to: .now) ?? .distantPast
                let end = calendar.date(byAdding: .day, value: 7, to: .now) ?? .distantFuture
                model.settings.strictDisableAuditIDs = model.planItems.filter {
                    guard $0.status != .archived, let date = $0.effectiveDate else { return false }
                    return start...end ~= date
                }.sorted { ($0.effectiveDate ?? .distantFuture) < ($1.effectiveDate ?? .distantFuture) }.map(\.id)
                model.settings.strictDisableAuditIndex = 0
                advance()
                password = ""
            }.buttonStyle(.bordered)
        }
    }

    private var fullAudit: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("2. 過去7日・今日・未来7日の全件監査").font(.title2.bold())
            Text("\(min(model.settings.strictDisableAuditIndex + 1, auditIDs.count)) / \(auditIDs.count)")
                .font(.headline.monospacedDigit())
            if let item = auditItem {
                Text(item.title).font(.largeTitle.bold())
                if let date = item.effectiveDate { Text(date.formatted()).foregroundStyle(.secondary) }
                HStack {
                    Button("完了") { audit(true, item: item) }.buttonStyle(.borderedProminent).tint(.green)
                    Button("未完了") { audit(false, item: item) }.buttonStyle(.bordered).tint(.red)
                }.controlSize(.large)
                if model.settings.strictDisableAuditIndex > 0 &&
                    model.settings.strictDisableAuditIndex % 3 == 0 {
                    Text("ここで解除を撤回し、タスクへ戻ることができます。").foregroundStyle(.green)
                }
            } else {
                Text("全件を監査しました。")
                Button("400文字の解除理由へ") { advance() }.buttonStyle(.bordered)
            }
        }
    }

    private var reasonAndRebuttals: some View {
        let required = Strictness.level(for: model.settings.policy.strictEscapeCount).rebuttals
        return VStack(alignment: .leading, spacing: 14) {
            Text("3. 解除理由と反論").font(.largeTitle.bold())
            Text("400文字以上。回答 \(model.settings.strictDisableRebuttals) / \(required)")
            TextEditor(text: $reason).frame(minHeight: 220).scrollContentBackground(.hidden)
                .padding(8).overlay(RoundedRectangle(cornerRadius: 8).stroke(.gray))
            Text("\(reason.count) / 400文字").font(.caption).monospacedDigit()
            if !rebuttal.isEmpty { Text(rebuttal).foregroundStyle(.red).font(.headline) }
            Button("回答を検証") {
                guard reason.trimmingCharacters(in: .whitespacesAndNewlines).count >= 400 else { return }
                rebuttal = rules.evaluate(reason).rebuttal
                model.settings.strictDisableRebuttals += 1
                reason = ""
                if model.settings.strictDisableRebuttals >= required { advance() }
                else { model.persistAll() }
            }.buttonStyle(.bordered).disabled(reason.count < 400)
            Text("入力本文は保存しません。文字数と進行段階だけを保持します。")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var penalty: some View {
        let strictness = Strictness.level(for: model.settings.policy.strictEscapeCount)
        return VStack(alignment: .leading, spacing: 18) {
            Text("4. ペナルティ").font(.largeTitle.bold())
            Text("課金完了だけでは解除されません。成長リセット確認と冷却時間が続きます。")
            Button(purchaseRunning ? "App Storeを確認中…" : "事前登録した消耗型商品で続行") {
                purchaseRunning = true
                Task {
                    do { try await PurchaseService().purchase(productID: strictness.productID); advance() }
                    catch { model.errorMessage = "購入は完了していません。苦行ルートを選べます。\(error.localizedDescription)" }
                    purchaseRunning = false
                }
            }.buttonStyle(.bordered).disabled(purchaseRunning)
            Divider()
            Text("課金なし苦行ルート").font(.headline)
            Text("全件監査を完了済みです。追加の確認文を入力して続行します。")
            Button("苦行ルートで続行") { advance() }.buttonStyle(.bordered)
        }
    }

    private var growthReset: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("5. 成長表示のリセット").font(.largeTitle.bold())
            Text("人間レベル \(model.settings.achievement.humanLevel)、連続 \(model.settings.achievement.streakDays)日、節約 \(model.settings.achievement.savedMinutes)分の表示が初期状態へ戻ります。予定とタスクは削除しません。")
            Toggle("リセットを理解し、実行する", isOn: $resetConfirmation).tint(.red)
            Button("リセットして冷却を開始") {
                guard resetConfirmation else { return }
                model.record(.growthReset, metadata: [
                    "level": "\(model.settings.achievement.humanLevel)",
                    "streak": "\(model.settings.achievement.streakDays)",
                    "savedMinutes": "\(model.settings.achievement.savedMinutes)"
                ])
                model.settings.achievement = Achievement()
                model.settings.strictDisableCoolingUntil = .now.addingTimeInterval(
                    Strictness.level(for: model.settings.policy.strictEscapeCount).coolingSeconds
                )
                advance()
            }.buttonStyle(.bordered).tint(.red).disabled(!resetConfirmation)
        }
    }

    private var cooling: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("6. 強制冷却").font(.largeTitle.bold())
            Text(remainingText).font(.system(size: 44, weight: .black, design: .rounded)).monospacedDigit()
            Text("端末時刻の巻き戻しが検出された場合、解除を進めません。")
                .foregroundStyle(.secondary)
            if remaining <= 0 { Button("最終確認へ") { advance() }.buttonStyle(.bordered) }
        }
    }

    private var finalConfirmation: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("最終確認").font(.largeTitle.bold())
            Text("峻厳モードを標準モードへ変更し、現在の恒久解除回数を増加します。")
            Button("峻厳モードを恒久解除") {
                guard remaining <= 0 else { return }
                model.settings.policy.mode = .standard
                model.settings.policy.strictEscapeCount += 1
                model.settings.strictDisableStage = 0
                model.settings.strictDisableAuditIDs = []
                model.settings.strictDisableAuditIndex = 0
                model.settings.strictDisableRebuttals = 0
                model.settings.strictDisableCoolingUntil = nil
                model.record(.strictDisabled)
                KeychainService.deletePassword()
                model.persistAll()
                try? screenTime.configureSchedule(model.settings.policy)
                dismiss()
            }.buttonStyle(.bordered).tint(.red)
        }
    }

    private var stage: Int { model.settings.strictDisableStage }
    private var auditIDs: [UUID] { model.settings.strictDisableAuditIDs }
    private var auditItem: PlanItem? {
        guard model.settings.strictDisableAuditIndex < auditIDs.count else { return nil }
        let id = auditIDs[model.settings.strictDisableAuditIndex]
        return model.planItems.first { $0.id == id }
    }
    private var remaining: TimeInterval {
        max(0, (model.settings.strictDisableCoolingUntil ?? .distantPast).timeIntervalSince(now))
    }
    private var remainingText: String {
        let total = Int(remaining)
        return String(format: "%02d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
    }
    private func audit(_ completed: Bool, item: PlanItem) {
        if completed && !item.isCompleted { model.toggleCompletion(item.id) }
        model.settings.strictDisableAuditIndex += 1
        model.persistAll()
    }
    private func advance() {
        model.settings.strictDisableStage += 1
        model.persistAll()
    }
}

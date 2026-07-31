import FamilyControls
import ManagedSettings
import SwiftUI
import StoicaCore

struct BlockView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var screenTime: ScreenTimeService
    @State private var showingPicker = false
    @State private var showingStrictSetup = false
    @State private var showingStrictDisable = false

    var body: some View {
        Form {
            Section("Screen Time") {
                HStack {
                    Label("認可状態", systemImage: "lock.shield")
                    Spacer()
                    Text(statusLabel).foregroundStyle(statusColor)
                }
                Button("Screen Timeアクセスを許可") {
                    Task {
                        do { try await screenTime.requestAuthorization() }
                        catch { model.errorMessage = error.localizedDescription }
                    }
                }
                Button("対象アプリ・カテゴリ・Webサイトを選択") { showingPicker = true }
                Text("選択: アプリ \(screenTime.selection.applicationTokens.count) / カテゴリ \(screenTime.selection.categoryTokens.count) / Web \(screenTime.selection.webDomainTokens.count)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("制限") {
                Toggle("制限を有効にする", isOn: Binding(
                    get: { model.settings.policy.enabled },
                    set: {
                        model.settings.policy.enabled = $0
                        if $0 { screenTime.applyShield() }
                        else { ManagedSettingsStore(named: .init("stoica")).clearAllSettings() }
                        do { try screenTime.configureSchedule(model.settings.policy) }
                        catch { model.errorMessage = error.localizedDescription }
                        model.persistAll()
                    }
                ))
                Picker("モード", selection: $model.settings.policy.mode) {
                    Text("標準").tag(RestrictionMode.standard)
                    Text("峻厳").tag(RestrictionMode.strict)
                }.disabled(model.settings.policy.mode == .strict)
                Picker("一時解放", selection: $model.settings.policy.releaseMinutes) {
                    ForEach(allowedReleaseMinutes, id: \.self) { Text("\($0)分").tag($0) }
                }
                DatePicker("開始", selection: scheduleTime(\.startMinutes), displayedComponents: .hourAndMinute)
                DatePicker("終了", selection: scheduleTime(\.endMinutes), displayedComponents: .hourAndMinute)
                if model.settings.policy.mode == .strict {
                    Button("峻厳モードの恒久解除フロー") { showingStrictDisable = true }.foregroundStyle(.red)
                } else {
                    Button("峻厳モードを設定") { showingStrictSetup = true }.foregroundStyle(.red)
                }
            }
            Section("自己診断") {
                LabeledContent("認可", value: statusLabel)
                LabeledContent("選択済み", value: screenTime.selection.applicationTokens.isEmpty ? "未設定" : "設定済み")
                LabeledContent("シールド", value: model.settings.policy.enabled ? "有効" : "無効")
                Button("設定を再適用") { screenTime.reconcile() }
                Button("関門をテスト") { model.beginGate(target: "テスト対象") }
            }
        }
        .navigationTitle("Block")
        .familyActivityPicker(isPresented: $showingPicker, selection: $screenTime.selection)
        .onChange(of: screenTime.selection) { _ in
            do { try screenTime.saveSelection(); if model.settings.policy.enabled { screenTime.applyShield() } }
            catch { model.errorMessage = error.localizedDescription }
        }
        .sheet(isPresented: $showingStrictSetup) { StrictSetupView() }
        .fullScreenCover(isPresented: $showingStrictDisable) { StrictDisableView() }
    }

    private var allowedReleaseMinutes: [Int] {
        model.settings.policy.mode == .standard ? [5, 15, 30] : [5, 15]
    }
    private var statusLabel: String {
        switch screenTime.authorizationStatus { case .approved: "認可済み"; case .denied: "拒否"; default: "未確定" }
    }
    private var statusColor: Color { screenTime.authorizationStatus == .approved ? .green : .red }
    private func scheduleTime(_ keyPath: WritableKeyPath<BlockSchedule, Int>) -> Binding<Date> {
        Binding {
            let minutes = model.settings.policy.schedule[keyPath: keyPath]
            return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
        } set: { date in
            let components = Calendar.current.dateComponents([.hour, .minute], from: date)
            model.settings.policy.schedule[keyPath: keyPath] = (components.hour ?? 0) * 60 + (components.minute ?? 0)
            model.persistAll()
            try? screenTime.configureSchedule(model.settings.policy)
        }
    }
}

private struct StrictSetupView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmation = ""
    @State private var password = ""
    @State private var acceptedLimit = false
    private let requiredText = "私は峻厳モードが通常設定から直接解除できず、iOS設定からの認可解除までは防げないことを理解しました"

    var body: some View {
        NavigationStack {
            Form {
                Section("有効化前の確認") {
                    LabeledContent("対象", value: "選択済みアプリ・カテゴリ")
                    LabeledContent("課金系列", value: "500円相当〜30,000円相当")
                    LabeledContent("最低冷却", value: "15分（解除回数で増加）")
                    Text("恒久解除では、全件監査・長文入力・反論・ペナルティ・成長表示リセット確認・冷却が必要です。")
                }
                Section("技術的限界") {
                    Toggle("設定から認可解除できる限界を理解した", isOn: $acceptedLimit)
                    Text(requiredText).font(.caption)
                    TextEditor(text: $confirmation).frame(minHeight: 110)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Section("専用パスワード") {
                    SecureField("12文字以上", text: $password)
                    Text("端末内Keychainにのみ保存します。生体認証だけでは解除できません。")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Button("峻厳モードを有効化") {
                    do {
                        try KeychainService.savePassword(password)
                        model.settings.policy.mode = .strict
                        model.settings.policy.enabled = true
                        model.persistAll()
                        dismiss()
                    } catch { model.errorMessage = error.localizedDescription }
                }
                .disabled(!acceptedLimit || confirmation != requiredText || password.count < 12)
                .foregroundStyle(.red)
            }
            .navigationTitle("峻厳モード")
            .toolbar { Button("閉じる") { dismiss() } }
        }
    }
}

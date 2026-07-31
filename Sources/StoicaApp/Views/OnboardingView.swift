import FamilyControls
import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var screenTime: ScreenTimeService
    @State private var showingPicker = false

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: icon).font(.system(size: 64)).foregroundStyle(.green)
            Text(title).font(.largeTitle.bold()).multilineTextAlignment(.center)
            Text(detail).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal)
            action
            Spacer()
            ProgressView(value: Double(model.settings.onboardingStep + 1), total: 7)
            Button(model.settings.onboardingStep == 6 ? "Stoicaを始める" : "次へ") { advance() }
                .buttonStyle(.borderedProminent).controlSize(.large)
        }
        .padding()
        .familyActivityPicker(isPresented: $showingPicker, selection: $screenTime.selection)
        .onChange(of: screenTime.selection) { _ in try? screenTime.saveSelection() }
    }

    @ViewBuilder private var action: some View {
        switch model.settings.onboardingStep {
        case 1:
            Button("通知を許可") { Task { _ = try? await NotificationService().requestAuthorization() } }.buttonStyle(.bordered)
        case 2:
            Button("カレンダーを許可") { Task { _ = try? await CalendarService().requestAccess() } }.buttonStyle(.bordered)
        case 3:
            Button("Screen Timeを許可") { Task { try? await screenTime.requestAuthorization() } }.buttonStyle(.bordered)
        case 4:
            Button("対象アプリを選ぶ") { showingPicker = true }.buttonStyle(.bordered)
        case 5:
            Text("ホーム画面を長押し → 編集 → ウィジェットを追加 → Stoica")
                .font(.callout).padding().background(.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
        default: EmptyView()
        }
    }
    private var title: String {
        ["時間を、自分で選ぶ", "通知", "カレンダー", "Screen Time", "対象を選択", "ウィジェット", "準備完了"][model.settings.onboardingStep]
    }
    private var detail: String {
        [
            "Stoicaは対象アプリを遮断し、現実のタスクへ戻る選択を支えます。医療・治療アプリではありません。",
            "今日の計画、期限、明日の授業を端末内の通知で知らせます。拒否しても主要機能は使えます。",
            "端末カレンダーを統合表示します。内容を外部サーバーへ送信せず、拒否してもStoica単体で使えます。",
            "選択したアプリやWebサイトをOSレベルでシールドするために必要です。設定から認可解除できる技術的限界があります。",
            "電話、決済、交通、認証、医療など生活に不可欠なアプリは対象にしないでください。",
            "次の予定と未完了数を、ホーム画面・ロック画面から確認できます。iOSの制約で自動追加はできません。",
            "データは端末内だけに保存されます。自動クラウド復旧はないため、定期的にJSONを書き出してください。"
        ][model.settings.onboardingStep]
    }
    private var icon: String {
        ["shield.checkered", "bell", "calendar", "lock.shield", "apps.iphone", "rectangle.3.group", "checkmark.seal"][model.settings.onboardingStep]
    }
    private func advance() {
        if model.settings.onboardingStep < 6 { model.settings.onboardingStep += 1 }
        else { model.settings.onboardingCompleted = true }
        model.persistAll()
    }
}

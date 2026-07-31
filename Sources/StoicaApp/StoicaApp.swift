import SwiftUI
import StoicaCore
import UserNotifications
import UIKit

@main
struct StoicaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()
    @StateObject private var screenTime = ScreenTimeService()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(screenTime)
                .onOpenURL(perform: handle)
                .alert("エラー", isPresented: Binding(
                    get: { model.errorMessage != nil },
                    set: { if !$0 { model.errorMessage = nil } }
                )) { Button("閉じる", role: .cancel) {} } message: {
                    Text(model.errorMessage ?? "")
                }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                screenTime.reconcile()
                model.reconcileAuthorization(isApproved: screenTime.isAuthorized)
            }
        }
    }

    private func handle(_ url: URL) {
        guard url.scheme == "stoica" else { return }
        switch url.host {
        case "gate": model.beginGate()
        case "task":
            if let idText = url.pathComponents.dropFirst().first, let id = UUID(uuidString: idText),
               let item = model.planItems.first(where: { $0.id == id }) {
                model.upsert(item)
            }
        default: break
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        guard let value = response.notification.request.content.userInfo["deepLink"] as? String,
              let url = URL(string: value) else { return }
        await UIApplication.shared.open(url)
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        Group {
            if !model.settings.onboardingCompleted {
                OnboardingView()
            } else {
                MainTabView()
            }
        }
        .fullScreenCover(isPresented: Binding(
            get: { model.activeGate != nil && model.activeGate?.phase != .completed },
            set: { if !$0 && model.activeGate != nil { model.abandonGate() } }
        )) { GateView() }
    }
}

struct MainTabView: View {
    var body: some View {
        TabView {
            NavigationStack { TodayView() }
                .tabItem { Label("Today", systemImage: "sun.max") }
            NavigationStack { PlanView() }
                .tabItem { Label("Plan", systemImage: "calendar") }
            NavigationStack { BlockView() }
                .tabItem { Label("Block", systemImage: "shield.lefthalf.filled") }
            NavigationStack { GrowthView() }
                .tabItem { Label("Growth", systemImage: "chart.line.uptrend.xyaxis") }
            NavigationStack { SettingsView() }
                .tabItem { Label("設定", systemImage: "gearshape") }
        }
        .tint(.green)
    }
}

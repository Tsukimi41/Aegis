import SwiftUI
import StoicaCore
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var exportDocument: StoicaDocument?
    @State private var exporting = false
    @State private var importing = false
    @State private var showingDelete = false
    @State private var calendarStatus = "未確認"
    @State private var notificationStatus = "未確認"

    var body: some View {
        Form {
            Section("権限") {
                Button("通知を許可") {
                    Task {
                        do {
                            let service = NotificationService()
                            notificationStatus = try await service.requestAuthorization() ? "許可済み" : "拒否"
                            if notificationStatus == "許可済み" {
                                try await service.rebuild(for: model.planItems,
                                                          dailyPlanningHour: model.settings.notificationHour)
                            }
                        }
                        catch { model.errorMessage = error.localizedDescription }
                    }
                }
                LabeledContent("通知", value: notificationStatus)
                Stepper("明日の計画: \(model.settings.notificationHour):00",
                        value: $model.settings.notificationHour, in: 0...23)
                    .onChange(of: model.settings.notificationHour) { _ in
                        model.persistAll()
                        Task {
                            try? await NotificationService().rebuild(
                                for: model.planItems, dailyPlanningHour: model.settings.notificationHour
                            )
                        }
                    }
                Button("カレンダーを許可") {
                    Task {
                        do {
                            let service = CalendarService()
                            let granted = try await service.requestAccess()
                            calendarStatus = granted ? "許可済み" : "拒否"
                            if granted {
                                let end = Calendar.current.date(byAdding: .month, value: 3, to: .now)!
                                let external = await service.events(from: .now, to: end)
                                for item in external where !model.planItems.contains(where: { $0.sourceIdentifier == item.sourceIdentifier }) {
                                    model.upsert(item)
                                }
                            }
                        } catch { model.errorMessage = error.localizedDescription }
                    }
                }
                LabeledContent("カレンダー", value: calendarStatus)
            }
            Section("データ") {
                Button("JSONを書き出す") {
                    do { exportDocument = StoicaDocument(data: try model.makeExportData()); exporting = true }
                    catch { model.errorMessage = error.localizedDescription }
                }
                Button("JSONを読み込む") { importing = true }
                Text("インポートはスキーマ、重複ID、必須項目を検証してから原子的に反映します。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("保持") {
                Stepper("監査ログ: \(model.settings.auditRetentionDays)日", value: $model.settings.auditRetentionDays, in: 30...1095, step: 30)
                    .onChange(of: model.settings.auditRetentionDays) { _ in model.persistAll() }
                Text("外部分析・CloudKit・外部DBへの自動送信は行いません。端末故障や削除時は手動書き出しがないと復旧できません。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("ウィジェット") {
                Label("ホーム画面を長押し → 編集 → ウィジェットを追加 → Stoica", systemImage: "apps.iphone")
                Text("iOSの制約上、アプリから自動追加はできません。").font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Button("全データを削除", role: .destructive) { showingDelete = true }
            } footer: {
                Text("タスク、授業、予定、ログ、設定、共有キャッシュを削除します。OS側のカレンダー、Screen Time、StoreKit購入履歴は削除されません。")
            }
        }
        .navigationTitle("設定")
        .fileExporter(isPresented: $exporting, document: exportDocument, contentType: .json,
                      defaultFilename: "Stoica-\(Date.now.formatted(.iso8601.year().month().day()))") { result in
            if case .failure(let error) = result { model.errorMessage = error.localizedDescription }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                guard url.startAccessingSecurityScopedResource() else { throw CocoaError(.fileReadNoPermission) }
                defer { url.stopAccessingSecurityScopedResource() }
                try model.importData(Data(contentsOf: url))
            } catch { model.errorMessage = error.localizedDescription }
        }
        .sheet(isPresented: $showingDelete) { DeleteAllView() }
    }
}

struct StoicaDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data = Data()) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct DeleteAllView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var pressing = false
    @State private var progress: Double = 0
    @State private var code = String(Int.random(in: 1000...9999))
    @State private var entered = ""
    @State private var holdComplete = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                Text("復元できない削除").font(.largeTitle.bold()).foregroundStyle(.red)
                Text("削除対象: タスク、授業、予定、監査ログ、設定、メッセージ履歴、購入ローカルキャッシュ")
                Text("確認コード: \(code)").font(.title2.monospaced().bold())
                TextField("確認コードを入力", text: $entered).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                ProgressView(value: progress)
                Text(holdComplete ? "長押し確認済み" : "下のボタンを8秒間押し続けてください")
                Button(role: .destructive) {
                    guard holdComplete && entered == code else { return }
                    do { try model.deleteAllData(); KeychainService.deletePassword(); dismiss() }
                    catch { model.errorMessage = error.localizedDescription }
                } label: {
                    Text("8秒間長押しして削除").frame(maxWidth: .infinity).padding()
                }
                .buttonStyle(.borderedProminent).tint(.red)
                .disabled(entered != code || !holdComplete)
                .onLongPressGesture(minimumDuration: 8, pressing: { value in
                    pressing = value
                    if value {
                        Task {
                            for tick in 1...80 where pressing {
                                try? await Task.sleep(for: .milliseconds(100))
                                progress = Double(tick) / 80
                            }
                        }
                    } else if progress < 1 { progress = 0 }
                }, perform: { holdComplete = true; progress = 1 })
                Spacer()
            }.padding()
            .navigationTitle("全データ削除")
            .toolbar { Button("閉じる") { dismiss() } }
        }
    }
}

import SwiftUI
import StoicaCore

struct TodayView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showingEditor = false
    @State private var editingItem: PlanItem?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                topCard
                metrics
                quickActions
                templates
                taskList
            }
            .padding()
        }
        .navigationTitle("今日")
        .toolbar { Button { editingItem = nil; showingEditor = true } label: { Image(systemName: "plus") } }
        .sheet(isPresented: $showingEditor) {
            PlanItemEditor(item: editingItem) { model.upsert($0) }
        }
    }

    private var topCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                if let next = model.nextItem {
                    Text(next.startAt.map { Calendar.current.isDateInTomorrow($0) ? "明日の予定" : "次の予定" } ?? "最重要タスク")
                        .font(.caption).foregroundStyle(.secondary)
                    Text(next.title).font(.title2.bold())
                    if let date = next.effectiveDate { Text(date, style: .date).font(.subheadline) + Text(" ") + Text(date, style: .time) }
                    Label(next.location.isEmpty ? "場所未設定" : next.location, systemImage: "mappin")
                        .foregroundStyle(.secondary)
                } else {
                    Text("予定はありません").font(.title3.bold())
                    Text("最初のタスクを作成して、一日の軸を決めましょう。").foregroundStyle(.secondary)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var metrics: some View {
        HStack {
            Metric(value: "\(model.incompleteToday.count)", label: "今日の残り", icon: "checklist")
            Metric(value: "Lv.\(model.settings.achievement.humanLevel)", label: "人間レベル", icon: "figure.stand")
            Metric(value: "\(model.settings.achievement.streakDays)日", label: "連続達成", icon: "flame")
        }
    }

    private var quickActions: some View {
        HStack {
            Button { editingItem = PlanItem(title: "", dueAt: .now); showingEditor = true } label: {
                Label("今日のタスク", systemImage: "plus.circle")
            }.buttonStyle(.borderedProminent)
            Button { model.beginGate(target: "自分を止める") } label: {
                Label("自分を止める", systemImage: "hand.raised")
            }.buttonStyle(.bordered)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var templates: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(model.templates.filter(\.pinned).prefix(5)) { template in
                    Button {
                        if let first = template.components.first { model.selectedPlanSection = first }
                    } label: { Label(template.name, systemImage: template.icon) }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private var taskList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("今日の必須タスク").font(.headline)
            if model.todayItems.isEmpty { ContentUnavailableView("今日のタスクはありません", systemImage: "checkmark.circle") }
            ForEach(model.todayItems) { item in
                TaskRow(item: item) { model.toggleCompletion(item.id) } edit: {
                    editingItem = item; showingEditor = true
                }
            }
        }
    }
}

private struct Metric: View {
    let value: String; let label: String; let icon: String
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon).foregroundStyle(.green)
            Text(value).font(.headline)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity).padding(.vertical, 10)
            .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct TaskRow: View {
    let item: PlanItem
    let toggle: () -> Void
    let edit: () -> Void
    var body: some View {
        HStack(alignment: .top) {
            Button(action: toggle) {
                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title3).foregroundStyle(item.isCompleted ? .green : .secondary)
            }.accessibilityLabel(item.isCompleted ? "完了を取り消す" : "完了にする")
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    if item.priority == .critical { Text("最重要").font(.caption2.bold()).foregroundStyle(.red) }
                    Text(item.title).strikethrough(item.isCompleted)
                }
                HStack {
                    if let date = item.effectiveDate { Label(date.formatted(date: .abbreviated, time: .shortened), systemImage: "clock") }
                    if !item.location.isEmpty { Label(item.location, systemImage: "mappin") }
                }.font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: edit) { Image(systemName: "ellipsis") }.accessibilityLabel("編集")
        }.padding(.vertical, 6)
    }
}

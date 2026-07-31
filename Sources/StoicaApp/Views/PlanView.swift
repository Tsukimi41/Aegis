import SwiftUI
import StoicaCore

struct PlanView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showingEditor = false
    @State private var editingItem: PlanItem?

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(ViewComponent.allCases.filter { $0 != .oneLook }, id: \.self) { component in
                        if model.selectedPlanSection == component {
                            Button(label(component)) { model.selectedPlanSection = component }
                                .buttonStyle(.borderedProminent)
                        } else {
                            Button(label(component)) { model.selectedPlanSection = component }
                                .buttonStyle(.bordered)
                        }
                    }
                }.padding(.horizontal)
            }.padding(.vertical, 8)
            List {
                ForEach(filteredItems) { item in
                    TaskRow(item: item) { model.toggleCompletion(item.id) } edit: {
                        editingItem = item; showingEditor = true
                    }
                }
                .onDelete { model.removeItems(at: $0, from: filteredItems) }
            }
            .overlay {
                if filteredItems.isEmpty {
                    ContentUnavailableView("項目がありません", systemImage: "calendar.badge.plus",
                                           description: Text("右上の＋から追加できます。"))
                }
            }
        }
        .navigationTitle(label(model.selectedPlanSection))
        .toolbar { Button { editingItem = nil; showingEditor = true } label: { Image(systemName: "plus") } }
        .sheet(isPresented: $showingEditor) {
            PlanItemEditor(item: editingItem, initialKind: kindForSection) { model.upsert($0) }
        }
    }

    private var filteredItems: [PlanItem] {
        switch model.selectedPlanSection {
        case .todo: model.planItems.filter { $0.kind == .todo }
        case .bucket: model.planItems.filter { $0.kind == .bucket }
        case .timetable: model.planItems.filter { $0.kind == .class }
        case .day: PlanQueries.today(model.planItems)
        case .week: PlanQueries.week(model.planItems)
        case .month:
            model.planItems.filter {
                guard let date = $0.effectiveDate else { return false }
                return Calendar.current.isDate(date, equalTo: .now, toGranularity: .month)
            }
        case .oneLook: model.planItems
        }
    }
    private var kindForSection: PlanKind {
        switch model.selectedPlanSection { case .bucket: .bucket; case .timetable: .class; default: .todo }
    }
    private func label(_ value: ViewComponent) -> String {
        [.todo: "Todo", .day: "日", .week: "週", .month: "月", .timetable: "時間割",
         .bucket: "バケット", .oneLook: "俯瞰"][value]!
    }
}

struct PlanItemEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var value: PlanItem
    private let isNew: Bool
    let save: (PlanItem) -> Void

    init(item: PlanItem?, initialKind: PlanKind = .todo, save: @escaping (PlanItem) -> Void) {
        _value = State(initialValue: item ?? PlanItem(kind: initialKind, title: ""))
        isNew = item == nil
        self.save = save
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("内容") {
                    TextField("名称", text: $value.title)
                    TextField("概要", text: $value.summary, axis: .vertical)
                    TextField("場所", text: $value.location)
                    TextField("カテゴリ・科目", text: Binding($value.category, replacingNilWith: ""))
                }
                Section("種類と重要度") {
                    Picker("種類", selection: $value.kind) {
                        ForEach(PlanKind.allCases, id: \.self) { Text(kindLabel($0)).tag($0) }
                    }
                    Picker("優先度", selection: $value.priority) {
                        ForEach(Priority.allCases, id: \.self) { Text(priorityLabel($0)).tag($0) }
                    }
                    Toggle("監査必須", isOn: Binding(
                        get: { value.requirement == .required },
                        set: { value.requirement = $0 ? .required : .optional }
                    ))
                }
                if value.kind != .bucket {
                    Section("日時") {
                        Toggle("開始日時", isOn: hasDate(\.startAt))
                        if value.startAt != nil { DatePicker("開始", selection: date(\.startAt)) }
                        Toggle("期限", isOn: hasDate(\.dueAt))
                        if value.dueAt != nil { DatePicker("期限", selection: date(\.dueAt)) }
                        Toggle("終日", isOn: $value.allDay)
                    }
                }
                Section("関連情報") {
                    TextField("URL", text: Binding(
                        get: { value.url?.absoluteString ?? "" },
                        set: { value.url = URL(string: $0) }
                    )).textInputAutocapitalization(.never).keyboardType(.URL)
                    TextField("繰り返し規則（例: FREQ=WEEKLY）", text: Binding($value.recurrenceRule, replacingNilWith: ""))
                }
            }
            .navigationTitle(isNew ? "項目を追加" : "項目を編集")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save(value); dismiss() }
                        .disabled(value.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func hasDate(_ keyPath: WritableKeyPath<PlanItem, Date?>) -> Binding<Bool> {
        Binding(get: { value[keyPath: keyPath] != nil },
                set: { value[keyPath: keyPath] = $0 ? .now : nil })
    }
    private func date(_ keyPath: WritableKeyPath<PlanItem, Date?>) -> Binding<Date> {
        Binding(get: { value[keyPath: keyPath] ?? .now },
                set: { value[keyPath: keyPath] = $0 })
    }
    private func kindLabel(_ kind: PlanKind) -> String {
        [.todo: "Todo", .class: "授業", .event: "予定", .bucket: "バケット"][kind]!
    }
    private func priorityLabel(_ priority: Priority) -> String {
        [.low: "低", .normal: "標準", .high: "高", .critical: "最重要"][priority]!
    }
}

private extension Binding where Value == String {
    init(_ source: Binding<String?>, replacingNilWith fallback: String) {
        self.init(get: { source.wrappedValue ?? fallback }, set: { source.wrappedValue = $0.isEmpty ? nil : $0 })
    }
}

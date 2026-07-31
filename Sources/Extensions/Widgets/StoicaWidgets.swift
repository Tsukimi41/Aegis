import AppIntents
import StoicaCore
import SwiftUI
import WidgetKit

struct StoicaEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct StoicaProvider: TimelineProvider {
    func placeholder(in context: Context) -> StoicaEntry { .init(date: .now, snapshot: fallback) }
    func getSnapshot(in context: Context, completion: @escaping (StoicaEntry) -> Void) {
        completion(.init(date: .now, snapshot: load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<StoicaEntry>) -> Void) {
        let entry = StoicaEntry(date: .now, snapshot: load())
        completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(15 * 60))))
    }
    private func load() -> WidgetSnapshot {
        guard let store = SharedStateStore(),
              let snapshot: WidgetSnapshot = try? store.load(WidgetSnapshot.self, forKey: SharedConstants.widgetSnapshotKey)
        else { return fallback }
        return snapshot
    }
    private var fallback: WidgetSnapshot {
        .init(nextTitle: nil, nextDate: nil, todayTitles: [], weekIncompleteCount: 0,
              restrictionActive: false, updatedAt: .now)
    }
}

struct StoicaWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StoicaEntry
    var body: some View {
        switch family {
        case .systemSmall, .accessoryRectangular:
            VStack(alignment: .leading) {
                Label(entry.snapshot.restrictionActive ? "制限中" : "Stoica",
                      systemImage: entry.snapshot.restrictionActive ? "shield.fill" : "calendar")
                    .font(.caption).foregroundStyle(entry.snapshot.restrictionActive ? .red : .green)
                Text(entry.snapshot.nextTitle ?? "次の予定なし").font(.headline).lineLimit(2)
                if let date = entry.snapshot.nextDate { Text(date, style: .time).font(.caption) }
            }.frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack { Text("今日").font(.headline); Spacer(); Text("週残り \(entry.snapshot.weekIncompleteCount)") }
                ForEach(entry.snapshot.todayTitles.prefix(family == .systemLarge ? 8 : 4), id: \.self) {
                    Label($0, systemImage: "circle").font(.caption).lineLimit(1)
                }
                if entry.snapshot.todayTitles.isEmpty { Text("今日のタスクはありません").foregroundStyle(.secondary) }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct StoicaHomeWidget: Widget {
    let kind = "StoicaHomeWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: StoicaProvider()) { StoicaWidgetView(entry: $0) }
            .configurationDisplayName("Stoica")
            .description("次の予定、今日のタスク、制限状態を表示します。")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

@main
struct StoicaWidgetBundle: WidgetBundle {
    var body: some Widget { StoicaHomeWidget() }
}

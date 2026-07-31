import DeviceActivity
import SwiftUI
import StoicaCore

struct GrowthView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var screenTime: ScreenTimeService
    @State private var usage: [DailyUsageSample] = []
    @State private var selectedUsage: DailyUsageSample?
    @State private var usageLoaded = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 6) {
                    Image(systemName: "figure.stand").font(.system(size: 54)).foregroundStyle(.green)
                    Text("人間レベル \(model.settings.achievement.humanLevel)").font(.largeTitle.bold())
                    Text("Stoica内のゲーム指標であり、人格や医療上の評価ではありません。")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                HStack {
                    growthMetric("\(model.settings.achievement.completedCount)", "完了", "checkmark")
                    growthMetric("\(model.settings.achievement.streakDays)日", "連続", "flame")
                    growthMetric("\(model.settings.achievement.savedMinutes)分", "節約推定", "hourglass")
                }
                usageHeatmap
                VStack(alignment: .leading, spacing: 12) {
                    Text("成長ノード").font(.headline)
                    GrowthNodes(count: min(model.settings.achievement.completedCount, 80))
                        .frame(height: 230)
                    Text("完了タスクを集約表示しています。節約時間は解放を断念した際の推定値です。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.padding()
        }
        .navigationTitle("Growth")
        .background(activityReport.frame(width: 1, height: 1).opacity(0.001).accessibilityHidden(true))
        .task(id: reportFilter) { await reloadUsageAfterReport() }
        .refreshable { await reloadUsageAfterReport() }
    }

    private var usageHeatmap: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("画面に渡した時間").font(.headline)
                    Text("直近53週間").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(totalUsageText).font(.title3.bold()).monospacedDigit()
            }
            Text("緑が濃いほど、その日に\(usageScopeLabel)へ渡した時間が長いことを示します。空白の日も、濃い日も、消さずに並び続けます。")
                .font(.callout).foregroundStyle(.secondary)
            if !usageLoaded {
                Label("Screen Timeの日別集計を読み込んでいます", systemImage: "hourglass")
                    .font(.caption).foregroundStyle(.secondary)
            }
            UsageHeatmap(samples: usage, selected: $selectedUsage)
                .frame(height: 150)
            if let selectedUsage {
                HStack {
                    Text(selectedUsage.day.formatted(date: .long, time: .omitted))
                    Spacer()
                    Text(durationText(selectedUsage.seconds)).bold().monospacedDigit()
                }
                .font(.callout)
                .padding(10)
                .background(UsagePalette.color(for: selectedUsage.seconds).opacity(0.22),
                            in: RoundedRectangle(cornerRadius: 10))
            } else {
                Text("マスをタップすると、その日の時間を確認できます。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 5) {
                Text("少").font(.caption2).foregroundStyle(.secondary)
                ForEach(0..<5, id: \.self) { level in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(UsagePalette.color(level: UsageIntensityLevel(rawValue: level) ?? .none))
                        .frame(width: 12, height: 12)
                        .accessibilityLabel((UsageIntensityLevel(rawValue: level) ?? .none).accessibilityLabel)
                }
                Text("多").font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Text("端末内集計").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    private var activityReport: some View {
        DeviceActivityReport(.stoicaDailyUsage, filter: reportFilter)
    }

    private var reportFilter: DeviceActivityFilter {
        let calendar = Calendar.autoupdatingCurrent
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: .now)) ?? .now
        let start = calendar.date(byAdding: .day, value: -370, to: end) ?? .distantPast
        return DeviceActivityFilter(
            segment: .daily(during: DateInterval(start: start, end: end)),
            applications: screenTime.selection.applicationTokens,
            categories: screenTime.selection.categoryTokens,
            webDomains: screenTime.selection.webDomainTokens
        )
    }

    private var usageScopeLabel: String {
        let selection = screenTime.selection
        return selection.applicationTokens.isEmpty && selection.categoryTokens.isEmpty && selection.webDomainTokens.isEmpty
            ? "端末" : "選択した対象"
    }

    private var totalUsageText: String { durationText(usage.reduce(0) { $0 + $1.seconds }) }

    private func reloadUsageAfterReport() async {
        for attempt in 0..<5 {
            if let store = SharedStateStore(),
               let loaded: [DailyUsageSample] = try? store.load([DailyUsageSample].self,
                                                                forKey: SharedConstants.dailyUsageKey) {
                usage = loaded
                usageLoaded = true
                if selectedUsage == nil { selectedUsage = loaded.last }
            }
            guard attempt < 4 else { break }
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    private func durationText(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        return minutes >= 60 ? "\(minutes / 60)時間\(minutes % 60)分" : "\(minutes)分"
    }

    private func growthMetric(_ value: String, _ label: String, _ icon: String) -> some View {
        VStack {
            Image(systemName: icon).foregroundStyle(.green)
            Text(value).font(.headline)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity).padding().background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }
}

private extension DeviceActivityReport.Context {
    static let stoicaDailyUsage = Self("Stoica Daily Usage")
}

private struct UsageHeatmap: View {
    let samples: [DailyUsageSample]
    @Binding var selected: DailyUsageSample?
    private let cellSize: CGFloat = 13
    private let spacing: CGFloat = 3

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            VStack(alignment: .trailing, spacing: spacing) {
                ForEach(weekdayLabels.indices, id: \.self) { index in
                    Text(weekdayLabels[index])
                        .font(.system(size: 8))
                        .foregroundStyle(.secondary)
                        .frame(width: 11, height: cellSize)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(rows: rows, spacing: spacing) {
                    ForEach(days) { sample in
                        Button { selected = sample } label: {
                            RoundedRectangle(cornerRadius: 2.5)
                                .fill(UsagePalette.color(for: sample.seconds))
                                .frame(width: cellSize, height: cellSize)
                                .overlay {
                                    if Calendar.current.isDateInToday(sample.day) {
                                        RoundedRectangle(cornerRadius: 2.5).stroke(.primary, lineWidth: 1)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(accessibilityLabel(for: sample))
                        .accessibilityHint("タップすると詳細を表示します")
                    }
                }
            }
        }
    }

    private var rows: [GridItem] {
        Array(repeating: GridItem(.fixed(cellSize), spacing: spacing), count: 7)
    }

    private var weekdayLabels: [String] { ["日", "月", "火", "水", "木", "金", "土"] }

    private var days: [DailyUsageSample] {
        let calendar = Calendar.autoupdatingCurrent
        let today = calendar.startOfDay(for: .now)
        let weekday = calendar.component(.weekday, from: today)
        let currentWeekStart = calendar.date(byAdding: .day, value: -(weekday - 1), to: today) ?? today
        let start = calendar.date(byAdding: .weekOfYear, value: -52, to: currentWeekStart) ?? currentWeekStart
        let values = Dictionary(samples.map { (calendar.startOfDay(for: $0.day), $0.seconds) }, uniquingKeysWith: +)
        return (0..<(53 * 7)).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
            return DailyUsageSample(day: day, seconds: day > today ? 0 : values[day, default: 0])
        }
    }

    private func accessibilityLabel(for sample: DailyUsageSample) -> String {
        let minutes = Int(sample.seconds / 60)
        return "\(sample.day.formatted(date: .long, time: .omitted))、使用時間\(minutes)分、\(UsageIntensityLevel.classify(seconds: sample.seconds).accessibilityLabel)"
    }
}

private enum UsagePalette {
    static func color(for seconds: TimeInterval) -> Color {
        color(level: UsageIntensityLevel.classify(seconds: seconds))
    }

    static func color(level: UsageIntensityLevel) -> Color {
        switch level {
        case .light: Color(red: 0.20, green: 0.48, blue: 0.27)
        case .moderate: Color(red: 0.13, green: 0.62, blue: 0.28)
        case .heavy: Color(red: 0.08, green: 0.75, blue: 0.25)
        case .severe: Color(red: 0.02, green: 0.90, blue: 0.18)
        case .none: Color.secondary.opacity(0.16)
        }
    }
}

private struct GrowthNodes: View {
    let count: Int
    var body: some View {
        Canvas { context, size in
            let columns = 8
            let spacingX = size.width / CGFloat(columns)
            let spacingY: CGFloat = 34
            let points = (0..<count).map { index in
                CGPoint(x: spacingX * (CGFloat(index % columns) + 0.5),
                        y: spacingY * (CGFloat(index / columns) + 0.7))
            }
            var path = Path()
            for (index, point) in points.enumerated() {
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            context.stroke(path, with: .color(.green.opacity(0.4)), lineWidth: 2)
            for (index, point) in points.enumerated() {
                let radius: CGFloat = index == count - 1 ? 8 : 5
                context.fill(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius,
                                                     width: radius * 2, height: radius * 2)),
                             with: .color(index == count - 1 ? .green : .secondary))
            }
        }
        .accessibilityLabel("完了タスク \(count)件の成長グラフ")
    }
}

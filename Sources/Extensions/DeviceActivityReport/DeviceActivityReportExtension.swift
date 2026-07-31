import DeviceActivity
import StoicaCore
import SwiftUI

@main
struct StoicaDeviceActivityReportExtension: DeviceActivityReportExtension {
    var body: some DeviceActivityReportScene {
        SavedTimeReport { configuration in
            VStack(alignment: .leading) {
                Text("端末内利用集計").font(.headline)
                Text("対象期間の利用時間 \(Int(configuration.reduce(0) { $0 + $1.seconds } / 60))分")
                    .foregroundStyle(.secondary)
            }.padding()
        }
    }
}

struct SavedTimeReport: DeviceActivityReportScene {
    let context: DeviceActivityReport.Context = .init("Stoica Daily Usage")
    let content: ([DailyUsageSample]) -> AnyView

    init<Content: View>(@ViewBuilder content: @escaping ([DailyUsageSample]) -> Content) {
        self.content = { AnyView(content($0)) }
    }

    func makeConfiguration(representing data: DeviceActivityResults<DeviceActivityData>) async -> [DailyUsageSample] {
        var secondsByDay: [Date: TimeInterval] = [:]
        let calendar = Calendar.autoupdatingCurrent
        for await activity in data {
            for await segment in activity.activitySegments {
                let day = calendar.startOfDay(for: segment.dateInterval.start)
                secondsByDay[day, default: 0] += segment.totalActivityDuration
            }
        }
        let cutoff = calendar.date(byAdding: .day, value: -370, to: calendar.startOfDay(for: .now)) ?? .distantPast
        let samples = secondsByDay
            .filter { $0.key >= cutoff }
            .map { DailyUsageSample(day: $0.key, seconds: $0.value) }
            .sorted { $0.day < $1.day }
        try? SharedStateStore()?.save(samples, forKey: SharedConstants.dailyUsageKey)
        return samples
    }
}

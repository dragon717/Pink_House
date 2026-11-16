import SwiftUI
import WidgetKit

struct SimpleEntry: TimelineEntry {
    let date: Date
    let data: WidgetData
    let mode: WardrobeWidgetMode
    let background: UIImage?
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SimpleEntry {
        SimpleEntry(date: .now, data: .empty, mode: .calendar, background: nil)
    }

    func snapshot(for configuration: ConfigurationAppIntent, in context: Context) async -> SimpleEntry {
        context.isPreview ? placeholder(in: context) : entry(for: configuration, in: context)
    }

    func timeline(for configuration: ConfigurationAppIntent, in context: Context) async -> Timeline<SimpleEntry> {
        let current = entry(for: configuration, in: context)
        let calendar = Calendar.current
        let dates: [Date]
        switch current.mode {
        case .calendar:
            if let monthStart = calendar.dateInterval(of: .month, for: current.date)?.start {
                let remainingMonths = 12 - calendar.component(.month, from: current.date)
                dates = (1..<(remainingMonths + 2)).compactMap { calendar.date(byAdding: .month, value: $0, to: monthStart) }
            } else {
                dates = []
            }
        case .nextPayment:
            dates = current.data.watch?.upcomingDates.compactMap {
                calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: $0))
            } ?? []
        case .wardrobe:
            dates = []
        }
        let future = Set(dates.filter { $0 > current.date }).sorted().map {
            SimpleEntry(date: $0, data: current.data, mode: current.mode, background: current.background)
        }
        return Timeline(entries: [current] + future, policy: .never)
    }

    private func entry(for configuration: ConfigurationAppIntent, in context: Context) -> SimpleEntry {
        let family: WidgetFamilyType
        switch context.family {
        case .systemSmall: family = .small
        case .systemMedium: family = .medium
        case .systemLarge: family = .large
        default: family = .common
        }
        return SimpleEntry(date: .now, data: WidgetDataManager.shared.load(), mode: configuration.mode,
                           background: WidgetBackgroundManager.shared.loadImage(for: family))
    }
}

import SwiftUI
import WidgetKit

private struct WardrobeEntry: TimelineEntry {
    let date: Date
    let snapshot: WatchWardrobeSnapshot?
}

private struct WardrobeProvider: TimelineProvider {
    func placeholder(in context: Context) -> WardrobeEntry {
        WardrobeEntry(date: .now, snapshot: WatchWardrobeSnapshot(pendingCount: 2, wardrobeCount: 24, upcomingDates: [.now]))
    }

    func getSnapshot(in context: Context, completion: @escaping (WardrobeEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : WardrobeEntry(date: .now, snapshot: .load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WardrobeEntry>) -> Void) {
        let now = Date()
        let calendar = Calendar.current
        let snapshot = WatchWardrobeSnapshot.load()
        var entries = [WardrobeEntry(date: now, snapshot: snapshot)]
        if let snapshot {
            for date in Set(snapshot.upcomingDates.compactMap({ calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: $0)) })).sorted() where date > now {
                entries.append(WardrobeEntry(date: date, snapshot: snapshot))
            }
        }
        completion(Timeline(entries: entries, policy: .never))
    }
}

@main
struct WatchWardrobeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WatchWardrobeSnapshot.widgetKind, provider: WardrobeProvider()) { entry in
            WatchWardrobeWidgetView(entry: entry)
        }
        .configurationDisplayName("少女心愿 · 尾款")
        .description("抬腕查看待付件数和下次尾款日期。")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline, .accessoryCorner])
    }
}

private struct WatchWardrobeWidgetView: View {
    let entry: WardrobeEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Label("心愿尾款", systemImage: "tag")
                        .font(.caption2.weight(.semibold))
                        .widgetAccentable()
                    if let date = entry.snapshot?.nextDate(on: entry.date) {
                        Text(date, format: .dateTime.month().day()).font(.headline).privacySensitive()
                    }
                    countLabel.font(.caption).privacySensitive()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: "tag").font(.caption2).widgetAccentable()
                        countValue.font(.system(.title3, design: .rounded, weight: .semibold)).minimumScaleFactor(0.45).privacySensitive()
                    }
                    .padding(4)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(countLabel)
            case .accessoryCorner:
                Image(systemName: "tag")
                    .widgetAccentable()
                    .widgetLabel { countLabel.privacySensitive() }
                    .accessibilityLabel(countLabel)
            default:
                countLabel.privacySensitive()
            }
        }
        .containerBackground(for: .widget) { Color.clear }
        .widgetURL(URL(string: "pinkhouse-watch://wardrobe"))
    }

    private var countValue: Text {
        if let count = entry.snapshot?.pendingCount {
            Text(count.formatted())
        } else {
            Text("–")
        }
    }

    private var countLabel: Text {
        if let count = entry.snapshot?.pendingCount {
            Text("待付 \(count) 件")
        } else {
            Text("等待 iPhone 同步")
        }
    }
}

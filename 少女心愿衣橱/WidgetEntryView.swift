import SwiftUI
import WidgetKit

struct WidgetEntryView: View {
    let entry: SimpleEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            switch entry.mode {
            case .calendar: calendar
            case .nextPayment: nextPayment
            case .wardrobe: wardrobe
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(family == .systemSmall ? 12 : 16)
        .containerBackground(for: .widget) {
            if let background = entry.background {
                Color.clear.overlay {
                    Image(uiImage: background).resizable().scaledToFill()
                }
                .clipped()
                .overlay(colorScheme == .dark ? Color.black.opacity(0.63) : Color.white.opacity(0.64))
            } else {
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [Color(red: 0.27, green: 0.12, blue: 0.20), Color(red: 0.13, green: 0.09, blue: 0.15)]
                        : [Color(red: 1, green: 0.95, blue: 0.95), Color(red: 0.97, green: 0.82, blue: 0.87)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            }
        }
    }

    @ViewBuilder private var header: some View {
        switch entry.mode {
        case .calendar: Label("尾款日历", systemImage: "calendar")
        case .nextPayment: Label("下次尾款", systemImage: "tag")
        case .wardrobe: Label("衣橱概览", systemImage: "hanger")
        }
    }

    @ViewBuilder private var calendar: some View {
        let parts = Calendar.current.dateComponents([.year, .month], from: entry.date)
        let months = entry.data.monthStats.filter { $0.year == parts.year && $0.month >= (parts.month ?? 1) }
        let month = months.first
        if family == .systemSmall {
            metric(Text((month?.count ?? 0).formatted()), caption: "本月待付")
            Text((month?.totalBalance ?? 0).formatted(.currency(code: "CNY")))
                .font(.footnote.weight(.medium))
                .lineLimit(1).minimumScaleFactor(0.65)
        } else if let month {
            VStack(alignment: .leading, spacing: family == .systemLarge ? 10 : 5) {
                metric(Text(month.totalBalance.formatted(.currency(code: "CNY"))), caption: "本月尾款")
                if family == .systemLarge {
                    Text("全年尾款 \(entry.data.totalBalance.formatted(.currency(code: "CNY")))")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
                ForEach(months.dropFirst().filter { $0.count > 0 }.prefix(family == .systemLarge ? 6 : 2)) { row in
                    HStack {
                        Text("\(row.month)月")
                        Spacer()
                        Text(row.totalBalance.formatted(.currency(code: "CNY")))
                            .monospacedDigit()
                    }
                    .font(.caption)
                    .lineLimit(1)
                }
            }
        } else {
            Text("暂无尾款记录").font(.footnote).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var nextPayment: some View {
        if let summary = entry.data.watch {
            if let date = summary.nextDate(on: entry.date) {
                metric(Text(date, format: .dateTime.month().day()), caption: "最近付款日")
            } else {
                Text("没有已安排的尾款日期").font(.footnote)
            }
            Text("待付 \(summary.pendingCount) 件").font(.caption).foregroundStyle(.secondary)
        } else {
            Text("打开少女心愿同步衣橱").font(.footnote)
        }
    }

    private var wardrobe: some View {
        VStack(alignment: .leading, spacing: 8) {
            metric(Text(entry.data.totalCount.formatted()), caption: "衣橱件数")
            Text("\(entry.data.totalStyleCount) 款").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func metric(_ value: Text, caption: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            value.font(.system(.title, design: .rounded, weight: .bold))
                .lineLimit(1).minimumScaleFactor(0.55)
            Text(caption).font(.caption2).foregroundStyle(.secondary)
        }
    }
}

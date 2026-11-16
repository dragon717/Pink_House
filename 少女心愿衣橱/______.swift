//
//  ItemManagerWidget.swift
//  ItemManager
//
//  Created by 少女心愿 Dev on 1/20/26.
//

import WidgetKit
import SwiftUI

@main
struct ______Bundle: WidgetBundle {
    var body: some Widget {
        ItemManagerWidget()
    }
}

struct ItemManagerWidget: Widget {
    let kind = WidgetDataManager.widgetKind

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: ConfigurationAppIntent.self, provider: Provider()) { entry in
            WidgetEntryView(entry: entry)
        }
        .configurationDisplayName("少女心愿衣橱")
        .description("抬眼查看衣橱统计、尾款日历与下次尾款。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled() // 允许背景充满
    }
}

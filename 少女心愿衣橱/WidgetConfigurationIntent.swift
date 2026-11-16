import WidgetKit
import AppIntents

enum WardrobeWidgetMode: String, AppEnum {
    case calendar, nextPayment, wardrobe

    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "显示内容")
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .calendar: "尾款日历",
        .nextPayment: "下次尾款",
        .wardrobe: "衣橱概览"
    ]
}

struct ConfigurationAppIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "配置衣橱小组件"
    static var description = IntentDescription("展示衣橱统计数据。")

    @Parameter(title: "显示内容", default: .calendar)
    var mode: WardrobeWidgetMode
}

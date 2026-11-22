import Foundation

enum AppFirstLaunchStep: String, CaseIterable, Identifiable {
    case none = "none"
    case welcome = "welcome"
    case running = "running"
    case pointing = "pointing"
    case complete = "complete"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none, .running, .pointing: return ""
        case .welcome: return "欢迎来到少女心愿衣橱"
        case .complete: return "引导完成"
        }
    }

    var description: String {
        switch self {
        case .none, .running: return ""
        case .welcome: return "我是你的向导奶茶，让我带你了解一下这个魔法衣橱吧！"
        case .pointing: return "点击右上角的 + 号，开始添加你的第一件裙子吧！"
        case .complete: return "你已经准备好开始使用啦！有问题随时找我哦~"
        }
    }

    var targetButtonText: String {
        switch self {
        case .none, .running, .pointing, .complete: return ""
        case .welcome: return "开始探索"
        }
    }
}

enum GuideTargetKey: Hashable {
    case wardrobeAddButton
    case wardrobeMoreMenuButton
}

struct AppFirstLaunchState: Codable {
    var isCompleted: Bool = false
    var currentStep: String = AppFirstLaunchStep.none.rawValue
    var skippedAt: Date? = nil
    var startedAt: Date = Date()
}

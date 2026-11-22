import AVKit
import SwiftUI

enum UsageTopic: CaseIterable, Identifiable {
    case firstGarment, batchImport, filter, privacy, backup

    var id: Self { self }

    var title: String {
        switch self {
        case .firstGarment: "录入第一件裙装"
        case .batchImport: "从照片批量入橱"
        case .filter: "按标签找裙装"
        case .privacy: "隐藏衣橱里的价格"
        case .backup: "保存一份本地备份"
        }
    }

    var symbol: String {
        switch self {
        case .firstGarment: "hanger"
        case .batchImport: "photo.on.rectangle.angled"
        case .filter: "tag"
        case .privacy: "eye.slash"
        case .backup: "externaldrive"
        }
    }

    var steps: [UsageStep] {
        switch self {
        case .firstGarment:
            [
                .init("plus", "衣橱", "在衣橱点加号，选择「手动创建」。"),
                .init("square.and.pencil", "裙装名称", "先填裙装名称，照片和品牌可以以后再补。"),
                .init("checkmark", "保存", "点「保存」，回到衣橱就能看到这件裙装。")
            ]
        case .batchImport:
            [
                .init("plus", "批量导入", "在衣橱点加号，选择「批量导入」。"),
                .init("photo", "添加图片", "填写系列名称，点「添加图片」从相册选图。每张图会单独生成一件裙装。"),
                .init("checkmark", "完成", "移除多选的图片，点「完成」，核对数量后点「确定」。")
            ]
        case .filter:
            [
                .init("line.3.horizontal.decrease.circle", "筛选", "在衣橱工具栏点筛选图标。"),
                .init("tag", "标签", "打开「标签」，选择要看的标签，衣橱会显示匹配的裙装。"),
                .init("xmark.circle", "清除筛选", "要取消标签限制，再次打开「标签」，点「清除筛选」。")
            ]
        case .privacy:
            [
                .init("tshirt", "梦幻衣橱", "在「我」打开「梦幻衣橱」。"),
                .init("eye.slash", "隐私显示", "找到「隐私显示」，分别关闭入库价格或原价。"),
                .init("hanger", "衣橱", "回到衣橱列表查看效果。裙装里保存的金额会保留。")
            ]
        case .backup:
            [
                .init("gearshape.fill", "系统与更多", "在「我」打开「系统与更多」，找到「本地备份与恢复」。"),
                .init("externaldrive.badge.plus", "备份数据 (Backup Data)", "点「备份数据」，再点「确认备份」，等待文件打包完成。"),
                .init("square.and.arrow.up", "存储到文件", "在分享菜单选「存储到文件」，选好文件夹后保存。")
            ]
        }
    }
}

struct UsageStep {
    let symbol: String
    let control: String
    let instruction: String

    init(_ symbol: String, _ control: String, _ instruction: String) {
        self.symbol = symbol
        self.control = control
        self.instruction = instruction
    }
}

struct UsageGuideView: View {
    var body: some View {
        List(UsageTopic.allCases) { topic in
            NavigationLink {
                UsageLessonView(topic: topic)
            } label: {
                Label(topic.title.appLocalized, systemImage: topic.symbol)
                    .padding(.vertical, 5)
            }
        }
        .navigationTitle("使用教程".appLocalized)
    }
}

private struct UsageLessonView: View {
    let topic: UsageTopic
    @Environment(ThemeManager.self) private var themeManager

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if topic == .firstGarment,
                   let url = Bundle.main.url(forResource: "FirstGarmentWalkthrough", withExtension: "mp4", subdirectory: "asserts/tutorials") {
                    UsageVideoLink(url: url)
                }

                ForEach(Array(topic.steps.enumerated()), id: \.offset) { index, step in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            Text((index + 1).formatted())
                                .font(.caption.weight(.bold))
                                .padding(8)
                                .background(.thinMaterial, in: Circle())
                            Label(step.control.appLocalized, systemImage: step.symbol)
                                .font(.headline)
                                .foregroundStyle(themeManager.accentTextColor)
                        }
                        if index == 0 && [.firstGarment, .batchImport, .filter].contains(topic) {
                            WardrobeToolbarIllustration(target: topic == .filter ? "line.3.horizontal.decrease.circle" : "plus")
                        }
                        Text(step.instruction.appLocalized)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding()
                    .themeSkinSectionCard(cornerRadius: 16)
                    .accessibilityElement(children: .combine)
                }


            }
            .padding()
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(topic.title.appLocalized)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// 放大工具栏，按实际顺序指出按钮。整条示意图不参与点击或语音焦点。
private struct WardrobeToolbarIllustration: View {
    let target: String
    private let symbols = ["arrow.up.arrow.down", "line.3.horizontal.decrease.circle", "square.grid.2x2", "ellipsis.circle", "plus"]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(symbols, id: \.self) { symbol in
                Image(systemName: symbol)
                    .frame(width: 27, height: 27)
                    .background {
                        if symbol == target {
                            Circle().strokeBorder(.tint, lineWidth: 2)
                        }
                    }
            }
        }
        .font(.body)
        .padding(6)
        .background(.thinMaterial, in: Capsule())
        .accessibilityHidden(true)
    }
}

private struct UsageVideoLink: View {
    let url: URL
    @State private var player: AVPlayer?
    @State private var showingVideo = false

    var body: some View {
        Button {
            player = AVPlayer(url: url)
            showingVideo = true
        } label: {
            Label("观看操作演示".appLocalized, systemImage: "play.circle.fill")
        }
        .buttonStyle(.bordered)
        .sheet(isPresented: $showingVideo, onDismiss: {
            player?.pause()
            player = nil
        }) {
            NavigationStack {
                VideoPlayer(player: player)
                    .onAppear { player?.play() }
                    .navigationTitle("录入第一件裙装".appLocalized)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成".appLocalized) { showingVideo = false }
                        }
                    }
            }
        }
    }
}

/// 从当前操作就近查阅，关闭教程后保留表单和筛选状态。
struct UsageTipLink: View {
    let topic: UsageTopic
    @State private var showingLesson = false

    var body: some View {
        Button {
            showingLesson = true
        } label: {
            Label(topic.title.appLocalized, systemImage: "book.pages")
                .font(.subheadline)
        }
        .sheet(isPresented: $showingLesson) {
            NavigationStack {
                UsageLessonView(topic: topic)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成".appLocalized) { showingLesson = false }
                        }
                    }
            }
        }
    }
}

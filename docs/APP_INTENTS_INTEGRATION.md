# 少女心愿 App Intents 接入

2026-11-16 · iOS / iPadOS 主 App，最低 iOS 17.4。

少女心愿可以把独立动作、数据查询和页面入口交给系统。首批接入快捷指令和带 App 名的 Siri 触发短语；需要选图、编辑、付款或恢复的流程在原页面完成。现有衣橱小组件的 `ConfigurationAppIntent` 只配置小组件，保持不变。

## 现有功能如何接入

| 功能 | 本次支持 | 后续可拆分的动作 |
| --- | --- | --- |
| 衣橱 | 打开衣橱、打开新建表单或继续草稿、按衣物名和品牌搜索、统计未删除的记录、打开衣物详情 | 收纳柜/统计页直达；按状态筛选；复用现有写入服务单独开放标签或收纳位置变更 |
| 心愿尾款 | 打开页面；返回仍有尾款待付的衣物，以现有付款流水判断 | 提醒和单条详情可以单独开放；支付记录仍走 App 内核对和确认 |
| 时光馆 | 打开店家上新 | 商品和系列查询可复用已发布目录；当前目录对象会合并运营本机覆盖层，系统查询应先隔离已发布数据。入橱继续用原有款式/档期选择、确认和到账反馈 |
| DIY 搭配、穿搭手帐、梦裙日历 | 打开既有页面 | 可按日期查询和直达单篇手帐；拖拽、抠图、拍照、3D 和编辑保留界面 |
| 萌宠、萌宠对话、每日打卡、来财 | 打开既有页面 | 可评估今日打卡状态、宠物状态等只读动作。喂食、打工、打卡、鱼币和记账涉及状态变更，应先复用业务入口并验证幂等性；AI 对话维持应用内授权和会话 |
| 回收站、我的、使用教程、衣橱设置、系统与更多、主题、VIP、备份与恢复 | 打开既有页面；保留界面内确认、权限和会员条件 | 批量导入和导出可用 `IntentFile` 传递文件，需先把校验、进度和完成反馈从界面逻辑拆出；注册、支付、系统授权、恢复和永久删除继续由原流程处理 |
| House、创作者后台、macOS 运营端 | House 当前隐藏，未列入系统入口；运营写操作不在 iOS 用户指令范围内 | macOS 是独立目标，若接入应单独设计。安卓和鸿蒙不通过 Apple App Intents 获得能力 |

“打开页面”提供 18 个固定选项，共声明 5 个预置 App Shortcut。衣物详情是可在快捷指令编辑器选择的单独动作，可以接到查询结果之后。快捷指令的衣物实体以 SwiftData UUID 标识，只返回名称与品牌；不主动索引私有数据。搜索最多返回 50 条，同一个 UUID 可在后续步骤中用来重新定位衣物。计数按记录、不按库存件数，包含预约。“待付尾款”既不暴露价格，也不改变已付状态。需要读取个人数据的动作要求解锁运行它的设备。隐藏和未解锁的页面仍按 App 内权限处理。

## 系统能力和发布边界

- `AppIntent` 是业务动作，`AppEnum` 是固定选项，`AppEntity` 是有稳定标识的记录。系统不会按现有界面自动生成这些能力。每个 Intent 应对应一个明确动作；短语用于发现和调用，结果可以继续传给其他快捷指令动作。[Apple 入门](https://developer.apple.com/documentation/appintents/getting-started-with-the-app-intents-framework) · [App Shortcuts 示例](https://developer.apple.com/videos/play/wwdc2025/244/)
- 本轮在 iOS 17.4 保留前台启动兼容路径；iOS 26 起使用 `supportedModes`。Spotlight 内容索引、小组件按钮、控制中心控件、Apple Intelligence App Schema 和 iOS 27 长任务是独立接入项。[App Intents 更新](https://developer.apple.com/documentation/updates/appintents/) · [WWDC26 新能力](https://developer.apple.com/videos/play/wwdc2026/345/)
- 通用 Siri AI 自定义工具是另一条路径。Apple 于 2026-11-03 开放 iOS 27.3 等系统的开发者预览，需符合设备、语言与地区要求。要适配 `@AppIntent(.tool)` 等新接口并用开发签名真机或内部 TestFlight 验证；预览能力不适用于外部 TestFlight 和 App Store 用户。本轮的 App Shortcuts 不依赖该预览。[Apple 发布说明](https://developer.apple.com/news/?id=gdk2umrf) · [Siri AI Developer Preview](https://developer.apple.com/documentation/appintents/siri-ai-developer-preview)

## 验收方法

1. 用 Xcode 27.1 或更新版本编译 ItemManager，检查主 App 的 `Metadata.appintents` 和简体、繁体 `AppShortcuts.strings`。短语保留 `${applicationName}` 和页面参数占位符；发布后维持现有 Intent 类型名、枚举原始值和衣物 ID。
2. 用快捷指令依次验证“搜索衣橱 → 从列表选一件 → 打开衣物”，确认命中名称或品牌、回收站条目不会出现，以及新增表单能继续旧草稿。分别检查冷启动和从别的 Tab 返回，核对衣橱/尾款同屏、多窗口和锁屏路径。
3. 在系统支持 Siri 的真机上检查中文、英文触发短语、设备解锁及区域可用性。模拟器的 AppIntentsTesting 可以覆盖系统执行和页面跳转，不能代替真实语音和锁屏验收。[Apple 测试指南](https://developer.apple.com/videos/play/wwdc2026/295/)

本机已用 Xcode 27.1 编译主 App 和测试目标，`ExtractAppIntentsMetadata` 与 `ValidateAppShortcutStringsMetadata` 通过，产物包含 6 个动作、5 个预置快捷指令、1 个衣物实体和 18 个页面选项。简繁中文短语已进入系统索引训练资源。独立 SwiftData 探针验证了名称、可选品牌、重音匹配、已删除记录排除和 UUID 查找。

本机测试命令（首次用 iPhone Duo，签名重试用 iPhone 18 Pro）：

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
  -project ItemManager.xcodeproj -scheme ItemManager \
  -destination 'platform=iOS Simulator,id=06CD41A1-CC4E-4BFC-B10B-09BF79BBBB8B' \
  -derivedDataPath /private/tmp/pink-house-app-intents-build \
  -clonedSourcePackagesDirPath /Users/sangyu/Library/Developer/Xcode/DerivedData/ItemManager-cujimhkdzvadtsdanhkygjqfdyoh/SourcePackages \
  -disableAutomaticPackageResolution -skipPackageUpdates -parallel-testing-enabled NO \
  -only-testing:ItemManagerTests/PinkHouseClothingIntentQueryTests \
  -only-testing:ItemManagerUITests/PinkHouseAppIntentsUITests \
  CODE_SIGNING_ALLOWED=NO test
```

运行前检查本地旧 App；重试前备份模拟器测试数据并清理上一轮安装和构建产物。首次编译和元数据检查完成；Duo 的系统数据迁移失败，无签名的 App 启动后也因缺少 CloudKit 权限未完成测试。重试将最后一行改为 `CODE_SIGN_IDENTITY=- test`，目标改为 iOS 27.0 的 iPhone 18 Pro（`FA7332BE-B29E-4879-A139-C68A24314DB1`）；模拟器长时间未就绪且构建停在资源编译，已终止重试。未取得 XCTest 执行结果，真机 Siri 和锁屏行为仍待验收。

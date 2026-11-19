# Apple Watch 表盘编辑与衣橱统计

## 功能与入口

iPhone「小组件设置 → Apple Watch 表盘 → 设计我的表盘」可选择五种颜色、最多一条裙装和三件配件。每个位置可以更换、移除、拖动；「调整位置」提供方向按钮，VoiceOver 也提供移动操作。修改后立即保存，配对手表可接收时由 WatchConnectivity 发送最新布局。

裙装与配件复用 `WardrobeStorageCategory` 的分类。裙装位筛选 JSK、OP、SK 等裙子；配件位包含小物、包包及套装中的独立配件。已删除和已售出记录不参与选择。优先使用已有抠图；普通商品图由现有衣柜抠图流程处理，失败时可以换图，不把原图背景直接放上表盘。

表盘底部的「衣橱」进入衣柜统计。插画左侧展示衣橱件数，右侧分格展示裙装和配件，下方进入尾款日历。统计只计算已拥有记录；总件数沿用主 App 口径，套装内附属配件另计入配件数，因此三个数不是相加关系。尾款页展示待付件数、最近日期及之后的日期；同步最多保留八个日期。没有同步数据时显示等候提示。

本功能延续 Watch App 内的指针表盘及原有系统表盘小组件。自由摆放针对 App 内表盘上的商品图。

## 共享布局与兼容

- iPhone 与 Watch 共用 `PinkHouseWatch/DialView.swift`，位置使用归一化坐标。
- `WatchDialLayout` 使用 `dial.layout.v2` 保存二进制属性列表；裙装缩略图最多 14 KiB，每件配件最多 9 KiB。布局最多四件，位置不能超出画面范围。
- 保留旧版 `dial.garment.v1` 单图读取与向旧 Watch 发送裙装图的兼容路径。
- `WatchWardrobeSnapshot` 新增可选裙装／配件数，旧数据缺少字段时显示短横线。
- 界面拆分为表盘、衣柜页面和同步连接；手机端商品挑选单独维护，避免单文件继续增长。

## 美术素材

`PinkHouseWatch/Assets.xcassets/WardrobeCabinet.imageset/cabinet.png` 来自原任务内置 imagegen 生成的透明衣柜素材。原始生成文件：`/Users/sangyu/.codex/generated_images/01a1e4e0-0187-7543-8b0b-69945a083ce7/call_qSgw7Co1qxBrB1Ebkyk9PME8.png`。

提示词：

> Production game UI sprite only, transparent background. Single complete open miniature French rococo wardrobe for a premium Apple Watch wardrobe app. Straight front elevation, very nearly no perspective, compact 4:5 portrait proportion, isolated silhouette with only a subtle short feet shadow. Sculpted warm antique gilt edging, dusty mauve burgundy wood, subtle carved florals and fine bevels, miniature dollhouse CGI with tactile enamel and high detail, strong readable shapes at 180px. Inside should be empty and dark warm plum with large plain writable negative space: one open well on left occupying 53% width, and right 47% divided into two equally sized cubbies by one shelf; one subtle bare brass hanging rail near top of left well. Doors absent, open cabinet front visible. All 3 interior zones must be truly EMPTY, no clothes, hangers, accessories or objects. Do not add text, icons, numbers, lines or UI outside cabinet. Fully visible including little feet, centered, crop canvas closely around it.

## 验证记录（2026-11-18）

完整命令、日志及运行截图保存在 `output/watch-wardrobe-2026-11-18/resumed/`。数据契约检查覆盖旧版解码、日期跨日、重复位置、坐标越界和四件图片负载。

构建使用 Xcode 27.1（27A9275），显式设置：

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
python3 output/watch-wardrobe-2026-11-18/prebuild-cleanup.py
xcodebuild -project ItemManager.xcodeproj -scheme PinkHouseWatch \
  -destination 'platform=watchOS Simulator,id=8CE56CAD-3CA9-494C-BF48-1F7E31F6AD03' \
  -derivedDataPath /private/tmp/pink-house-watch-resumed-1118 \
  -clonedSourcePackagesDirPath build/SourcePackages -jobs 5 CODE_SIGNING_ALLOWED=NO build
# 第二次构建前再次清理已确认归属的旧 App：
python3 output/watch-wardrobe-2026-11-18/prebuild-cleanup.py
xcodebuild -project ItemManager.xcodeproj -scheme ItemManager \
  -destination 'platform=iOS Simulator,id=FE09DA3E-8184-4D52-8289-702A02E87630' \
  -derivedDataPath /private/tmp/pink-house-watch-resumed-1118 \
  -clonedSourcePackagesDirPath build/SourcePackages -jobs 2 CODE_SIGNING_ALLOWED=NO build
xcrun swiftc -O ItemManager/Services/WatchWardrobeSnapshot.swift \
  ItemManager/Services/WidgetDataManager.swift ItemManager/Services/FinancialDataSanitizer.swift \
  tools/testing/benchmark_watch_snapshot.swift \
  -o output/watch-wardrobe-2026-11-18/resumed/watch-snapshot-check
output/watch-wardrobe-2026-11-18/resumed/watch-snapshot-check
```

截图入口仅供 Debug 模拟器验收：手表 `-watch-dial-preview`、`-watch-wardrobe-preview`、`-watch-payments-preview`，手机 `-watch-editor-preview`。手表统计为演示值，手机预览的保存回调不写入设置。Release 构建不包含这些启动入口。

手表截图采集于 Apple Watch Ultra 4（49mm）/ watchOS 27.0，采用本轮安装后启动的新进程。电脑控制无法获取 Device Hub 或 Xcode 窗口，返回 `cgWindowNotFound`，故改用 `simctl io screenshot` 采集后逐图核对；未将其记为触控操作验收。真机 watchOS 26、实际手机至手表的传输、拖动和商品抠图的交互链路仍须真机／可操作模拟器验证。

结果：两次 `xcodebuild` 均为 **BUILD SUCCEEDED**；数据契约检查通过；`git diff --check` 通过。保留了现有项目的 Swift 并发和弃用 API 警告，本轮没有据此扩大修改范围。编译前第一次未发现遗留 App，第二次把本轮生成的两个旧 `.app` 移到可恢复目录，再重新构建。手表产物的 `MinimumOSVersion` 已核对为 10.4。

本轮没有上传新的 TestFlight，也没有执行 Git commit。其他任务已有的快捷指令、运营端和项目约定改动继续保留在工作区。

手机模拟器首次安装停在系统框架扫描，保留数据重启后重试，同一 App 包安装成功（安装日志记录 0.87 秒），并以进程 12644 启动独立编辑器预览。

已逐张核对的运行截图：

- `output/watch-wardrobe-2026-11-18/resumed/01-watch-dial.png`：指针表盘和衣橱入口。
- `output/watch-wardrobe-2026-11-18/resumed/02-watch-wardrobe.png`：衣柜插画、总件数、裙装与配件分格。
- `output/watch-wardrobe-2026-11-18/resumed/03-watch-payments.png`：待付件数、下一次尾款与后续日期标题；长内容继续向下滚动。
- `output/watch-wardrobe-2026-11-18/resumed/04-phone-editor.png`：空摆件初始状态，五色选择、裙装位和三个配件位均完整显示，没有文字重叠。

机器可读结果：`output/watch-wardrobe-2026-11-18/resumed/verification.json`。

//
//  ItemManagerApp.swift
//  ItemManager
//
//  Created by 木鸟 on 1/15/26.
//

import SwiftUI
import SwiftData
import os
import CloudKit

class AppDelegate: NSObject, UIApplicationDelegate {
    static var orientationLock = UIInterfaceOrientationMask.all
    
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        return AppDelegate.orientationLock
    }
    
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // 注册内存警告通知
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { _ in
            DailyCheckInManager.shared.handleMemoryWarning()
            print("📱 [AppDelegate] 收到内存警告通知")
        }

        if !ShopCatalogAutoRefresh.isTestHost {
            application.registerForRemoteNotifications()
            NotificationCenter.default.addObserver(
                forName: .CKAccountChanged, object: nil, queue: .main
            ) { _ in
                Task { @MainActor in ShopCatalogAutoRefresh.shared.accountDidChange() }
            }
        }
        return true
    }

    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        guard ShopCatalogReleaseNotifications.accepts(userInfo) else {
            completionHandler(.noData)
            return
        }
        Task { @MainActor in
            // 静默通知的后台执行预算有限；弱网下载可在安装链路中继续，
            // 但回调须及时且仅执行一次，回到前台仍会检查最新发布。
            var completed = false
            let deadline = Task { @MainActor in
                do { try await Task.sleep(for: .seconds(25)) } catch { return }
                guard !completed else { return }
                completed = true
                completionHandler(.noData)
            }
            let previousSeq = ShopCatalogPackCache.loadControl().installedReleaseSeq
            let service = ShopCatalogCloudSyncService.shared
            await service.syncIfNeeded(force: true)
            deadline.cancel()
            guard !completed else { return }
            completed = true
            if service.state.isFailure {
                completionHandler(.failed)
            } else {
                completionHandler(ShopCatalogPackCache.loadControl().installedReleaseSeq != previousSeq
                    ? .newData : .noData)
            }
        }
    }
    
}

@main
struct ItemManagerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @State private var themeManager = ThemeManager.shared
    @State private var calendarThemeManager = CalendarThemeManager.shared
    @State private var languageManager = LanguageManager.shared
    @Environment(\.scenePhase) private var scenePhase
    
    // Splash Screen State
    @State private var showSplash = true
    
    init() {
        // Ensure NotificationManager is initialized to set the delegate
        _ = NotificationManager.shared
        // UI 测试的创作者模式启动参数必须在首帧渲染前生效：
        // `CreatorMode.shared` 之前只在设置页被创建，导致门控读取的是上一次
        // 运行残留的存档值，UI 用例之间互相污染（本轮踩过）。
        _ = CreatorMode.shared
        // 角色判定同理要在首帧前初始化：服务层的写接口是同步校验，
        // 读的是 `CreatorAccess` 的快照，晚一步就可能出现「首屏期间一律当普通用户」。
        _ = CreatorAccess.shared
        LegacyTimeHallDataCleaner.purgeIfNeeded()
    }
    
    var body: some Scene {
        WindowGroup {
            #if DEBUG && targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("-watch-editor-preview") {
                WatchDialEditor(previewLayout: WatchDialLayout(palette: .rose))
                    .environment(\.locale, Locale(identifier: "zh_CN"))
            } else if CommandLine.arguments.contains("--in-memory-wardrobe-perf") {
                WardrobePerformanceEntry()
                    .environment(themeManager)
                    .environment(calendarThemeManager)
                    .environment(languageManager)
                    .environment(\.locale, languageManager.locale)
            } else {
                appContent
            }
            #else
            appContent
            #endif
        }
        .modelContainer(SharedPersistence.shared.sharedModelContainer)
    }

    private var appContent: some View {
            MainContentView()
                .environment(themeManager)
                .environment(calendarThemeManager)
                .environment(languageManager)
                .environment(\.locale, languageManager.locale)
                .tint(themeManager.accentTextColor)
    }
}

// 主内容视图，处理启动逻辑
struct MainContentView: View {
    private static let lastAutoShownDailyCheckInDateKey = "dailyCheckIn.lastAutoShownDate"

    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSplash = true
    @State private var hasMountedPrimaryInterface = false
    @State private var showMigrationOverlay = false
    @State private var showDailyCheckIn = false
    @State private var didStartLaunchFlow = false
    @State private var hasCompletedLaunchPresentation = false
    @State private var hasScheduledDeferredLaunchMaintenance = false
    @State private var pendingFirstLaunchGuideAfterCheckIn = false
    @StateObject private var guideManager = AppFirstLaunchGuideManager.shared
    @StateObject private var migrationManager = SwiftDataMigrationManager.shared
    @StateObject private var shortcutNavigation = PinkHouseIntentNavigation.shared
    @State private var shortcutPage: PinkHousePage?
    @State private var lastShortcutNavigationAt: Date?
    private let launchLogger = AppLogger.category("LaunchFlow")
    
    var body: some View {
        ZStack {
            if hasMountedPrimaryInterface {
                MainTabView()
                    .floatingPetHidden(.launchPresentation, isActive: showSplash || !hasCompletedLaunchPresentation)
                    .floatingPetHidden(.migrationOverlay, isActive: migrationManager.isMigrating)
                    .floatingPetHidden(.presentationActive, isActive: showDailyCheckIn)
                    .floatingPetHidden(.presentationActive, isActive: shortcutPage != nil)
                    .zIndex(0)
            } else {
                Color.clear
                    .ignoresSafeArea()
                    .zIndex(0)
            }

            GlobalGuideOverlaySceneInstaller()
                .frame(width: 0, height: 0)
                .allowsHitTesting(false)
                .zIndex(0.5)
            
            if showSplash {
                SplashScreenView {
                    Task { @MainActor in
                        completeLaunchPresentationIfNeeded(trigger: "user_tap")
                    }
                }
                    .transition(.opacity)
                    .zIndex(1)
            }
            
            // 迁移进度遮罩
            if migrationManager.isMigrating {
                MigrationProgressView()
                    .zIndex(2)
            }
            
            OperationFeedbackSceneInstaller(isEnabled: !showSplash && !migrationManager.isMigrating)
                .frame(width: 0, height: 0)
                .allowsHitTesting(false)

        }
        .sheet(isPresented: $showDailyCheckIn) {
            DailyCheckInView()
        }
        .sheet(item: $shortcutPage) { page in
            PinkHouseShortcutPage(page: page)
        }
        .onChange(of: readyShortcutID, initial: true) { _, id in
            guard let id, let destination = shortcutNavigation.take(id: id) else { return }
            lastShortcutNavigationAt = Date()
            presentShortcut(destination)
        }
        .onAppear {
            guard !didStartLaunchFlow else { return }
            didStartLaunchFlow = true

            // 启动即把本机 iCloud 用户标识与创作者白名单判定打进日志。
            // 排查「为什么这台设备看不到运营上传入口」时，在 Xcode 控制台搜索
            // `CreatorGate` 就能看到：本机 key、白名单、是否命中、判定结果。
            Task { _ = await NoticeCloudKitService.shared.creatorGate() }
            // 同上，把判定结果同步进 `CreatorAccess`：
            // 之后所有创作者入口与写接口都以它为准（默认普通用户，判定成功才升级）。
            Task { await CreatorAccess.shared.refresh() }

            if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetDataManager.appGroupIdentifier) {
                print("App Group Container URL: \(url.path)")
            } else {
                print("CRITICAL ERROR: App Group Container NOT FOUND. Check Entitlements.")
            }
            
            // 打印当前同步状态
            let migrationManager = SwiftDataMigrationManager.shared
            print("iCloud 同步状态: \(migrationManager.isCloudSyncEnabled ? "已启用" : "未启用")")
            print("迁移完成状态: \(migrationManager.isMigrationCompleted ? "已完成" : "未完成")")
            
            launchLogger.info("launch_start low_memory=\(NotificationManager.Config.isLowMemoryDevice)")
            CloudSyncManager.shared.checkNetworkPermission()
            hasMountedPrimaryInterface = true
            
            Task {
                await MainActor.run {
                    ClothingDuplicateRepairService.shared.scheduleRepair(
                        modelContainer: SharedPersistence.shared.sharedModelContainer,
                        reason: "launch-start",
                        delayNanoseconds: 1_800_000_000
                    )
                    launchLogger.info("launch_duplicate_repair_scheduled")
                }
                let ootdIdentityStartedAt = Date()
                let ootdIdentityReport = await MainActor.run {
                    OOTDIdentityRepairService.repairIfNeeded(
                        context: modelContext,
                        source: "launch-start"
                    )
                }
                let ootdIdentityDurationMs = Int(Date().timeIntervalSince(ootdIdentityStartedAt) * 1000)
                launchLogger.info("launch_ootd_identity_repair_finish changed=\(ootdIdentityReport.didChange) duration_ms=\(ootdIdentityDurationMs)")

                await SharedPersistence.shared.syncWidgetData(reason: "launch-start")
                await runStartupInitialization()
            }
            
            // 开屏展示时长与初始化解耦，避免某个 await 卡住导致无法进入主界面
            Task {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                await MainActor.run {
                    completeLaunchPresentationIfNeeded(trigger: "auto_timeout")
                }
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active, !ShopCatalogAutoRefresh.isTestHost else { return }
            await ShopCatalogAutoRefresh.shared.runWhileActive()
        }
        .onReceive(ShopCatalogCloudSyncService.shared.$state) { state in
            guard !ShopCatalogAutoRefresh.isTestHost else { return }
            switch state {
            case .updated, .upToDate: break
            default: return
            }
            let report = ShopCatalogWardrobeBalanceSync.syncIfNeeded(store: .shared, modelContext: modelContext)
            if report.updatedCount > 0 {
                Task { await syncDepositNotificationsIfNeeded(reason: "catalog-update") }
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background || newPhase == .inactive {
                Task {
                    await SharedPersistence.shared.syncWidgetData(reason: "scene-background")
                }
            } else if newPhase == .active {
                // 从后台回到前台时检查是否需要打卡
                checkAndShowDailyCheckIn()
                startDeferredFirstLaunchGuideIfNeeded()
                guard hasCompletedLaunchPresentation else { return }
                Task {
                    await NotificationManager.shared.reconcileDeliveredNotifications(modelContext: modelContext)
                    await syncDepositNotificationsIfNeeded(reason: "foreground")
                    await MainActor.run {
                        NotificationManager.shared.updateApplicationBadge()
                    }
                }
            }
        }
        .onChange(of: showDailyCheckIn) { _, isPresented in
            guard !isPresented else { return }
            startDeferredFirstLaunchGuideIfNeeded()
        }
    }
    
    // MARK: - 启动初始化（不阻塞开屏消失）
    @MainActor
    private func syncDepositNotificationsIfNeeded(reason: String) async {
        await NotificationManager.shared.refreshAllKnownDepositNotifications(
            modelContext: modelContext,
            reason: reason
        )
    }

    @MainActor
    private func runStartupInitialization() async {
        let startedAt = Date()
        PetHistoryResetManager.shared.applyForcedResetIfNeeded()
        #if DEBUG
        DebugMeowCoinGrantManager.grantIfNeeded()
        #endif
        
        // 0.5 Migrate 3D models from Clothing to Model3D
        await Model3DMigrationService.shared.migrateIfNeeded(modelContainer: SharedPersistence.shared.sharedModelContainer)
        
        // 0.6 Validate Model3D references integrity
        await Model3DValidationService.shared.validateIfNeeded(modelContainer: SharedPersistence.shared.sharedModelContainer)
        
        // 0.8 刷新功能访问条件（开屏关键路径仅使用缓存，避免 iOS 17.x SwiftData fetchCount/CoreData 崩溃）
        FeatureUnlockManager.shared.refreshFeatureAccess(modelContext: nil, refreshClothingCount: false)

        // 0.9 OOTD 坐标版本迁移（将老数据的绝对坐标转换为相对坐标）
        await OOTDCoordinateMigrationService.shared.migrateIfNeeded(modelContext: modelContext)

        // 0.95 校验自定义小物总价，确保开屏后的总价统计包含正确的小物金额
        await ClothingAccessoryPriceValidationService.shared.validateIfNeeded(
            modelContainer: SharedPersistence.shared.sharedModelContainer
        )

        #if DEBUG
        _ = await WardrobePerfSeedService.seedIfRequested(modelContext: modelContext)
        #endif

        // 0.10 并行预加载每日打卡数据（问候语 + 穿搭色）
        // 使用 TaskGroup 实现并行加载，减少开屏等待时间
        await withTaskGroup(of: Void.self) { group in
            // 预加载今日问候语
            group.addTask {
                _ = await DailyGreetingManager.shared.getCurrentGreeting()
            }
            
            // 预加载今日穿搭色
            group.addTask {
                await DailyCheckInManager.shared.preloadTodayOutfitColor()
            }
        }
        
        // 0.11 预加载本周穿搭色（可选优化，低内存设备建议注释掉）
        // await DailyCheckInManager.shared.preloadWeekOutfitColors()
        let durationMs = Int(Date().timeIntervalSince(startedAt) * 1000)
        launchLogger.info("launch_critical_init_finish duration_ms=\(durationMs)")
    }
    
    @MainActor
    private var readyShortcutID: UUID? {
        guard scenePhase == .active, hasMountedPrimaryInterface, hasCompletedLaunchPresentation,
              !migrationManager.isMigrating, !showDailyCheckIn, shortcutPage == nil else { return nil }
        return shortcutNavigation.pending?.id
    }

    @MainActor
    private func presentShortcut(_ destination: PinkHouseIntentNavigation.Destination) {
        guard !ClothingEditDraftManager.shared.hasActiveEditor else { return }
        switch destination {
        case .page(let page):
            guard (try? page.checkAccess()) != nil else { return }
            if let feature = page.feature {
                TabNavigationManager.shared.navigate(to: feature)
            } else if page == .dailyCheckIn {
                markDailyCheckInAutoShownToday()
                showDailyCheckIn = true
            } else {
                shortcutPage = page
            }
        case .wardrobe(let action):
            guard (try? PinkHouseIntentAccess.require(.wardrobe)) != nil else { return }
            TabNavigationManager.shared.navigate(to: .wardrobe(.wardrobe))
            TabNavigationManager.shared.pendingWardrobeIntent = action
        }
    }

    @MainActor
    private var isHandlingShortcutNavigation: Bool {
        shortcutNavigation.pending != nil || shortcutPage != nil ||
            (lastShortcutNavigationAt.map { Date().timeIntervalSince($0) < 2 } ?? false)
    }

    @MainActor
    private func completeLaunchPresentationIfNeeded(trigger: String) {
        guard !hasCompletedLaunchPresentation else { return }
        hasCompletedLaunchPresentation = true
        
        launchLogger.info("splash_finish trigger=\(trigger, privacy: .public)")
        withAnimation(.easeOut(duration: 0.5)) {
            showSplash = false
        }
        scheduleDeferredLaunchMaintenanceIfNeeded(trigger: trigger)
        
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 300_000_000) // 等待 0.3 秒确保动画完成
            guard !isHandlingShortcutNavigation else { return }
            if guideManager.shouldShowGuide && !DailyCheckInManager.shared.hasCheckedInToday {
                pendingFirstLaunchGuideAfterCheckIn = true
                checkAndShowDailyCheckIn()
            } else {
                guideManager.startGuide()
                if !guideManager.isShowingGuide {
                    checkAndShowDailyCheckIn()
                }
            }
        }
    }

    @MainActor
    private func startDeferredFirstLaunchGuideIfNeeded() {
        guard pendingFirstLaunchGuideAfterCheckIn else { return }
        guard !showDailyCheckIn else { return }
        guard DailyCheckInManager.shared.hasCheckedInToday else { return }
        guard guideManager.shouldShowGuide else {
            pendingFirstLaunchGuideAfterCheckIn = false
            return
        }

        pendingFirstLaunchGuideAfterCheckIn = false
        guideManager.startGuide()
    }

    @MainActor
    private func scheduleDeferredLaunchMaintenanceIfNeeded(trigger: String) {
        guard !hasScheduledDeferredLaunchMaintenance else { return }
        hasScheduledDeferredLaunchMaintenance = true

        let delayNanoseconds: UInt64 = NotificationManager.Config.isLowMemoryDevice
            ? 1_600_000_000
            : 1_000_000_000

        Task(priority: .background) {
            try? await Task.sleep(nanoseconds: delayNanoseconds)
            await performDeferredLaunchMaintenance(trigger: trigger)
        }
    }

    @MainActor
    private func performDeferredLaunchMaintenance(trigger: String) async {
        let notificationStartedAt = Date()
        await NotificationManager.shared.reconcileDeliveredNotifications(modelContext: modelContext)
        await syncDepositNotificationsIfNeeded(reason: "launch-deferred")
        NotificationManager.shared.updateApplicationBadge()
        let notificationDurationMs = Int(Date().timeIntervalSince(notificationStartedAt) * 1000)
        launchLogger.info("deferred_notification_finish trigger=\(trigger, privacy: .public) duration_ms=\(notificationDurationMs)")

        let accessStartedAt = Date()
        FeatureUnlockManager.shared.refreshFeatureAccess(modelContext: modelContext)
        let accessDurationMs = Int(Date().timeIntervalSince(accessStartedAt) * 1000)
        launchLogger.info("deferred_feature_access_finish trigger=\(trigger, privacy: .public) duration_ms=\(accessDurationMs)")

        Task(priority: .background) {
            await SharedPersistence.shared.syncWidgetData(reason: "launch-deferred")
        }

        guard !NotificationManager.Config.isLowMemoryDevice else {
            launchLogger.info("deferred_warmup_skip low_memory=true")
            return
        }

        Task.detached(priority: .background) {
            let warmupStartedAt = Date()
            RealityKitHelper.warmUp()
            let warmupDurationMs = Int(Date().timeIntervalSince(warmupStartedAt) * 1000)
            AppLogger.category("LaunchFlow").info("realitykit_warmup_finish duration_ms=\(warmupDurationMs)")
        }
    }
    
    // MARK: - 检查并显示每日打卡
    private func checkAndShowDailyCheckIn() {
        guard !isHandlingShortcutNavigation else { return }
        guard !showDailyCheckIn else { return }
        guard !hasAutoShownDailyCheckInToday() else { return }
        // 服装创建/编辑 sheet 正在展示时，不自动弹每日打卡，避免抢占 sheet 导致草稿视图重建。
        guard !ClothingEditDraftManager.shared.hasActiveEditor else { return }

        // 检查今天是否已经打卡
        if !DailyCheckInManager.shared.hasCheckedInToday {
            // 延迟一点显示，让主界面先加载完成
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                guard !showDailyCheckIn, !DailyCheckInManager.shared.hasCheckedInToday else { return }
                guard !isHandlingShortcutNavigation else { return }
                guard !hasAutoShownDailyCheckInToday() else { return }
                guard !ClothingEditDraftManager.shared.hasActiveEditor else { return }
                markDailyCheckInAutoShownToday()
                showDailyCheckIn = true
            }
        }
    }

    private func hasAutoShownDailyCheckInToday() -> Bool {
        guard let lastShownDate = UserDefaults.standard.object(
            forKey: Self.lastAutoShownDailyCheckInDateKey
        ) as? Date else {
            return false
        }
        return Calendar.current.isDateInToday(lastShownDate)
    }

    private func markDailyCheckInAutoShownToday() {
        UserDefaults.standard.set(Date(), forKey: Self.lastAutoShownDailyCheckInDateKey)
    }
}

// MARK: - Migration Progress View
struct MigrationProgressView: View {
    @ObservedObject private var manager = SwiftDataMigrationManager.shared
    
    var body: some View {
        ZStack {
            Color.black.opacity(0.7)
                .ignoresSafeArea()
            
            VStack(spacing: 20) {
                Image(systemName: "arrow.triangle.2.circlepath.icloud")
                    .font(.system(size: 60))
                    .foregroundStyle(.blue)
                    .symbolEffect(.bounce)
                
                Text("正在同步到 iCloud")
                    .font(.title2)
                    .fontWeight(.semibold)
                    .foregroundStyle(.white)
                
                Text("首次启用 iCloud 同步需要一些时间...")
                    .font(.subheadline)
                    .foregroundStyle(.gray)
                    .multilineTextAlignment(.center)
                
                ProgressView(value: manager.migrationProgress)
                    .progressViewStyle(LinearProgressViewStyle(tint: .blue))
                    .frame(width: 250)
                
                Text("\(Int(manager.migrationProgress * 100))%")
                    .font(.caption)
                    .foregroundStyle(.gray)
                
                if let error = manager.migrationError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
            }
            .padding(30)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(.ultraThinMaterial)
            )
        }
    }
}

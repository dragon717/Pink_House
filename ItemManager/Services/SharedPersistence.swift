//
//  SharedPersistence.swift
//  ItemManager
//
//  Created by 少女心愿 Dev on 1/20/26.
//

import Foundation
import SwiftData
import WidgetKit
import SwiftUI
import CoreData
import os

private enum SharedPersistencePerformanceConfig {
    static let lowMemoryThresholdBytes: UInt64 = 3_500_000_000

    static var isLowMemoryDevice: Bool {
        ProcessInfo.processInfo.physicalMemory <= lowMemoryThresholdBytes
    }

    static var cloudMaintenanceDebounceDelay: TimeInterval {
        isLowMemoryDevice ? 3.0 : 2.0
    }

    static var cloudMaintenanceMinimumInterval: TimeInterval {
        isLowMemoryDevice ? 45.0 : 20.0
    }

    static var repeatedDeleteReplayMinimumInterval: TimeInterval {
        isLowMemoryDevice ? 5 * 60 : 2 * 60
    }

    static var cloudDuplicateRepairMinimumInterval: TimeInterval {
        isLowMemoryDevice ? 15 * 60 : 8 * 60
    }

    static var ootdRemoteRepairMinimumInterval: TimeInterval {
        isLowMemoryDevice ? 600.0 : 240.0
    }

    static func widgetSyncMinimumInterval(for bucket: String) -> TimeInterval {
        switch bucket {
        case "cloud":
            return isLowMemoryDevice ? 45.0 : 25.0
        case "launch":
            return isLowMemoryDevice ? 10.0 : 5.0
        default:
            return 0
        }
    }
}

@MainActor
class SharedContainer {
    static let shared = SharedContainer()
    private let widgetLogger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.pinkhouse.itemmanager",
        category: "WidgetSync"
    )
    private var deleteReplayTask: Task<Void, Never>?
    private var pendingCloudMaintenanceReason: String?
    private var pendingCloudMaintenanceEventCount = 0
    private var lastCloudMaintenanceAt: Date?
    private var lastCloudMaintenanceDeleteFingerprint: String?
    private var lastCloudDuplicateRepairAt: Date?
    private var lastOOTDRemoteRepairAt: Date?
    private var lastSuccessfulWidgetSyncByBucket: [String: Date] = [:]
    
    // 使用 MigrationManager 创建 ModelContainer，支持本地和 iCloud 双模式
    let container: ModelContainer
    
    var sharedModelContainer: ModelContainer { container }
    
    // 便捷访问点，与旧代码兼容
    static var sharedModelContainer: ModelContainer {
        return shared.container
    }
    
    private init() {
        // 使用 SwiftDataMigrationManager 创建合适的 ModelContainer
        do {
            // 主应用使用 MigrationManager
            self.container = try SwiftDataMigrationManager.shared.createModelContainer()
            #if DEBUG && targetEnvironment(simulator)
            if CommandLine.arguments.contains("--in-memory-wardrobe-perf"),
               container.configurations.allSatisfy(\.isStoredInMemoryOnly) {
                return
            }
            #endif
            
            // ⚠️ 关键：延迟应用删除，确保数据已经从 iCloud 同步过来
            // 因为 ModelContainer 创建后，iCloud 同步是异步的，需要等待一段时间
            let context = self.container.mainContext
            ClothingConditionRepair.repair(context: context)
            DeleteTracker.shared.pendingContext = context
            iCloudSyncManager.shared.startMonitoring(with: self.container)
            setupDeleteTrackerAfterSync()
            ClothingDuplicateRepairService.shared.scheduleRepair(
                modelContainer: self.container,
                reason: "container-startup",
                delayNanoseconds: 1_500_000_000
            )
            
            // 延迟5秒首次应用删除，确保 iCloud 同步完成
            DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) {
                print("DeleteTracker: 首次应用删除...")
                DeleteTracker.shared.applyAllDeletes(context: context)
            }
            
            // 10秒后再次应用删除（处理同步延迟较大的情况）
            DispatchQueue.main.asyncAfter(deadline: .now() + 10.0) {
                print("DeleteTracker: 第二次应用删除...")
                DeleteTracker.shared.applyAllDeletes(context: context)
            }
        } catch {
            // 最后的回退方案 - 如果 MigrationManager 也失败了
            print("⚠️ MigrationManager 创建失败: \(error)")
            print("🔄 使用最后的回退方案...")
            
            do {
                // 主应用使用完整的 schema
                let schema = Schema([
                    Clothing.self,
                    WealthSavingEntry.self,
                    Item.self,
                    Tag.self,
                    Brand.self,
                    AccessoryItem.self,
                    CutoutItem.self,
                    Outfit.self,
                    OutfitItem.self,
                    BookGroup.self,
                    SpaceBookGroup.self,
                    SpaceOutfit.self,
                    SceneObjectData.self,
                    Model3D.self,
                    StoredImage.self,
                    Notice.self,
                    ClothingImageSyncRecord.self,
                    DepositNotificationRecord.self,
                    DepositNotificationSettings.self
                ])
                let fallbackConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false, cloudKitDatabase: .none)
                self.container = try ModelContainer(for: schema, configurations: [fallbackConfig])
                print("✅ 回退到本地存储成功")
            } catch {
                fatalError("无法创建 ModelContainer: \(error)")
            }
        }
    }
    
    /// 设置 iCloud 同步完成后的删除追踪器
    /// 在 iCloud 同步完成后应用删除，避免访问失效对象导致崩溃
    private func setupDeleteTrackerAfterSync() {
        // 监听 iCloud 同步完成事件
        NotificationCenter.default.addObserver(
            forName: .NSPersistentStoreRemoteChange,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self = self else { return }
            
            Task { @MainActor [weak self] in
                self?.scheduleDeleteReplayAfterCloudSync(
                    reason: "icloud-remote-change",
                    delay: SharedPersistencePerformanceConfig.cloudMaintenanceDebounceDelay
                )
            }
        }
        
        // 同时监听导入完成事件（从 iCloud 恢复数据时）
        NotificationCenter.default.addObserver(
            forName: .NSPersistentStoreDidImportUbiquitousContentChanges,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self = self else { return }
            
            Task { @MainActor [weak self] in
                self?.scheduleDeleteReplayAfterCloudSync(
                    reason: "icloud-import",
                    delay: SharedPersistencePerformanceConfig.cloudMaintenanceDebounceDelay
                )
            }
        }

        NotificationCenter.default.addObserver(
            forName: iCloudSyncManager.syncStatusChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self else { return }
            guard iCloudSyncManager.shared.syncStatus == .synced else { return }

            Task { @MainActor [weak self] in
                self?.scheduleDeleteReplayAfterCloudSync(
                    reason: "icloud-synced",
                    delay: SharedPersistencePerformanceConfig.cloudMaintenanceDebounceDelay
                )
            }
        }
    }

    @MainActor
    private func scheduleDeleteReplayAfterCloudSync(reason: String, delay: TimeInterval) {
        pendingCloudMaintenanceReason = reason
        pendingCloudMaintenanceEventCount += 1

        if deleteReplayTask != nil {
            return
        }

        let now = Date()
        let pendingFingerprint = DeleteTracker.shared.pendingDeletesFingerprint
        let deleteRecordsChanged = pendingFingerprint != lastCloudMaintenanceDeleteFingerprint
        let minimumInterval = DeleteTracker.shared.hasPendingDeletes && !deleteRecordsChanged
            ? SharedPersistencePerformanceConfig.repeatedDeleteReplayMinimumInterval
            : SharedPersistencePerformanceConfig.cloudMaintenanceMinimumInterval
        if !deleteRecordsChanged,
           let lastCloudMaintenanceAt,
           now.timeIntervalSince(lastCloudMaintenanceAt) < minimumInterval {
            widgetLogger.info("cloud_maintenance_skip reason=\(reason) cooldown=true pending_deletes=\(DeleteTracker.shared.hasPendingDeletes)")
            pendingCloudMaintenanceReason = nil
            pendingCloudMaintenanceEventCount = 0
            return
        }

        deleteReplayTask = Task { @MainActor [weak self] in
            let nanoseconds = UInt64(delay * 1_000_000_000)
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard !Task.isCancelled, let self else { return }

            let replayReason = self.pendingCloudMaintenanceReason ?? reason
            let eventCount = self.pendingCloudMaintenanceEventCount
            self.pendingCloudMaintenanceReason = nil
            self.pendingCloudMaintenanceEventCount = 0
            self.deleteReplayTask = nil

            self.lastCloudMaintenanceAt = Date()
            self.lastCloudMaintenanceDeleteFingerprint = DeleteTracker.shared.pendingDeletesFingerprint
            print("DeleteTracker: iCloud 同步稳定后应用删除保护 (\(replayReason))，合并事件数: \(eventCount)")
            self.replayDeletesAfterCloudSync(reason: replayReason)
        }
    }

    @MainActor
    private func replayDeletesAfterCloudSync(reason: String) {
        Task {
            ClothingConditionRepair.repair(context: container.mainContext)
            let reconciledFinalPayments = WealthSavingLedger.reconcilePaidFinalPayments(context: container.mainContext)
            if reconciledFinalPayments > 0 {
                widgetLogger.info("final_payment_reconcile reason=\(reason) count=\(reconciledFinalPayments)")
            }

            var deleteReplayResult = DeleteTracker.ApplyResult.noPending
            if DeleteTracker.shared.hasPendingDeletes {
                deleteReplayResult = DeleteTracker.shared.applyAllDeletes(context: container.mainContext, clearRecords: false)
                if deleteReplayResult.didChangeData, shouldRunOOTDRemoteRepair(reason: reason) {
                    OOTDIdentityRepairService.repairIfNeeded(
                        context: container.mainContext,
                        source: reason
                    )
                }
            } else {
                widgetLogger.info("delete_replay_skip reason=\(reason) pending_deletes=false")
            }

            if shouldRunCloudDuplicateRepair(reason: reason, deleteReplayChanged: deleteReplayResult.didChangeData) {
                ClothingDuplicateRepairService.shared.scheduleRepair(
                    modelContainer: container,
                    reason: reason,
                    delayNanoseconds: 700_000_000
                )
            }
            await syncWidgetData(reason: reason)
        }
    }

    @MainActor
    private func shouldRunCloudDuplicateRepair(reason: String, deleteReplayChanged: Bool) -> Bool {
        let now = Date()
        if !deleteReplayChanged,
           let lastCloudDuplicateRepairAt,
           now.timeIntervalSince(lastCloudDuplicateRepairAt) < SharedPersistencePerformanceConfig.cloudDuplicateRepairMinimumInterval {
            widgetLogger.info("duplicate_repair_skip reason=\(reason) cooldown=true delete_replay_changed=false")
            return false
        }

        lastCloudDuplicateRepairAt = now
        return true
    }

    @MainActor
    private func shouldRunOOTDRemoteRepair(reason: String) -> Bool {
        let now = Date()
        if let lastOOTDRemoteRepairAt,
           now.timeIntervalSince(lastOOTDRemoteRepairAt) < SharedPersistencePerformanceConfig.ootdRemoteRepairMinimumInterval {
            widgetLogger.info("ootd_repair_skip reason=\(reason) cooldown=true")
            return false
        }

        lastOOTDRemoteRepairAt = now
        return true
    }
    
    // 同步数据给小组件
    // 这个方法应该在数据发生变化时调用（如添加、修改、删除衣物后）
    @MainActor
    func syncWidgetData(reason: String = "default") async {
        guard !SwiftDataMigrationManager.shared.isMigrating else {
            widgetLogger.info("sync_skip reason=\(reason) cloud_migration_in_progress=true")
            return
        }

        let throttleBucket = Self.widgetSyncThrottleBucket(for: reason)
        let throttleInterval = SharedPersistencePerformanceConfig.widgetSyncMinimumInterval(for: throttleBucket)
        let now = Date()
        if throttleInterval > 0,
           let lastSyncAt = lastSuccessfulWidgetSyncByBucket[throttleBucket],
           now.timeIntervalSince(lastSyncAt) < throttleInterval {
            widgetLogger.info("sync_skip reason=\(reason) bucket=\(throttleBucket) cooldown=true")
            return
        }

        let startedAt = Date()
        let context = sharedModelContainer.mainContext
        
        do {
            var descriptor = FetchDescriptor<Clothing>(predicate: #Predicate { $0.deletedAt == nil && !$0.isDeleted })
            descriptor.relationshipKeyPathsForPrefetching = [\Clothing.accessoryItems]
            let clothings = try context.fetch(descriptor)
            let calendar = Calendar.current
            let currentYear = calendar.component(.year, from: now)
            let today = calendar.startOfDay(for: now)
            var months = (1...12).map {
                WidgetMonthInfo(month: $0, year: currentYear, count: 0, totalBalance: 0)
            }
            var totalCount = 0
            var ownedStyleCount = 0
            var totalPrice: Decimal = 0
            var pendingCount = 0
            var garmentCount = 0
            var accessoryCount = 0
            var upcomingDays = Set<Date>()

            for clothing in clothings {
                let count = FinancialDataSanitizer.stock(clothing.stock)
                totalPrice += clothing.wardrobeListValueAmount
                switch clothing.reservationKind {
                case .owned:
                    totalCount += count
                    ownedStyleCount += 1
                    let category = WardrobeStorageCategory.classify(name: clothing.name, types: clothing.types,
                                                                   accessories: clothing.accessories, tagNames: clothing.tags?.map(\.name) ?? [])
                    if category == .wardrobe && WardrobeStorageCategory.isSkirt(name: clothing.name, types: clothing.types) {
                        garmentCount += count
                    }
                    if category == .accessories || category == .bags { accessoryCount += count }
                    accessoryCount += clothing.accessoryItems?.count ?? 0
                    continue
                case .fullPaymentReservation, .sold:
                    continue
                case .depositPlan:
                    break
                }
                pendingCount += count
                guard let paymentDate = clothing.finalPaymentDate else { continue }
                if paymentDate >= today {
                    upcomingDays.insert(calendar.startOfDay(for: paymentDate))
                }
                let parts = calendar.dateComponents([.year, .month], from: paymentDate)
                guard parts.year == currentYear, let month = parts.month, months.indices.contains(month - 1) else { continue }
                months[month - 1].count += count
                months[month - 1].totalBalance += clothing.wardrobeListTotalBalance
            }

            let watch = WatchWardrobeSnapshot(
                pendingCount: pendingCount,
                wardrobeCount: totalCount,
                upcomingDates: Array(upcomingDays.sorted().prefix(WatchWardrobeSnapshot.maximumDateCount)),
                garmentCount: garmentCount,
                accessoryCount: accessoryCount
            )
            let widgetData = WidgetData(
                totalCount: totalCount,
                totalStyleCount: ownedStyleCount,
                totalPrice: totalPrice,
                totalBalance: months.reduce(0) { $0 + $1.totalBalance },
                monthStats: months,
                watch: watch
            )
            if try WidgetDataManager.shared.saveIfChanged(widgetData) {
                WidgetCenter.shared.reloadTimelines(ofKind: WidgetDataManager.widgetKind)
            }
            #if os(iOS)
            PhoneWatchWardrobeSync.shared.publish(watch)
            #endif
            lastSuccessfulWidgetSyncByBucket[throttleBucket] = Date()
            let durationMs = Int(Date().timeIntervalSince(startedAt) * 1000)
            widgetLogger.info("sync_finish reason=\(reason) duration_ms=\(durationMs) clothing_count=\(clothings.count)")
        } catch {
            widgetLogger.error("sync_failed reason=\(reason) error=\(error.localizedDescription)")
        }
    }

    private static func widgetSyncThrottleBucket(for reason: String) -> String {
        if reason.hasPrefix("icloud-") {
            return "cloud"
        }

        if reason == "launch-start" || reason == "launch-deferred" {
            return "launch"
        }

        return reason
    }
    

}

// MARK: - 向后兼容的类型别名
typealias SharedPersistence = SharedContainer

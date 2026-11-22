import Foundation
import SwiftUI
import Combine
import UIKit
import AVFoundation

final class AppFirstLaunchGuideManager: ObservableObject {
    static let shared = AppFirstLaunchGuideManager()
    
    // MARK: - Published Properties

    @Published var state: AppFirstLaunchState = AppFirstLaunchState()
    @Published var isShowingGuide: Bool = false
    @Published var currentStep: AppFirstLaunchStep = .none
    @Published var isRunningAnimation: Bool = false
    @Published var isRunningVideoLooping: Bool = true
    @Published var isGuideCatFlipped: Bool = false
    @Published var catPosition: CGPoint = .zero
    @Published var showPointingVideo: Bool = false
    @Published var showCreateButtonHighlight: Bool = false  // 是否显示创建按钮高亮

    @Published private var guideTargetFrames: [GuideTargetKey: CGRect] = [:]
    @Published private var guideInteractiveRegions: [String: CGRect] = [:]
    // MARK: - 配置
    
    private let stateKey = "newbieGuide.state"
    private let hasSeenWelcomeKey = "newbieGuide.hasSeenWelcome"
    private let firstCompletionRewardClaimedKey = "newbieGuide.firstCompletionRewardClaimed"
    private let firstCompletionRewardAmount = 888
    
    let runningVideoName = "naicha_new_role"
    let pointingVideoName = "naicha_pointto"
    let guideVideoPlaybackRate: Float = 1.5
    private let runningTravelDurationAt1x: TimeInterval = 4.6
    private let defaultRunningDuration: TimeInterval = 5.0
    private let runningStartDelay: TimeInterval = 0.3
    private let runningTailPlaybackLeadDuration: TimeInterval = 0.12
    private let runningTailFrameHoldDuration: TimeInterval = 0.18
    private let runningFallbackGraceDuration: TimeInterval = 0.45
    private(set) var runningDuration: TimeInterval = 5.0
    private let guideVideoPrepareQueue = DispatchQueue(
        label: "com.pinkhouse.newbieGuide.videoPrepare",
        qos: .userInitiated
    )
    private var cachedFirstLaunchVideoDurations: [String: TimeInterval] = [:]
    private var isPreparingFirstLaunchVideoDurations: Bool = false
    private var runningStartWorkItem: DispatchWorkItem?
    private var runningLoopStopWorkItem: DispatchWorkItem?
    private var runningFallbackTransitionWorkItem: DispatchWorkItem?
    private var runningFinishTransitionWorkItem: DispatchWorkItem?
    
    // 小猫跑步终点位置（右上角）
    var createButtonPosition: CGPoint {
        let screenBounds = UIScreen.main.bounds
        let addButtonFrame = firstLaunchAddButtonGuideFrame
        let horizontalOffset = min(max(screenBounds.width * 0.075, addButtonFrame.width * 0.75), 44)
        let verticalOffset = min(max(screenBounds.height * 0.035, addButtonFrame.height * 0.78), 42)
        return CGPoint(
            x: max(32, addButtonFrame.midX - horizontalOffset),
            y: min(screenBounds.height - 140, addButtonFrame.midY + verticalOffset)
        )
    }
    
    // 高亮圈位置（+ 号按钮位置）- 可以独立调整
    var highlightCirclePosition: CGPoint {
        let addButtonFrame = firstLaunchAddButtonGuideFrame
        return CGPoint(x: addButtonFrame.midX, y: addButtonFrame.midY)
    }
    
    // 悬浮小猫起始位置（底部中间）- 往上移动
    var floatingCatStartPosition: CGPoint {
        let screenBounds = UIScreen.main.bounds
        let proportionalDownOffset = screenBounds.height * 0.024
        let maxAllowedY = screenBounds.height - max(currentWindowSafeAreaBottom + 92, 108)
        let targetY = min(screenBounds.height - 155 + proportionalDownOffset, maxAllowedY)
        return CGPoint(x: screenBounds.width / 2, y: targetY)
    }
    
    // MARK: - 计算属性
    
    var isFirstLaunch: Bool {
        return !UserDefaults.standard.bool(forKey: hasSeenWelcomeKey)
    }
    
    var shouldShowGuide: Bool {
        return !state.isCompleted && isFirstLaunch
    }

    var isPadGuideLayout: Bool {
        UIDevice.current.userInterfaceIdiom == .pad
    }

    var shouldUseGuideFallbackFrames: Bool {
        !isPadGuideLayout
    }
    
    // MARK: - Initialization
    
    private init() {
        loadState()
        prepareFirstLaunchVideoDurationsIfNeeded()
    }
    
    // MARK: - 状态管理
    
    private func loadState() {
        if let data = UserDefaults.standard.data(forKey: stateKey),
           let decoded = try? JSONDecoder().decode(AppFirstLaunchState.self, from: data) {
            state = decoded
            currentStep = AppFirstLaunchStep(rawValue: decoded.currentStep) ?? .none
        }
    }
    
    private func saveState() {
        state.currentStep = currentStep.rawValue
        if let encoded = try? JSONEncoder().encode(state) {
            UserDefaults.standard.set(encoded, forKey: stateKey)
        }
    }
    
    // MARK: - 引导控制
    
    func startGuide() {
        guard shouldShowGuide else { return }
        prepareFirstLaunchVideoDurationsIfNeeded()

        currentStep = .welcome
        isShowingGuide = true
        saveState()
        
        UserDefaults.standard.set(true, forKey: hasSeenWelcomeKey)
    }
    
    /// 开始跑步动画（从欢迎界面点击后调用）
    func startRunningAnimation() {
        cancelPendingRunningAnimationWorkItems()

        currentStep = .running
        isRunningAnimation = true
        isRunningVideoLooping = true
        showPointingVideo = false
        showCreateButtonHighlight = false
        prepareFirstLaunchVideoDurationsIfNeeded()
        runningDuration = resolvedRunningAnimationDuration()
        
        // 设置起始位置（悬浮小猫位置）
        catPosition = floatingCatStartPosition
        isGuideCatFlipped = createButtonPosition.x < floatingCatStartPosition.x
        
        // 延迟后开始动画
        let startWorkItem = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            guard self.currentStep == .running, self.isRunningAnimation else { return }
            
            // 动画移动到目标位置（创建按钮位置）
            withAnimation(.linear(duration: self.runningDuration)) {
                self.catPosition = self.createButtonPosition
            }

            let stopLoopDelay = max(self.runningDuration, 0.1)

            // 路径动画结束时先关闭循环，等待当前轮播放结束后再切换到 pointing。
            let loopStopWorkItem = DispatchWorkItem { [weak self] in
                guard let self = self else { return }
                guard self.currentStep == .running, self.isRunningAnimation else { return }
                self.isRunningVideoLooping = false
            }
            self.runningLoopStopWorkItem = loopStopWorkItem
            DispatchQueue.main.asyncAfter(deadline: .now() + stopLoopDelay, execute: loopStopWorkItem)

            // 兜底推进：关闭循环后允许“最多再播放一整轮”再强制切换，避免提前截断首段。
            let fallbackDelay = stopLoopDelay + max(stopLoopDelay, 0.5) + self.runningFallbackGraceDuration
            let fallbackWorkItem = DispatchWorkItem { [weak self] in
                guard let self = self else { return }
                guard self.currentStep == .running, self.isRunningAnimation else { return }
                self.transitionFromRunningToPointing()
            }
            self.runningFallbackTransitionWorkItem = fallbackWorkItem
            DispatchQueue.main.asyncAfter(deadline: .now() + fallbackDelay, execute: fallbackWorkItem)
        }
        runningStartWorkItem = startWorkItem
        DispatchQueue.main.asyncAfter(deadline: .now() + runningStartDelay, execute: startWorkItem)
    }

    func handleRunningVideoPlaybackFinished() {
        guard currentStep == .running, isRunningAnimation else { return }
        scheduleTransitionFromRunningToPointing(after: runningTailFrameHoldDuration)
    }

    private func transitionFromRunningToPointing() {
        guard currentStep == .running else { return }
        cancelPendingRunningAnimationWorkItems()
        catPosition = createButtonPosition
        isRunningAnimation = false
        isRunningVideoLooping = true
        showPointingVideo = true
        showCreateButtonHighlight = true
        currentStep = .pointing
        saveState()
    }

    private func resolvedVideoDuration(name: String, fallback: TimeInterval) -> TimeInterval {
        guard let url = VideoResourceManager.shared.findVideoURL(name: name) else {
            return fallback
        }

        let asset = AVURLAsset(url: url)
        let duration = CMTimeGetSeconds(asset.duration)
        guard duration.isFinite, duration > 0.1 else {
            return fallback
        }
        return duration
    }

    private func prepareFirstLaunchVideoDurationsIfNeeded() {
        let requiredVideoNames = [runningVideoName, pointingVideoName]
        let unresolvedVideoNames = requiredVideoNames.filter { cachedFirstLaunchVideoDurations[$0] == nil }

        guard !unresolvedVideoNames.isEmpty else { return }
        guard !isPreparingFirstLaunchVideoDurations else { return }
        isPreparingFirstLaunchVideoDurations = true

        guideVideoPrepareQueue.async { [weak self] in
            guard let self = self else { return }

            var preparedDurations: [String: TimeInterval] = [:]
            for videoName in unresolvedVideoNames {
                let duration = self.resolvedVideoDuration(name: videoName, fallback: self.defaultRunningDuration)
                preparedDurations[videoName] = duration
            }

            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                for (videoName, duration) in preparedDurations {
                    guard duration > 0 else { continue }
                    self.cachedFirstLaunchVideoDurations[videoName] = duration
                }
                self.isPreparingFirstLaunchVideoDurations = false
            }
        }
    }

    private func resolvedRunningAnimationDuration() -> TimeInterval {
        let effectiveRate = max(Double(guideVideoPlaybackRate), 0.1)
        let tunedRunDuration = runningTravelDurationAt1x / effectiveRate
        let runningVideoDuration = cachedFirstLaunchVideoDurations[runningVideoName] ?? defaultRunningDuration
        let runningVideoRealDuration = runningVideoDuration / effectiveRate
        let latestSafeRunDuration = max(
            runningVideoRealDuration - runningStartDelay - runningTailPlaybackLeadDuration,
            0.1
        )
        return max(min(tunedRunDuration, latestSafeRunDuration), defaultRunningDuration / 3.0)
    }

    private func scheduleTransitionFromRunningToPointing(after delay: TimeInterval) {
        runningFinishTransitionWorkItem?.cancel()
        let transitionWorkItem = DispatchWorkItem { [weak self] in
            self?.transitionFromRunningToPointing()
        }
        runningFinishTransitionWorkItem = transitionWorkItem
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, delay), execute: transitionWorkItem)
    }

    private func cancelPendingRunningAnimationWorkItems() {
        runningStartWorkItem?.cancel()
        runningStartWorkItem = nil

        runningLoopStopWorkItem?.cancel()
        runningLoopStopWorkItem = nil

        runningFallbackTransitionWorkItem?.cancel()
        runningFallbackTransitionWorkItem = nil

        runningFinishTransitionWorkItem?.cancel()
        runningFinishTransitionWorkItem = nil
    }
    
    /// 用户点击了创建按钮，结束引导
    func userTappedCreateButton() {
        guard currentStep == .pointing else { return }
        completeGuide()
    }

    // MARK: - 功能体验引导

    func guideTargetFrame(for key: GuideTargetKey) -> CGRect? {
        guideTargetFrames[key]
    }

    func normalizedTopTrailingToolbarButtonFrame(
        _ frame: CGRect,
        containerSize: CGSize,
        safeAreaTop: CGFloat
    ) -> CGRect {
        let minimumSide: CGFloat = 40
        let maximumSide: CGFloat = 48
        var normalized = frame

        let looksLikeGroupedCapsule = frame.width > frame.height * 1.45 && frame.width > 52
        if looksLikeGroupedCapsule {
            let targetSide = min(max(frame.height - 6, minimumSide), maximumSide)
            normalized = CGRect(
                x: frame.maxX - targetSide - 4,
                y: frame.midY - targetSide / 2,
                width: targetSide,
                height: targetSide
            )
        }

        let looksLikeIconOnlyCapture = normalized.width < 30 || normalized.height < 30
        if looksLikeIconOnlyCapture || normalized.width < minimumSide || normalized.height < minimumSide {
            let targetSide = min(
                max(max(normalized.width, normalized.height) + (looksLikeIconOnlyCapture ? 22 : 8), minimumSide),
                maximumSide
            )
            let verticalBias = looksLikeIconOnlyCapture
                ? min(max(containerSize.height * 0.012, targetSide * 0.24), targetSide * 0.40)
                : 0
            normalized = CGRect(
                x: normalized.midX - targetSide / 2,
                y: normalized.midY - targetSide / 2 + verticalBias,
                width: targetSide,
                height: targetSide
            )
        }

        let minX: CGFloat = 8
        let maxX = max(minX, containerSize.width - normalized.width - 8)
        let minY = max(safeAreaTop + 6, 12)
        let maxY = max(minY, containerSize.height * 0.34)

        return CGRect(
            x: min(max(normalized.minX, minX), maxX),
            y: min(max(normalized.minY, minY), maxY),
            width: normalized.width,
            height: normalized.height
        )
    }


    private var currentWindowSafeAreaTop: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .safeAreaInsets.top ?? 0
    }

    private var currentWindowSafeAreaBottom: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .safeAreaInsets.bottom ?? 0
    }

    private var firstLaunchAddButtonGuideFrame: CGRect {
        let screenBounds = UIScreen.main.bounds
        let safeAreaTop = currentWindowSafeAreaTop
        let fallbackFrame = CGRect(
            x: screenBounds.width - 56,
            y: max(safeAreaTop + 6, 12),
            width: 40,
            height: 40
        )

        if let moreMenuGlobalFrame = guideTargetFrame(for: .wardrobeMoreMenuButton),
           moreMenuGlobalFrame.width > 0,
           moreMenuGlobalFrame.height > 0 {
            let moreButtonFrame = normalizedTopTrailingToolbarButtonFrame(
                moreMenuGlobalFrame,
                containerSize: screenBounds.size,
                safeAreaTop: safeAreaTop
            )
            let inferredAddFrame = CGRect(
                x: min(screenBounds.width - moreButtonFrame.width - 8, moreButtonFrame.maxX + 8),
                y: moreButtonFrame.minY,
                width: moreButtonFrame.width,
                height: moreButtonFrame.height
            )
            return normalizedTopTrailingToolbarButtonFrame(
                inferredAddFrame,
                containerSize: screenBounds.size,
                safeAreaTop: safeAreaTop
            )
        }

        let capturedFrame = guideTargetFrame(for: .wardrobeAddButton) ?? fallbackFrame
        return normalizedTopTrailingToolbarButtonFrame(
            capturedFrame,
            containerSize: screenBounds.size,
            safeAreaTop: safeAreaTop
        )
    }

    func updateGuideTargetFrame(_ frame: CGRect, for key: GuideTargetKey) {
        guard frame.width > 0, frame.height > 0 else { return }
        guideTargetFrames[key] = frame
    }


    func updateGuideInteractiveRegion(_ frame: CGRect, for id: String) {
        guard frame.width > 0, frame.height > 0 else { return }
        guideInteractiveRegions[id] = frame
    }

    func clearGuideInteractiveRegion(for id: String) {
        guideInteractiveRegions[id] = nil
    }

    func resetGuideInteractiveRegions() {
        guideInteractiveRegions.removeAll()
    }

    func hasGuideInteractiveRegions() -> Bool {
        !guideInteractiveRegions.isEmpty
    }

    func isPointInGuideInteractiveRegions(_ point: CGPoint, hitSlop: CGFloat = 12) -> Bool {
        guideInteractiveRegions.values.contains { region in
            region.insetBy(dx: -hitSlop, dy: -hitSlop).contains(point)
        }
    }

    /// 完成引导
    func completeGuide(shouldGrantFirstCompletionReward: Bool = true) {
        let wasCompletedBefore = state.isCompleted
        cancelPendingRunningAnimationWorkItems()

        state.isCompleted = true
        currentStep = .complete
        isShowingGuide = false
        isRunningAnimation = false
        isRunningVideoLooping = true
        showPointingVideo = false
        showCreateButtonHighlight = false
        resetGuideInteractiveRegions()

        if shouldGrantFirstCompletionReward, !wasCompletedBefore {
            grantFirstCompletionRewardIfNeeded()
        }
        saveState()
    }

    /// 重置引导状态
    func resetGuide() {
        cancelPendingRunningAnimationWorkItems()
        state = AppFirstLaunchState()
        currentStep = .none
        isShowingGuide = false
        isRunningAnimation = false
        isRunningVideoLooping = true
        showPointingVideo = false
        showCreateButtonHighlight = false
        resetGuideInteractiveRegions()
        UserDefaults.standard.set(false, forKey: hasSeenWelcomeKey)
        saveState()
    }

    private func grantFirstCompletionRewardIfNeeded() {
        guard !UserDefaults.standard.bool(forKey: firstCompletionRewardClaimedKey) else { return }

        let receipt = RewardManager.shared.triggerReward(
            type: .custom(
                amount: firstCompletionRewardAmount,
                message: "首次完成新手引导"
            ), operationID: "newbie-guide:first-completion"
        )
        if receipt.actualAmount > 0 || receipt.status == .duplicate {
            UserDefaults.standard.set(true, forKey: firstCompletionRewardClaimedKey)
        }
    }
}

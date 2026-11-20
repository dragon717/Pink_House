import SwiftUI
import Combine

// MARK: - 黄金存储视图

struct GoldStorageView: View {
    @Bindable var viewModel: WealthViewModel
    let isActive: Bool
    @ObservedObject private var hapticManager = HapticEngineManager.shared
    @ObservedObject private var soundManager = SoundManager.shared
    
    var body: some View {
        VStack(spacing: 16) {
            // 黄金重量显示
            goldDisplay
                .padding(.top, 16)
            
            // 金价信息
            HStack(spacing: 4) {
                Text("\(WealthExperienceCopy.Storage.goldPrice): \(String(format: "%.0f", viewModel.goldPriceCNYPerGram)) CNY/g")
                Text(viewModel.goldPriceSource)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .scaleEffect(0.8)
                
                if viewModel.isFetchingRate {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    Button {
                        Task {
                            await viewModel.fetchExchangeRate()
                        }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)
            
            // 参考价已有默认值，等待联网刷新时也能渲染金豆。
            if isActive {
                GoldPhysicsView(
                    totalWeightGrams: viewModel.totalGoldWeightGrams,
                    beanWeight: viewModel.goldBeanWeightGrams
                )
            } else {
                // 非激活状态显示占位
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onChange(of: isActive) { oldValue, newValue in
            if oldValue && !newValue {
                // 从激活变为非激活，停止音效和震动
                soundManager.stopAllSounds()
                hapticManager.stopHaptics()
            }
        }
    }
    
    private var goldDisplay: some View {
        let goldInfo = viewModel.goldDisplayValue
        return HStack(alignment: .firstTextBaseline, spacing: 4) {
            LiquidRollingNumber(
                value: goldInfo.value,
                exchangeRateToCNY: 1.0,
                fractionLength: goldInfo.value.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 2,
                fixedTier: .sparklingGold
            )
            .font(.system(size: 64, weight: .heavy, design: .rounded))
            
            Text(goldInfo.unit)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(
                    LinearGradient(
                        colors: WealthTier.sparklingGold.textColors,
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .themeSkinAdaptiveSectionCard(slot: .statsCard, cornerRadius: 24) {
            RoundedRectangle(cornerRadius: 24)
                .fill(Color(uiColor: .secondarySystemBackground).opacity(0.6))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
        }
        .padding(.horizontal)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }
}

// MARK: - 白银存储视图

struct SilverStorageView: View {
    @Bindable var viewModel: WealthViewModel
    let isActive: Bool
    @ObservedObject private var hapticManager = HapticEngineManager.shared
    @ObservedObject private var soundManager = SoundManager.shared
    
    var body: some View {
        VStack(spacing: 16) {
            // 白银重量显示
            silverDisplay
                .padding(.top, 16)
            
            // 银价信息
            HStack(spacing: 4) {
                Text("\(WealthExperienceCopy.Storage.silverPrice): \(String(format: "%.1f", viewModel.silverPriceCNYPerGram)) CNY/g")
                Text(viewModel.silverPriceSource)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .scaleEffect(0.8)
                
                if viewModel.isFetchingRate {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    Button {
                        Task {
                            await viewModel.fetchExchangeRate()
                        }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)
            
            // 参考价已有默认值，等待联网刷新时也能渲染银珠。
            if isActive {
                SilverPhysicsView(
                    totalWeightGrams: viewModel.totalSilverWeightGrams,
                    beanWeight: viewModel.silverBeanWeightGrams
                )
            } else {
                // 非激活状态显示占位
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onChange(of: isActive) { oldValue, newValue in
            if oldValue && !newValue {
                // 从激活变为非激活，停止音效和震动
                soundManager.stopAllSounds()
                hapticManager.stopHaptics()
            }
        }
    }
    
    private var silverDisplay: some View {
        let silverInfo = viewModel.silverDisplayValue
        return HStack(alignment: .firstTextBaseline, spacing: 4) {
            LiquidRollingNumber(
                value: silverInfo.value,
                exchangeRateToCNY: 1.0,
                fractionLength: silverInfo.value.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 2,
                fixedTier: .silver
            )
            .font(.system(size: 64, weight: .heavy, design: .rounded))
            
            Text(silverInfo.unit)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(
                    LinearGradient(
                        colors: WealthTier.silver.textColors,
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .themeSkinAdaptiveSectionCard(slot: .statsCard, cornerRadius: 24) {
            RoundedRectangle(cornerRadius: 24)
                .fill(Color(uiColor: .secondarySystemBackground).opacity(0.6))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
        }
        .padding(.horizontal)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }
}

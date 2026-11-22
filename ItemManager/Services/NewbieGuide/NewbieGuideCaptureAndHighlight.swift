import SwiftUI
import UIKit

enum GuideAdaptiveScale {
    static func factor(screenWidth: CGFloat = UIScreen.main.bounds.width) -> CGFloat {
        guard UIDevice.current.userInterfaceIdiom != .pad else { return 1.0 }
        return screenWidth / 375.0
    }
}

struct GuideTargetCaptureModifier: ViewModifier {
    let key: GuideTargetKey

    func body(content: Content) -> some View {
        content.background(
            GeometryReader { proxy in
                let frame = proxy.frame(in: .global)
                Color.clear
                    .onAppear {
                        AppFirstLaunchGuideManager.shared.updateGuideTargetFrame(frame, for: key)
                    }
                    .onChange(of: frame) { _, newValue in
                        AppFirstLaunchGuideManager.shared.updateGuideTargetFrame(newValue, for: key)
                    }
            }
        )
    }
}

struct GuideInteractionRegionCaptureModifier: ViewModifier {
    let id: String
    @State private var regionUUID = UUID().uuidString

    private var regionKey: String { "\(id)#\(regionUUID)" }

    func body(content: Content) -> some View {
        content.background(
            GeometryReader { proxy in
                let frame = proxy.frame(in: .global)
                Color.clear
                    .onAppear {
                        AppFirstLaunchGuideManager.shared.updateGuideInteractiveRegion(frame, for: regionKey)
                    }
                    .onChange(of: frame) { _, newValue in
                        AppFirstLaunchGuideManager.shared.updateGuideInteractiveRegion(newValue, for: regionKey)
                    }
                    .onDisappear {
                        AppFirstLaunchGuideManager.shared.clearGuideInteractiveRegion(for: regionKey)
                    }
            }
        )
    }
}

extension View {
    func captureGuideInteractionRegion(_ id: String) -> some View {
        modifier(GuideInteractionRegionCaptureModifier(id: id))
    }

    func captureGuideToolbarIconTarget(
        _ key: GuideTargetKey,
        touchSize: CGFloat = 36
    ) -> some View {
        overlay {
            Color.clear
                .frame(width: touchSize, height: touchSize)
                .allowsHitTesting(false)
                .modifier(GuideTargetCaptureModifier(key: key))
        }
    }
}

struct HighlightPulseViewNoClick: View {
    let center: CGPoint
    let radius: CGFloat

    @State private var pulseScale: CGFloat = 1.0
    @State private var pulseOpacity: Double = 0.8

    private var adaptiveRadius: CGFloat {
        let scaleFactor = GuideAdaptiveScale.factor()
        return radius * scaleFactor
    }

    var body: some View {
        Group {
            if radius > 0 {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(pulseOpacity), lineWidth: 2)
                        .frame(width: adaptiveRadius * 2 * pulseScale, height: adaptiveRadius * 2 * pulseScale)
                        .position(center)

                    Circle()
                        .stroke(Color.white, lineWidth: 2)
                        .frame(width: adaptiveRadius * 2, height: adaptiveRadius * 2)
                        .position(center)
                        .shadow(color: .white.opacity(0.5), radius: 10, x: 0, y: 0)
                }
                .allowsHitTesting(false)
                .onAppear {
                    withAnimation(
                        Animation.easeInOut(duration: 1.5)
                            .repeatForever(autoreverses: false)
                    ) {
                        pulseScale = 1.5
                        pulseOpacity = 0.0
                    }
                }
            } else {
                EmptyView()
            }
        }
    }
}

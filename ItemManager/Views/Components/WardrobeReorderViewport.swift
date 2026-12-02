import OSLog
import SwiftUI
import UIKit
import UniformTypeIdentifiers

@MainActor
final class WardrobeReorderSession<ID: Hashable> {
    private var source: ID?
    private var token: String?

    var isDragging: Bool { source != nil }

    func begin(_ id: ID) -> NSItemProvider {
        let token = UUID().uuidString
        source = id
        self.token = token
        let provider = NSItemProvider()
        provider.registerDataRepresentation(for: .plainText, visibility: .ownProcess) { completion in
            completion(Data(token.utf8), nil)
            return nil
        }
        return provider
    }

    func receiveDrop(from providers: [NSItemProvider], completion: @escaping @MainActor (ID?) -> Void) -> Bool {
        let type = UTType.plainText.identifier
        guard let token, let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(type) }) else { return false }
        // 系统转交拖放对象时可能重建 NSItemProvider，来源以注册的数据为准。
        provider.loadDataRepresentation(forTypeIdentifier: type) { [weak self] data, _ in
            let received = data.flatMap { String(data: $0, encoding: .utf8) }
            Task { @MainActor in
                guard let self, self.token == token, received == token else {
                    completion(nil)
                    return
                }
                let source = self.source
                self.cancel()
                completion(source)
            }
        }
        return true
    }

    func cancel() {
        source = nil
        token = nil
    }
}

private struct WardrobeReorderTarget<ID: Hashable>: ViewModifier {
    let id: ID
    @Environment(\.wardrobeReorderSpace) private var space
    @Environment(\.wardrobeReorderLiftedCard) private var liftedCard

    func body(content: Content) -> some View {
        content
            .opacity(liftedCard == AnyHashable(id) ? WardrobeReorderLiftStyle.placeholderOpacity : 1)
            .background {
                if let space {
                    GeometryReader { geometry in
                        Color.clear.preference(key: WardrobeReorderCardFrames<ID>.self,
                                               value: [id: geometry.frame(in: .named(space))])
                    }
                }
            }
    }
}

extension View {
    func wardrobeReorderTarget<ID: Hashable>(_ id: ID) -> some View {
        modifier(WardrobeReorderTarget(id: id))
    }
}

private extension EnvironmentValues {
    @Entry var wardrobeReorderSpace: Namespace.ID? = nil
    @Entry var wardrobeReorderLiftedCard: AnyHashable? = nil
}

extension EnvironmentValues {
    @Entry var wardrobeReorderTouch: WardrobeReorderTouchActions? = nil
}

struct WardrobeReorderTouchActions {
    let location: (UIGestureRecognizer) -> CGPoint?
    let begin: (CGPoint) -> Bool
    let cancel: () -> Void
    let update: (UIGestureRecognizer.State, CGPoint) -> Void
}

/// 长按和滑动交给同一个 UIScrollView 仲裁，避免两套 SwiftUI 手势同时处理一根手指。
final class WardrobeReorderTouchGesture: NSObject, UIGestureRecognizerDelegate {
    var actions: WardrobeReorderTouchActions
    private weak var scrollView: UIScrollView?
    private lazy var recognizer: UILongPressGestureRecognizer = {
        let recognizer = UILongPressGestureRecognizer(target: self, action: #selector(handlePress(_:)))
        recognizer.minimumPressDuration = 0.35
        recognizer.delegate = self
        return recognizer
    }()

    init(actions: WardrobeReorderTouchActions) {
        self.actions = actions
    }

    func attach(to scrollView: UIScrollView?) {
        guard self.scrollView !== scrollView else { return }
        if let previousScrollView = self.scrollView {
            actions.cancel()
            previousScrollView.removeGestureRecognizer(recognizer)
        }
        self.scrollView = scrollView
        if let scrollView {
            scrollView.addGestureRecognizer(recognizer)
            Self.trace("touch recognizer attached")
        }
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let point = actions.location(gestureRecognizer) else {
            Self.trace("long press has no viewport location")
            return false
        }
        let canBegin = actions.begin(point)
        Self.trace("long press at \(point), card hit: \(canBegin)")
        return canBegin
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        // 普通滑动移出长按容差后交给滚动，长按已成立时由排序手势接管。
        other === scrollView?.panGestureRecognizer
    }

    @objc private func handlePress(_ recognizer: UILongPressGestureRecognizer) {
        guard let point = actions.location(recognizer) else {
            Self.trace("touch phase \(recognizer.state.rawValue) has no viewport location")
            actions.cancel()
            return
        }
        if recognizer.state != .changed { Self.trace("touch phase \(recognizer.state.rawValue) at \(point)") }
        actions.update(recognizer.state, point)
    }

    fileprivate static func trace(_ message: @autoclosure () -> String) {
        #if DEBUG && targetEnvironment(simulator)
        if CommandLine.arguments.contains("--in-memory-wardrobe-perf") {
            let event = message()
            Logger(subsystem: "bugod2.ItemManager", category: "WardrobeDrag").notice("\(event, privacy: .public)")
        }
        #endif
    }
}

private enum WardrobeReorderLiftStyle {
    static let placeholderOpacity = 0.26
    static let scale: CGFloat = 1.05
    static let rise: CGFloat = 9
    static let cornerRadius: CGFloat = 12
    static let shadowRadius: CGFloat = 10
    static let shadowOpacity: Float = 0.29
    static let duration: TimeInterval = 0.16
}

private final class WardrobeReorderTouchOverlay {
    weak var view: UIView?
    private var preview: (view: UIView, grabOffset: CGPoint)?

    func location(of recognizer: UIGestureRecognizer) -> CGPoint? {
        guard let view, let window = view.window, recognizer.view?.window === window else { return nil }
        return recognizer.location(in: view)
    }

    func lift(_ frame: CGRect, grabbedAt origin: CGPoint, reduceMotion: Bool) -> Bool {
        clearPreview()
        guard !frame.isEmpty, let view, let window = view.window,
              let snapshot = window.resizableSnapshotView(from: view.convert(frame, to: window),
                                                          afterScreenUpdates: false, withCapInsets: .zero) else { return false }

        // 抬起时只截取一次原卡片。后续移动只更新预览位置，避免重绘衣橱内容。
        let raised = UIView(frame: frame)
        raised.isUserInteractionEnabled = false
        raised.accessibilityElementsHidden = true
        snapshot.frame = raised.bounds
        snapshot.layer.cornerRadius = WardrobeReorderLiftStyle.cornerRadius
        snapshot.clipsToBounds = true
        raised.addSubview(snapshot)
        raised.layer.shadowPath = UIBezierPath(roundedRect: raised.bounds, cornerRadius: WardrobeReorderLiftStyle.cornerRadius).cgPath
        raised.layer.shadowOffset = CGSize(width: 0, height: WardrobeReorderLiftStyle.rise)
        raised.layer.shadowRadius = WardrobeReorderLiftStyle.shadowRadius
        raised.layer.shadowOpacity = WardrobeReorderLiftStyle.shadowOpacity
        view.addSubview(raised)
        let rise = reduceMotion ? 0 : WardrobeReorderLiftStyle.rise
        preview = (raised, CGPoint(x: frame.midX - origin.x, y: frame.midY - origin.y - rise))
        if !reduceMotion {
            let scale = WardrobeReorderLiftStyle.scale
            UIView.animate(withDuration: WardrobeReorderLiftStyle.duration) {
                raised.transform = CGAffineTransform(scaleX: scale, y: scale)
            }
        }
        return true
    }

    func movePreview(to point: CGPoint) {
        guard let preview else { return }
        preview.view.center = CGPoint(x: point.x + preview.grabOffset.x, y: point.y + preview.grabOffset.y)
    }

    func clearPreview() {
        preview?.view.removeFromSuperview()
        preview = nil
    }
}

private struct WardrobeReorderTouchOverlayView: UIViewRepresentable {
    let overlay: WardrobeReorderTouchOverlay

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        overlay.view = uiView
    }
}

private struct WardrobeReorderCardFrames<ID: Hashable>: PreferenceKey {
    static var defaultValue: [ID: CGRect] { [:] }

    static func reduce(value: inout [ID: CGRect], nextValue: () -> [ID: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

struct WardrobeReorderViewport<ID: Hashable, Content: View>: View {
    let ids: [ID]
    let session: WardrobeReorderSession<ID>?
    let columns: Int
    var reordersWithTouch = false
    var topInset: CGFloat = 0
    var topAnchor: AnyHashable? = nil
    var highlightColor: Color? = nil
    let scrollID: (Int, ID) -> AnyHashable
    let move: (ID, ID) -> Void
    @ViewBuilder let content: () -> Content
    @Namespace private var space
    @Environment(\.wardrobeStoragePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drop = WardrobeReorderDropState<ID>()
    @State private var touchOverlay = WardrobeReorderTouchOverlay()

    var body: some View {
        GeometryReader { geometry in
            let inset = min(topInset, geometry.size.height)
            let bounds = CGRect(x: 0, y: inset, width: geometry.size.width, height: geometry.size.height - inset)
            ScrollViewReader { proxy in
                let scroll: (Int, ID, UnitPoint) -> Void = { index, id, anchor in
                    let target = index == 0 && anchor == .top ? topAnchor ?? scrollID(index, id) : scrollID(index, id)
                    proxy.scrollTo(target, anchor: anchor)
                }
                content()
                    .environment(\.wardrobeReorderSpace, reordersWithTouch || session != nil ? space : nil)
                    .environment(\.wardrobeReorderLiftedCard, drop.liftedCard.map(AnyHashable.init))
                    .environment(\.wardrobeReorderTouch, reordersWithTouch ? touchReorder(in: bounds, scroll: scroll) : nil)
                    .contentShape(Rectangle())
                    .onPreferenceChange(WardrobeReorderCardFrames<ID>.self) { drop.updateFrames($0, in: bounds) }
                    .onDrop(of: session == nil ? [] : [.plainText], delegate: WardrobeReorderDrop(
                        ids: ids, session: session, columns: columns, state: drop, bounds: bounds, scroll: scroll, move: move))
                    .overlay(alignment: .topLeading) {
                        if let frame = drop.highlight {
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(highlightColor ?? palette.accent.color, lineWidth: 2)
                                .frame(width: frame.width, height: frame.height)
                                .position(x: frame.midX, y: frame.midY)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    .overlay {
                        if reordersWithTouch {
                            WardrobeReorderTouchOverlayView(overlay: touchOverlay)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    .coordinateSpace(name: space)
            }
        }
        .clipped()
        .onChange(of: session == nil) { drop.reset() }
        .onChange(of: ids) {
            session?.cancel()
            if let pickup = drop.touchPickup, !ids.contains(pickup.id) {
                finishTouch()
            } else {
                drop.reset()
            }
        }
        .onDisappear { finishTouch() }
    }

    private func touchReorder(in bounds: CGRect, scroll: @escaping (Int, ID, UnitPoint) -> Void) -> WardrobeReorderTouchActions {
        let begin: (CGPoint) -> Bool = { point in
            // 开始回调送达时，手指可能已经移到另一件商品上。用长按成立时的落点锁定来源。
            drop.touchPickup = drop.card(at: point, in: bounds).map { (id: $0.key, frame: $0.value, point: point) }
            return drop.touchPickup != nil
        }
        return WardrobeReorderTouchActions(location: touchOverlay.location, begin: begin, cancel: finishTouch) { phase, point in
            switch phase {
            case .began, .changed:
                guard let pickup = drop.touchPickup else { return }
                if phase == .began,
                   touchOverlay.lift(pickup.frame.intersection(bounds), grabbedAt: pickup.point, reduceMotion: reduceMotion) {
                    drop.liftedCard = pickup.id
                }
                touchOverlay.movePreview(to: point)
                drop.update(at: point, in: bounds, ids: ids, columns: columns,
                            isDragging: { [weak drop] in drop?.touchPickup != nil }, scroll: scroll)
            case .ended:
                defer { finishTouch() }
                // 衣橱内重排直接用松手坐标提交，系统拖放投递中断时也能完成换位。
                guard let source = drop.touchPickup?.id, bounds.contains(point),
                      let target = drop.target(at: point, in: bounds)?.key else {
                    WardrobeReorderTouchGesture.trace("release outside reorderable cards, bounds: \(bounds)")
                    return
                }
                WardrobeReorderTouchGesture.trace("release resolved, original card: \(source == target)")
                move(source, target)
            case .cancelled, .failed:
                finishTouch()
            default:
                break
            }
        }
    }

    private func finishTouch() {
        touchOverlay.clearPreview()
        drop.resetTouch()
    }
}

@MainActor
@Observable
private final class WardrobeReorderDropState<ID: Hashable> {
    private enum Edge { case top, bottom }
    private(set) var highlight: CGRect?
    var liftedCard: ID?
    @ObservationIgnored private var frames: [ID: CGRect] = [:]
    @ObservationIgnored private var location: CGPoint?
    @ObservationIgnored private var edge: Edge?
    @ObservationIgnored private var scrollTask: Task<Void, Never>?
    @ObservationIgnored var touchPickup: (id: ID, frame: CGRect, point: CGPoint)?

    func card(at point: CGPoint, in bounds: CGRect) -> (key: ID, value: CGRect)? {
        guard bounds.contains(point) else { return nil }
        return frames.first { $0.value.contains(point) }
    }

    func updateFrames(_ frames: [ID: CGRect], in bounds: CGRect) {
        self.frames = frames
        if let location { highlight = target(at: location, in: bounds)?.value.intersection(bounds) }
    }

    func target(at point: CGPoint, in bounds: CGRect) -> (key: ID, value: CGRect)? {
        frames.lazy.filter { $0.value.intersects(bounds) }.min {
            distanceSquared(from: point, to: $0.value) < distanceSquared(from: point, to: $1.value)
        }
    }

    private func distanceSquared(from point: CGPoint, to frame: CGRect) -> CGFloat {
        let dx = point.x - min(max(point.x, frame.minX), frame.maxX)
        let dy = point.y - min(max(point.y, frame.minY), frame.maxY)
        return dx * dx + dy * dy
    }

    func update(at point: CGPoint, in bounds: CGRect, ids: [ID], columns: Int, isDragging: @escaping () -> Bool,
                scroll: @escaping (Int, ID, UnitPoint) -> Void) {
        guard bounds.contains(point) else { reset(); return }
        location = point
        highlight = target(at: point, in: bounds)?.value.intersection(bounds)
        let inset = min(40, bounds.height / 5)
        let newEdge: Edge? = point.y < bounds.minY + inset ? .top : point.y > bounds.maxY - inset ? .bottom : nil
        guard edge != newEdge else { return }
        scrollTask?.cancel()
        edge = newEdge
        guard let newEdge else { return }
        scrollTask = Task { [weak self] in
            var previousIndex: Int?
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(220))
                guard !Task.isCancelled, let self, isDragging() else { return }
                let isVisible: (ID) -> Bool = { self.frames[$0]?.intersects(bounds) == true }
                let visibleIndex = newEdge == .top ? ids.firstIndex(where: isVisible) : ids.lastIndex(where: isVisible)
                guard let visibleIndex else { continue }
                let index = min(max(visibleIndex + (newEdge == .top ? -columns : columns), 0), ids.count - 1)
                guard index != previousIndex else { continue }
                previousIndex = index
                scroll(index, ids[index], newEdge == .top ? .top : .bottom)
            }
        }
    }

    func reset() {
        location = nil
        highlight = nil
        edge = nil
        scrollTask?.cancel()
        scrollTask = nil
    }

    func resetTouch() {
        touchPickup = nil
        liftedCard = nil
        reset()
    }
}

private struct WardrobeReorderDrop<ID: Hashable>: DropDelegate {
    let ids: [ID]
    let session: WardrobeReorderSession<ID>?
    let columns: Int
    let state: WardrobeReorderDropState<ID>
    let bounds: CGRect
    let scroll: (Int, ID, UnitPoint) -> Void
    let move: (ID, ID) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        session?.isDragging == true && info.hasItemsConforming(to: [.plainText])
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard let session else { return DropProposal(operation: .cancel) }
        state.update(at: info.location, in: bounds, ids: ids, columns: columns,
                     isDragging: { session.isDragging }, scroll: scroll)
        return DropProposal(operation: bounds.contains(info.location) ? .move : .cancel)
    }

    func dropExited(info: DropInfo) { state.reset() }

    func performDrop(info: DropInfo) -> Bool {
        defer { state.reset() }
        guard let session,
              bounds.contains(info.location),
              let target = state.target(at: info.location, in: bounds)?.key else { return false }
        return session.receiveDrop(from: info.itemProviders(for: [.plainText])) { source in
            if let source { move(source, target) }
        }
    }
}

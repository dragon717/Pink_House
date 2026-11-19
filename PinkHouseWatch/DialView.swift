import SwiftUI

extension DialPalette {
    var title: LocalizedStringKey {
        switch self {
        case .onyx: "曜石黑"
        case .rose: "心愿粉"
        case .emerald: "翡翠绿"
        case .scarlet: "珐琅大红"
        case .indigo: "午夜蓝"
        }
    }

    var highlight: Color {
        switch self {
        case .onyx: Color(rgb: 0x43404F)
        case .rose: Color(rgb: 0xE7ACAB)
        case .emerald: Color(rgb: 0x237653)
        case .scarlet: Color(rgb: 0xC81732)
        case .indigo: Color(rgb: 0x384A92)
        }
    }

    var edge: Color {
        switch self {
        case .onyx: Color(rgb: 0x101015)
        case .rose: Color(rgb: 0x955261)
        case .emerald: Color(rgb: 0x092C20)
        case .scarlet: Color(rgb: 0x560719)
        case .indigo: Color(rgb: 0x101935)
        }
    }

    var metal: Color { self == .rose ? Color(rgb: 0x381C2C) : Color(rgb: 0xFFF0D2) }
}

struct WatchDialPiece: Identifiable {
    let placement: WatchDialPlacement
    let image: CGImage

    var id: WatchDialSlot { placement.id }
}

struct DialView: View {
    let palette: DialPalette
    let pieces: [WatchDialPiece]
    #if os(watchOS)
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    #else
    private let isLuminanceReduced = false
    #endif

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let pivot = CGPoint(x: size.width / 2, y: size.height * 0.456)
            let radius = min(size.width, size.height) * 0.405
            ZStack {
                if isLuminanceReduced {
                    Color.black
                } else {
                    RadialGradient(colors: [palette.highlight, palette.edge],
                                   center: UnitPoint(x: 0.48, y: 0.36),
                                   startRadius: 2, endRadius: size.height * 0.68)
                    Image("DialEngraving")
                        .resizable()
                        .frame(width: size.width, height: size.height)
                        .blendMode(.screen)
                        .opacity(0.86)
                    ForEach(pieces) { piece in
                        Image(decorative: piece.image, scale: 1)
                            .resizable()
                            .scaledToFit()
                            .frame(width: size.width * piece.id.widthFraction, height: size.height * piece.id.heightFraction)
                            .position(x: size.width * piece.placement.x, y: size.height * piece.placement.y)
                    }
                }

                DialTicks(center: pivot, radius: radius, metal: isLuminanceReduced ? .gray : palette.metal)

                TimelineView(.everyMinute) { timeline in
                    let time = Calendar.current.dateComponents([.hour, .minute], from: timeline.date)
                    let minute = Double(time.minute ?? 0)
                    let hour = Double((time.hour ?? 0) % 12) + minute / 60
                    let metal: Color = isLuminanceReduced ? .white : palette.metal
                    ZStack {
                        DialHand(angle: hour * 30, length: radius * 0.54, width: 5.5, metal: metal)
                        DialHand(angle: minute * 6, length: radius * 0.84, width: 3.3, metal: metal)
                        Circle().fill(metal).frame(width: 7, height: 7)
                        Circle().fill(isLuminanceReduced ? .black : palette.edge).frame(width: 2.5, height: 2.5)
                    }
                    .position(pivot)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(timeline.date, style: .time))
                }
            }
            .clipped()
            .contentShape(Rectangle())
        }
    }
}

private struct DialTicks: View {
    let center: CGPoint
    let radius: CGFloat
    let metal: Color

    var body: some View {
        Canvas { context, _ in
            func point(_ angle: Double, _ distance: CGFloat) -> CGPoint {
                CGPoint(x: center.x + sin(angle) * distance, y: center.y - cos(angle) * distance)
            }
            for index in 0..<60 {
                let hour = index.isMultiple(of: 5)
                let angle = Double(index) * .pi / 30
                if hour {
                    var marker = Path()
                    marker.move(to: point(angle, radius))
                    marker.addLine(to: point(angle + 0.022, radius * 0.94))
                    marker.addLine(to: point(angle, radius * (index.isMultiple(of: 15) ? 0.83 : 0.88)))
                    marker.addLine(to: point(angle - 0.022, radius * 0.94))
                    marker.closeSubpath()
                    context.fill(marker, with: .color(metal))
                } else {
                    var marker = Path()
                    marker.move(to: point(angle, radius))
                    marker.addLine(to: point(angle, radius * 0.968))
                    context.stroke(marker, with: .color(metal.opacity(0.65)), lineWidth: 0.7)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct DialHand: View {
    let angle: Double
    let length: CGFloat
    let width: CGFloat
    let metal: Color

    var body: some View {
        Path { p in
            p.move(to: CGPoint(x: width / 2, y: 0))
            p.addLine(to: CGPoint(x: width, y: length * 0.68))
            p.addLine(to: CGPoint(x: width * 0.73, y: length + 6))
            p.addLine(to: CGPoint(x: width * 0.27, y: length + 6))
            p.addLine(to: CGPoint(x: 0, y: length * 0.68))
            p.closeSubpath()
        }
        .fill(metal)
        .frame(width: width, height: length + 6)
        .offset(y: (6 - length) / 2)
        .frame(width: 1, height: 1)
        .rotationEffect(.degrees(angle))
        .accessibilityHidden(true)
    }
}

private extension Color {
    init(rgb: UInt32) {
        self.init(red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}

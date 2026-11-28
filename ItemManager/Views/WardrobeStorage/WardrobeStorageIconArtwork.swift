import SwiftUI

/// 和原有柜子图案共用 100 × 100 的描边坐标及主题配色。
enum WardrobeStorageIconArtwork {
    static func draw(_ kind: WardrobeStorageIconKind, body: inout Path, detail: inout Path) {
        switch kind {
        case .dress:
            body.move(35, 24); body.line(44, 21); body.quad(56, 21, via: (50, 31)); body.line(65, 24)
            body.quad(62, 45, via: (58, 35)); body.quad(82, 79, via: (68, 64))
            body.quad(18, 79, via: (50, 91)); body.quad(38, 45, via: (32, 64))
            body.quad(35, 24, via: (42, 35)); body.closeSubpath()
            detail.move(38, 46); detail.quad(62, 46, via: (50, 50))
            detail.move(43, 51); detail.quad(35, 80, via: (41, 65))
            detail.move(57, 51); detail.quad(65, 80, via: (59, 65))
            detail.move(24, 74); detail.quad(76, 74, via: (50, 84))
        case .skirt:
            body.move(36, 26); body.line(64, 26); body.line(66, 36)
            body.quad(82, 73, via: (72, 56)); body.quad(18, 73, via: (50, 91))
            body.quad(34, 36, via: (28, 56)); body.closeSubpath()
            detail.move(34, 36); detail.line(66, 36)
            detail.move(42, 39); detail.quad(35, 76, via: (41, 59))
            detail.move(50, 39); detail.line(50, 80)
            detail.move(58, 39); detail.quad(65, 76, via: (59, 59))
        case .blouse:
            body.move(38, 24); body.line(62, 24); body.line(76, 30); body.line(88, 51)
            body.line(74, 59); body.line(69, 51); body.line(69, 78); body.line(31, 78)
            body.line(31, 51); body.line(26, 59); body.line(12, 51); body.line(24, 30)
            body.closeSubpath()
            detail.move(38, 24); detail.line(36, 36); detail.line(43, 43); detail.line(50, 32)
            detail.line(57, 43); detail.line(64, 36); detail.line(62, 24)
            detail.move(50, 44); detail.line(50, 77)
            detail.move(29, 46); detail.line(17, 53); detail.move(71, 46); detail.line(83, 53)
        case .coat:
            body.move(38, 21); body.line(62, 21); body.line(74, 29); body.line(84, 69)
            body.line(73, 73); body.line(68, 55); body.line(70, 84); body.line(30, 84)
            body.line(32, 55); body.line(27, 73); body.line(16, 69); body.line(26, 29)
            body.closeSubpath()
            detail.move(38, 21); detail.line(50, 45); detail.line(62, 21)
            detail.move(35, 27); detail.line(35, 39); detail.line(50, 50); detail.line(65, 39); detail.line(65, 27)
            detail.move(50, 50); detail.line(50, 84)
            detail.move(36, 65); detail.line(44, 62); detail.move(56, 62); detail.line(64, 65)
            for y in [57.0, 65.0, 73.0] { detail.addEllipse(in: CGRect(x: 54, y: y, width: 2, height: 2)) }
        case .hairClip:
            body.move(20, 59); body.line(71, 31); body.quad(82, 47, via: (88, 31))
            body.line(30, 75); body.quad(20, 59, via: (12, 75)); body.closeSubpath()
            detail.move(27, 65); detail.line(74, 39)
            for center in [(29.0, 61.0), (41.0, 54.0), (53.0, 47.0), (65.0, 40.0)] {
                detail.addEllipse(in: CGRect(x: center.0 - 3.5, y: center.1 - 3.5, width: 7, height: 7))
            }
        case .headband:
            body.move(17, 69); body.curve(50, 25, via: (20, 41), (32, 25))
            body.curve(83, 69, via: (68, 25), (80, 41)); body.line(74, 74)
            body.curve(50, 35, via: (72, 49), (63, 36)); body.curve(26, 74, via: (37, 36), (28, 49))
            body.closeSubpath()
            body.move(47, 28); body.quad(31, 20, via: (40, 18)); body.quad(35, 39, via: (27, 28))
            body.quad(47, 34, via: (41, 36)); body.quad(65, 38, via: (56, 40))
            body.quad(69, 20, via: (73, 30)); body.quad(53, 28, via: (61, 18)); body.closeSubpath()
            detail.addRoundedRect(in: CGRect(x: 46, y: 26, width: 8, height: 9), cornerSize: CGSize(width: 2, height: 2))
            detail.move(39, 30); detail.line(46, 31); detail.move(54, 31); detail.line(61, 29)
        case .socks:
            body.move(40, 21); body.line(67, 21); body.line(67, 59)
            body.quad(63, 72, via: (68, 67)); body.line(45, 82)
            body.quad(25, 78, via: (33, 87)); body.quad(29, 66, via: (21, 70))
            body.line(40, 58); body.closeSubpath()
            detail.move(40, 30); detail.line(67, 30)
            detail.move(47, 33); detail.line(47, 45); detail.move(54, 33); detail.line(54, 45); detail.move(61, 33); detail.line(61, 45)
            detail.move(29, 66); detail.quad(39, 84, via: (38, 70))
            detail.move(67, 55); detail.quad(58, 74, via: (54, 63))
        case .necklace:
            detail.move(24, 21); detail.curve(50, 60, via: (12, 41), (32, 58))
            detail.curve(76, 21, via: (68, 58), (88, 41))
            detail.move(29, 23); detail.curve(50, 55, via: (20, 39), (35, 55))
            detail.curve(71, 23, via: (65, 55), (80, 39))
            body.move(50, 65); body.curve(37, 68, via: (41, 57), (35, 62))
            body.quad(50, 84, via: (37, 76)); body.quad(63, 68, via: (63, 76))
            body.curve(50, 65, via: (65, 62), (59, 57)); body.closeSubpath()
            detail.move(43, 68); detail.quad(47, 74, via: (43, 71))
        case .parasol:
            body.move(14, 55); body.quad(50, 21, via: (21, 27)); body.quad(86, 55, via: (79, 27))
            body.quad(62, 55, via: (74, 45)); body.quad(38, 55, via: (50, 45)); body.quad(14, 55, via: (26, 45)); body.closeSubpath()
            detail.move(50, 17); detail.line(50, 21); detail.quad(38, 54, via: (37, 33))
            detail.move(50, 21); detail.quad(62, 54, via: (63, 33))
            detail.move(50, 51); detail.line(50, 76); detail.curve(64, 77, via: (50, 88), (64, 87))
        case .boots:
            body.move(44, 21); body.line(73, 21); body.line(70, 56)
            body.quad(74, 79, via: (74, 66)); body.line(24, 79)
            body.quad(20, 64, via: (15, 73)); body.quad(44, 54, via: (29, 60)); body.closeSubpath()
            detail.move(44, 29); detail.line(72, 29); detail.move(22, 72); detail.line(73, 72)
            for y in [36.0, 43.0, 50.0] { detail.move(48, y); detail.line(58, y) }
        case .backpack:
            detail.move(41, 30); detail.line(41, 24); detail.quad(59, 24, via: (50, 17)); detail.line(59, 30)
            body.move(29, 39); body.quad(39, 29, via: (31, 30)); body.line(61, 29)
            body.quad(71, 39, via: (69, 30)); body.line(76, 73); body.quad(66, 82, via: (76, 82))
            body.line(34, 82); body.quad(24, 73, via: (24, 82)); body.closeSubpath()
            detail.addRoundedRect(in: CGRect(x: 35, y: 55, width: 30, height: 19), cornerSize: CGSize(width: 5, height: 5))
            detail.move(36, 61); detail.line(64, 61); detail.move(39, 40); detail.quad(61, 40, via: (50, 34))
        case .doll:
            body.addEllipse(in: CGRect(x: 27, y: 21, width: 17, height: 18))
            body.addEllipse(in: CGRect(x: 56, y: 21, width: 17, height: 18))
            body.addEllipse(in: CGRect(x: 35, y: 51, width: 30, height: 31))
            body.addEllipse(in: CGRect(x: 29, y: 28, width: 42, height: 34))
            body.addEllipse(in: CGRect(x: 26, y: 68, width: 19, height: 15))
            body.addEllipse(in: CGRect(x: 55, y: 68, width: 19, height: 15))
            detail.addEllipse(in: CGRect(x: 40, y: 41, width: 3, height: 3))
            detail.addEllipse(in: CGRect(x: 57, y: 41, width: 3, height: 3))
            detail.addEllipse(in: CGRect(x: 43, y: 47, width: 14, height: 9))
            detail.move(47, 50); detail.quad(53, 50, via: (50, 54))
        case .brooch:
            for center in [(50.0, 34.0), (65, 43), (59, 60), (41, 60), (35, 43)] {
                body.addEllipse(in: CGRect(x: center.0 - 12, y: center.1 - 12, width: 24, height: 24))
            }
            detail.addEllipse(in: CGRect(x: 44, y: 41, width: 12, height: 12))
            detail.move(43, 70); detail.line(36, 80); detail.line(62, 75)
        case .earrings:
            for x: CGFloat in [35, 65] {
                detail.addEllipse(in: CGRect(x: x - 4, y: 22, width: 8, height: 8))
                detail.move(x, 30); detail.line(x, 49)
                body.move(x, 47)
                body.quad(x - 11, 70, via: (x - 13, 63))
                body.quad(x + 11, 70, via: (x, 86))
                body.quad(x, 47, via: (x + 13, 63))
                body.closeSubpath()
            }
        case .ring:
            // 戒圈用描边保留镂空。
            detail.addEllipse(in: CGRect(x: 31, y: 44, width: 38, height: 39))
            detail.addEllipse(in: CGRect(x: 37, y: 50, width: 26, height: 27))
            body.move(34, 34); body.line(42, 24); body.line(58, 24); body.line(66, 34)
            body.line(50, 50); body.closeSubpath()
            detail.move(35, 34); detail.line(65, 34)
            detail.move(44, 25); detail.line(41, 34); detail.line(50, 49)
            detail.line(59, 34); detail.line(56, 25)
        case .cuffs:
            for x: CGFloat in [20, 54] {
                body.move(x, 35); body.quad(x + 26, 35, via: (x + 13, 29))
                body.line(x + 30, 67)
                body.quad(x + 20, 72, via: (x + 27, 78))
                body.quad(x + 10, 72, via: (x + 15, 79))
                body.quad(x - 2, 67, via: (x + 1, 78)); body.closeSubpath()
                detail.move(x, 60); detail.quad(x + 28, 60, via: (x + 14, 66))
            }
        case .lipstick:
            body.addRoundedRect(in: CGRect(x: 35, y: 59, width: 30, height: 23), cornerSize: CGSize(width: 4, height: 4))
            body.addRoundedRect(in: CGRect(x: 40, y: 49, width: 20, height: 11), cornerSize: CGSize(width: 2, height: 2))
            body.move(42, 49); body.line(42, 35)
            body.quad(58, 23, via: (49, 27))
            body.line(58, 49); body.closeSubpath()
            detail.move(36, 67); detail.line(64, 67)
        case .cup:
            detail.move(68, 47); detail.curve(65, 67, via: (89, 40), (88, 64))
            body.move(24, 42); body.line(72, 42)
            body.quad(48, 76, via: (70, 76))
            body.quad(24, 42, via: (25, 76)); body.closeSubpath()
            detail.move(24, 81); detail.quad(72, 81, via: (48, 88))
            detail.move(47, 35); detail.curve(51, 18, via: (57, 28), (45, 26))
        case .tag:
            body.move(27, 31); body.line(53, 25); body.line(78, 51)
            body.quad(78, 58, via: (82, 55)); body.line(58, 78)
            body.quad(51, 78, via: (55, 82)); body.line(25, 52); body.closeSubpath()
            detail.addEllipse(in: CGRect(x: 34, y: 34, width: 10, height: 10))
        default:
            break
        }
    }
}

private extension Path {
    mutating func move(_ x: CGFloat, _ y: CGFloat) { move(to: CGPoint(x: x, y: y)) }
    mutating func line(_ x: CGFloat, _ y: CGFloat) { addLine(to: CGPoint(x: x, y: y)) }
    mutating func quad(_ x: CGFloat, _ y: CGFloat, via control: (CGFloat, CGFloat)) {
        addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: control.0, y: control.1))
    }
    mutating func curve(_ x: CGFloat, _ y: CGFloat, via a: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat)) {
        addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: a.0, y: a.1), control2: CGPoint(x: b.0, y: b.1))
    }
}

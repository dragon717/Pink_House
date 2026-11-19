import SwiftUI

enum WardrobeRoute: Hashable {
    case wardrobe
    case payments
}

enum WardrobeInk {
    static let cream = Color(red: 1, green: 0.95, blue: 0.87)
    static let gold = Color(red: 0.91, green: 0.72, blue: 0.53)
    static let muted = Color(red: 0.81, green: 0.69, blue: 0.64)
    static let deep = Color(red: 0.14, green: 0.08, blue: 0.10)
    static let background = LinearGradient(colors: [
        Color(red: 0.23, green: 0.12, blue: 0.16),
        Color(red: 0.065, green: 0.047, blue: 0.058),
        .black
    ], startPoint: .top, endPoint: .bottom)
}

struct WardrobeSummary: View {
    let snapshot: WatchWardrobeSnapshot?

    var body: some View {
        ScrollView {
            VStack(spacing: 9) {
                cabinet
                    .frame(maxWidth: 156)
                    .accessibilityElement(children: .contain)

                if let snapshot {
                    NavigationLink(value: WardrobeRoute.payments) {
                        PaymentDoor(snapshot: snapshot)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("watch.wardrobe.payments")
                } else {
                    Text("打开 iPhone 上的少女心愿，等候衣橱同步。")
                        .font(.caption2)
                        .foregroundStyle(WardrobeInk.muted)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 10)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10)
            .padding(.bottom, 8)
        }
        .background { WardrobeInk.background.ignoresSafeArea() }
        .navigationTitle("衣橱")
    }

    private var cabinet: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            ZStack {
                Image("WardrobeCabinet")
                    .resizable()
                    .scaledToFit()
                    .frame(width: width, height: height)
                    .accessibilityHidden(true)

                Path { path in
                    path.move(to: CGPoint(x: width * 0.30, y: height * 0.28))
                    path.addLine(to: CGPoint(x: width * 0.22, y: height * 0.42))
                    path.move(to: CGPoint(x: width * 0.30, y: height * 0.28))
                    path.addLine(to: CGPoint(x: width * 0.38, y: height * 0.42))
                }
                .stroke(WardrobeInk.gold.opacity(0.72), lineWidth: 0.65)
                .accessibilityHidden(true)

                WardrobePlaque(title: "衣橱件数", symbol: "diamond.fill", count: snapshot?.wardrobeCount, isPrimary: true)
                    .frame(width: width * 0.36)
                    .position(x: width * 0.30, y: height * 0.53)

                WardrobePlaque(title: "裙装", symbol: "hanger", count: snapshot?.garmentCount, isPrimary: false)
                    .frame(width: width * 0.34)
                    .position(x: width * 0.718, y: height * 0.36)

                WardrobePlaque(title: "配件", symbol: "sparkles", count: snapshot?.accessoryCount, isPrimary: false)
                    .frame(width: width * 0.34)
                    .position(x: width * 0.718, y: height * 0.64)
            }
        }
        .aspectRatio(1122.0 / 1390.0, contentMode: .fit)
    }
}

private struct WardrobePlaque: View {
    let title: LocalizedStringKey
    let symbol: String
    let count: Int?
    let isPrimary: Bool

    var body: some View {
        VStack(spacing: 1) {
            Image(systemName: symbol)
                .font(.system(size: isPrimary ? 5 : 9))
                .foregroundStyle(WardrobeInk.gold)
                .accessibilityHidden(true)

            Text(count?.formatted() ?? "–")
                .font(.system(size: isPrimary ? 28 : 21, weight: .semibold, design: .serif))
                .monospacedDigit()
                .foregroundStyle(WardrobeInk.cream)
                .lineLimit(1)
                .minimumScaleFactor(0.53)

            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(WardrobeInk.gold)
                .lineLimit(1)
                .minimumScaleFactor(0.76)
        }
        .padding(.horizontal, 3)
        .padding(.vertical, isPrimary ? 7 : 2)
        .frame(maxWidth: .infinity)
        .background {
            if isPrimary {
                let shape = UnevenRoundedRectangle(topLeadingRadius: 21, bottomLeadingRadius: 6,
                                                   bottomTrailingRadius: 6, topTrailingRadius: 21)
                ZStack {
                    shape.fill(WardrobeInk.deep.opacity(0.93))
                    shape.strokeBorder(WardrobeInk.gold.opacity(0.60), lineWidth: 0.7)
                }
            }
        }
        .shadow(color: .black, radius: 2, y: 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(count?.formatted() ?? "–"))
    }
}

private struct PaymentDoor: View {
    let snapshot: WatchWardrobeSnapshot

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "calendar")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(WardrobeInk.gold)
                .frame(width: 30, height: 30)
                .background(WardrobeInk.deep, in: Circle())
                .overlay { Circle().strokeBorder(WardrobeInk.gold.opacity(0.42), lineWidth: 0.7) }

            VStack(alignment: .leading, spacing: 3) {
                Text("尾款日历")
                    .font(.system(.footnote, design: .serif).weight(.semibold))
                    .foregroundStyle(WardrobeInk.cream)
                Text("待付 \(snapshot.pendingCount) 件")
                    .font(.caption2)
                    .foregroundStyle(WardrobeInk.muted)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)

            Spacer(minLength: 2)

            if let next = snapshot.nextDate(on: .now) {
                Text(next, format: .dateTime.month(.defaultDigits).day())
                    .font(.system(.caption2, design: .serif).weight(.semibold))
                    .foregroundStyle(WardrobeInk.gold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.63)
            }

            Image(systemName: "chevron.forward")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(WardrobeInk.gold)
        }
        .frame(minHeight: 44)
        .padding(.horizontal, 3)
        .overlay(alignment: .top) { goldRule }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var goldRule: some View {
        Rectangle()
            .fill(LinearGradient(colors: [.clear, WardrobeInk.gold.opacity(0.45), .clear],
                                 startPoint: .leading, endPoint: .trailing))
            .frame(height: 1)
    }
}

struct WardrobePayments: View {
    let snapshot: WatchWardrobeSnapshot?

    var body: some View {
        ScrollView {
            if let snapshot {
                let today = Calendar.current.startOfDay(for: .now)
                let dates = Array(Set(snapshot.upcomingDates.filter { $0 >= today })).sorted()

                VStack(spacing: 12) {
                    seal(count: snapshot.pendingCount)

                    if let next = dates.first {
                        VStack(spacing: 3) {
                            Text("下次尾款").font(.caption2).foregroundStyle(WardrobeInk.gold)
                            Text(next, format: .dateTime.month().day().weekday(.abbreviated))
                                .font(.system(.title3, design: .serif).weight(.semibold))
                                .foregroundStyle(WardrobeInk.cream)
                                .multilineTextAlignment(.center)
                        }
                        .accessibilityElement(children: .combine)

                        if dates.count > 1 {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("之后的日期")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(WardrobeInk.gold)
                                    .accessibilityAddTraits(.isHeader)

                                ForEach(dates.dropFirst(), id: \.self) { date in
                                    HStack(spacing: 9) {
                                        Image(systemName: "diamond")
                                            .font(.system(size: 7, weight: .medium))
                                            .foregroundStyle(WardrobeInk.gold)
                                            .accessibilityHidden(true)
                                        Text(date, format: .dateTime.month().day().weekday(.abbreviated))
                                            .font(.system(.footnote, design: .serif))
                                            .foregroundStyle(WardrobeInk.cream)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 4)
                        }
                    } else {
                        Text("没有已安排的尾款日期")
                            .font(.footnote)
                            .foregroundStyle(WardrobeInk.muted)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
            } else {
                Text("打开 iPhone 上的少女心愿，等候衣橱同步。")
                    .font(.footnote)
                    .foregroundStyle(WardrobeInk.muted)
                    .multilineTextAlignment(.center)
                    .padding(12)
            }
        }
        .background { WardrobeInk.background.ignoresSafeArea() }
        .navigationTitle("尾款日历")
    }

    private func seal(count: Int) -> some View {
        VStack(spacing: 2) {
            Image(systemName: "sparkle")
                .font(.system(size: 8, weight: .medium))
                .foregroundStyle(WardrobeInk.gold)
                .accessibilityHidden(true)
            Text(count.formatted())
                .font(.system(size: 29, weight: .semibold, design: .serif))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.60)
                .padding(.horizontal, 4)
                .foregroundStyle(WardrobeInk.cream)
            Text("待付尾款")
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.68)
                .foregroundStyle(WardrobeInk.gold)
        }
        .frame(width: 92, height: 92)
        .background {
            ZStack {
                Circle().fill(WardrobeInk.deep)
                Circle().strokeBorder(WardrobeInk.gold.opacity(0.75), lineWidth: 0.8)
                Circle().inset(by: 4).strokeBorder(WardrobeInk.gold.opacity(0.38), style: StrokeStyle(lineWidth: 1, dash: [1, 2]))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("待付 \(count) 件")
    }
}

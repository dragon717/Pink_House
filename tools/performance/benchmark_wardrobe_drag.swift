import Foundation

// swiftc -O ItemManager/Services/WardrobeDragOrder.swift tools/performance/benchmark_wardrobe_drag.swift -o /tmp/wardrobe-drag
@main
enum WardrobeDragBenchmark {
    static func main() {
        verifyOrder()
        for count in [2_000, 10_000, 100_000] {
            let ids = (0..<count).map { _ in UUID() }
            for selected in [Set<UUID>(), Set(ids.enumerated().compactMap { $0.offset.isMultiple(of: 4) ? $0.element : nil })] {
                var order = WardrobeDragOrder(ids: ids, selection: selected)
                order.begin(ids[0], selection: selected)
                var samples: [UInt64] = []
                samples.reserveCapacity(10_000)
                var checksum = 0
                for step in 0..<10_000 {
                    let i = (step * 97 % (count / 4)) * 4 + 1
                    let start = DispatchTime.now().uptimeNanoseconds
                    precondition(order.hover(over: ids[i]))
                    let position = order.position(of: ids[0])!
                    precondition(order[position] == ids[0])
                    samples.append(DispatchTime.now().uptimeNanoseconds - start)
                    checksum &+= position
                }
                let materializeStart = DispatchTime.now().uptimeNanoseconds
                let dropped = order.applying(to: ids)
                let materialize = DispatchTime.now().uptimeNanoseconds - materializeStart
                precondition(dropped.count == count && dropped[order.position(of: ids[0])!] == ids[0])
                samples.sort()
                print("items=\(count) selected=\(selected.count) samples=\(samples.count) p99_us=\(Double(samples[9899]) / 1000) max_us=\(Double(samples.last!) / 1000) materialize_ms=\(Double(materialize) / 1_000_000) checksum=\(checksum)")
            }
        }
    }

    static func verifyOrder() {
        let values = Array(0..<8)
        for mask in 0..<256 {
            let selection = Set(values.filter { mask & (1 << $0) != 0 })
            for source in values {
                let isGroup = selection.count > 1 && selection.contains(source)
                var order = WardrobeDragOrder(ids: values, selection: selection)
                order.begin(source, selection: selection)
                var expected = values
                var lastTarget: Int?
                for target in values + values.reversed() {
                    let shouldMove = source != target && target != lastTarget && !(isGroup && selection.contains(target))
                    precondition(order.hover(over: target) == shouldMove)
                    if shouldMove {
                        lastTarget = target
                        if isGroup {
                            let group = expected.filter(selection.contains)
                            expected.removeAll(where: selection.contains)
                            expected.insert(contentsOf: group, at: expected.firstIndex(of: target)!)
                        } else {
                            let to = expected.firstIndex(of: target)!
                            expected.remove(at: expected.firstIndex(of: source)!)
                            expected.insert(source, at: to)
                        }
                    }
                    precondition(Array(order) == expected && order.applying(to: values) == expected)
                    precondition(!order.hover(over: target))
                    for (i, id) in expected.enumerated() { precondition(order.position(of: id) == i) }
                }
            }
        }
        var partial = WardrobeDragOrder(ids: values, selection: [0, 10])
        partial.begin(0, selection: [0, 10])
        precondition(!partial.hover(over: 2) && Array(partial) == values)
    }
}

import SwiftUI

/// Values at fractions of a movement, eased from each one to the next.
nonisolated struct Keyframes: Sendable {
    typealias Key = (at: Double, value: Double)

    private let keys: [Key]
    /// The easing of each stretch between two keys. The last one is reused for any stretch without its own.
    private let curves: [UnitCurve]

    init(_ keys: [Key], curve: UnitCurve = .easeInOut) {
        self.init(keys, curves: [curve])
    }

    init(_ keys: [Key], curves: [UnitCurve]) {
        self.keys = keys
        self.curves = curves
    }

    /// The value at a fraction of the movement. Holds the first and last values outside 0...1.
    func value(at progress: Double) -> Double {
        guard let next = keys.firstIndex(where: { $0.at > progress }) else { return keys.last?.value ?? 0 }
        guard next > 0 else { return keys[0].value }
        let from = keys[next - 1], to = keys[next], curve = curves[min(next, curves.count) - 1]
        return from.value + (to.value - from.value) * curve.value(at: (progress - from.at) / (to.at - from.at))
    }

    /// The value at a moment of a movement that repeats forever.
    func looping(at time: Double, every period: Double) -> Double {
        value(at: (time / period).truncatingRemainder(dividingBy: 1))
    }
}

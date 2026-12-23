import SwiftUI

/// The yarn rolls in, Miso pounces, and it rolls away again. Times are seconds from the throw.
nonisolated enum YarnGame {
    static let rollIn = 1.5
    static let leapStarts = 2.15
    static let leapEnds = 3.05
    static let ends = 4.05

    private static let rolling = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.2, y: 0.7), endControlPoint: UnitPoint(x: 0.3, y: 1))
    private static let inX = Keyframes([(0, 150), (0.7, -38), (1, 0)], curve: .linear)
    private static let inTurn = Keyframes([(0, 560), (0.7, -60), (1, 0)], curve: .linear)
    private static let leapX = Keyframes([(0, 0), (0.4, 16), (0.62, 34), (0.8, 34), (1, 0)], curve: .linear)
    private static let leapY = Keyframes([(0, 0), (0.4, -26), (0.62, 2), (0.8, 0), (1, 0)], curve: .linear)
    private static let leapTurn = Keyframes([(0, 0), (0.4, 5), (0.62, 0)], curve: .linear)

    static func yarn(at time: Double) -> (x: Double, turn: Double) {
        if time < leapEnds {
            let p = rolling.value(at: min(1, time / rollIn))
            return (inX.value(at: p), inTurn.value(at: p))
        }
        let p = rolling.value(at: min(1, (time - leapEnds) / (ends - leapEnds)))
        return (90 * p, 330 * p)
    }

    static func leap(at time: Double) -> (x: Double, y: Double, turn: Double) {
        let p = UnitCurve.easeInOut.value(at: min(1, max(0, (time - leapStarts) / (leapEnds - leapStarts))))
        return (leapX.value(at: p), leapY.value(at: p), leapTurn.value(at: p))
    }
}

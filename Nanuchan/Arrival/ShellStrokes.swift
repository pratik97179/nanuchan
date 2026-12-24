import SwiftUI

/// Short brush strokes around the shell, drawn anew each time it is struck, on the 874 x 404 picture.
nonisolated enum ShellStrokes {
    /// The same numbers in the same order for the same strike, on every phone.
    private struct Dice {
        var seed: UInt32
        mutating func roll() -> Double {
            seed &+= 0x6D2B_79F5
            var t = (seed ^ seed >> 15) &* (1 | seed)
            t = (t &+ (t ^ t >> 7) &* (61 | t)) ^ t
            return Double(t ^ t >> 14) / 4_294_967_296
        }
    }

    /// Curves that hug the shell for a strike, rays when it opens.
    static func path(for strike: Int) -> Path {
        var dice = Dice(seed: UInt32(strike * 31 + 4)), path = Path()
        let middle = CGPoint(x: 437, y: 246)

        func stroke(_ points: [CGPoint], width: Double) {
            var left: [CGPoint] = [], right: [CGPoint] = []
            for (i, point) in points.enumerated() {
                let t = Double(i) / Double(points.count - 1), a = points[max(0, i - 1)], b = points[min(points.count - 1, i + 1)]
                let length = max(0.001, hypot(b.x - a.x, b.y - a.y)), half = width * pow(sin(.pi * (0.12 + 0.88 * t)), 0.8) * (0.85 + dice.roll() * 0.3) / 2
                let side = CGVector(dx: -(b.y - a.y) / length * half, dy: (b.x - a.x) / length * half)
                left.append(CGPoint(x: point.x + side.dx, y: point.y + side.dy))
                right.append(CGPoint(x: point.x - side.dx, y: point.y - side.dy))
            }
            path.addLines(left + right.reversed())
            path.closeSubpath()
        }

        if strike >= ShellBreak.strikes.count {
            for i in 0..<17 {
                let angle = -Double.pi * (0.02 + 0.96 * (Double(i) + dice.roll() * 0.5) / 16.6), from = 98 + dice.roll() * 22, to = from + 26 + dice.roll() * 46
                stroke([0, 0.33, 0.66, 1].map { t in
                    let far = from + (to - from) * t
                    return CGPoint(x: middle.x + cos(angle) * far * 1.12, y: middle.y + sin(angle) * far)
                }, width: 4.6)
            }
        } else {
            for side in [-1.0, 1] {
                for i in 0..<(ShellBreak.strikes[strike].force > 1.1 ? 3 : 2) {
                    let far = 66 + Double(i) * 13 + dice.roll() * 4, centre = -0.42 + (dice.roll() - 0.5) * 0.5, reach = (0.36 - Double(i) * 0.07) * (0.8 + dice.roll() * 0.4)
                    stroke([-1, -0.5, 0, 0.5, 1].map { t in
                        CGPoint(x: middle.x + side * cos(centre + t * reach) * far, y: middle.y + sin(centre + t * reach) * far * 1.22)
                    }, width: 3.6 - Double(i) * 0.5)
                }
            }
        }
        return path
    }
}

import SwiftUI

/// The small movements that never stop, so Miso looks alive when nobody is touching it.
nonisolated enum IdleMotion {
    /// How a moving part sits at one moment.
    struct Pose {
        var transform = CGAffineTransform.identity
        var opacity = 1.0
    }

    private static let blink = Keyframes([(0, 1), (0.93, 1), (0.96, 0.06), (1, 1)], curve: .linear)
    private static let rightEar = Keyframes([(0, 0), (0.58, 0), (0.64, 9), (0.7, -3), (0.76, 2), (1, 0)])
    private static let leftEar = Keyframes([(0, 0), (0.3, -4), (0.66, 3), (1, 0)])
    private static let tail = Keyframes([(0, -3), (0.5, 4), (1, -3)])
    private static let head = Keyframes([(0, 0), (0.45, 0), (0.55, 3.5), (0.8, 3.5), (1, 0)])
    private static let glanceX = Keyframes([(0, 0), (0.3, 0), (0.38, 5), (0.6, 5), (0.7, -5), (0.88, -5), (1, 0)])
    private static let glanceY = Keyframes([(0, 0), (0.3, 0), (0.38, -3), (0.6, -3), (0.7, 0), (1, 0)])
    private static let doze = Keyframes([(0, 1), (0.5, 0.35), (1, 1)])
    private static let peek = Keyframes([(0, 6), (0.5, -8), (1, 6)])
    private static let there = Keyframes([(0, 0), (0.5, 1), (1, 0)])
    private static let step = Keyframes([(0, 15), (0.5, -15), (1, 15)])
    private static let rocking = Keyframes([(0, 0), (0.6, 0), (0.66, -5), (0.74, 5), (0.82, -3), (0.9, 2), (1, 0)])
    private static let breath = Keyframes([(0, 0), (0.5, 1), (1, 0)])

    static func breathing(at time: Double) -> CGAffineTransform {
        let amount = breath.looping(at: time, every: 3.6)
        return CGAffineTransform(scaleX: 1 + 0.018 * amount, y: 1 - 0.028 * amount)
    }

    /// How far the egg leans, in degrees.
    static func rock(at time: Double, every seconds: Double) -> Double { rocking.looping(at: time, every: seconds) }

    /// - Parameters:
    ///   - gaze: where the eyes look, in the drawing's units.
    ///   - attention: 0 to glance around freely, 1 to follow `gaze`.
    static func pose(of part: Figure.Part, at time: Double, gaze: CGVector, attention: Double) -> Pose {
        switch part {
        case .blink: Pose(transform: CGAffineTransform(scaleX: 1, y: blink.looping(at: time, every: 5.4)))
        case .earR: rotation(rightEar.looping(at: time, every: 5.4))
        case .earL: rotation(leftEar.looping(at: time, every: 5.4))
        case .sway: rotation(tail.looping(at: time, every: 4.2))
        case .head: rotation(head.looping(at: time, every: 7.2))
        case .look: Pose(transform: CGAffineTransform(
            translationX: glanceX.looping(at: time, every: 9) * (1 - attention) + gaze.dx * attention,
            y: glanceY.looping(at: time, every: 9) * (1 - attention) + gaze.dy * attention
        ))
        case .wag: rotation(tail.looping(at: time, every: 1.8))
        case .peek: Pose(transform: CGAffineTransform(translationX: 0, y: peek.looping(at: time, every: 4.2)))
        case .reach:
            Pose(transform: CGAffineTransform(translationX: 4 * there.looping(at: time, every: 1.9), y: -14 * there.looping(at: time, every: 1.9)))
        case .wiggle: Pose(transform: CGAffineTransform(translationX: 7 * there.looping(at: time, every: 0.7), y: 0))
        case .stepA: rotation(step.looping(at: time, every: 1))
        case .stepB: rotation(step.looping(at: time + 0.5, every: 1))
        case .doze: Pose(opacity: doze.looping(at: time, every: 3.2))
        }
    }

    private static func rotation(_ degrees: Double) -> Pose {
        Pose(transform: CGAffineTransform(rotationAngle: degrees * .pi / 180))
    }
}

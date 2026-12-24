import SwiftUI

/// Your partner's light, led by their finger. Touches arrive late and unevenly, so the light never jumps to one:
/// it keeps its place and its speed, and heads for the newest.
nonisolated struct GuidedLight: Equatable, Sendable {
    /// Where your partner's finger is, or nil once it is lifted.
    private(set) var finger: CGPoint?

    /// A place, and how strongly the finger holds the light there: 0 when the light is left to itself, 1 when it is held.
    private typealias Pose = AnimatablePair<CGPoint.AnimatableData, Double>
    private static let spring = Spring(duration: 0.25, bounce: 0)
    private var start = Pose(.zero, 0), speed = Pose.zero, goal = Pose(.zero, 0)
    private var date = Date.distantPast

    mutating func follow(_ finger: CGPoint?, at now: Date) {
        guard finger != self.finger else { return }
        let time = elapsed(at: now), pose = pose(at: now)
        speed = Self.spring.velocity(target: goal - start, initialVelocity: speed, time: time)
        start = pose
        date = now
        self.finger = finger
        guard let finger else { return goal.second = 0 }
        goal = Pose(finger.animatableData, 1)
        // Left to itself, the light has no place of its own to come from.
        if pose.second < 0.02 {
            start.first = goal.first
            speed.first = .zero
        }
    }

    /// Where the light is while it has nowhere else to be.
    func place(at now: Date) -> CGPoint {
        var point = CGPoint.zero
        point.animatableData = pose(at: now).first
        return point
    }

    /// Where the light is between its own resting place and the finger.
    func place(at now: Date, resting rest: CGPoint) -> CGPoint {
        let held = place(at: now), pull = pose(at: now).second
        return CGPoint(x: rest.x + (held.x - rest.x) * pull, y: rest.y + (held.y - rest.y) * pull)
    }

    private func pose(at now: Date) -> Pose { start + Self.spring.value(target: goal - start, initialVelocity: speed, time: elapsed(at: now)) }
    /// The spring has long settled after ten seconds.
    private func elapsed(at now: Date) -> Double { min(10, max(0, now.timeIntervalSince(date))) }
}

import SwiftUI

/// How your light moves, so your partner can tell it is you.
nonisolated enum LightMotion: String, CaseIterable, Identifiable {
    case steady, flicker, drift, sparkle
    var id: Self { self }

    private static let flickering = Keyframes([(0, 1), (0.18, 0.72), (0.26, 1), (0.55, 0.84), (0.63, 0.98), (1, 1)])

    struct Pose {
        var offset = CGSize.zero
        var scale = 1.0
        var opacity = 1.0
    }

    func pose(at time: Double) -> Pose {
        func wave(_ period: Double) -> Double { (1 - cos(time / period * 2 * .pi)) / 2 }
        return switch self {
        case .steady: Pose()
        case .flicker: Pose(opacity: Self.flickering.looping(at: time, every: 1.7))
        case .drift: Pose(offset: CGSize(width: 3 * wave(3.6), height: -6 * wave(3.6)))
        case .sparkle: Pose(scale: 1 + 0.16 * wave(1.15))
        }
    }
}

/// The small glowing orb that stands for a person.
struct PersonLight: View {
    let color: Color
    let size: Double
    var motion = LightMotion.steady
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation(paused: still || motion == .steady)) { timeline in
            let pose = still ? LightMotion.Pose() : motion.pose(at: timeline.date.timeIntervalSinceReferenceDate)
            Circle()
                .fill(RadialGradient(stops: [
                    .init(color: .white, location: 0.12), .init(color: color.mix(with: .white, by: 0.45), location: 0.24),
                    .init(color: color, location: 0.52), .init(color: color.mix(with: Color(hex: "#30204A"), by: 0.28), location: 1),
                ], center: UnitPoint(x: 0.42, y: 0.38), startRadius: 0, endRadius: size * 0.75))
                .frame(width: size, height: size)
                .shadow(color: color.opacity(0.6), radius: size * 0.35)
                .shadow(color: color.opacity(0.3), radius: size * 0.9)
                .offset(pose.offset)
                .scaleEffect(pose.scale)
                .opacity(pose.opacity)
        }
        .accessibilityHidden(true)
    }
}

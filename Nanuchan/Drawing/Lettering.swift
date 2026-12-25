import CoreText
import SwiftUI

/// The two hands of the app: brush for what someone says or writes, pixels for boards, banners, meters and numbers.
nonisolated enum Lettering {
    static let name = "CaveatBrush-Regular", pixels = "Minecraft"
    /// The pixel letters are bigger for their size than the brush ones, so they are set this much smaller.
    static let pixelScale = 0.78

    /// Call once at launch, before any words are drawn.
    static func register(in bundle: Bundle = .main) {
        for name in [name, pixels] {
            // The pixel font is not part of the repository. Without it those words use the system font.
            guard let url = bundle.url(forResource: name, withExtension: "ttf") else { assert(name == pixels, "Missing font \(name)"); continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

/// Marks a word that is painted bigger, in the colour of the mood. Written *like this* in a line.
nonisolated private struct Stress: TextAttribute {}

extension String {
    /// The line without its painted-word marks, for reading aloud.
    nonisolated var unmarked: String { replacing("*", with: "") }
}

/// How a line of text feels.
nonisolated enum Mood: String, CaseIterable, Sendable { case calm, hungry, happy, curious, mischievous, sleeping }

extension Mood {
    nonisolated var ink: Color {
        switch self {
        case .calm: Color(hex: "#DDE8C4")
        case .hungry: Color(hex: "#FFB877")
        case .happy: Color(hex: "#FFD37A")
        case .curious: Color(hex: "#A9ECEC")
        case .mischievous: Color(hex: "#F7AFC6")
        case .sleeping: Color(hex: "#BCC9F5")
        }
    }
}

/// Words said about Miso, brushed on in wet ink one letter at a time, in the way Miso feels.
struct MoodText: View {
    let words: String
    let mood: Mood
    let size: Double
    var alignment = Alignment.bottom
    /// True while Miso is being stroked, which makes the letters purr.
    var purring = false

    private struct Line: Equatable {
        let words: String
        let mood: Mood
        let date: Date
    }

    @State private var line: Line?
    @State private var leaving: Line?
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { timeline in
            let current = line ?? Line(words: words, mood: mood, date: timeline.date)
            ZStack(alignment: alignment) {
                if let leaving, !still, timeline.date.timeIntervalSince(current.date) < MoodInk.exit {
                    text(leaving, at: timeline.date, left: timeline.date.timeIntervalSince(current.date))
                }
                text(current, at: timeline.date, left: nil)
            }
            .mask { DryBrush.grain.resizable(resizingMode: .tile).padding(-size) }
        }
        .onAppear { line = Line(words: words, mood: mood, date: .now) }
        .onChange(of: words) {
            leaving = line
            line = Line(words: words, mood: mood, date: .now)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words.unmarked)
    }

    private func text(_ line: Line, at date: Date, left: Double?) -> some View {
        let ink = MoodInk(mood: line.mood, elapsed: still ? 1000 : date.timeIntervalSince(line.date), left: left, size: size, purring: purring && !still, still: still)
        return painted(line).textRenderer(ink)
    }

    private func painted(_ line: Line) -> Text {
        line.words.split(separator: "*", omittingEmptySubsequences: false).enumerated().reduce(Text(verbatim: "")) { whole, part in
            let stressed = part.offset % 2 == 1
            // Painted words get a little more air around them.
            let piece = Text(verbatim: stressed ? "\u{2009}\(part.element)\u{2009}" : String(part.element)).font(.custom(Lettering.name, fixedSize: stressed ? size * 1.42 : size))
            return Text("\(whole)\(stressed ? piece.foregroundStyle(line.mood.ink).customAttribute(Stress()) : piece)")
        }
    }
}

/// Places each letter for one instant.
private struct MoodInk: TextRenderer {
    static let exit = 0.45

    let mood: Mood
    let elapsed: Double
    /// Seconds since these words began to leave, or nil while they stay.
    let left: Double?
    let size: Double
    let purring: Bool
    let still: Bool

    /// Room for letters that hop or droop outside their line.
    var displayPadding: EdgeInsets { EdgeInsets(top: size * 1.4, leading: size, bottom: size, trailing: size) }

    private struct Pose {
        var x = 0.0, y = 0.0, turn = 0.0, width = 1.0, height = 1.0, opacity = 1.0
        /// 1 when the ink is fresh and still spreading, 0 once dry.
        var wet = 0.0
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        var i = 0
        for line in layout {
            for run in line {
                let force = run[Stress.self] == nil ? 1 : 1.5
                for letter in run {
                    let pose = pose(of: Double(i), force: force), box = letter.typographicBounds.rect
                    i += 1
                    guard pose.opacity > 0 else { continue }
                    var layer = context
                    layer.opacity *= pose.opacity
                    layer.translateBy(x: box.midX + pose.x * size, y: box.maxY + pose.y * size)
                    layer.rotate(by: .degrees(pose.turn))
                    layer.scaleBy(x: pose.width, y: pose.height)
                    layer.translateBy(x: -box.midX, y: -box.maxY)
                    if pose.wet > 0.02 {
                        // Fresh ink bleeds past the stroke before it dries.
                        var bleed = layer
                        bleed.opacity *= pose.wet
                        bleed.addFilter(.blur(radius: size * 0.16 * pose.wet))
                        bleed.draw(letter)
                    }
                    layer.draw(letter)
                }
            }
        }
    }

    /// Offsets are fractions of the letter size.
    private func pose(of i: Double, force: Double) -> Pose {
        // No two letters sit quite the same, as if written by hand.
        var pose = Pose(y: 0.045 * sin(i * 2.4), turn: 3.5 * sin(i * 1.7))
        guard !still else { return pose }
        func arrival(_ gap: Double, _ length: Double) -> Double { min(1, max(0, (elapsed - i * gap) / length)) }
        func dry(_ gap: Double) { pose.wet = max(0, 1 - max(0, elapsed - i * gap) / 0.7) }
        switch mood {
        case .calm:
            let p = UnitCurve.easeOut.value(at: arrival(0.022, 0.4))
            dry(0.022)
            pose.opacity = p
            pose.y += 0.12 * (1 - p) + 0.02 * force * sin(elapsed * 1.5 - i * 0.35)
        case .hungry:
            // Shuffles, then a wave of hops: look here, look here.
            let p = arrival(0.025, 0.3), beat = (elapsed + 1.6).truncatingRemainder(dividingBy: 3)
            dry(0.025)
            pose.opacity = p
            let hop = (beat - 2 - i * 0.03) / 0.36
            if hop > 0, hop < 1 {
                pose.y -= 0.34 * force * sin(.pi * hop)
                pose.height = 1 + 0.16 * sin(.pi * hop)
            } else if beat > 1.4, beat < 2 {
                pose.x = 0.07 * sin((beat - 1.4) / 0.6 * 6 * .pi)
            }
        case .happy:
            // Pops in fat, stretches as it leaps, squashes as it lands.
            let p = arrival(0.022, 0.34), after = max(0, elapsed - i * 0.05 - 0.3)
            dry(0.022)
            let energy = 0.18 + 0.82 * exp(-after * 0.8), leap = abs(sin(after * 5))
            pose.opacity = min(1, p * 3)
            let pop = 0.2 + 0.8 * p + 0.6 * sin(.pi * p)
            pose.width = pop * (1 + 0.16 * energy * (0.5 - leap))
            pose.height = pop * (1 - 0.24 * energy * (0.5 - leap))
            pose.y -= 0.5 * force * leap * energy * min(1, after * 3)
            pose.turn += 9 * sin(after * 5 + i) * energy * p
        case .curious:
            // Heads tilt one after another, and a swell runs along the line.
            let p = arrival(0.03, 0.3), wave = sin(elapsed * 2.4 - i * 0.42)
            dry(0.03)
            pose.opacity = p
            pose.turn += 15 * wave
            pose.y -= 0.14 * force * max(0, wave)
            pose.width = 1 + 0.12 * max(0, wave)
            pose.height = pose.width
        case .mischievous:
            // Sneaks in flat along the floor, pops up, and keeps glancing sideways.
            let p = UnitCurve.easeOut.value(at: arrival(0.08, 0.45)), glance = sin(elapsed * 1.6) > 0.35 ? 1.0 : 0
            dry(0.08)
            pose.opacity = min(1, p * 2)
            pose.x = -0.9 * (1 - p) + 0.03 * glance
            pose.height = 0.25 + 0.75 * p
            pose.y += 0.08 * force * sin(elapsed * 3 + i * .pi)
            pose.turn += -18 * (1 - p) + 7 * glance
        case .sleeping:
            // Drifts in slowly, breathes with Miso, and nods off toward the end.
            let p = UnitCurve.easeInOut.value(at: arrival(0.07, 1.3)), breath = sin(elapsed / 3.6 * 2 * .pi - i * 0.1)
            pose.wet = 0.5 * (1 - p)
            pose.opacity = p * (0.8 + 0.18 * breath)
            pose.y += 0.4 * (1 - p) - 0.12 * force * breath + 0.007 * i
            pose.turn += 5 + 4 * breath
            pose.height = 1 + 0.06 * breath
        }
        if purring {
            pose.x += 0.028 * sin(elapsed * 95 + i * 2.1)
            pose.y += 0.028 * cos(elapsed * 80 + i * 1.3)
        }
        if let left { leave(&pose, i: i, p: min(1, left / Self.exit)) }
        return pose
    }

    /// Each mood goes the way it came.
    private func leave(_ pose: inout Pose, i: Double, p: Double) {
        pose.opacity *= 1 - p
        switch mood {
        case .happy:
            pose.y -= 1.3 * p
            pose.x += 0.8 * p * sin(i * 2.7)
            pose.turn += 50 * p * sin(i * 1.9)
        case .mischievous:
            pose.x += 1.4 * p
            pose.height *= 1 - 0.8 * p
        case .sleeping:
            pose.y -= 0.7 * p
            pose.wet = p
        case .curious:
            pose.turn += 70 * p
            pose.y += 0.3 * p
        case .hungry, .calm:
            pose.y += 0.5 * p
            pose.wet = p
        }
    }
}

/// Streaks where a drying brush leaves less ink.
private enum DryBrush {
    static let grain: Image = {
        let width = 384, height = 192
        var seed: UInt32 = 7
        func random() -> Double {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return Double(seed) / 4_294_967_296
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let picture = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { renderer in
            let context = renderer.cgContext
            context.setFillColor(UIColor.black.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.setBlendMode(.destinationOut)
            for _ in 0..<1500 {
                let length = 3 + 22 * random() * random(), thickness = 0.6 + 1.3 * random()
                context.setFillColor(UIColor.black.withAlphaComponent(0.15 + 0.5 * random()).cgColor)
                context.saveGState()
                context.translateBy(x: random() * Double(width), y: random() * Double(height))
                context.rotate(by: -0.35 + 0.2 * random())
                context.fillEllipse(in: CGRect(x: 0, y: 0, width: length, height: thickness))
                context.restoreGState()
            }
        }
        return Image(uiImage: UIImage(cgImage: picture.cgImage!, scale: 3, orientation: .up))
    }()
}

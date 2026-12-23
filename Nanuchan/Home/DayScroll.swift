import SwiftUI

/// The last day as one long brush painting. Pull it to look back.
struct DayScroll: View {
    let model: HomeModel
    let stage: Stage
    @State private var pulledFrom: Double?

    /// How many points of paper the 22 hours take.
    private static let length = 496.0
    private static let paper = CGSize(width: 192, height: 17)

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            let day = LastDay(now: timeline.date), label = day.label(at: model.position)
            ZStack {
                scroll(day)
                    .placed(x: 312, y: 0, width: 220, height: 50, on: stage)
                HStack(alignment: .firstTextBaseline, spacing: 5 * stage.scale) {
                    Text(label.day).font(stage.font(12)).opacity(0.8)
                    Text(label.time).font(stage.font(15)).monospacedDigit()
                }
                .foregroundStyle(Color.words)
                .wordShade()
                .fixedSize()
                .frame(maxWidth: .infinity, alignment: .leading)
                .placed(x: 530, y: 14, width: 150, height: 22, on: stage)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Look back through time")
            .accessibilityValue("\(label.day), \(label.time)")
            .accessibilityAdjustableAction { direction in
                model.look(at: model.position + (direction == .increment ? 0.045 : -0.045))
                model.release()
            }
        }
    }

    private func scroll(_ day: LastDay) -> some View {
        Canvas { context, _ in
            context.scaleBy(x: stage.scale, y: stage.scale)
            let frame = CGRect(origin: CGPoint(x: 14, y: 16), size: Self.paper)
            var back = context
            back.addFilter(.shadow(color: Color(hex: "#080A10").opacity(0.4), radius: 2, y: 2))
            back.fill(Path(frame.insetBy(dx: -2, dy: 0)), with: .color(Color(hex: "#3A2F28")))

            var paper = context
            paper.clip(to: Path(frame))
            paper.translateBy(x: frame.midX, y: frame.minY)
            // The painting is one full day long and repeats, so any hour can lie under the marker.
            let width = SkyPainting.size.width, x = day.daylight(at: model.position).hour / 24 * width
            for i in -1...1 { paper.draw(SkyPainting.image, in: CGRect(x: Double(i) * width - x, y: 0, width: width, height: SkyPainting.size.height)) }
            let present = (1 - model.position) * Self.length
            paper.fill(Path(CGRect(x: present, y: 0, width: Self.paper.width, height: Self.paper.height)), with: .color(day.daylight(at: 1).sky))
            var seals = SampleDay.moments.compactMap { moment in day.position(ofHour: moment.hour).map { (who: moment.who, position: $0) } }
            if model.noteWaiting.current { seals.append((who: [.partner], position: 1)) }
            for seal in seals {
                for (i, person) in seal.who.enumerated() {
                    let x = (seal.position - model.position) * Self.length + (seal.who.count > 1 ? Double(i) * 6 - 3 : 0)
                    let dot = Path(ellipseIn: CGRect(x: x - 2.5, y: 10, width: 5, height: 5))
                    paper.stroke(dot, with: .color(Color(hex: "#1E1A18").opacity(0.6)), lineWidth: 1.5)
                    paper.fill(dot, with: .color(person == .you ? .coral : .aqua))
                }
            }

            var marker = context
            marker.addFilter(.shadow(color: .black.opacity(0.7), radius: 1))
            marker.fill(Path(CGRect(x: frame.midX - 0.75, y: 13, width: 1.5, height: 23)), with: .color(Color(hex: "#FBF9F3")))
        }
        .contentShape(.rect)
        .gesture(pulling)
    }

    private var pulling: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { touch in
                guard model.caring.current == nil else { return }
                let from = pulledFrom ?? model.position
                pulledFrom = from
                if abs(touch.translation.width) >= 4 { model.look(at: from - touch.translation.width / stage.scale / Self.length * 1.6) }
            }
            .onEnded { touch in
                guard let from = pulledFrom else { return }
                pulledFrom = nil
                if abs(touch.translation.width) < 4 { model.look(at: from + (touch.location.x / stage.scale - 110) / Self.length) }
                model.release()
            }
    }
}

/// A full day of sky, midnight to midnight, painted once with small brush marks.
private enum SkyPainting {
    static let size = CGSize(width: 496 * 24 / LastDay.hours, height: 34)

    static let image: Image = {
        let renderer = ImageRenderer(content: SkyPaper())
        renderer.scale = 3
        return renderer.uiImage.map(Image.init(uiImage:)) ?? Image(systemName: "photo")
    }()

    private struct SkyPaper: View {
        var body: some View {
            Canvas { context, _ in
                for x in stride(from: 0.0, to: size.width, by: 1) {
                    context.fill(Path(CGRect(x: x, y: 0, width: 1.5, height: size.height)), with: .color(Daylight(hour: x / size.width * 24).sky))
                }
                // A fixed seed, so the painting is the same every time.
                var seed: UInt32 = 12
                func random(_ from: Double, _ to: Double) -> Double {
                    seed = seed &* 1_664_525 &+ 1_013_904_223
                    return from + Double(seed) / 4_294_967_296 * (to - from)
                }
                for _ in 0..<640 {
                    let x = random(0, size.width), y = random(0, 26), length = random(8.5, 38), half = random(0.4, 1.7), angle = random(-0.05, 0.05)
                    let hour = (x / size.width * 24 + random(-1.1, 1.1) + 24).truncatingRemainder(dividingBy: 24)
                    let color = random(0, 1) > 0.5 ? Color(hex: "#FFF6E6") : Daylight(hour: hour).sky
                    let mark = Path { path in
                        let end = CGPoint(x: x + cos(angle) * length, y: y + sin(angle) * length)
                        path.move(to: CGPoint(x: x, y: y))
                        path.addQuadCurve(to: end, control: CGPoint(x: (x + end.x) / 2, y: (y + end.y) / 2 + half))
                        path.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: (x + end.x) / 2, y: (y + end.y) / 2 - half))
                    }
                    context.fill(mark, with: .color(color.opacity(random(0.05, 0.2))))
                }
            }
            .frame(width: size.width, height: size.height)
            .saturation(0.62)
        }
    }
}

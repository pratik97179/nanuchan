import SwiftUI

/// One moment of the garden house, drawn in the 844 x 390 design's points.
struct GardenScene {
    let pictures: Pictures
    let miso: [String: Figure]
    let model: HomeModel
    let date: Date
    /// Where a finger is, and since when it has been down or up.
    let finger: CGPoint
    let touching: Change<Bool>
    /// True when the person asked the phone for less motion.
    let still: Bool

    private var time: Double { still ? 0 : date.timeIntervalSinceReferenceDate }

    /// Seconds since something happened. Movements are already over when motion is reduced.
    private func since(_ moment: Date) -> Double { still ? 1000 : date.timeIntervalSince(moment) }

    private func progress(since moment: Date, over seconds: Double) -> Double { min(1, max(0, since(moment) / seconds)) }

    /// 1 while a thing is shown, easing in and out as that changes.
    private func presence(_ shown: Change<Bool>) -> Double {
        let p = UnitCurve.easeInOut.value(at: progress(since: shown.date, over: 0.4))
        return shown.current ? p : 1 - p
    }

    func draw(in context: GraphicsContext) {
        let light = LastDay(now: date).daylight(at: model.position)
        draw(.garden, in: Stage.bounds, light: light, context: context)
        if model.tracesShown { context.fill(Path(Stage.bounds), with: .color(.black.opacity(0.38))) }

        // Miso and what lies on the floor sit a little deeper in the room.
        var floor = context
        floor.translateBy(x: 422, y: 343.2)
        floor.scaleBy(x: 0.86, y: 0.86)
        floor.translateBy(x: -422, y: -343.2)
        drawShade(CGRect(x: 352, y: 318, width: 150, height: 34), in: floor)
        if !model.life.current.isEgg {
            drawShade(CGRect(x: 285, y: 327, width: 66, height: 18), in: floor)
            draw(.bowl, in: CGRect(x: 284, y: 297, width: 68, height: 46), light: light, context: floor)
        }
        draw(.food, in: CGRect(x: 289, y: 293, width: 60, height: 29), light: light, opacity: presence(model.foodShown), context: floor)
        draw(.letter, in: CGRect(x: 494, y: 322, width: 74, height: 28), light: light, opacity: model.letterShown ? 1 : 0, context: floor)
        drawYarn(in: floor)
        if model.life.current.isEgg { drawEgg(light: light, in: floor) } else { drawMiso(light: light, in: floor) }
        drawFlecks(in: floor)

        drawComb(in: context)
        drawLights(in: context)
    }

    /// Draws a thing in the light of the hour: morning first, then dusk and night laid over it.
    private func draw(_ thing: Pictures.Lit, in box: CGRect, light: Daylight, opacity: Double = 1, context: GraphicsContext) {
        guard opacity > 0 else { return }
        var layer = context
        layer.opacity *= opacity
        if light.night < 1 {
            if light.dusk < 1 { layer.draw(pictures[thing, .morning], in: box) }
            if light.dusk > 0 {
                var dusk = layer
                dusk.opacity *= light.dusk
                dusk.draw(pictures[thing, .dusk], in: box)
            }
        }
        if light.night > 0 {
            layer.opacity *= light.night
            layer.draw(pictures[thing, .night], in: box)
        }
    }

    private static let shade = Gradient(stops: [
        .init(color: Color(hex: "#141622").opacity(0.62), location: 0), .init(color: Color(hex: "#141622").opacity(0.3), location: 0.6), .init(color: Color(hex: "#141622").opacity(0), location: 1),
    ])

    private func drawShade(_ box: CGRect, in context: GraphicsContext) {
        var layer = context
        layer.translateBy(x: box.midX, y: box.midY)
        layer.scaleBy(x: box.width / 2, y: box.height / 2)
        layer.fill(Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)), with: .radialGradient(Self.shade, center: .zero, startRadius: 0, endRadius: 1))
    }

    // MARK: Miso

    private static let squashX = Keyframes([(0, 1), (0.3, 1.05), (0.65, 0.98), (1, 1)])
    private static let squashY = Keyframes([(0, 1), (0.3, 0.93), (0.65, 1.03), (1, 1)])

    private func drawMiso(light: Daylight, in context: GraphicsContext) {
        let run = model.life.current == .baby ? model.ranIn.map { progress(since: $0, over: 2.4) } ?? 1 : 1
        guard let figure = miso[run < 1 ? "baby-walking" : model.figure] else { return }
        var layer = context
        layer.translateBy(x: -190 * (1 - run), y: 0)
        if light.night > 0.01 { layer.addFilter(.colorMultiply(Color(white: 1 - 0.2 * light.night))) }
        if model.caring.current == .play, model.yarnShown.current {
            let leap = YarnGame.leap(at: since(model.yarnShown.date))
            layer.translateBy(x: 424 + leap.x, y: 242 + leap.y)
            layer.rotate(by: .degrees(leap.turn))
            layer.translateBy(x: -424, y: -242)
        }
        if let hopped = model.hopped { layer.translateBy(x: 0, y: -6 * sin(.pi * progress(since: hopped, over: 0.38))) }
        let squash = progress(since: model.mood.date, over: 0.42)
        layer.translateBy(x: 424, y: 327.75)
        layer.scaleBy(x: 0.41277 * Self.squashX.value(at: squash), y: 0.41277 * Self.squashY.value(at: squash))
        layer.concatenate(IdleMotion.breathing(at: time))
        let gaze = CGVector(dx: min(6, max(-6, (finger.x - 424) / 30)), dy: min(5, max(-5, (finger.y - 190) / 24)))
        layer.drawLayer { inner in
            figure.draw(in: inner) { IdleMotion.pose(of: $0, at: time, gaze: gaze, attention: attention) }
        }
    }

    private static let basket = CGRect(x: -205, y: -196, width: 410, height: 252)
    /// The part of the basket in front of the egg.
    private static let basketFront = Path(vector: "M-210 -128C-176 -66 -92 -46 0 -46C92 -46 176 -66 210 -128L210 70L-210 70Z") ?? Path()

    private func drawEgg(light: Daylight, in context: GraphicsContext) {
        guard let figure = miso[model.figure] else { return }
        var layer = context
        layer.translateBy(x: 424, y: 327.75)
        layer.scaleBy(x: 0.41277, y: 0.41277)
        let warmth = switch model.life.current {
        case .egg(.new): 0.0
        case .egg(.warm): 0.45
        default: 0.6
        }
        let held = presence(model.holding), glow = max(warmth, held * 0.75) * (0.85 + 0.15 * sin(time * 2))
        if glow > 0 {
            let radius = 300 + 50 * held, light = Color(hex: "#FFD9A0")
            layer.fill(Path(ellipseIn: CGRect(x: -radius, y: -170 - radius, width: radius * 2, height: radius * 2)),
                       with: .radialGradient(Gradient(colors: [light.opacity(glow), light.opacity(0)]), center: CGPoint(x: 0, y: -170), startRadius: 0, endRadius: radius))
        }
        var wicker = layer
        if light.night > 0.01 { wicker.addFilter(.colorMultiply(Color(white: 1 - 0.4 * light.night))) }
        wicker.draw(pictures[.basket], in: Self.basket)

        var shell = layer
        if light.night > 0.01 { shell.addFilter(.colorMultiply(Color(white: 1 - 0.2 * light.night))) }
        shell.translateBy(x: 0, y: -36)
        let lean = switch (model.hatching.current, model.life.current) {
        case (.open, _), (nil, .egg(.new)): 0.0
        case (.rocking, _): IdleMotion.rock(at: time, every: 0.8)
        case (nil, .egg(.warm)): IdleMotion.rock(at: time, every: 4.8)
        default: IdleMotion.rock(at: time, every: 2.2)
        }
        shell.rotate(by: .degrees(lean))
        shell.drawLayer { inner in figure.draw(in: inner) { IdleMotion.pose(of: $0, at: time, gaze: .zero, attention: 0) } }

        wicker.clip(to: Self.basketFront)
        wicker.draw(pictures[.basket], in: Self.basket)
    }

    /// How much Miso and your light follow the finger, from 0 to 1.
    private var attention: Double {
        let p = UnitCurve.easeInOut.value(at: progress(since: touching.date, over: 0.3))
        return touching.current ? p : 1 - p
    }

    // MARK: Care

    private func drawYarn(in context: GraphicsContext) {
        let shown = model.yarnShown
        let playing = model.caring.current == .play && shown.current && !still
        let opacity = playing ? 1 : presence(shown)
        guard opacity > 0 else { return }
        let roll = playing ? YarnGame.yarn(at: since(shown.date)) : (x: 0, turn: 0)
        drawShade(CGRect(x: 558 + roll.x, y: 337, width: 38, height: 11), in: context)
        var layer = context
        layer.opacity *= opacity
        layer.translateBy(x: 577 + roll.x, y: 327)
        layer.rotate(by: .degrees(roll.turn))
        layer.draw(pictures[.yarn], in: CGRect(x: -17, y: -17, width: 34, height: 34))
    }

    private static let combTimes = [0, 0.3, 0.36, 0.65, 0.7, 1]
    private static let combX = Keyframes(zip(combTimes, [372, 452, 378, 462, 374, 456]).map { (at: $0, value: $1) }, curve: .linear)
    private static let combY = Keyframes(zip(combTimes, [176, 196, 218, 240, 258, 282]).map { (at: $0, value: $1) }, curve: .linear)

    private func drawComb(in context: GraphicsContext) {
        guard model.caring.current == .groom, !still else { return }
        let p = UnitCurve.easeInOut.value(at: progress(since: model.caring.date, over: 2))
        var layer = context
        layer.addFilter(.shadow(color: Color(hex: "#080C14").opacity(0.45), radius: 4, y: 8))
        // The baby is only half as tall.
        if model.life.current == .baby { layer.translateBy(x: 0, y: 34) }
        let width = 39 * 0.55, height = 92 * 0.55
        layer.draw(pictures[.comb], in: CGRect(x: Self.combX.value(at: p) + 19.5 - width / 2, y: Self.combY.value(at: p) + 46 - height / 2, width: width, height: height))
    }

    private static let heart = Path(vector: "M0 8C-14 -2 -8 -13 0 -6C8 -13 14 -2 0 8Z") ?? Path()
    private static let fur = Path(vector: "M0 0Q5 -7 11 -1Q6 0 7 6Q1 6 0 0Z") ?? Path()

    private func drawFlecks(in context: GraphicsContext) {
        guard !still else { return }
        for fleck in model.flecks {
            let elapsed = date.timeIntervalSince(fleck.start) / fleck.duration
            guard elapsed > 0, elapsed < 1 else { continue }
            let p = UnitCurve.easeOut.value(at: elapsed)
            var layer = context
            func move(_ amount: Double) { layer.translateBy(x: fleck.origin.x + fleck.travel.dx * amount, y: fleck.origin.y + fleck.travel.dy * amount) }
            switch fleck.kind {
            case .kibble(let dark):
                move(p)
                layer.rotate(by: .degrees(fleck.turn * p))
                layer.fill(Path(ellipseIn: CGRect(x: -fleck.size, y: -2.6, width: fleck.size * 2, height: 5.2)), with: .color(Color(hex: dark ? "#A8713F" : "#C48C56")))
            case .bubble:
                let rising = max(0, (p - 0.35) / 0.65), r = fleck.size * min(1, p / 0.35) * (1 + 0.1 * rising)
                move(rising)
                layer.opacity *= 1 - rising
                let circle = Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
                layer.fill(circle, with: .color(Color(hex: "#EAFBFF").opacity(0.5)))
                layer.stroke(circle, with: .color(.white), lineWidth: 1.2)
                layer.fill(Path(ellipseIn: CGRect(x: -r * 0.57, y: -r * 0.57, width: r * 0.44, height: r * 0.44)), with: .color(.white))
            case .fur(let pale):
                move(p)
                layer.rotate(by: .degrees(fleck.turn * p))
                layer.opacity *= 0.95 * (1 - p)
                layer.fill(Self.fur, with: .color(Color(hex: pale ? "#FFF1DC" : "#F0A864")))
            case .heart(let person):
                let first = min(1, p / 0.3), rest = max(0, (p - 0.3) / 0.7)
                layer.translateBy(x: fleck.origin.x + fleck.travel.dx * rest, y: fleck.origin.y - 14 * first + (fleck.travel.dy + 14) * rest)
                let size = 0.3 + 0.9 * first - 0.2 * rest
                layer.scaleBy(x: size, y: size)
                layer.opacity *= first * (1 - rest)
                layer.fill(Self.heart, with: .color(person == .you ? .coral : .aqua))
            }
        }
    }

    // MARK: The two lights

    private func drawLights(in context: GraphicsContext) {
        let idle = CGPoint(x: 312 + sin(time / 1.7) * 12, y: 200 + sin(time / 1.1) * 9)
        let yours = CGPoint(x: idle.x + (finger.x - idle.x) * attention, y: idle.y + (finger.y - 14 - idle.y) * attention)
        drawLight(.coral, at: yours, in: context)
        guard model.partnerHere else { return }
        let rest = CGPoint(x: 548 + sin(time / 1.5 + 2) * 13, y: 196 + sin(time / 1.25) * 10), touch = model.partnerTouch
        func place(_ point: CGPoint?) -> CGPoint { point.map { CGPoint(x: $0.x, y: $0.y - 14) } ?? rest }
        // Touches arrive about ten times a second, so the light glides from one to the next.
        let from = place(touch.previous), to = place(touch.current), p = progress(since: touch.date, over: touch.previous == nil || touch.current == nil ? 0.3 : 0.12)
        drawLight(.aqua, at: CGPoint(x: from.x + (to.x - from.x) * p, y: from.y + (to.y - from.y) * p), in: context)
    }

    private func drawLight(_ color: Color, at point: CGPoint, in context: GraphicsContext) {
        func glow(_ stops: [Gradient.Stop], radius: Double) {
            let box = CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: box), with: .radialGradient(Gradient(stops: stops), center: point, startRadius: 0, endRadius: radius))
        }
        glow([.init(color: color.opacity(0.2), location: 0), .init(color: color.opacity(0.12), location: 0.45), .init(color: color.opacity(0), location: 1)], radius: 32)
        glow([.init(color: .white.opacity(0.95), location: 0), .init(color: color.mix(with: .white, by: 0.3), location: 0.26), .init(color: color.opacity(0.5), location: 0.5), .init(color: color.opacity(0), location: 0.8)], radius: 7.5)
    }
}

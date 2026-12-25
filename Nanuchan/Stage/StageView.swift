import SwiftUI

/// The house on screen. Everything in it is drawn by the stage script; this only paints and passes fingers on.
struct StageView: View {
    /// The size the rooms are drawn in.
    static let size = CGSize(width: 1688, height: 780)

    let script: StageScript
    let rooms: RoomShop
    let night: Double
    @State private var clock = Clock()
    @State private var spots: [StageScript.Spot] = []
    @Environment(\.accessibilityVoiceOverEnabled) private var speaks

    private final class Clock {
        var last: Date?
        #if DEBUG
        var gaps: [Double] = [], work: [Double] = []
        #endif
        var frame = StageScript.Frame()
    }

    var body: some View {
        GeometryReader { proxy in
            let scale = max(proxy.size.width / Self.size.width, proxy.size.height / Self.size.height)
            let corner = CGPoint(x: (proxy.size.width - Self.size.width * scale) / 2, y: (proxy.size.height - Self.size.height * scale) / 2)
            TimelineView(.animation) { timeline in
                Canvas(opaque: true) { context, _ in
                    let seconds = min(0.05, max(0, clock.last.map { timeline.date.timeIntervalSince($0) } ?? 0.016))
                    clock.last = timeline.date
                    #if DEBUG
                    let began = CACurrentMediaTime(), gap = seconds
                    defer { measure(gap, CACurrentMediaTime() - began) }
                    #endif
                    if let frame = script.frame(after: seconds) { clock.frame = frame }
                    context.translateBy(x: corner.x, y: corner.y)
                    context.scaleBy(x: scale, y: scale)
                    paint(clock.frame, in: context)
                }
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { script.finger(.you, at: CGPoint(x: ($0.location.x - corner.x) / scale, y: ($0.location.y - corner.y) / scale), isDown: true) }
                .onEnded { script.finger(.you, at: CGPoint(x: ($0.location.x - corner.x) / scale, y: ($0.location.y - corner.y) / scale), isDown: false) })
            .accessibilityHidden(true)
            .overlay {
                // For VoiceOver: a button wherever something can be touched.
                if speaks {
                    ForEach(spots) { spot in
                        Button(spot.words) { script.activate(spot.id) }
                            .buttonStyle(ClearStyle())
                            .frame(width: spot.w * scale, height: spot.h * scale)
                            .position(x: corner.x + (spot.x + spot.w / 2) * scale, y: corner.y + (spot.y + spot.h / 2) * scale)
                    }
                }
            }
            .task(id: speaks) {
                while speaks, !Task.isCancelled {
                    spots = script.spots
                    try? await Task.sleep(for: .seconds(1))
                }
            }
        }
        .ignoresSafeArea()
    }

    #if DEBUG
    /// Prints every five seconds how smoothly it runs.
    private func measure(_ gap: Double, _ work: Double) {
        clock.gaps.append(gap * 1000)
        clock.work.append(work * 1000)
        guard clock.gaps.reduce(0, +) > 5000 else { return }
        let sorted = clock.work.sorted()
        print(String(format: "%.0f pictures/s, late %d, work middle %.1f ms, slowest 1%% %.1f ms, worst %.1f ms", 1000 * Double(clock.gaps.count) / clock.gaps.reduce(0, +), clock.gaps.count { $0 > 25 }, sorted[sorted.count / 2], sorted[sorted.count * 99 / 100], sorted[sorted.count - 1]))
        (clock.gaps, clock.work) = ([], [])
    }
    #endif

    private struct ClearStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(0.01).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(.rect) }
    }

    private func paint(_ frame: StageScript.Frame, in context: GraphicsContext) {
        let all = CGRect(origin: .zero, size: Self.size), sprites = script.sprites
        var world = context
        world.translateBy(x: 844, y: 390)
        world.scaleBy(x: frame.zoom, y: frame.zoom)
        world.translateBy(x: -frame.x, y: -frame.y)
        _ = rooms.has(frame.room)
        if let day = rooms[frame.room, "day"], night < 1 { world.draw(day, in: all) }
        if let dark = rooms[frame.room, "night"], night > 0 {
            var layer = world
            layer.opacity = night
            layer.draw(dark, in: all)
        }
        frame.play.draw(in: world, sprites: sprites)
        let phases = [("day", (1 - night) * (1 - frame.dark)), ("night", night * (1 - frame.dark)), ("dark", frame.dark)]
        for (phase, strength) in phases where strength > 0.01 {
            for (half, mode) in [("multiply", GraphicsContext.BlendMode.multiply), ("screen", .screen)] {
                guard let light = sprites["light:\(frame.room):\(phase):\(half)"] else { continue }
                var layer = world
                layer.blendMode = mode
                layer.opacity = strength
                layer.draw(light.image, in: light.box)
            }
        }
        frame.top.draw(in: world, sprites: sprites)
        if frame.cut > 0 { context.fill(Path(all.insetBy(dx: -40, dy: -40)), with: .color(Color(hex: "#1E1238").opacity(frame.cut))) }
        frame.page.draw(in: context, sprites: sprites)
    }
}

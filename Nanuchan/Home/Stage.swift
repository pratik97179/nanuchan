import SwiftUI

/// Fits the 844 x 390 landscape design to the phone, filling the screen.
nonisolated struct Stage: Equatable {
    static let bounds = CGRect(x: 0, y: 0, width: 844, height: 390)

    let scale: Double
    let origin: CGPoint

    init(filling size: CGSize) {
        scale = max(size.width / Self.bounds.width, size.height / Self.bounds.height)
        origin = CGPoint(x: (size.width - Self.bounds.width * scale) / 2, y: (size.height - Self.bounds.height * scale) / 2)
    }

    func toScreen(_ point: CGPoint) -> CGPoint {
        CGPoint(x: origin.x + point.x * scale, y: origin.y + point.y * scale)
    }

    func toDesign(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - origin.x) / scale, y: (point.y - origin.y) / scale)
    }

    /// Brush letters run small for their size, so every size is raised by the same amount.
    func letterSize(_ size: Double) -> Double { size * 1.25 * scale }

    func font(_ size: Double) -> Font { .custom(Lettering.name, fixedSize: letterSize(size)) }

    func pixels(_ size: Double) -> Font { .custom(Lettering.pixels, fixedSize: letterSize(size) * Lettering.pixelScale) }
}

extension View {
    /// Puts a view at a rectangle of the design.
    func placed(x: Double, y: Double, width: Double, height: Double, on stage: Stage) -> some View {
        frame(width: width * stage.scale, height: height * stage.scale)
            .position(stage.toScreen(CGPoint(x: x + width / 2, y: y + height / 2)))
    }

    /// One wide soft shade behind words that sit on the room, never an outline.
    func wordShade() -> some View {
        shadow(color: Color(hex: "#141416").opacity(0.55), radius: 7).shadow(color: Color(hex: "#141416").opacity(0.35), radius: 2, y: 1)
    }
}

extension Color {
    static let coral = Color(hex: "#FF8A73")
    static let aqua = Color(hex: "#7DE8F2")
    static let words = Color(hex: "#F8F3E8")
}

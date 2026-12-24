import SwiftUI

/// Every rendered picture in the app, decoded up front so nothing stutters when it first appears.
struct Pictures {
    enum LoadError: Error {
        case missingFile(String)
    }

    enum Light: String, CaseIterable { case morning, dusk, night }
    enum Lit: String, CaseIterable { case garden, bowl, food, letter }
    enum Object: String, CaseIterable { case jar, pail, comb, yarn, basket, cloth, pockets, door, screen, note, wall, path }

    private let lit: [String: Image]
    private let objects: [Object: Image]
    /// Each egg lying in the basket, for looking back at the day it hatched.
    let nests: [Image]

    init(from bundle: Bundle = .main) throws {
        func load(_ file: String) throws -> Image {
            guard let url = bundle.url(forResource: file, withExtension: "webp"), let picture = UIImage(contentsOfFile: url.path) else {
                throw LoadError.missingFile(file)
            }
            return Image(uiImage: picture.preparingForDisplay() ?? picture)
        }
        var lit: [String: Image] = [:]
        for thing in Lit.allCases {
            for light in Light.allCases { lit["\(thing.rawValue)-\(light.rawValue)"] = try load("\(thing.rawValue)-\(light.rawValue)") }
        }
        self.lit = lit
        nests = try (0..<7).map { try load("nest-\($0)") }
        objects = try Dictionary(uniqueKeysWithValues: Object.allCases.map { ($0, try load($0.rawValue)) })
    }

    subscript(_ thing: Lit, _ light: Light) -> Image { lit["\(thing.rawValue)-\(light.rawValue)"]! }
    subscript(_ object: Object) -> Image { objects[object]! }

    /// Draws a thing in the light of the hour: morning first, then dusk and night laid over it.
    func draw(_ thing: Lit, in box: CGRect, light: Daylight, opacity: Double = 1, context: GraphicsContext) {
        guard opacity > 0 else { return }
        var layer = context
        layer.opacity *= opacity
        if light.night < 1 {
            if light.dusk < 1 { layer.draw(self[thing, .morning], in: box) }
            if light.dusk > 0 {
                var dusk = layer
                dusk.opacity *= light.dusk
                dusk.draw(self[thing, .dusk], in: box)
            }
        }
        if light.night > 0 {
            layer.opacity *= light.night
            layer.draw(self[thing, .night], in: box)
        }
    }
}

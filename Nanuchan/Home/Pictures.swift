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
        objects = try Dictionary(uniqueKeysWithValues: Object.allCases.map { ($0, try load($0.rawValue)) })
    }

    subscript(_ thing: Lit, _ light: Light) -> Image { lit["\(thing.rawValue)-\(light.rawValue)"]! }
    subscript(_ object: Object) -> Image { objects[object]! }
}

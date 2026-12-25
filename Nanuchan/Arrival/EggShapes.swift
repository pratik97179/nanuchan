import Foundation
import simd

/// The egg's shell, whole and in pieces, as listed in `eggs.json`. The corners themselves are in `eggs.bin`.
nonisolated struct EggShapes: Decodable, Sendable {
    /// Which triangles belong to a piece. The painted outside comes first, then the bare inside and the broken edge.
    struct Range: Decodable, Sendable { let first: Int, painted: Int, count: Int, base: Int }

    struct Part: Decodable, Sendable {
        /// The cup stays in the basket and the cap ends up on Miso's head. Chips fall out before the plates do.
        enum Kind: String, Decodable, Sendable { case cup, cap, chip, plate }
        let kind: Kind
        let range: Range
        let middle: SIMD3<Float>
        let size: Double
        /// Numbers from 0 to 1 that make each piece fall in its own way, the same on both phones.
        let luck: [Double]
    }

    /// A tiny bit of shell that breaks off along a crack.
    struct Crumb: Decodable, Sendable {
        let range: Range
        let middle: SIMD3<Float>
        let scale: Float
        let turn: SIMD4<Float>
        let size: Double
        let luck: [Double]
    }

    let corners: Int
    let names: [String]
    let marks: [String]
    let whole: Range
    let parts: [Part]
    let crumbs: [Crumb]

    static func load(from bundle: Bundle = .main) throws -> EggShapes {
        guard let url = bundle.url(forResource: "eggs", withExtension: "json") else { throw ChildStore.LoadError.missingFile("eggs") }
        return try JSONDecoder().decode(EggShapes.self, from: Data(contentsOf: url))
    }

    /// The egg for any position in an endless row.
    func wrap(_ index: Int) -> Int { Self.wrap(index, count: names.count) }
    static func wrap(_ index: Int, count: Int) -> Int { (index % count + count) % count }
    /// How far to turn from one position to reach an egg, the short way round.
    static func turn(from index: Int, to egg: Int, count: Int) -> Int {
        let ahead = wrap(egg - index, count: count)
        return ahead > count / 2 ? ahead - count : ahead
    }
}

import Foundation
import simd

/// A shell coming apart, worked out in small equal steps so both phones show the same thing.
/// Places are in points from the middle of the 874 x 404 scene, with y pointing up and z towards you.
nonisolated struct ShellBreak: Sendable {
    /// When the shell is struck, in seconds, how far the cracks have run by then, and how hard it shakes. Uneven on purpose.
    static let strikes: [(at: Double, cracks: Double, force: Double)] = [
        (0, 0.1, 0.7), (0.42, 0.22, 0.8), (0.56, 0.31, 1), (1.02, 0.47, 1.15), (1.46, 0.62, 1.2), (1.6, 0.76, 1.3), (1.7, 0.88, 1.5), (1.79, 1, 1.7),
    ]
    static let opens = 1.95
    private static let chipsFall = [0.56, 1.02, 1.03, 1.46, 1.47, 1.6, 1.7, 1.71, 1.79, 1.8]
    private static let gravity = 1500.0, tick = 1.0 / 120
    /// The egg in the basket: half its height in points, how far it leans towards you, and where its middle is.
    static let size: Float = 66
    static let lean = simd_float3x3(simd_quatf(angle: 0.2, axis: [1, 0, 0]))
    static let middle = SIMD3<Float>(0, -46, 0)

    struct Bit: Sendable {
        /// Nil for a crumb.
        let kind: EggShapes.Part.Kind?
        let range: EggShapes.Range
        let size: Double
        let luck: [Double]
        /// Within the egg until it breaks off, in the room afterwards.
        fileprivate(set) var place: SIMD3<Float>
        fileprivate(set) var turn: simd_float3x3
        fileprivate(set) var isShown = true
        fileprivate(set) var isLoose = false
        /// Height above the floor.
        fileprivate(set) var height = 0.0
        fileprivate var speed = SIMD3<Double>.zero
        fileprivate var axis = SIMD3<Float>(0, 1, 0)
        fileprivate var spin = 0.0
        fileprivate var rests = false
    }

    private(set) var bits: [Bit]
    private(set) var time = 0.0

    init(_ shapes: EggShapes) {
        bits = shapes.parts.map { Bit(kind: $0.kind, range: $0.range, size: $0.size, luck: $0.luck, place: $0.middle, turn: matrix_identity_float3x3) }
            + shapes.crumbs.map { Bit(kind: nil, range: $0.range, size: $0.size, luck: $0.luck, place: $0.middle, turn: simd_float3x3(simd_quatf(vector: $0.turn)) * $0.scale, isShown: false) }
    }

    // MARK: The egg as a whole

    /// How far the cracks have run, from 0 to 1. Each new branch is there at once.
    static func cracks(at time: Double) -> Double {
        guard let last = strikes.lastIndex(where: { $0.at <= time }) else { return 0 }
        let before = last == 0 ? 0 : strikes[last - 1].cracks
        return before + (strikes[last].cracks - before) * min(1, (time - strikes[last].at) / 0.045)
    }

    /// A short rattle after each strike, then stillness.
    static func shake(at time: Double) -> (sway: Double, hop: Double) {
        guard time < opens, let last = strikes.last(where: { $0.at <= time }) else { return (0, 0) }
        let since = time - last.at
        return (sin(since * 2 * .pi * 17) * exp(-since * 11) * last.force, abs(sin(since * 2 * .pi * 8.5)) * exp(-since * 13) * last.force * 6)
    }

    /// Where the egg stands and how it is turned, for a given sway and hop.
    static func body(sway: Double, hop: Double) -> (place: SIMD3<Float>, turn: simd_float3x3) {
        let rock = simd_quatf(angle: Float(sway * 0.06), axis: [0, 1, 0]) * simd_quatf(angle: Float(sway * 0.085), axis: [0, 0, 1])
        return (middle + lean * SIMD3(Float(sway * 0.028) * size, Float(hop), 0), lean * simd_float3x3(rock) * size)
    }

    // MARK: Falling

    static func floor(at z: Double) -> Double { -128 - z * 0.3 }

    mutating func advance(to end: Double) {
        while time + Self.tick <= end {
            time += Self.tick
            step()
        }
    }

    private mutating func step() {
        var chips = Self.chipsFall.makeIterator()
        for i in bits.indices {
            let bit = bits[i], luck = bit.luck, side = bit.place.x < 0 ? -1.0 : 1
            if bit.kind == .chip, let falls = chips.next(), !bit.isLoose, time >= falls {
                release(i, x: side * (138 + luck[1] * 70), z: 20 + luck[2] * 100, after: 0.5 + luck[4] * 0.12)
            }
            if bit.kind == nil, !bit.isLoose, time >= Self.strikes[1 + i % (Self.strikes.count - 1)].at {
                release(i, x: side * (132 + luck[1] * 120), z: -20 + luck[2] * 130, after: 0.42 + luck[4] * 0.22)
            }
            if bit.kind == .chip || bit.kind == .plate, !bits[i].isLoose, time >= Self.opens {
                let way = abs(bit.place.x) < 0.15 ? (luck[0] < 0.5 ? -1.0 : 1) : side
                release(i, x: way * (140 + luck[1] * 200), z: -70 + luck[2] * 200, after: 0.62 + luck[4] * 0.4)
            }
            if bits[i].isLoose { fall(i) }
        }
    }

    /// Throws a piece so that it comes down at a chosen spot, clear of the basket.
    private mutating func release(_ i: Int, x: Double, z: Double, after seconds: Double) {
        let shake = Self.shake(at: time), body = Self.body(sway: shake.sway, hop: shake.hop), luck = bits[i].luck
        bits[i].place = body.place + body.turn * bits[i].place
        bits[i].turn = body.turn * bits[i].turn
        let from = SIMD3<Double>(bits[i].place)
        bits[i].speed = [(x - from.x) / seconds, (Self.floor(at: z) + 3 - from.y) / seconds + Self.gravity * seconds / 2, (z - from.z) / seconds]
        bits[i].axis = simd_normalize(SIMD3(Float(luck[0]) - 0.5, Float(luck[1]) - 0.5, Float(luck[2]) - 0.5))
        bits[i].spin = 5 + luck[3] * 13
        bits[i].isLoose = true
        bits[i].isShown = true
    }

    private mutating func fall(_ i: Int) {
        guard !bits[i].rests else { return }
        bits[i].speed.y -= Self.gravity * Self.tick
        var place = SIMD3<Double>(bits[i].place) + bits[i].speed * Self.tick
        bits[i].turn = simd_float3x3(simd_quatf(angle: Float(bits[i].spin * Self.tick), axis: bits[i].axis)) * bits[i].turn
        let floor = Self.floor(at: place.z) + 3
        if place.y < floor, bits[i].speed.y < 0 {
            place.y = floor
            bits[i].rests = bits[i].speed.y > -90
            bits[i].speed *= [0.5, -0.28, 0.5]
            bits[i].spin *= 0.4
        }
        bits[i].height = place.y - floor
        bits[i].place = SIMD3<Float>(place)
    }
}

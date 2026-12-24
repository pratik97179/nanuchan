/// How far Miso has grown.
nonisolated enum Life: Equatable, Sendable {
    enum Egg: Equatable, Sendable { case new, warm, cracked }

    case egg(Egg), baby, grown

    var isEgg: Bool { if case .egg = self { true } else { false } }
}

nonisolated extension Life.Egg {
    var word: String {
        switch self {
        case .new: "New"
        case .warm: "Warm"
        case .cracked: "Ready"
        }
    }

    var line: String {
        switch self {
        case .new: "*Somebody* is in there. Hold the egg to warm it."
        case .warm: "The egg is *warm.* It needs you both."
        case .cracked: "*A crack!* Hold it together, both at once."
        }
    }
}

extension PetEvent.Kind {
    /// Whether this is something you do for Miso, and not a step in its life.
    nonisolated var isCare: Bool {
        switch self {
        case .fed, .bathed, .groomed, .played, .stroked: true
        case .paired, .warmed, .hatched: false
        }
    }
}

/// How far Miso has grown. The egg has a number once you have chosen it.
nonisolated enum Life: Equatable, Sendable {
    case egg(Int?), baby, grown

    var isEgg: Bool { if case .egg = self { true } else { false } }
}

extension PetEvent.Kind {
    /// Whether this is something you do for Miso, and not a step in its life.
    nonisolated var isCare: Bool {
        switch self {
        case .fed, .bathed, .groomed, .played, .stroked: true
        case .paired, .chosen, .warmed, .hatched: false
        }
    }
}

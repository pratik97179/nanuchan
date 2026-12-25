import Foundation

nonisolated enum Person: String, Codable, Sendable { case you, partner }

/// Something that happened with the child. Never edited afterwards.
nonisolated struct ChildEvent: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable, CaseIterable {
        /// Two people came together, agreed on an egg, opened it and gave the child a name.
        case paired, chosen, hatched, named
        case fed, comforted, bathed, brushed, slept, played, walked, dressed, taught, created, outside
        /// Went to see a friend, was called home with the bell, and told you what happened.
        case left, called, told

        var isCare: Bool {
            switch self {
            case .paired, .chosen, .hatched, .named, .left, .called: false
            default: true
            }
        }
    }
    /// The same on both phones, so an event that arrives twice counts once.
    let id: UUID
    let kind: Kind
    let who: Person
    let date: Date
    /// Which egg was chosen.
    let egg: Int?
    /// The name, the time zone the child was born in, which friend and for how many minutes,
    /// or how it was done: which game, which lesson, which drawing, which story and what you advised.
    let detail: String?

    init(id: UUID = UUID(), kind: Kind, who: Person, date: Date, egg: Int? = nil, detail: String? = nil) {
        (self.id, self.kind, self.who, self.date, self.egg, self.detail) = (id, kind, who, date, egg, detail)
    }
}

/// Something one person wrote to the other. Never edited afterwards.
nonisolated struct Note: Codable, Equatable, Sendable {
    var id = UUID()
    let who: Person
    let text: String
    let date: Date
}

/// The four children. The egg decides which one it is.
nonisolated enum Animal: String, CaseIterable, Sendable {
    case penguin, dog, panda, cat

    init(egg: Int) { self = Self.allCases[(egg % 4 + 4) % 4] }

    var name: String {
        switch self {
        case .penguin: "Pip"
        case .dog: "Biscuit"
        case .panda: "Bao"
        case .cat: "Miso"
        }
    }
    /// What comes easily. Nobody learns Heart fastest, because it grows from the two of you.
    var gift: Ability {
        switch self {
        case .penguin: .mind
        case .dog: .strength
        case .panda: .imagination
        case .cat: .independence
        }
    }
}

nonisolated enum Age: Int, CaseIterable, Comparable, Sendable {
    case baby, toddler, little
    static func < (a: Age, b: Age) -> Bool { a.rawValue < b.rawValue }

    var name: String { ["baby", "toddler", "little"][rawValue] }
    var words: String { ["baby", "toddler", "little one"][rawValue] }
    /// The first day it can begin, counting the day of hatching as day 1.
    var firstDay: Int { [1, 3, 10][rawValue] }
    /// How much care it takes, all together and from each of you.
    var care: (all: Int, each: Int) { [(0, 0), (8, 2), (36, 8)][rawValue] }
    var height: Int { [60, 64, 68][rawValue] }
}

nonisolated enum Ability: Int, CaseIterable, Sendable {
    case mind, strength, heart, imagination, independence
    var name: String { ["Mind", "Strength", "Heart", "Imagination", "Independence"][rawValue] }
    var skills: [Skill] { Skill.allCases.filter { $0.ability == self } }
}

nonisolated enum Skill: Int, CaseIterable, Sendable {
    case language, numbers, nature, running, balance, stamina, kindness, courage, trust, drawing, music, pretendPlay, dressing, tidying, cooking
    var ability: Ability { Ability(rawValue: rawValue / 3)! }
    var name: String { ["Language", "Numbers", "Nature", "Running", "Balance", "Stamina", "Kindness", "Courage", "Trust", "Drawing", "Music", "Pretend play", "Dressing", "Tidying", "Cooking"][rawValue] }
}

nonisolated enum Need: Int, CaseIterable, Sendable {
    case food, energy, clean, fun, close
    var name: String { ["Food", "Energy", "Clean", "Fun", "Close"][rawValue] }
    /// How much is used up in an hour awake.
    var hourly: Double { [0.1, 0.065, 0.035, 0.075, 0.055][rawValue] }
}

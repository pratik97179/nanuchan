import Foundation

nonisolated enum Person: String, Codable, Sendable { case you, partner }

/// Something that happened at home and can be looked back at.
nonisolated struct Moment: Equatable, Sendable {
    let date: Date
    let who: Person
    let mood: Mood
    let line: String
    var food = false
    var yarn = false
}

extension Moment {
    init(_ event: PetEvent) {
        let who = event.who == .you ? "You" : "Your partner"
        let (mood, line): (Mood, String) = switch event.kind {
        case .fed: (.hungry, "\(who) *filled* the bowl.")
        case .bathed: (.curious, "\(who) gave Miso a *warm* bath.")
        case .groomed: (.happy, "\(who) *combed* Miso until it shone.")
        case .played: (.curious, "\(who) and Miso chased the *yarn.*")
        case .stroked: (.happy, "\(who) *stroked* Miso.")
        case .paired: (.calm, "You found *each other.*")
        case .chosen: (.calm, "You *chose* this egg together.")
        case .warmed: (.calm, "\(who) *warmed* the egg.")
        case .hatched: (.happy, "The egg *opened.* You were both there.")
        }
        self.init(date: event.date, who: event.who, mood: mood, line: line, food: event.kind == .fed, yarn: event.kind == .played)
    }
}

/// Where in the house your partner left a mark, and what they did there.
nonisolated struct Trace: Equatable, Sendable {
    let x: Double, y: Double
    let words: String

    static let note = Trace(x: 540, y: 303, words: "Left you a note")
}

extension Trace {
    /// Nil for what leaves no mark.
    init?(_ event: PetEvent) {
        let mark: (x: Double, y: Double, words: String)? = switch event.kind {
        case .fed: (316.0, 300.0, "Filled the bowl")
        case .stroked: (424.0, 116.0, "Stroked Miso")
        case .bathed: (578.0, 222.0, "Bathed Miso")
        case .groomed: (270.0, 222.0, "Combed Miso")
        case .played: (578.0, 150.0, "Rolled the yarn")
        case .paired, .chosen, .warmed, .hatched: nil
        }
        guard let mark else { return nil }
        self.init(x: mark.x, y: mark.y, words: "\(mark.words), \(event.date.formatted(.dateTime.hour()).lowercased())")
    }
}

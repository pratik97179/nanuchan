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
        }
        self.init(date: event.date, who: event.who, mood: mood, line: line, food: event.kind == .fed, yarn: event.kind == .played)
    }
}

/// Stand-in for your partner's half of the day, taken from the approved design. Real history replaces it once two phones share one cat.
nonisolated enum SampleDay {
    static func moments(in day: LastDay) -> [Moment] {
        [
            Moment(date: day.latest(hour: 23), who: .partner, mood: .sleeping, line: "Your partner stayed until Miso *fell asleep.*"),
            Moment(date: day.latest(hour: 11), who: .partner, mood: .curious, line: "Your partner *rolled* the yarn from far away.", yarn: true),
        ]
    }
    static let traces: [(x: Double, y: Double, words: String)] = [
        (316, 300, "Washed the bowl, 5 pm"), (540, 303, "Left you a note"), (424, 116, "Stroked Miso behind the ear"),
    ]
    static let note = "Saved you the warm spot. Back by eight."
    static let noteDetail = "Miso chewed the corner."
}

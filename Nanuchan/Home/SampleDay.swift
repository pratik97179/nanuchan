import Foundation

nonisolated enum Person: Sendable { case you, partner }

/// Something that happened at home and can be looked back at.
nonisolated struct Moment: Equatable, Sendable {
    let hour: Double
    let who: [Person]
    let mood: Mood
    let line: String
    var food = false
    var yarn = false
}

/// Stand-in for a shared day, taken from the approved design. Real history replaces it once two phones share one cat.
nonisolated enum SampleDay {
    static let moments = [
        Moment(hour: 23, who: [.partner], mood: .sleeping, line: "Your partner stayed until Miso *fell asleep.*"),
        Moment(hour: 7, who: [.you], mood: .hungry, line: "You filled the bowl. Breakfast took *nine seconds.*", food: true),
        Moment(hour: 11, who: [.partner], mood: .curious, line: "Your partner *rolled* the yarn from far away.", yarn: true),
        Moment(hour: 15, who: [.you, .partner], mood: .happy, line: "You both stroked Miso at the *same time.*"),
    ]
    static let traces: [(x: Double, y: Double, words: String)] = [
        (316, 300, "Washed the bowl, 5 pm"), (540, 303, "Left you a note"), (424, 116, "Stroked Miso behind the ear"),
    ]
    static let note = "Saved you the warm spot. Back by eight."
    static let noteDetail = "Miso chewed the corner."
}

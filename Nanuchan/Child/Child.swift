import Foundation

/// Everything that is remembered about the child. Age, needs and abilities are all worked out from the events,
/// so both phones agree and nothing can contradict the history.
nonisolated struct Child: Codable, Equatable, Sendable {
    /// Oldest first.
    private(set) var events: [ChildEvent] = []
    /// Oldest first.
    private(set) var notes: [Note] = []
    /// Your events and notes that have reached the shared history.
    private var delivered: Set<UUID> = []
    private var home: String?
    /// Whether a real partner shares the child, also while there is no connection.
    var isShared = false
    var lastVisit: Date?
    // What has been watched on this phone.
    private(set) var sawHatching = false
    var sawAge = 0
    /// The visit whose story was heard on this phone.
    var heard: UUID?

    // MARK: Remembering

    mutating func remember(_ kind: ChildEvent.Kind, by who: Person, at date: Date, egg: Int? = nil, detail: String? = nil) {
        events.append(ChildEvent(kind: kind, who: who, date: date, egg: egg, detail: detail))
        sort()
    }

    /// By id when two dates are equal, so both phones agree on the order.
    private mutating func sort() { events.sort { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) } }
    func last(_ kind: ChildEvent.Kind) -> ChildEvent? { events.last { $0.kind == kind } }
    func first(_ kind: ChildEvent.Kind) -> ChildEvent? { events.first { $0.kind == kind } }

    // MARK: Sharing

    /// Your partner's latest note, until you have written back.
    var waitingNote: Note? { notes.last.flatMap { $0.who == .partner ? $0 : nil } }
    /// What the other phone cannot know about yet.
    var undelivered: [ChildEvent] { events.filter { $0.who == .you && !delivered.contains($0.id) } }
    var undeliveredNotes: [Note] { notes.filter { $0.who == .you && !delivered.contains($0.id) } }

    /// Everything of yours has to be sent again to a home that has not seen it.
    mutating func move(into home: String) {
        guard home != self.home else { return }
        self.home = home
        delivered = []
    }

    mutating func write(_ text: String, at date: Date) { add([Note(who: .you, text: text, date: date)]) }

    private mutating func add(_ new: [Note]) {
        var known = Set(notes.map(\.id))
        notes = (notes + new.filter { known.insert($0.id).inserted }).sorted { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) }
    }

    mutating func receive(_ shared: [Note]) {
        add(shared)
        delivered.formUnion(shared.lazy.filter { $0.who == .you }.map(\.id))
    }

    /// Takes in events from the shared history, in any order and any number of times.
    mutating func receive(_ shared: [ChildEvent]) {
        var known = Set(events.map(\.id))
        events += shared.filter { known.insert($0.id).inserted }
        sort()
        delivered.formUnion(shared.lazy.filter { $0.who == .you }.map(\.id))
    }

    // MARK: Who it is

    /// The first agreement counts, in case both phones noted it.
    var egg: Int? { first(.chosen)?.egg }
    var animal: Animal { Animal(egg: egg ?? 3) }
    var name: String { last(.named)?.detail ?? animal.name }
    var hasName: Bool { last(.named) != nil }
    var missedHatching: Bool { first(.hatched) != nil && !sawHatching }
    mutating func watchedHatching() { sawHatching = true }

    /// The clock of the place where the child was born, the same for both of you.
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = first(.hatched)?.detail.flatMap(TimeZone.init(identifier:)) ?? .current
        return calendar
    }

    /// The day of hatching is day 1.
    func day(at now: Date) -> Int {
        guard let born = first(.hatched)?.date else { return 0 }
        let calendar = calendar
        return max(1, (calendar.dateComponents([.day], from: calendar.startOfDay(for: born), to: calendar.startOfDay(for: now)).day ?? 0) + 1)
    }

    /// Care that counts: the same thing done by both of you at the same moment happened once.
    private var care: [ChildEvent] {
        var latest: [ChildEvent.Kind: Date] = [:]
        return events.filter { event in
            guard event.kind.isCare else { return false }
            if let before = latest[event.kind], event.date.timeIntervalSince(before) < 45 { return false }
            latest[event.kind] = event.date
            return true
        }
    }

    /// Growing up takes days and enough care from both of you. A quiet week only delays it.
    func age(at now: Date) -> Age {
        let day = day(at: now), counts = careCounts(until: now), least = min(counts.yours, counts.partners)
        return Age.allCases.last { day >= $0.firstDay && counts.all >= $0.care.all && least >= $0.care.each } ?? .baby
    }

    func careCounts(until now: Date) -> (all: Int, yours: Int, partners: Int) {
        let care = care.filter { $0.date <= now }, yours = care.count { $0.who == .you }
        return (care.count, yours, care.count - yours)
    }

    // MARK: Needs

    /// From the evening until the morning, by the child's own clock.
    func isNight(at now: Date) -> Bool {
        let hour = calendar.component(.hour, from: now)
        return hour >= 21 || hour < 7
    }

    private static func gains(_ event: ChildEvent) -> [Need: Double] {
        switch event.kind {
        case .fed: event.detail == "cooked" ? [.food: 0.75, .fun: 0.15, .close: 0.1] : [.food: 0.6, .close: 0.05]
        case .comforted: [.close: 0.45]
        case .bathed: [.clean: 0.85, .fun: 0.1]
        case .brushed: [.clean: 0.2]
        case .slept: [.energy: 0.55, .close: 0.1]
        case .played: [.fun: 0.5, .energy: -0.06, .food: -0.04]
        case .walked: [.fun: 0.25, .close: 0.3, .energy: -0.06]
        case .dressed: [.close: 0.12, .fun: 0.08]
        case .taught: [.fun: 0.15, .close: 0.12, .energy: -0.04]
        case .created: [.fun: 0.35, .close: 0.1]
        case .outside: [.fun: 0.45, .close: 0.15, .energy: -0.1, .clean: -0.18]
        case .told: [.fun: 0.3, .close: 0.35]
        case .paired, .chosen, .hatched, .named, .left, .called: [:]
        }
    }

    /// Five values from 0 to 1. They never reach zero: a child is fine after a quiet week, only glad to see you.
    func needs(at now: Date) -> [Double] {
        guard let born = first(.hatched)?.date else { return [0.8, 0.8, 0.8, 0.8, 0.8] }
        // After three days nothing of the start is left, so older events need not be counted.
        let from = max(born, now.addingTimeInterval(-3 * 86400)), start = from == born ? 0.72 : 0.12, floor = 0.12
        var values = [Double](repeating: start, count: 5), clock = from
        func pass(until end: Date) {
            while clock < end {
                let step = min(end.timeIntervalSince(clock), 1800), hours = step / 3600, isNight = isNight(at: clock)
                for need in Need.allCases {
                    let i = need.rawValue
                    if isNight { values[i] = need == .energy ? min(1, values[i] + 0.11 * hours) : max(min(values[i], 0.35), values[i] - need.hourly * 0.3 * hours) } else { values[i] = max(min(values[i], floor), values[i] - need.hourly * hours) }
                }
                clock.addTimeInterval(step)
            }
        }
        for event in care where event.date > from && event.date <= now {
            pass(until: event.date)
            for (need, gain) in Self.gains(event) { values[need.rawValue] = min(1, max(floor, values[need.rawValue] + gain)) }
        }
        pass(until: now)
        return values
    }

    // MARK: Abilities

    private static func lessons(_ event: ChildEvent) -> [Skill: Double] {
        switch (event.kind, event.detail ?? "") {
        case (.fed, "cooked"): [.cooking: 2, .stamina: 1]
        case (.fed, "table"): [.stamina: 1, .cooking: 0.6]
        case (.fed, _): [.stamina: 1, .trust: 0.6]
        case (.comforted, _): [.trust: 2, .kindness: 1]
        case (.bathed, _): [.tidying: 1.5, .trust: 0.6]
        case (.brushed, _): [.tidying: 1.5]
        case (.slept, _): [.trust: 1.5, .language: 1]
        case (.played, "blocks"): [.balance: 2, .pretendPlay: 1]
        case (.played, "ball"): [.running: 2, .stamina: 1]
        case (.played, _): [.pretendPlay: 2, .courage: 1.2]
        case (.walked, _): [.balance: 2, .courage: 2]
        case (.dressed, _): [.dressing: 2]
        case (.taught, "letters"): [.language: 2]
        case (.taught, "nature"): [.nature: 2]
        case (.taught, _): [.numbers: 2]
        case (.created, "music"): [.music: 2, .language: 0.6]
        case (.created, _): [.drawing: 2, .pretendPlay: 1]
        case (.outside, _): [.nature: 1.5, .running: 1.2, .courage: 1]
        case (.told, let how) where how.hasSuffix(":half"): [.trust: 1, .language: 1]
        case (.told, let how) where how.hasSuffix(":paint"): [.courage: 3, .drawing: 1]
        case (.told, _): [.kindness: 2, .courage: 2]
        default: [:]
        }
    }

    /// Fifteen values from 0 to 100 that never fall. Doing the same again on one day counts for less each time.
    func skills(at now: Date) -> [Double] {
        var values = [Double](repeating: 0, count: Skill.allCases.count), today: [String: Int] = [:], day = 0
        let gift = animal.gift, calendar = calendar
        for event in care where event.date <= now {
            let current = calendar.ordinality(of: .day, in: .era, for: event.date) ?? 0
            if current != day { (day, today) = (current, [:]) }
            let key = event.kind.rawValue + (event.kind == .created && event.detail != "music" ? "" : event.detail ?? ""), times = today[key, default: 0]
            today[key] = times + 1
            for (skill, points) in Self.lessons(event) {
                let i = skill.rawValue
                values[i] = min(100, values[i] + points * pow(0.5, Double(times)) * (skill.ability == gift ? 1.3 : 1) * (1 - values[i] / 140))
            }
        }
        return values
    }

    /// Levels from 0 to 10, one for each ability.
    static func levels(_ skills: [Double]) -> [Double] { Ability.allCases.map { ability in ability.skills.reduce(0) { $0 + skills[$1.rawValue] } / 30 } }

    /// What the child would like to learn next.
    func nextLesson(at now: Date) -> String {
        let skills = skills(at: now), all: [(Skill, String)] = [(.numbers, "numbers"), (.language, "letters"), (.nature, "nature")]
        return all.min { skills[$0.0.rawValue] < skills[$1.0.rawValue] }!.1
    }

    /// Sun, rain or cold, the same on both phones.
    func weather(at now: Date) -> String {
        let calendar = calendar, day = calendar.ordinality(of: .day, in: .era, for: now) ?? 0, month = calendar.component(.month, from: now), roll = (day &* 7919 &+ 13) % 10
        let isWinter = month <= 2 || month == 12
        return roll < 3 ? "rain" : roll < (isWinter ? 8 : 4) ? "cold" : "sun"
    }

    /// What the child put on for today.
    func outfit(at now: Date) -> String? {
        guard let event = last(.dressed), calendar.isDate(event.date, inSameDayAs: now) else { return nil }
        return event.detail
    }
}

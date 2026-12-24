import Foundation

/// Something a person did with Miso. Never edited afterwards.
nonisolated struct PetEvent: Codable, Equatable, Sendable {
    /// `paired` brings two people together, `chosen` is the egg they agreed on, and `hatched` opens it.
    /// `warmed` is only found in older histories, from when an egg took days to open.
    enum Kind: String, Codable, Sendable { case fed, bathed, groomed, played, stroked, paired, chosen, warmed, hatched }
    /// The same on both phones, so an event that arrives twice counts once.
    let id: UUID
    let kind: Kind
    let who: Person
    let date: Date
    /// Which egg was chosen.
    let egg: Int?

    init(id: UUID = UUID(), kind: Kind, who: Person, date: Date, egg: Int? = nil) {
        (self.id, self.kind, self.who, self.date, self.egg) = (id, kind, who, date, egg)
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        // Events saved before two people could share Miso have no id yet.
        id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        kind = try values.decode(Kind.self, forKey: .kind)
        who = try values.decode(Person.self, forKey: .who)
        date = try values.decode(Date.self, forKey: .date)
        egg = try values.decodeIfPresent(Int.self, forKey: .egg)
    }
}

/// Something one person wrote to the other. Never edited afterwards.
nonisolated struct Note: Codable, Equatable, Sendable {
    var id = UUID()
    let who: Person
    let text: String
    let date: Date
}

/// Everything that is remembered about Miso. Needs, moods and character are all worked out from the events,
/// so they cannot disagree with the history.
nonisolated struct Pet: Codable, Equatable, Sendable {
    /// Oldest first.
    private(set) var events: [PetEvent] = []
    // Nil in files saved before sharing existed.
    private var writtenNotes: [Note]?
    /// Your events and notes that have reached the shared history.
    private var delivered: Set<UUID>?
    private var shared: Bool?
    private var home: String?
    var lastVisit: Date?
    // Nil until it has been watched on this phone.
    private var sawHatching: Bool?
    private var sawGrown: Bool?

    /// How Miso feels, and what there is to say about it.
    struct Feeling: Equatable, Sendable {
        let mood: Mood
        let line: String
    }

    /// Slowly formed by what you do together, each from 0 to 1.
    struct Character: Equatable, Sendable {
        var playful = 0.0, cuddly = 0.0, proud = 0.0
    }

    private static let hour = 3600.0
    private static let hungryAfter = 5 * hour
    private static let glowsFor = 0.75 * hour
    private static let staysAwake = 600.0

    // MARK: Remembering

    /// Adds an event. Stroking again and again within ten minutes counts once.
    mutating func remember(_ kind: PetEvent.Kind, by who: Person, at date: Date, egg: Int? = nil) {
        if kind == .stroked, let last = events.last(where: { $0.kind == kind && $0.who == who }), date.timeIntervalSince(last.date) < 600 { return }
        events.append(PetEvent(kind: kind, who: who, date: date, egg: egg))
        events.sort { $0.date < $1.date }
    }

    // MARK: Sharing

    /// Whether a real partner shares Miso, also while there is no connection.
    var isShared: Bool {
        get { shared ?? false }
        set { shared = newValue }
    }
    /// Oldest first.
    var notes: [Note] { writtenNotes ?? [] }
    /// Your partner's latest note, until you have written back.
    var waitingNote: Note? { notes.last.flatMap { $0.who == .partner ? $0 : nil } }

    /// Your care and notes that the other phone cannot know about yet.
    var undelivered: [PetEvent] { events.filter { $0.who == .you && !isDelivered($0.id) } }
    var undeliveredNotes: [Note] { notes.filter { $0.who == .you && !isDelivered($0.id) } }
    private func isDelivered(_ id: UUID) -> Bool { delivered?.contains(id) ?? false }

    /// Everything of yours has to be sent again to a home that has not seen it.
    mutating func move(into home: String) {
        guard home != self.home else { return }
        self.home = home
        delivered = []
    }

    mutating func write(_ text: String, at date: Date) { add([Note(who: .you, text: text, date: date)]) }

    private mutating func add(_ new: [Note]) {
        var known = Set(notes.map(\.id))
        writtenNotes = (notes + new.filter { known.insert($0.id).inserted }).sorted { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) }
    }

    mutating func receive(_ shared: [Note]) {
        add(shared)
        delivered = (delivered ?? []).union(shared.lazy.filter { $0.who == .you }.map(\.id))
    }

    /// Takes in events from the shared history, in any order and any number of times.
    mutating func receive(_ shared: [PetEvent]) {
        var known = Set(events.map(\.id))
        events += shared.filter { known.insert($0.id).inserted }
        // By id when two dates are equal, so both phones agree on the order.
        events.sort { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) }
        delivered = (delivered ?? []).union(shared.lazy.filter { $0.who == .you }.map(\.id))
    }

    func last(_ kind: PetEvent.Kind) -> PetEvent? { events.last { $0.kind == kind } }

    /// Seconds since something last happened, or nil if it never has. A clock set back counts as just now.
    private func since(_ kind: PetEvent.Kind, _ now: Date) -> Double? { last(kind).map { max(0, now.timeIntervalSince($0.date)) } }

    /// How long nobody has been here.
    func timeAway(at now: Date) -> Double {
        [lastVisit, events.last?.date].compactMap(\.self).max().map { max(0, now.timeIntervalSince($0)) } ?? 0
    }

    // MARK: Growing up

    /// The egg you agreed on.
    var egg: Int? { events.first { $0.kind == .chosen }?.egg }

    func life(at date: Date) -> Life {
        let past = events.prefix { $0.date <= date }
        guard let laid = past.firstIndex(where: { $0.kind == .paired }) else { return .grown }
        let since = past[laid...]
        guard let hatched = since.firstIndex(where: { $0.kind == .hatched }) else { return .egg(since.first { $0.kind == .chosen }?.egg) }
        // Time alone is not enough: you must also have done some of the same things.
        guard date.timeIntervalSince(past[hatched].date) >= 14 * 24 * Self.hour else { return .baby }
        func care(by who: Person) -> Set<PetEvent.Kind> { Set(since[hatched...].lazy.filter { $0.who == who && $0.kind.isCare }.map(\.kind)) }
        return care(by: .you).intersection(care(by: .partner)).count >= 3 ? .grown : .baby
    }

    /// The egg has opened, but this phone has not shown it yet.
    var missedHatching: Bool { last(.hatched) != nil && sawHatching != true }
    mutating func watchedHatching() { sawHatching = true }

    /// Miso grew up from the egg, and this phone has not remarked on it yet.
    func hasJustGrown(at now: Date) -> Bool { last(.hatched) != nil && sawGrown != true && life(at: now) == .grown }
    mutating func noticedGrowth() { sawGrown = true }

    // MARK: Needs

    func isHungry(at now: Date) -> Bool { since(.fed, now).map { $0 > Self.hungryAfter } ?? true }

    /// Fed so recently that Miso only nibbles.
    func isFull(at now: Date) -> Bool { since(.fed, now).map { $0 < Self.hour } ?? false }

    /// From 1, rested, down to 0. Each game costs some, and four hours bring it back.
    func energy(at now: Date) -> Double {
        // A baby tires sooner.
        let cost = life(at: now) == .baby ? 0.5 : 0.3
        let spent = events.reversed().prefix { now.timeIntervalSince($0.date) < 4 * Self.hour }.filter { $0.kind == .played }
            .reduce(0) { $0 + cost * (1 - max(0, now.timeIntervalSince($1.date)) / (4 * Self.hour)) }
        return max(0, 1 - spent)
    }

    /// Asleep at night, and for a nap when worn out, unless somebody was here a moment ago.
    func isAsleep(at now: Date, bedtime: Bool) -> Bool {
        guard bedtime || energy(at: now) < 0.35 else { return false }
        return events.last.map { now.timeIntervalSince($0.date) >= Self.staysAwake } ?? true
    }

    /// The jar empties a little with each meal and is full again a day later.
    func foodLeft(at now: Date) -> Double {
        let meals = events.count { $0.kind == .fed && now.timeIntervalSince($0.date) < 24 * Self.hour }
        return max(0.35, 1 - 0.16 * Double(meals))
    }

    // MARK: Character

    var character: Character {
        // Each shared moment moves Miso a small step, so a habit takes weeks to form and weeks to change.
        // The cat from the egg starts with a character of its own.
        let own = events.firstIndex { $0.kind == .paired }.map { events[$0...] } ?? events[...]
        return own.lazy.filter(\.kind.isCare).reduce(into: Character()) { character, event in
            func drift(_ value: inout Double, toward goal: Double) { value += (goal - value) * 0.015 }
            drift(&character.playful, toward: event.kind == .played ? 1 : 0)
            drift(&character.cuddly, toward: event.kind == .stroked ? 1 : 0)
            drift(&character.proud, toward: event.kind == .groomed || event.kind == .bathed ? 1 : 0)
        }
    }

    // MARK: Feeling

    func feeling(at now: Date, bedtime: Bool) -> Feeling {
        if life(at: now).isEgg { return Feeling(mood: .calm, line: "The egg waits for you *both.*") }
        if isAsleep(at: now, bedtime: bedtime) {
            return Feeling(mood: .sleeping, line: bedtime ? Mood.sleeping.reason : "*Worn out* from all that yarn. A short nap.")
        }
        if isHungry(at: now) {
            return Feeling(mood: .hungry, line: last(.fed) == nil ? "Miso *dragged* the bowl over to you." : Mood.hungry.reason)
        }
        if let latest = events.last, now.timeIntervalSince(latest.date) < Self.glowsFor {
            return switch latest.kind {
            case .fed: Feeling(mood: .happy, line: "A *full* belly and good company.")
            case .bathed: Feeling(mood: .calm, line: "*Clean,* and quietly proud of it.")
            case .groomed: Feeling(mood: .happy, line: "Still *soft* from the comb.")
            case .played: Feeling(mood: .happy, line: "Miso is *thinking* about that yarn.")
            case .stroked: Feeling(mood: .happy, line: Mood.happy.reason)
            case .hatched: Feeling(mood: .curious, line: "*Everything* is new today.")
            case .paired, .chosen, .warmed: Feeling(mood: .calm, line: calmLine)
            }
        }
        // A playful cat gets restless sooner.
        let restless = (12 - 6 * character.playful) * Self.hour, idle = since(.played, now) ?? .infinity
        if idle > restless * 2 { return Feeling(mood: .mischievous, line: "Nobody has played today. Miso is *making plans.*") }
        if idle > restless { return Feeling(mood: .curious, line: "Miso has *noticed* the yarn.") }
        return Feeling(mood: .calm, line: calmLine)
    }

    private var calmLine: String {
        let character = character
        return switch max(character.playful, character.cuddly, character.proud) {
        case ..<0.3: Mood.calm.reason
        case character.playful: "Miso *practises* pouncing on nothing."
        case character.cuddly: "Miso sits *close,* the way it always does now."
        default: "Miso *tidies* one paw. It has become that sort of cat."
        }
    }

    /// What Miso does when you come back after a long time. Never a reproach.
    func welcome(at now: Date) -> String? {
        switch timeAway(at: now) / (24 * Self.hour) {
        case ..<1.5: nil
        case ..<7: "*There* you are. Miso kept your spot warm."
        default: "*You're back!* Miso saw you first."
        }
    }
}

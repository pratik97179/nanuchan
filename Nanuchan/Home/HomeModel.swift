import Foundation
import Observation
import SwiftUI

/// What comes before the house: getting started, choosing an egg, and opening it together.
nonisolated enum Arrival: Equatable, Sendable { case start, choosing, egg(Int) }

/// How far the two of you are with choosing an egg.
nonisolated struct EggChoice: Equatable, Sendable {
    /// The egg both phones show.
    var egg = 1
    var turnedByPartner = false
    /// The egg each of you likes.
    var yours: Int?
    var partners: Int?
}

/// What is true at home. The stage shows it, and tells what you did.
@Observable
final class HomeModel {
    private(set) var choice = EggChoice()
    /// When the shell was struck, or nil while it is whole.
    private(set) var struck: Date?
    /// For the knocks you feel while the shell breaks.
    private(set) var knocks = 0
    /// Whether your partner is looking right now.
    private(set) var partnerHere = false
    /// Follows your partner's finger.
    private(set) var partnerLight = GuidedLight()
    /// What is true at this moment, as the stage needs it.
    private(set) var facts = Facts()

    private var child: Child
    private var awakeUntil = Date.distantPast
    @ObservationIgnored private var isHolding = false
    @ObservationIgnored private let store: ChildStore
    @ObservationIgnored private let now: () -> Date

    init(store: ChildStore = .onPhone, now: @escaping () -> Date = { .now }) {
        self.store = store
        self.now = now
        child = store.load()
        arrive()
    }

    // MARK: Coming and going

    func arrive() {
        child.lastVisit = now()
        store.save(child)
        if child.missedHatching { struck = now().addingTimeInterval(1.2) }
        refresh()
    }

    func leave() {
        child.lastVisit = now()
        store.save(child)
    }

    // MARK: What the stage shows

    /// Written as text for the drawing code.
    nonisolated struct Facts: Encodable, Equatable, Sendable {
        struct Book: Encodable, Equatable, Sendable {
            /// The time, what happened, and whether it was you. Nil for what you did together.
            struct Line: Encodable, Equatable, Sendable {
                let time: String, words: String, isYours: Bool?
                func encode(to encoder: any Encoder) throws {
                    var list = encoder.unkeyedContainer()
                    try list.encode(time)
                    try list.encode(words)
                    if let isYours { try list.encode(isYours) } else { try list.encodeNil() }
                }
            }
            var title = "", lines: [Line] = [], drawings: [String] = []
        }
        /// Where the child is while it is not at home.
        struct Away: Encodable, Equatable, Sendable { let words: String, back: String, friend: String, hasCard: Bool, isCalled: Bool }
        /// What it has to tell.
        struct Story: Encodable, Equatable, Sendable { let story: String, friend: String, half: Bool, ending: String?, heard: Bool }
        var kind = Animal.cat.rawValue, name = "", age = "baby", day = 1
        var night = 0.0, asleep = false
        var needs = [0.8, 0.8, 0.8, 0.8, 0.8], levels = [0.0, 0, 0, 0, 0], here = [1, 0]
        var weather = "sun", wear: String?, lesson = "numbers", told = 0
        var drawings: [String] = [], book = Book()
        /// Empty if it can visit a friend, otherwise why not.
        var away: Away?, stay = "", tale: Story?

        var text: String { (try? JSONEncoder().encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? "{}" }

        private enum Keys: String, CodingKey { case kind, name, age, day, night, asleep, needs, levels, here, weather, wear, lesson, told, drawings, book, away, stay, tale }
        func encode(to encoder: any Encoder) throws {
            var all = encoder.container(keyedBy: Keys.self)
            try all.encode(kind, forKey: .kind); try all.encode(name, forKey: .name); try all.encode(age, forKey: .age); try all.encode(day, forKey: .day)
            try all.encode(night, forKey: .night); try all.encode(asleep, forKey: .asleep); try all.encode(needs, forKey: .needs); try all.encode(levels, forKey: .levels)
            try all.encode(here, forKey: .here); try all.encode(weather, forKey: .weather)
            // Said even when there is none, so yesterday's coat comes off.
            try all.encode(wear, forKey: .wear)
            try all.encode(lesson, forKey: .lesson); try all.encode(told, forKey: .told); try all.encode(drawings, forKey: .drawings); try all.encode(book, forKey: .book)
            try all.encode(away, forKey: .away); try all.encode(stay, forKey: .stay); try all.encode(tale, forKey: .tale)
        }
    }

    /// Works everything out again. Called when something happened, and now and then because time passes.
    func refresh() {
        let now = now(), animal = child.animal, age = child.age(at: now), day = child.day(at: now), needs = child.needs(at: now), skills = child.skills(at: now), levels = Child.levels(skills), calendar = child.calendar
        var facts = Facts()
        (facts.kind, facts.name, facts.age, facts.day) = (animal.rawValue, child.name, age.name, day)
        let hour = Double(calendar.component(.hour, from: now)) + Double(calendar.component(.minute, from: now)) / 60
        facts.night = hour < 6 || hour >= 20 ? 1 : hour < 7 ? 7 - hour : hour >= 18.5 ? (hour - 18.5) / 1.5 : 0
        facts.asleep = isAsleep(at: now)
        facts.needs = needs.map { ($0 * 100).rounded() / 100 }
        facts.levels = levels.map { ($0 * 10).rounded() / 10 }
        facts.here = [1, partnerHere ? 1 : 0]
        if let outing = child.outing(at: now) {
            let time = outing.planned.formatted(Date.FormatStyle(timeZone: calendar.timeZone).hour().minute()), share = now.timeIntervalSince(outing.start) / outing.planned.timeIntervalSince(outing.start)
            facts.away = Facts.Away(words: "at \(outing.friend.name)'s", back: outing.called == nil ? "back \(time)" : "on the way", friend: outing.friend.rawValue, hasCard: share > 0.3, isCalled: outing.called != nil)
            facts.asleep = false
        }
        facts.stay = (facts.asleep ? .asleep : child.reasonToStay(at: now))?.rawValue ?? ""
        facts.tale = child.tale(at: now).map { Facts.Story(story: $0.story, friend: $0.friend.rawValue, half: $0.isHalf, ending: $0.ending, heard: child.heard == $0.outing) }
        facts.weather = child.weather(at: now)
        facts.wear = child.outfit(at: now)
        facts.lesson = child.nextLesson(at: now)
        facts.told = child.events.count { $0.kind == .slept }
        facts.drawings = child.events.compactMap { $0.kind == .created && $0.detail != "music" ? $0.detail : nil }.suffix(4)
        let today = child.events.filter { calendar.isDate($0.date, inSameDayAs: now) }
        facts.book = Facts.Book(title: "Day \(max(1, day))", lines: today.compactMap { event in Self.words(for: event, name: child.name).map { Facts.Book.Line(time: event.date.formatted(Date.FormatStyle(timeZone: calendar.timeZone).hour().minute()), words: $0, isYours: event.kind.isCare ? event.who == .you : nil) } }, drawings: facts.drawings)
        guard facts != self.facts else { return }
        self.facts = facts
    }

    // MARK: Numbers

    struct Report {
        struct Point: Identifiable { let need: Need, hours: Double, value: Double, isAhead: Bool; var id: String { "\(need.rawValue)|\(hours)|\(isAhead)" } }
        struct Row: Identifiable { let skill: Skill, value: Double, gain: Double; var id: Int { skill.rawValue } }
        struct Day: Identifiable { let date: Date, who: Person, count: Int; var id: String { "\(date)|\(who.rawValue)" } }
        var needs: [Double] = [], course: [Point] = [], skills: [Row] = [], levels: [Double] = [], days: [Day] = []
        var age = Age.baby, day = 1, care = 0, growth = Growth()
    }
    /// How far it is to the next age.
    struct Growth: Equatable { var days = 0.0, care = 0.0, next: Age?; var all: Double { next == nil ? 1 : (days + care) / 2 } }

    var growth: Growth {
        let now = now(), age = child.age(at: now)
        guard let next = Age(rawValue: age.rawValue + 1) else { return Growth(days: 1, care: 1) }
        let counts = child.careCounts(until: now), day = child.day(at: now)
        let days = min(1, Double(day - age.firstDay) / Double(next.firstDay - age.firstDay))
        let care = min(1, Double(counts.all) / Double(next.care.all), Double(min(counts.yours, counts.partners)) / Double(next.care.each))
        return Growth(days: max(0, days), care: care, next: next)
    }

    /// Everything for the statistics page.
    func report() -> Report {
        let now = now(), skills = child.skills(at: now), before = child.skills(at: now.addingTimeInterval(-7 * 86400)), calendar = child.calendar, today = calendar.startOfDay(for: now)
        var report = Report()
        report.needs = child.needs(at: now)
        for hour in stride(from: -18.0, through: 6, by: 1) {
            let values = child.needs(at: now.addingTimeInterval(hour * 3600))
            guard child.first(.hatched).map({ $0.date <= now.addingTimeInterval(hour * 3600) }) ?? false else { continue }
            report.course += Need.allCases.map { Report.Point(need: $0, hours: hour, value: values[$0.rawValue], isAhead: hour > 0) }
            // The forecast starts where the present ends.
            if hour == 0 { report.course += Need.allCases.map { Report.Point(need: $0, hours: 0, value: values[$0.rawValue], isAhead: true) } }
        }
        report.skills = Skill.allCases.map { Report.Row(skill: $0, value: skills[$0.rawValue], gain: skills[$0.rawValue] - before[$0.rawValue]) }
        report.levels = Child.levels(skills)
        for back in (0..<7).reversed() {
            guard let date = calendar.date(byAdding: .day, value: -back, to: today) else { continue }
            let events = child.events.filter { $0.kind.isCare && calendar.isDate($0.date, inSameDayAs: date) }
            for who in [Person.you, .partner] { report.days.append(Report.Day(date: date, who: who, count: events.count { $0.who == who })) }
        }
        (report.age, report.day, report.care, report.growth) = (child.age(at: now), child.day(at: now), child.careCounts(until: now).all, growth)
        return report
    }

    var hasNote: Bool { child.waitingNote != nil }

    private func isAsleep(at now: Date) -> Bool {
        guard child.first(.hatched) != nil, now >= awakeUntil else { return false }
        if child.isNight(at: now) { return true }
        // A nap after being put to bed by day.
        return child.last(.slept).map { slept in now.timeIntervalSince(slept.date) < 1200 && slept.date > awakeUntil } ?? false
    }

    private var minutesAway: Int {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "Rehearsal") != nil { return 2 }
        #endif
        return .random(in: 4...8) * 5
    }

    /// The bell by the door. The child sets off at once.
    func callHome() {
        guard let outing = child.outing(at: now()), outing.called == nil else { return }
        child.remember(.called, by: .you, at: now())
        store.save(child)
        refresh()
    }

    /// This phone has seen the story, so it is not offered here again.
    func hearTale() {
        child.heard = child.tale(at: now())?.outing
        store.save(child)
        refresh()
    }

    static func words(for event: ChildEvent, name: String) -> String? {
        switch event.kind {
        case .paired: "You found each other."
        case .chosen: "You chose the egg."
        case .hatched: "The egg opened!"
        case .named: event.detail.map { "The name is \($0)." }
        case .fed: event.detail == "cooked" ? "Cooked together." : event.detail == "spoon" ? "Four spoonfuls." : "Ate at the table."
        case .comforted: "A long hug."
        case .bathed: "Bath with bubbles."
        case .brushed: "Teeth brushed."
        case .slept: "Bed, story, light out."
        case .played: event.detail == "blocks" ? "Built a tower." : event.detail == "ball" ? "Threw the ball." : "Hide and seek."
        case .walked: "First steps!"
        case .dressed: "Dressed for the weather."
        case .taught: event.detail == "letters" ? "Put letters together." : event.detail == "nature" ? "Learned about animals." : "Counted apples."
        case .created: event.detail == "music" ? "Played a tune." : "Drew a \(event.detail ?? "picture")."
        case .outside: event.detail == "park" ? "Went to the park." : "Explored the garden."
        case .left: "Went to see \(event.detail?.split(separator: ":").first.flatMap { Animal(rawValue: String($0)) }?.name ?? "a friend")."
        case .called: "The bell rang. Home early."
        case .told: "Told: \(Tale.title(event.detail?.split(separator: ":").first.map(String.init) ?? ""))."
        }
    }

    // MARK: What you did

    /// Something was done on the stage. Answers with the skills that grew from it.
    func did(_ what: String) -> [(skill: String, by: Int)] {
        let parts = what.split(separator: ":", maxSplits: 1).map(String.init)
        guard let kind = parts.first.flatMap(ChildEvent.Kind.init(rawValue:)), kind.isCare || kind == .left else { return [] }
        var detail = parts.count > 1 ? parts[1] : nil
        switch kind {
        case .left:
            guard facts.away == nil, facts.stay.isEmpty, let friend = detail else { return [] }
            detail = "\(friend):\(minutesAway)"
        // The other phone may have said it already.
        case .told: guard let tale = facts.tale, tale.ending == nil else { return [] }
        default: break
        }
        let before = child.skills(at: now())
        if kind == .slept { awakeUntil = .distantPast }
        child.remember(kind, by: .you, at: now(), detail: detail)
        store.save(child)
        knocks += 1
        let after = child.skills(at: now())
        refresh()
        return Skill.allCases.filter { after[$0.rawValue] - before[$0.rawValue] > 0.05 }
            .sorted { after[$0.rawValue] - before[$0.rawValue] > after[$1.rawValue] - before[$1.rawValue] }
            .map { ($0.name, max(1, Int((after[$0.rawValue] - before[$0.rawValue]).rounded()))) }
    }

    func wake() {
        awakeUntil = now().addingTimeInterval(900)
        refresh()
    }

    var name: String { child.name }
    /// Nobody has given a name yet.
    var isNameless: Bool { arrival == nil && !child.hasName }
    /// Changes each time your partner settles on a name.
    var partnersNaming: UUID? { child.events.last { $0.kind == .named && $0.who == .partner }?.id }
    /// Also remembered when the name stays the same, because it closes the question on your partner's phone.
    func give(name: String) {
        let name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(12))
        guard !name.isEmpty else { return }
        child.remember(.named, by: .you, at: now(), detail: name)
        store.save(child)
        refresh()
    }

    // MARK: Notes

    var note: (text: String, detail: String)? { child.waitingNote.map { ($0.text, $0.date.formatted(.dateTime.weekday(.wide).hour().minute())) } }
    func reply(_ words: String) {
        let words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return }
        child.write(words, at: now())
        store.save(child)
    }

    // MARK: The shared home

    var isShared: Bool { child.isShared }
    /// What still has to reach the shared history.
    var undelivered: [ChildEvent] { child.undelivered }
    var undeliveredNotes: [Note] { child.undeliveredNotes }

    func open(home: String) {
        child.move(into: home)
        store.save(child)
    }

    /// Two people share the child from now on.
    func share() {
        guard !isShared else { return }
        child.isShared = true
        if child.last(.paired) == nil { child.remember(.paired, by: .you, at: now()) }
        store.save(child)
        agree()
        // Back after logging out: the egg may have opened long ago.
        openEgg()
        refresh()
    }

    func receive(_ events: [ChildEvent]) {
        child.receive(events)
        store.save(child)
        openEgg()
        refresh()
    }

    func receive(_ notes: [Note]) {
        child.receive(notes)
        store.save(child)
    }

    func partner(isHere: Bool) {
        partnerHere = isHere
        if !isHere { partnerLight.follow(nil, at: now()) }
        refresh()
    }

    func partner(touches point: CGPoint?) {
        partnerLight.follow(point, at: now())
        openEgg()
    }

    // MARK: The egg

    /// Nil once the child is out of the shell and you have seen it happen.
    var arrival: Arrival? {
        guard child.isShared else { return .start }
        guard child.first(.hatched) == nil || child.missedHatching else { return nil }
        return child.egg.map(Arrival.egg) ?? (child.missedHatching ? .egg(choice.egg) : .choosing)
    }

    func receive(_ choice: EggChoice) {
        self.choice = choice
        agree()
    }

    /// The egg is yours as soon as both of you like the one in front of you.
    private func agree() {
        guard arrival == .choosing, choice.yours == choice.egg, choice.partners == choice.egg else { return }
        child.remember(.chosen, by: .you, at: now(), egg: choice.egg)
        store.save(child)
        refresh()
    }

    static func isOnEgg(_ point: CGPoint) -> Bool { hypot(point.x - 422, (point.y - 241) * 0.9) < 106 }

    /// Your finger came down on the egg, or left it.
    func hold(_ isHolding: Bool) {
        self.isHolding = isHolding
        openEgg()
    }

    /// The shell breaks the first time you both touch it together, or when your partner's phone has seen that happen.
    private func openEgg() {
        guard struck == nil, case .egg = arrival else { return }
        if !child.missedHatching {
            guard isHolding, partnerLight.finger.map(Self.isOnEgg) == true else { return }
            // The child keeps the clock of the place where it was born.
            child.remember(.hatched, by: .you, at: now(), detail: TimeZone.current.identifier)
            store.save(child)
        }
        struck = now().addingTimeInterval(0.12)
    }

    func knock() { knocks += 1 }

    /// The shell is open and you have met. The house comes next, with a child that is wide awake.
    func finishHatching() {
        guard child.missedHatching else { return }
        child.watchedHatching()
        store.save(child)
        isHolding = false
        wake()
    }
}

#if DEBUG
extension HomeModel {
    /// A child of any kind and age, only on this phone, for trying things out: `-Rehearsal little -egg 3 -hour 12`.
    static func rehearsal() -> HomeModel? {
        let options = UserDefaults.standard
        guard let name = options.string(forKey: "Rehearsal") else { return nil }
        // `hatch` plays the opening of the egg.
        let age = Age.allCases.first { $0.name == name } ?? .baby
        let hour = options.object(forKey: "hour") == nil ? Calendar.current.component(.hour, from: .now) : options.integer(forKey: "hour")
        let shift = name == "hatch" ? 0 : Calendar.current.date(bySettingHour: hour, minute: 10, second: 0, of: .now)!.timeIntervalSinceNow, now = Date.now.addingTimeInterval(shift)
        var child = Child()
        let born = now.addingTimeInterval(-Double(age.firstDay) * 86400 + 3600)
        child.isShared = true
        child.remember(.chosen, by: .you, at: born.addingTimeInterval(-60), egg: options.object(forKey: "egg") == nil ? 3 : options.integer(forKey: "egg"))
        child.remember(.hatched, by: .you, at: born, detail: TimeZone.current.identifier)
        if name != "hatch" {
            child.remember(.named, by: .you, at: born, detail: child.animal.name)
            child.watchedHatching()
        }
        let things: [(ChildEvent.Kind, String?)] = [(.fed, "spoon"), (.played, "blocks"), (.bathed, nil), (.taught, "numbers"), (.created, "whale"), (.comforted, nil), (.outside, "garden"), (.taught, "letters"), (.created, "music"), (.slept, nil)]
        for i in 0..<age.care.all + 12 { child.remember(things[i % 10].0, by: i % 2 == 0 ? .you : .partner, at: now.addingTimeInterval(-Double(age.care.all + 12 - i) * max(600, now.timeIntervalSince(born) / Double(age.care.all + 14))), detail: things[i % 10].1) }
        let store = ChildStore(file: URL.temporaryDirectory.appending(path: "rehearsal.json"))
        store.save(child)
        return HomeModel(store: store, now: { Date.now.addingTimeInterval(shift) })
    }
}
#endif

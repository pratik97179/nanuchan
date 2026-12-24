import CoreGraphics
import Foundation
import Observation

nonisolated enum Mood: String, CaseIterable, Sendable {
    case calm, hungry, happy, curious, mischievous, sleeping

    var word: String {
        switch self {
        case .calm: "Content"
        case .hungry: "Peckish"
        case .happy: "Delighted"
        case .curious: "Curious"
        case .mischievous: "Up to something"
        case .sleeping: "Asleep"
        }
    }

    var reason: String {
        switch self {
        case .calm: "Nothing to report. Miso is *enjoying* the room."
        case .hungry: "Miso keeps looking at the *food jar.*"
        case .happy: "*You two* are the reason."
        case .curious: "Something *moved.* Miso would like it to move *again.*"
        case .mischievous: "Miso *knows* where the button went."
        case .sleeping: "*Deep breaths.* One paw is still busy in a dream."
        }
    }
}

nonisolated enum Care: String, CaseIterable, Identifiable, Sendable {
    case feed, bathe, groom, play
    var id: Self { self }
    var word: String { rawValue.capitalized }
}

nonisolated enum Place: String, CaseIterable, Identifiable, Sendable {
    case home, path, memories
    var id: Self { self }
    var word: String { rawValue.capitalized }
}

/// A value that changed at a known moment, so the drawing can move from the old one to the new one.
nonisolated struct Change<Value: Equatable & Sendable>: Equatable, Sendable {
    private(set) var previous: Value
    private(set) var current: Value
    private(set) var date: Date

    init(_ value: Value) {
        previous = value
        current = value
        date = .distantPast
    }

    mutating func set(_ value: Value, at date: Date) {
        guard value != current else { return }
        previous = current
        current = value
        self.date = date
    }
}

/// A small thing that flies and is gone: kibble, a bubble, a tuft of fur, a heart.
nonisolated struct Fleck: Sendable {
    enum Kind: Sendable { case kibble(dark: Bool), bubble, fur(pale: Bool), heart(Person) }
    let kind: Kind
    let origin: CGPoint
    let travel: CGVector
    var turn = 0.0
    var size = 1.0
    let start: Date
    let duration: Double
}

/// Who is warming the egg right now.
nonisolated enum Hold { case nobody, you, both }

/// The egg rocks, then Miso looks out of it.
nonisolated enum Hatching: Sendable { case rocking, open }

/// What is happening in the garden house, and how Miso answers.
@Observable
final class HomeModel {
    private(set) var mood: Change<Mood>
    private(set) var caption: String
    /// How far Miso had grown at the time on the scroll.
    private(set) var life = Change(Life.grown)
    /// Whether you are holding the egg.
    private(set) var holding = Change(false)
    private(set) var hatching: Change<Hatching?> = Change(nil)
    /// When the baby last came running to meet you.
    private(set) var ranIn: Date?
    /// Where the scroll stands: 1 is now, 0 is 22 hours ago.
    private(set) var position = 1.0
    private(set) var foodShown = Change(false)
    private(set) var yarnShown = Change(false)
    private(set) var noteWaiting: Change<Bool>
    private(set) var caring: Change<Care?> = Change(nil)
    /// When a pail was last used, so it stays wet for a while.
    private(set) var bathed: Date?
    private(set) var hopped: Date?
    private(set) var tracesShown = false
    private(set) var flecks: [Fleck] = []
    /// Counts for touch feedback.
    private(set) var strokes = 0
    private(set) var knocks = 0

    /// Where a touch reaches Miso, or the egg.
    static let misoArea = CGRect(x: 343, y: 122, width: 160, height: 172)

    var isNow: Bool { position > 0.985 }
    var day: LastDay { LastDay(now: now()) }
    /// The note lies on the floor only in the present.
    var letterShown: Bool { noteWaiting.current && isNow }

    var moodWord: String { if case .egg(let egg) = life.current { egg.word } else { mood.current.word } }

    /// The name of the drawing for this moment.
    var figure: String {
        switch life.current {
        case .egg(let egg): hatching.current == .open ? "egg-open" : egg == .cracked ? "egg-cracked" : "egg-whole"
        case .baby: caring.current == .play && yarnShown.current && mood.current != .happy ? "baby-playing" : "baby-\(mood.current.rawValue)"
        case .grown: mood.current.rawValue
        }
    }

    var foodLeft: Double { pet.foodLeft(at: now()) }
    /// Whether your partner shares Miso.
    var isShared: Bool { pet.isShared }
    /// Whether your partner is looking at Miso right now.
    private(set) var partnerHere = false
    /// Where your partner touches, or nil.
    private(set) var partnerTouch = Change<CGPoint?>(nil)
    /// Your partner's note, and the small line below it.
    var note: (text: String, detail: String)? {
        pet.waitingNote.map { ($0.text, $0.date.formatted(.dateTime.weekday(.wide).hour().minute())) }
    }
    /// What your partner did today, where they did it.
    var traces: [Trace] {
        let day = day
        var latest: [PetEvent.Kind: PetEvent] = [:]
        for event in pet.events where event.who == .partner && day.position(of: event.date) != nil { latest[event.kind] = event }
        return latest.values.compactMap(Trace.init) + (noteWaiting.current ? [Trace.note] : [])
    }
    /// What can be looked back at.
    var moments: [Moment] { pet.events.filter { day.position(of: $0.date) != nil }.map(Moment.init) }
    /// Your care that still has to reach the shared history.
    var undelivered: [PetEvent] { pet.undelivered }
    var undeliveredNotes: [Note] { pet.undeliveredNotes }

    private var pet: Pet
    private var feeling: Pet.Feeling {
        let now = now(), bedtime = LastDay(now: now).daylight(at: 1).isBedtime, feeling = pet.feeling(at: now, bedtime: bedtime)
        // Woken by hand: Miso stays up for a while even if nothing else happened.
        guard feeling.mood == .sleeping, now < awakeUntil else { return feeling }
        return pet.isHungry(at: now) ? Pet.Feeling(mood: .hungry, line: Mood.hungry.reason) : Pet.Feeling(mood: .calm, line: Mood.calm.reason)
    }
    private var awakeUntil = Date.distantPast
    /// Keeps the answer to what you just did on screen before Miso's own mood returns.
    private var answeringUntil = Date.distantPast
    private enum Showing: Equatable { case now, moment(Moment), quiet }
    @ObservationIgnored private var showing = Showing.now
    @ObservationIgnored private let store: PetStore
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let pause: (Double) async -> Void

    init(
        store: PetStore = .onPhone,
        now: @escaping () -> Date = { .now },
        pause: @escaping (Double) async -> Void = { try? await Task.sleep(for: .seconds($0)) }
    ) {
        self.store = store
        self.now = now
        self.pause = pause
        let pet = store.load()
        self.pet = pet
        noteWaiting = Change(pet.waitingNote != nil)
        mood = Change(.calm)
        caption = ""
        arrive()
    }

    // MARK: Coming and going

    /// You opened the app. Miso is as time has left it, and glad if you were gone for long.
    func arrive() {
        let welcome = pet.welcome(at: now())
        pet.lastVisit = now()
        store.save(pet)
        guard caring.current == nil else { return }
        position = 1
        showing = .now
        foodShown.set(false, at: now())
        yarnShown.set(false, at: now())
        if pet.hasJustGrown(at: now()) {
            pet.noticedGrowth()
            store.save(pet)
            return settle(.happy, "*When* did Miso get so tall?")
        }
        if currentLife == .baby, ![.sleeping, .hungry].contains(feeling.mood) { ranIn = now() }
        if let welcome, !currentLife.isEgg, feeling.mood != .sleeping { settle(.happy, welcome) } else { showPresent() }
    }

    func leave() {
        pet.lastVisit = now()
        store.save(pet)
    }

    private func remember(_ kind: PetEvent.Kind) {
        pet.remember(kind, by: .you, at: now())
        store.save(pet)
    }

    // MARK: The shared home

    func open(home: String) {
        pet.move(into: home)
        store.save(pet)
    }

    /// Two people share Miso from now on.
    func share() {
        guard !isShared else { return }
        pet.isShared = true
        store.save(pet)
        guard caring.current == nil else { return }
        if pet.last(.paired) == nil { remember(.paired) }
        look(at: 1)
        showPresent()
    }

    /// Care from the shared history arrived. Miso answers at once if it happens right now.
    func receive(_ events: [PetEvent], live: Bool) {
        let known = Set(pet.events.map(\.id))
        pet.receive(events)
        store.save(pet)
        if live, isNow, caring.current == nil, let event = events.last, !known.contains(event.id), now().timeIntervalSince(event.date) < 60, event.kind.isCare || event.kind == .warmed {
            add(.heart(.partner), at: CGPoint(x: 444, y: 168), travel: CGVector(dx: 12, dy: -62), for: 1.5)
            settle(event.kind == .bathed ? .calm : .happy, Moment(event).line)
        } else {
            followClock()
        }
    }

    func receive(_ notes: [Note], live: Bool) {
        let before = pet.waitingNote
        pet.receive(notes)
        store.save(pet)
        noteWaiting.set(pet.waitingNote != nil, at: now())
        guard live, isNow, caring.current == nil, let note = pet.waitingNote, note != before else { return }
        answeringUntil = now().addingTimeInterval(20)
        caption = "Miso *brings* you a note."
    }

    func partner(isHere: Bool) {
        partnerHere = isHere
        if !isHere { partnerTouch.set(nil, at: now()) }
    }

    func partner(touches point: CGPoint?) { partnerTouch.set(point, at: now()) }

    // MARK: Looking back

    func look(at position: Double) {
        self.position = min(1, max(0, position))
        let day = day
        let near = nearest(to: self.position, within: 0.055)
        let next: Showing = isNow ? .now : near.map(Showing.moment) ?? .quiet
        updateLife()
        guard next != showing else { return }
        showing = next
        tracesShown = false
        switch next {
        case .now:
            showPresent()
        case .moment(let moment):
            show(moment.mood)
            caption = moment.line
        case .quiet:
            let slept = day.daylight(at: self.position).isBedtime && !life.current.isEgg
            show(slept ? .sleeping : .calm)
            caption = slept ? "Miso slept." : life.current.isEgg ? "The egg *waited.*" : "A quiet stretch."
        }
        if case .moment(let moment) = next {
            foodShown.set(moment.food, at: now())
            yarnShown.set(moment.yarn, at: now())
        } else {
            foodShown.set(false, at: now())
            yarnShown.set(false, at: now())
        }
    }

    /// Lets go of the scroll: it settles on the present or on a moment close by.
    func release() {
        if position > 0.965 { return look(at: 1) }
        let day = day
        if let close = nearest(to: position, within: 0.03).flatMap({ day.position(of: $0.date) }) { look(at: close) }
    }

    private func nearest(to position: Double, within reach: Double) -> Moment? {
        let day = day
        return moments.compactMap { moment in day.position(of: moment.date).map { (moment, abs($0 - position)) } }
            .filter { $0.1 < reach }.min { $0.1 < $1.1 }?.0
    }

    /// Hunger, sleep and restlessness come and go with real time.
    func followClock() {
        guard isNow, caring.current == nil, hatching.current == nil, hold == .nobody, now() >= answeringUntil,
              mood.current != feeling.mood || life.current != currentLife else { return }
        showPresent()
    }

    private func showPresent() {
        let feeling = feeling
        show(feeling.mood)
        caption = feeling.line
    }

    // MARK: The egg

    private var currentLife: Life { pet.missedHatching ? .egg(.cracked) : pet.life(at: now()) }
    private func updateLife() { life.set(isNow ? currentLife : pet.life(at: day.date(at: position)), at: now()) }

    var hold: Hold {
        guard isNow, life.current.isEgg, hatching.current == nil, holding.current else { return .nobody }
        return partnerTouch.current.map(Self.misoArea.contains) == true ? .both : .you
    }

    /// A finger came down on the egg, or left it.
    func hold(_ isHolding: Bool) {
        guard isHolding != holding.current else { return }
        if isHolding, life.current.isEgg { look(at: 1) }
        holding.set(isHolding, at: now())
        if !isHolding, life.current.isEgg, hatching.current == nil, now() >= answeringUntil { showPresent() }
    }

    /// Warms the egg for as long as `hold` stays the same. Cancelled when it changes.
    func warm() async {
        let hold = hold
        guard hold != .nobody else { return }
        let opens = hold == .both && life.current == .egg(.cracked)
        answeringUntil = .distantPast
        caption = opens ? "*Don't let go.*" : hold == .both ? "It feels you *both.*" : "Keep *holding.*"
        await pause(opens ? 4 : 2.5)
        guard !Task.isCancelled, self.hold == hold else { return }
        strokes += 1
        remember(opens ? .hatched : .warmed)
        addHearts()
        guard !opens else { return }
        updateLife()
        answeringUntil = now().addingTimeInterval(20)
        caption = life.current == .egg(.cracked) ? "It is *ready.* Now it needs both of you at once." : "*Warm.* Something moved in there."
    }

    /// The egg has opened and you have not seen it yet, because it happened just now or while you were gone.
    var mustHatch: Bool { pet.missedHatching && isNow && caring.current == nil }

    func hatch() async {
        guard hatching.current == nil, pet.missedHatching else { return }
        updateLife()
        tracesShown = false
        hatching.set(.rocking, at: now())
        caption = "It is *moving.*"
        await pause(2.4)
        hatching.set(.open, at: now())
        knocks += 1
        caption = "*Somebody* is looking at you."
        await pause(4)
        pet.watchedHatching()
        store.save(pet)
        hatching.set(nil, at: now())
        updateLife()
        addHearts()
        settle(.happy, "*Hello,* little one.")
    }

    // MARK: Touching Miso

    func stroke() {
        guard caring.current == nil, !life.current.isEgg else { return }
        let woke = wake()
        strokes += 1
        remember(.stroked)
        addHearts()
        settle(.happy, woke ? "Miso *wakes up* and leans into your hand." : "Miso *leans* into your hand.")
    }

    func touch() {
        guard caring.current == nil, !life.current.isEgg else { return }
        if wake() {
            show(feeling.mood)
            caption = "Miso blinks awake. *Oh,* it's you."
        } else {
            caption = "Miso *blinks* at you. Stroke to say hello."
        }
    }

    /// Brings the room to the present with Miso awake. Returns whether Miso had been asleep.
    @discardableResult private func wake() -> Bool {
        let slept = mood.current == .sleeping
        awakeUntil = now().addingTimeInterval(600)
        look(at: 1)
        return slept
    }

    func askWhy() {
        hopped = now()
        caption = isNow && mood.current == feeling.mood ? feeling.line : mood.current.reason
    }

    // MARK: Care

    func pickUp() {
        guard caring.current == nil, !refusesCare() else { return }
        wake()
        show(.curious)
        caption = "*Drop it* on Miso."
    }

    func putBack() {
        guard caring.current == nil else { return }
        show(feeling.mood)
        caption = "Back where it lives."
    }

    /// An egg wants nothing but warmth.
    private func refusesCare() -> Bool {
        guard currentLife.isEgg else { return false }
        guard hatching.current == nil else { return true }
        look(at: 1)
        answeringUntil = now().addingTimeInterval(20)
        caption = "The egg only needs *warmth.*"
        return true
    }

    func use(_ care: Care) async {
        guard caring.current == nil, !refusesCare() else { return }
        tracesShown = false
        let slept = wake()
        ranIn = nil
        caring.set(care, at: now())
        knocks += 1
        if slept {
            show(.curious)
            caption = "*One* eye opens. Then the *other.*"
            await pause(1.1)
            caring.set(nil, at: now())
            caring.set(care, at: now())
        }
        switch care {
        case .feed: await feed()
        case .bathe: await bathe()
        case .groom: await groom()
        case .play: await play()
        }
        caring.set(nil, at: now())
    }

    private func feed() async {
        let full = pet.isFull(at: now())
        for i in 0..<16 {
            add(.kibble(dark: .random()), at: CGPoint(x: .random(in: 309...329), y: 262), travel: CGVector(dx: .random(in: -5...5), dy: 62), turn: .random(in: 0...200), size: .random(in: 3...4), after: Double(i) * 0.028, for: 0.33)
        }
        await pause(0.42)
        foodShown.set(true, at: now())
        remember(.fed)
        show(.hungry)
        caption = full ? "Miso is full, but takes *one* piece. To be polite." : "Miso inspects it first. *Standards.*"
        await pause(1.7)
        foodShown.set(false, at: now())
        settle(.happy, "*All gone.* The bowl is very clean.")
    }

    private func bathe() async {
        show(.curious)
        caption = "*Warm* water. Miso allows it."
        for _ in 0..<34 {
            add(.bubble, at: CGPoint(x: .random(in: 350...500), y: .random(in: 215...325)), travel: CGVector(dx: .random(in: -20...20), dy: .random(in: -100 ... -40)), size: .random(in: 4...13), after: .random(in: 0...0.9), for: .random(in: 1.5...2.4))
        }
        bathed = now()
        remember(.bathed)
        await pause(2.3)
        settle(.calm, "*Clean,* and pretending it was a choice.")
    }

    private func groom() async {
        show(.happy)
        caption = "The *purring* starts at the second stroke."
        for i in 0..<14 {
            add(.fur(pale: Int.random(in: 0..<10) < 3), at: CGPoint(x: .random(in: 440...464), y: .random(in: 200...270)), travel: CGVector(dx: .random(in: 20...60), dy: .random(in: 20...70)), turn: .random(in: 0...260), after: 0.3 + Double(i) * 0.11, for: 1.5)
        }
        await pause(2)
        remember(.groomed)
        addHearts()
        settle(.happy, "*Soft* enough to show off.")
    }

    private func play() async {
        show(.curious)
        caption = "Eyes on the *yarn.*"
        yarnShown.set(true, at: now())
        await pause(YarnGame.rollIn)
        show(.mischievous)
        await pause(YarnGame.leapEnds - YarnGame.rollIn)
        remember(.played)
        settle(.happy, "*Caught it.* Let it go. Caught it *again.*")
        await pause(YarnGame.ends - YarnGame.leapEnds)
        yarnShown.set(false, at: now())
    }

    // MARK: Your partner

    func toggleTraces() {
        if tracesShown {
            tracesShown = false
            caption = partnerHere ? "Your partner is here." : "Your partner is *away.*"
        } else {
            look(at: 1)
            tracesShown = true
            caption = traces.isEmpty ? "Your partner has not been by today." : "What your partner touched today."
        }
    }

    func reply(_ words: String) {
        guard !words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            caption = noteWaiting.current ? "Nothing written yet. The note stays here." : "Nothing written yet."
            return
        }
        pet.write(words.trimmingCharacters(in: .whitespacesAndNewlines), at: now())
        noteWaiting.set(false, at: now())
        store.save(pet)
        wake()
        answeringUntil = now().addingTimeInterval(20)
        show(.mischievous)
        caption = "Miso *took* your note to your partner."
    }

    func open(_ place: Place) {
        switch place {
        case .home: look(at: 1)
        case .path: caption = "Walks will start here."
        case .memories: caption = "Your memories will hang here."
        }
    }

    // MARK: Helpers

    private func show(_ next: Mood) {
        updateLife()
        mood.set(next, at: now())
    }

    private func settle(_ next: Mood, _ words: String) {
        answeringUntil = now().addingTimeInterval(20)
        showing = .now
        show(next)
        caption = words
    }

    private func add(_ kind: Fleck.Kind, at origin: CGPoint, travel: CGVector, turn: Double = 0, size: Double = 1, after delay: Double = 0, for duration: Double) {
        let now = now()
        flecks.removeAll { now.timeIntervalSince($0.start) > $0.duration }
        flecks.append(Fleck(kind: kind, origin: origin, travel: travel, turn: turn, size: size, start: now.addingTimeInterval(delay), duration: duration))
    }

    private func addHearts() {
        add(.heart(.you), at: CGPoint(x: 400, y: 168), travel: CGVector(dx: -12, dy: -62), for: 1.5)
        // Your partner's heart joins when you are both touching Miso.
        guard partnerTouch.current != nil else { return }
        add(.heart(.partner), at: CGPoint(x: 444, y: 168), travel: CGVector(dx: 12, dy: -62), after: 0.14, for: 1.5)
    }
}

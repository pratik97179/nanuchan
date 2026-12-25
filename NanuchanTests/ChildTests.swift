import CoreGraphics
import Foundation
import Testing
@testable import Nanuchan

struct ChildTests {
    /// Midday, so that no test depends on the night.
    private let start = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date(timeIntervalSinceReferenceDate: 800_000_000))!
    private func hours(_ count: Double) -> Date { start.addingTimeInterval(count * 3600) }
    private func child(_ events: (ChildEvent.Kind, Person, Double, String?)...) -> Child {
        var child = Child()
        child.remember(.chosen, by: .you, at: hours(-1), egg: 3)
        child.remember(.hatched, by: .you, at: hours(0), detail: TimeZone.current.identifier)
        for (kind, who, hour, detail) in events { child.remember(kind, by: who, at: hours(hour), detail: detail) }
        return child
    }

    // MARK: Sharing

    private func send(_ child: Child, from account: String) -> [String: SharedEvent] { Dictionary(uniqueKeysWithValues: child.undelivered.map { ($0.id.uuidString, SharedEvent($0, by: account)) }) }
    private func read(_ history: [String: SharedEvent], on account: String) -> [ChildEvent] { history.compactMap { $1.event(id: $0, on: account) } }

    @Test func twoPhonesApartEndUpWithTheSameChild() {
        var mine = child(), yours = Child()
        yours.remember(.played, by: .you, at: hours(1), detail: "ball")
        mine.remember(.taught, by: .you, at: hours(2), detail: "letters")
        let history = send(mine, from: "a").merging(send(yours, from: "b")) { old, _ in old }
        mine.receive(read(history, on: "a"))
        yours.receive(read(history, on: "b"))
        #expect(mine.events.map(\.id) == yours.events.map(\.id))
        #expect(mine.events.map(\.detail) == yours.events.map(\.detail))
        #expect(mine.needs(at: hours(3)) == yours.needs(at: hours(3)))
        #expect(mine.skills(at: hours(3)) == yours.skills(at: hours(3)))
        #expect(mine.animal == .cat && yours.animal == .cat)
    }

    @Test func nothingIsLostOrCountedTwice() throws {
        var child = child((.fed, .you, 1, "spoon"))
        let sent = read(send(child, from: "a"), on: "a")
        child.receive(sent)
        child.receive(sent)
        #expect(child.events.count == 3 && child.undelivered.isEmpty)
        // Care without signal waits, also across a restart.
        child.remember(.played, by: .you, at: hours(2), detail: "blocks")
        let restarted = try JSONDecoder().decode(Child.self, from: JSONEncoder().encode(child))
        #expect(restarted.undelivered.map(\.kind) == [.played])
        child.move(into: "partner's")
        #expect(child.undelivered.count == 4)
    }

    @Test func unknownEventsAreSkipped() throws {
        let shared = try JSONDecoder().decode(SharedEvent.self, from: Data(#"{"kind":"flown","who":"a","at":1}"#.utf8))
        #expect(shared.event(id: UUID().uuidString, on: "a") == nil)
    }

    @Test func notesGoBackAndForth() {
        var child = Child()
        child.receive([Note(who: .partner, text: "Hello", date: hours(1))])
        #expect(child.waitingNote?.text == "Hello")
        child.write("Hi", at: hours(2))
        #expect(child.waitingNote == nil && child.undeliveredNotes.count == 1)
    }

    @Test func inviteCodesSurviveBeingTyped() {
        let code = InviteCode.random()
        #expect(InviteCode(typed: code.spoken.lowercased()) == code)
    }
    @Test(arguments: ["", "ABCD", "ABCDEFGHJ", "ABCD EFG0", "../../ab"]) func wrongCodesAreRefused(typed: String) { #expect(InviteCode(typed: typed) == nil) }

    // MARK: Growing

    @Test func everyEggHoldsAnotherAnimal() { #expect(Set((0..<4).map(Animal.init(egg:))).count == 4) }

    @Test func growingUpTakesDaysAndCareFromBoth() {
        var child = child()
        #expect(child.age(at: hours(1)) == .baby)
        for i in 0..<10 { child.remember(.fed, by: .you, at: hours(Double(i) * 3 + 1)) }
        #expect(child.age(at: hours(60)) == .baby, "one person alone is not enough")
        for i in 0..<10 { child.remember(.bathed, by: .partner, at: hours(Double(i) * 3 + 2)) }
        #expect(child.age(at: hours(30)) == .baby, "too early")
        #expect(child.age(at: hours(49)) == .toddler)
        #expect(child.age(at: hours(24 * 20)) == .toddler, "a quiet time only delays it")
        for i in 0..<20 { child.remember(i % 2 == 0 ? .played : .taught, by: i % 3 == 0 ? .you : .partner, at: hours(24 * 9 + Double(i))) }
        #expect(child.age(at: hours(24 * 9 - 1)) == .toddler)
        #expect(child.age(at: hours(24 * 11)) == .little)
    }

    @Test func theSameThingDoneByBothAtOnceCountsOnce() {
        let once = child((.fed, .you, 5, "spoon")), twice = child((.fed, .you, 5, "spoon"), (.fed, .partner, 5.005, "spoon"))
        #expect(once.needs(at: hours(6)) == twice.needs(at: hours(6)))
        #expect(once.skills(at: hours(6)) == twice.skills(at: hours(6)))
    }

    // MARK: Needs and abilities

    @Test func needsFallWithTimeAndCareFillsThem() {
        let alone = child(), fed = child((.fed, .you, 4, "table"))
        #expect(alone.needs(at: hours(4))[0] < alone.needs(at: hours(1))[0])
        #expect(fed.needs(at: hours(4.1))[0] > alone.needs(at: hours(4.1))[0] + 0.4)
        #expect(alone.needs(at: hours(24 * 14)).allSatisfy { $0 >= 0.12 }, "nobody is punished for a quiet fortnight")
    }

    @Test func sleepingBringsEnergyBack() {
        let child = child()
        let evening = Calendar.current.date(bySettingHour: 21, minute: 0, second: 0, of: start)!
        #expect(child.isNight(at: evening.addingTimeInterval(3600)))
        #expect(child.needs(at: evening.addingTimeInterval(10 * 3600 - 60))[1] > child.needs(at: evening)[1] + 0.4)
    }

    @Test func abilitiesNeverFallAndVarietyBeatsRepeating() {
        let same = child((.taught, .you, 1, "numbers"), (.taught, .you, 2, "numbers"), (.taught, .you, 3, "numbers"))
        let varied = child((.taught, .you, 1, "numbers"), (.taught, .you, 2, "letters"), (.taught, .you, 3, "nature"))
        #expect(varied.skills(at: hours(4)).reduce(0, +) > same.skills(at: hours(4)).reduce(0, +))
        #expect(same.skills(at: hours(4)) == same.skills(at: hours(24 * 60)))
        #expect(same.skills(at: hours(2.5)).reduce(0, +) < same.skills(at: hours(3.5)).reduce(0, +))
    }
}

@MainActor struct HomeTests {
    private let start = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date(timeIntervalSinceReferenceDate: 800_000_000))!
    private let onTheEgg = CGPoint(x: 422, y: 241)

    private func home(_ events: [ChildEvent] = [], shared: Bool = true, at hour: Double = 3) -> HomeModel {
        let store = ChildStore(file: URL.temporaryDirectory.appending(path: "\(UUID()).json"))
        var child = Child()
        child.receive(events)
        child.isShared = shared
        store.save(child)
        let date = start.addingTimeInterval(hour * 3600)
        return HomeModel(store: store, now: { date })
    }
    private func event(_ kind: ChildEvent.Kind, _ hour: Double, egg: Int? = nil, _ detail: String? = nil) -> ChildEvent { ChildEvent(kind: kind, who: .partner, date: start.addingTimeInterval(hour * 3600), egg: egg, detail: detail) }

    @Test func gettingStartedComesFirst() {
        #expect(home(shared: false).arrival == .start)
        #expect(home([event(.paired, 0)]).arrival == .choosing)
        #expect(home([event(.paired, 0), event(.chosen, 1, egg: 2)]).arrival == .egg(2))
    }

    @Test func theEggIsYoursOnceBothLikeTheSameOne() {
        let model = home([event(.paired, 0)])
        model.receive(EggChoice(egg: 2, yours: 2, partners: nil))
        #expect(model.arrival == .choosing)
        model.receive(EggChoice(egg: 2, yours: 2, partners: 1))
        #expect(model.arrival == .choosing)
        model.receive(EggChoice(egg: 2, yours: 2, partners: 2))
        #expect(model.arrival == .egg(2) && model.facts.kind == "panda")
    }

    @Test func onlyBothTogetherOpenTheEggAndThenNameTheChild() {
        let model = home([event(.paired, 0), event(.chosen, 1, egg: 3)])
        model.hold(true)
        #expect(model.struck == nil)
        model.partner(touches: CGPoint(x: 10, y: 10))
        #expect(model.struck == nil)
        model.partner(touches: onTheEgg)
        #expect(model.struck != nil && model.arrival == .egg(3) && !model.isNameless)
        model.finishHatching()
        #expect(model.arrival == nil && model.isNameless && model.facts.age == "baby" && !model.facts.asleep)
        model.give(name: "  Mochi  ")
        #expect(model.name == "Mochi" && !model.isNameless && model.facts.name == "Mochi")
    }

    @Test func aNameFromEitherOfYouAnswersForBoth() {
        let model = home([event(.paired, 0), event(.chosen, 1, egg: 3), event(.hatched, 1, "UTC")])
        model.finishHatching()
        #expect(model.isNameless && model.partnersNaming == nil)
        model.receive([event(.named, 2, "Nanu")])
        let answer = model.partnersNaming
        #expect(answer != nil && !model.isNameless && model.name == "Nanu" && model.facts.name == "Nanu")
        // Agreeing without a change still has to reach the other phone.
        model.give(name: "Nanu")
        #expect(model.partnersNaming == answer && model.undelivered.map(\.detail) == ["Nanu"])
    }

    /// Old enough and cared for enough to visit friends. Noon is hour 0 of the tenth day.
    private var raised: [ChildEvent] {
        let care: [ChildEvent.Kind] = [.fed, .bathed, .played, .comforted]
        return [event(.paired, -250), event(.chosen, -249, egg: 2), event(.hatched, -248, TimeZone.current.identifier), event(.named, -247, "Bao")]
            + (0..<48).map { i in ChildEvent(kind: care[i % 4], who: i % 2 == 0 ? .you : .partner, date: start.addingTimeInterval(Double(i - 60) * 3600)) }
    }

    private func friendHome(_ more: [ChildEvent] = [], at hour: Double) -> HomeModel {
        let model = home(raised + more, at: hour)
        model.finishHatching()
        return model
    }

    @Test func aVisitEmptiesTheHouseUntilTheChildIsBack() {
        let model = friendHome(at: 1)
        #expect(model.facts.age == "little" && model.facts.stay.isEmpty && model.facts.away == nil && model.facts.tale == nil)
        _ = model.did("left:dog")
        let sent = model.undelivered.last
        #expect(sent?.kind == .left && model.facts.away?.words == "at Biscuit's" && model.facts.away?.isCalled == false)
        // A second departure while the child is out changes nothing.
        _ = model.did("left:cat")
        #expect(model.undelivered.count { $0.kind == .left } == 1)
        let left = event(.left, 1, "dog:30")
        #expect(friendHome([left], at: 1.4).facts.away?.hasCard == true)
        let back = friendHome([left], at: 1.6)
        #expect(back.facts.away == nil && back.facts.stay == "just" && back.facts.tale?.story == "spoon" && back.facts.tale?.half == false)
        #expect(friendHome([left], at: 2.6).facts.stay.isEmpty)
    }

    @Test func theEarlierOfTwoDeparturesCountsOnBothPhones() {
        let first = event(.left, 1, "cat:20"), second = event(.left, 1.001, "dog:40")
        for events in [[first, second], [second, first]] { #expect(friendHome(events, at: 1.1).facts.away?.friend == "cat") }
        #expect(friendHome([first, second], at: 1.4).facts.away == nil)
    }

    @Test func theBellBringsTheChildHomeWithHalfAStory() {
        let left = event(.left, 1, "dog:30")
        let model = friendHome([left], at: 1.1)
        model.callHome()
        model.callHome()
        #expect(model.undelivered.count { $0.kind == .called } == 1 && model.facts.away?.isCalled == true)
        let called = event(.called, 1.1), home = friendHome([left, called], at: 1.15)
        #expect(home.facts.away == nil && home.facts.tale?.half == true)
        // Told halfway, so the whole story comes after the next visit.
        let next = friendHome([left, called, event(.told, 1.2, "spoon:half"), event(.left, 3, "cat:20")], at: 3.5)
        #expect(next.facts.tale?.story == "spoon" && next.facts.tale?.half == false && next.facts.tale?.ending == nil)
    }

    @Test func aStoryIsWrittenDownOnceAndHeardOnEachPhone() {
        let left = event(.left, 1, "dog:20"), model = friendHome([left], at: 1.5)
        #expect(!model.did("told:spoon:paint").isEmpty)
        #expect(model.did("told:spoon:sorry").isEmpty && model.facts.tale?.ending == "paint" && model.facts.tale?.heard == false)
        model.hearTale()
        #expect(model.facts.tale?.heard == true)
        // The other phone was away. It can still hear the story, with the advice that was given.
        let other = friendHome([left, event(.told, 1.4, "spoon:paint")], at: 5)
        #expect(other.facts.tale?.ending == "paint" && other.facts.tale?.heard == false)
        #expect(friendHome([left, event(.told, 1.4, "spoon:paint"), event(.left, 3, "cat:20")], at: 3.5).facts.tale == nil)
    }

    @Test func smallChildrenAndEveningsStayAtHome() {
        #expect(home([event(.paired, 0), event(.chosen, 0, egg: 3), event(.hatched, 1, TimeZone.current.identifier)]).facts.stay == "small")
        #expect(friendHome(at: 8).facts.stay == "late")
    }

    @Test func signingInAgainLeadsBackToTheHouse() {
        let model = home(shared: false)
        model.receive([event(.paired, 0), event(.chosen, 1, egg: 3), event(.hatched, 2, "UTC")])
        model.share()
        #expect(model.struck != nil && model.undelivered.isEmpty)
        model.finishHatching()
        #expect(model.arrival == nil)
    }

    @Test func careIsRememberedAndAnswersWithWhatGrew() {
        let model = home([event(.paired, 0), event(.chosen, 0, egg: 3), event(.hatched, 1, "UTC")])
        model.finishHatching()
        let grew = model.did("taught:letters")
        #expect(grew.first?.skill == "Language" && (grew.first?.by ?? 0) >= 1)
        #expect(model.undelivered.last?.detail == "letters")
        #expect(model.did("hatched").isEmpty && model.did("nonsense").isEmpty)
        #expect(model.facts.book.lines.last?.words == "Put letters together.")
    }

    @Test func theChildSleepsAtNightAndWakesWhenTouched() {
        let model = home([event(.paired, 0), event(.chosen, 0, egg: 3), event(.hatched, 1, TimeZone.current.identifier)], at: 11)
        model.finishHatching()
        #expect(!model.facts.asleep, "awake for you after hatching")
        #expect(!model.did("slept").isEmpty && model.facts.asleep)
        model.wake()
        #expect(!model.facts.asleep)
    }
}

/// Plays the real stage without a screen.
@MainActor struct StageTests {
    @Test(arguments: Animal.allCases, ["baby", "toddler", "little"]) func everyRoomCanBeDrawn(animal: Animal, age: String) throws {
        let script = try StageScript()
        var facts = HomeModel.Facts()
        (facts.kind, facts.age, facts.name) = (animal.rawValue, age, "Test")
        script.tell(facts.text)
        for room in ["room:hall", "room:kitchen", "room:bath", "room:study", "room:bedroom"] {
            script.activate(room)
            var frame: StageScript.Frame?
            for _ in 0..<120 { frame = script.frame(after: 1.0 / 30) }
            let drawn = try #require(frame)
            #expect(!drawn.play.nodes.isEmpty)
            #expect("room:" + drawn.room.replacing("nursery", with: "bedroom") == room)
        }
        script.activate("book")
        #expect(script.frame(after: 0.1)?.page.nodes.isEmpty == false)
        #expect(script.sprites["page:1"] != nil, "the book")
        #expect(script.problem == nil && !script.spots.isEmpty)
    }

    @Test(arguments: ["chair", "tub", "basin", "bed", "toys", "ball"]) func activitiesEndWithCare(spot: String) throws {
        let script = try StageScript()
        var did: [String] = [], facts = HomeModel.Facts()
        facts.name = "Test"
        script.heard = { what, detail in
            if what == "did" { did.append(detail) }
            return "[]"
        }
        script.tell(facts.text)
        script.activate(spot)
        for i in 1...1800 where did.isEmpty {
            _ = script.frame(after: 1.0 / 30)
            if i % 45 == 0 { script.activate("next") }
        }
        #expect(did.count == 1 && script.problem == nil)
    }

    @Test func aSleepingChildStaysInBed() throws {
        let script = try StageScript()
        var facts = HomeModel.Facts()
        (facts.name, facts.asleep, facts.night) = ("Test", true, 1)
        script.tell(facts.text)
        _ = script.frame(after: 0.1)
        #expect(script.spots.contains { $0.id == "kid" })
        script.activate("room:kitchen")
        for _ in 0..<60 { _ = script.frame(after: 1.0 / 30) }
        script.tell(facts.text)
        #expect(!script.spots.contains { $0.id == "kid" }, "nobody sleeps in the air")
        script.activate("room:bedroom")
        for _ in 0..<60 { _ = script.frame(after: 1.0 / 30) }
        #expect(script.spots.contains { $0.id == "kid" } && script.problem == nil)
    }
}

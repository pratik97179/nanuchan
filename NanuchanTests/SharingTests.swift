import Foundation
import Testing
@testable import Nanuchan

struct SharingTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private func hours(_ count: Double) -> Date { start.addingTimeInterval(count * 3600) }

    /// Sends everything one phone has not delivered, and returns it as the shared history holds it.
    private func send(_ pet: Pet, from account: String) -> [String: SharedEvent] {
        Dictionary(uniqueKeysWithValues: pet.undelivered.map { ($0.id.uuidString, SharedEvent($0, by: account)) })
    }
    private func read(_ history: [String: SharedEvent], on account: String) -> [PetEvent] {
        history.compactMap { $1.event(id: $0, on: account) }
    }

    @Test func twoPhonesApartEndUpWithTheSameMiso() {
        var mine = Pet(), yours = Pet()
        mine.remember(.fed, by: .you, at: hours(0))
        yours.remember(.played, by: .you, at: hours(1))
        mine.remember(.groomed, by: .you, at: hours(2))

        let history = send(mine, from: "a").merging(send(yours, from: "b")) { old, _ in old }
        mine.receive(read(history, on: "a"))
        yours.receive(read(history, on: "b"))

        #expect(mine.events.map(\.id) == yours.events.map(\.id))
        #expect(mine.events.map(\.kind) == [.fed, .played, .groomed])
        #expect(mine.events.map(\.who) == [.you, .partner, .you])
        #expect(yours.events.map(\.who) == [.partner, .you, .partner])
        #expect(mine.character == yours.character)
        #expect(mine.feeling(at: hours(3), bedtime: false) == yours.feeling(at: hours(3), bedtime: false))
    }

    @Test func nothingIsLostOrCountedTwice() throws {
        var pet = Pet()
        pet.remember(.fed, by: .you, at: hours(0))
        let first = read(send(pet, from: "a"), on: "a")
        pet.receive(first)
        pet.receive(first)
        #expect(pet.events.count == 1)
        #expect(pet.undelivered.isEmpty)

        // Care without signal waits, also across a restart.
        pet.remember(.played, by: .you, at: hours(1))
        let restarted = try JSONDecoder().decode(Pet.self, from: JSONEncoder().encode(pet))
        #expect(restarted.undelivered.map(\.kind) == [.played])
    }

    @Test func movingHomeSendsEverythingAgain() {
        var pet = Pet()
        pet.move(into: "mine")
        pet.remember(.fed, by: .you, at: hours(0))
        pet.receive(read(send(pet, from: "a"), on: "a"))
        pet.move(into: "mine")
        #expect(pet.undelivered.isEmpty)
        pet.move(into: "partner's")
        #expect(pet.undelivered.count == 1)
    }

    @Test func strokingAtTheSameTimeCountsOnceEach() {
        var pet = Pet()
        for minute in 0..<6 { pet.remember(.stroked, by: minute.isMultiple(of: 2) ? .you : .partner, at: hours(Double(minute) / 60)) }
        #expect(pet.events.map(\.who) == [.you, .partner])
    }

    @Test func memoryFromBeforeSharingIsKept() throws {
        let old = Data(#"{"events":[{"kind":"fed","who":"you","date":800000000}],"noteAnswered":true}"#.utf8)
        let pet = try JSONDecoder().decode(Pet.self, from: old)
        #expect(pet.events.map(\.kind) == [.fed])
        #expect(pet.undelivered.count == 1)
    }

    @Test func theChosenEggReachesTheOtherPhone() {
        var yours = Pet()
        yours.remember(.chosen, by: .you, at: start, egg: 5)
        #expect(read(send(yours, from: "ann"), on: "ben").first?.egg == 5)
    }

    @Test func unknownEventsAreSkipped() throws {
        let later = try JSONDecoder().decode(SharedEvent.self, from: Data(#"{"kind":"flown","who":"b","at":1}"#.utf8))
        #expect(later.event(id: UUID().uuidString, on: "a") == nil)
    }

    @Test func inviteCodesSurviveBeingTyped() {
        let code = InviteCode.random()
        #expect(InviteCode(typed: code.spoken) == code)
        #expect(InviteCode(typed: code.text.lowercased()) == code)
    }

    @Test(arguments: ["", "ABCD", "ABCDEFGHJ", "ABCD EFG0", "../../ab"])
    func wrongCodesAreRefused(typed: String) {
        #expect(InviteCode(typed: typed) == nil)
    }

    @Test func notesGoBackAndForth() {
        var mine = Pet(), yours = Pet()
        mine.write("Back by eight", at: hours(0))
        let sent = mine.undeliveredNotes.map { ($0.id.uuidString, SharedNote($0, by: "a")) }
        yours.receive(sent.compactMap { $1.note(id: $0, on: "b") })
        mine.receive(sent.compactMap { $1.note(id: $0, on: "a") })
        #expect(mine.undeliveredNotes.isEmpty)
        #expect(mine.waitingNote == nil)
        #expect(yours.waitingNote?.text == "Back by eight")
        yours.write("See you then", at: hours(1))
        #expect(yours.waitingNote == nil)
        #expect(yours.undeliveredNotes.map(\.text) == ["See you then"])
    }

    @Test @MainActor func aPartnerArrives() throws {
        let store = PetStore(file: URL.temporaryDirectory.appending(path: "\(UUID()).json"))
        let noon = try #require(Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: start))
        let model = HomeModel(store: store, now: { noon }, pause: { _ in })
        #expect(model.note == nil && !model.isShared && !model.partnerHere)

        model.share()
        #expect(model.note == nil && !model.noteWaiting.current && !model.partnerHere)
        #expect(model.isShared && model.traces.isEmpty)
        #expect(model.life.current == .egg(nil) && model.arrival == .choosing && model.undelivered.map(\.kind) == [.paired])

        model.receive([PetEvent(kind: .fed, who: .partner, date: noon)], live: true)
        #expect(model.caption.unmarked == "Your partner filled the bowl.")
        #expect(model.mood.current == .happy)
        #expect(model.traces.count == 1)

        model.receive([Note(who: .partner, text: "Hello", date: noon)], live: true)
        #expect(model.noteWaiting.current && model.note?.text == "Hello")

        // Without signal, the next start still knows the real partner.
        let restarted = HomeModel(store: store, now: { noon }, pause: { _ in })
        #expect(restarted.isShared && restarted.note?.text == "Hello" && !restarted.partnerHere)
        restarted.reply("  Hi  ")
        #expect(restarted.undeliveredNotes.map(\.text) == ["Hi"])
        #expect(!restarted.noteWaiting.current)
    }
}

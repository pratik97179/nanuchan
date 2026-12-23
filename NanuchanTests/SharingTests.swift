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
        #expect(pet.noteAnswered)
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
}

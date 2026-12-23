import Foundation
import Testing
@testable import Nanuchan

struct PetTests {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private func hours(_ count: Double) -> Date { start.addingTimeInterval(count * 3600) }
    private func pet(_ events: (PetEvent.Kind, Double)...) -> Pet {
        var pet = Pet()
        for (kind, hour) in events { pet.remember(kind, by: .you, at: hours(hour)) }
        return pet
    }

    @Test func hungerReturnsWithTime() {
        let pet = pet((.played, 0), (.fed, 0))
        #expect(pet.feeling(at: hours(0.2), bedtime: false).mood == .happy)
        #expect(pet.feeling(at: hours(3), bedtime: false).mood == .calm)
        #expect(pet.feeling(at: hours(6), bedtime: false).mood == .hungry)
    }

    @Test func boredomGrowsUntilSomebodyPlays() {
        var pet = pet((.played, 0), (.fed, 13))
        #expect(pet.feeling(at: hours(15), bedtime: false).mood == .curious)
        pet.remember(.fed, by: .you, at: hours(24))
        #expect(pet.feeling(at: hours(26), bedtime: false).mood == .mischievous)
        pet.remember(.played, by: .you, at: hours(26))
        #expect(pet.feeling(at: hours(26.1), bedtime: false).mood == .happy)
    }

    @Test func manyGamesEndInANap() {
        let pet = pet((.fed, 0), (.played, 0.1), (.played, 0.2), (.played, 0.3))
        #expect(pet.feeling(at: hours(0.35), bedtime: false).mood == .happy)
        #expect(pet.feeling(at: hours(0.5), bedtime: false).mood == .sleeping)
        #expect(pet.feeling(at: hours(2.5), bedtime: false).mood != .sleeping)
    }

    @Test func nightBringsSleepUnlessSomebodyIsHere() {
        let pet = pet((.fed, 0))
        #expect(pet.feeling(at: hours(0.1), bedtime: true).mood != .sleeping)
        #expect(pet.feeling(at: hours(0.2), bedtime: true).mood == .sleeping)
    }

    @Test func characterFormsSlowly() {
        var pet = Pet()
        for day in 0..<3 { pet.remember(.played, by: .you, at: hours(Double(day) * 24)) }
        #expect(pet.character.playful < 0.05)
        for day in 3..<60 { pet.remember(.played, by: .you, at: hours(Double(day) * 24)) }
        #expect(pet.character.playful > 0.5)
        #expect(pet.character.cuddly == 0)
    }

    @Test func strokingOverAndOverCountsOnce() {
        #expect(pet((.stroked, 0), (.stroked, 0.05), (.stroked, 0.1), (.stroked, 1)).events.count == 2)
    }

    @Test @MainActor func twoWeeksAwayEndInAWarmWelcome() async {
        let store = PetStore(file: URL.temporaryDirectory.appending(path: "\(UUID()).json"))
        var date = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: start)!
        let before = HomeModel(store: store, now: { date }, pause: { _ in })
        await before.use(.feed)
        before.reply("See you soon")
        before.leave()

        date += 14 * 86400
        let after = HomeModel(store: store, now: { date }, pause: { _ in })
        #expect(after.mood.current == .happy)
        #expect(after.caption.unmarked == "You're back! Miso saw you first.")
        #expect(!after.noteWaiting.current)
        #expect(after.foodLeft == 1)
        date += 30
        after.followClock()
        #expect(after.mood.current == .hungry)
    }

    @Test func memorySurvivesSavingAndDamage() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString), store = PetStore(file: folder.appending(path: "miso.json"))
        #expect(store.load() == Pet())
        var pet = pet((.fed, 0), (.groomed, 1))
        pet.lastVisit = hours(2)
        store.save(pet)
        #expect(store.load() == pet)

        try Data("broken".utf8).write(to: store.file)
        #expect(store.load() == Pet())
        let kept = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(kept.count == 1 && kept[0].contains("unreadable"))
    }
}

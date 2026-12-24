import CoreGraphics
import Foundation
import Testing
@testable import Nanuchan

struct LifeTests {
    private let start = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date(timeIntervalSinceReferenceDate: 800_000_000))!
    private func hours(_ count: Double) -> Date { start.addingTimeInterval(count * 3600) }
    private func pet(_ events: (PetEvent.Kind, Person, Double)...) -> Pet {
        var pet = Pet()
        for (kind, who, hour) in events { pet.remember(kind, by: who, at: hours(hour)) }
        return pet
    }

    @Test func theEggCracksOnceBothHaveWarmedIt() {
        var pet = pet((.fed, .you, -5), (.paired, .you, 0))
        #expect(pet.life(at: hours(-1)) == .grown)
        #expect(pet.life(at: hours(100)) == .egg(.new))
        pet.remember(.warmed, by: .you, at: hours(100))
        #expect(pet.life(at: hours(101)) == .egg(.warm))
        pet.remember(.warmed, by: .partner, at: hours(102))
        #expect(pet.life(at: hours(103)) == .egg(.cracked))
    }

    @Test func theEggNeedsThreeDays() {
        let pet = pet((.paired, .you, 0), (.warmed, .you, 1), (.warmed, .partner, 1))
        #expect(pet.life(at: hours(47)) == .egg(.warm))
        #expect(pet.life(at: hours(49)) == .egg(.cracked))
    }

    @Test func growingUpTakesTimeAndSharedCare() {
        let weeks = 14.0 * 24
        var pet = pet((.paired, .you, 0), (.hatched, .you, 50), (.fed, .you, 51), (.fed, .partner, 52), (.played, .you, 53), (.played, .partner, 54), (.groomed, .you, 55))
        #expect(pet.life(at: hours(60 + weeks)) == .baby)
        pet.remember(.groomed, by: .partner, at: hours(56))
        #expect(pet.life(at: hours(49 + weeks)) == .baby)
        #expect(pet.life(at: hours(51 + weeks)) == .grown)
        #expect(pet.hasJustGrown(at: hours(51 + weeks)))
    }

    /// A home with an egg that is ready to open.
    @MainActor private func readyHome(_ more: [PetEvent] = []) -> HomeModel {
        let store = PetStore(file: URL.temporaryDirectory.appending(path: "\(UUID()).json"))
        var pet = pet((.paired, .you, 0), (.warmed, .you, 1), (.warmed, .partner, 1))
        pet.receive(more)
        store.save(pet)
        let date = hours(50)
        return HomeModel(store: store, now: { date }, pause: { _ in })
    }

    @Test @MainActor func onlyBothTogetherOpenTheEgg() async {
        let model = readyHome()
        model.hold(true)
        #expect(model.hold == .you)
        await model.warm()
        #expect(!model.mustHatch)

        model.partner(touches: CGPoint(x: 10, y: 10))
        #expect(model.hold == .you)
        model.partner(touches: CGPoint(x: 424, y: 220))
        #expect(model.hold == .both)
        await model.warm()
        #expect(model.mustHatch)
        #expect(model.life.current == .egg(.cracked))
        await model.hatch()
        #expect(!model.mustHatch)
        #expect(model.life.current == .baby)
    }

    @Test @MainActor func lettingGoStopsTheWarming() async {
        let store = PetStore(file: URL.temporaryDirectory.appending(path: "\(UUID()).json"))
        store.save(pet((.paired, .you, 0)))
        let date = hours(1)
        var letGo: () -> Void = {}
        let model = HomeModel(store: store, now: { date }, pause: { _ in letGo() })
        letGo = { model.hold(false) }
        model.hold(true)
        await model.warm()
        #expect(model.undelivered.map(\.kind) == [.paired])
    }

    @Test @MainActor func aMissedHatchingIsShownOnce() async {
        let model = readyHome([PetEvent(kind: .hatched, who: .partner, date: hours(49))])
        #expect(model.life.current == .egg(.cracked))
        #expect(model.mustHatch)
        await model.hatch()
        #expect(!model.mustHatch)
        #expect(model.life.current == .baby)
    }

    @Test(arguments: Care.allCases) @MainActor func theEggWantsNoCare(care: Care) async {
        let model = readyHome()
        await model.use(care)
        model.stroke()
        #expect(!model.undelivered.contains { $0.kind.isCare })
        #expect(model.life.current == .egg(.cracked))
    }
}

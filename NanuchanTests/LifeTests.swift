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

    @Test func anEggIsChosenAndThenHatches() {
        var pet = pet((.fed, .you, -5), (.paired, .you, 0))
        #expect(pet.life(at: hours(-1)) == .grown)
        #expect(pet.life(at: hours(1)) == .egg(nil))
        pet.remember(.chosen, by: .partner, at: hours(2), egg: 4)
        #expect(pet.life(at: hours(3)) == .egg(4))
        pet.remember(.hatched, by: .you, at: hours(3))
        #expect(pet.life(at: hours(2.5)) == .egg(4))
        #expect(pet.life(at: hours(3)) == .baby)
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

    private let onTheEgg = CGPoint(x: 422, y: 241)

    @MainActor private func home(_ events: [PetEvent], shared: Bool = true) -> HomeModel {
        let store = PetStore(file: URL.temporaryDirectory.appending(path: "\(UUID()).json"))
        var pet = Pet()
        pet.receive(events)
        pet.isShared = shared
        store.save(pet)
        let date = hours(3)
        return HomeModel(store: store, now: { date }, pause: { _ in })
    }

    private var paired: PetEvent { PetEvent(kind: .paired, who: .you, date: hours(0)) }
    private var chosen: PetEvent { PetEvent(kind: .chosen, who: .partner, date: hours(1), egg: 4) }

    @Test @MainActor func gettingStartedComesFirst() {
        #expect(home([PetEvent(kind: .fed, who: .you, date: hours(-5))], shared: false).arrival == .start)
        #expect(home([paired]).arrival == .choosing)
        #expect(home([paired, chosen]).arrival == .egg(4))
    }

    @Test @MainActor func theEggIsYoursOnceBothLikeTheSameOne() {
        let model = home([paired])
        model.receive(EggChoice(egg: 4, yours: 4, partners: nil))
        #expect(model.arrival == .choosing)
        // Your partner liked an egg that has been turned away since.
        model.receive(EggChoice(egg: 4, yours: 4, partners: 2))
        #expect(model.arrival == .choosing)
        model.receive(EggChoice(egg: 4, yours: 4, partners: 4))
        #expect(model.arrival == .egg(4))
        #expect(model.undelivered.last?.egg == 4)
    }

    @Test @MainActor func aChoiceSeenOnlyByYourPartnerCounts() {
        let model = home([paired])
        model.receive([chosen], live: true)
        #expect(model.arrival == .egg(4))
    }

    @Test @MainActor func onlyBothTogetherOpenTheEgg() {
        let model = home([paired, chosen])
        model.hold(true)
        #expect(model.struck == nil)
        model.partner(touches: CGPoint(x: 10, y: 10))
        #expect(model.struck == nil)
        model.hold(false)
        model.partner(touches: onTheEgg)
        #expect(model.struck == nil)
        model.hold(true)
        #expect(model.struck != nil)
        #expect(model.undelivered.map(\.kind) == [.hatched])
        #expect(model.arrival == .egg(4))
        model.finishHatching()
        #expect(model.arrival == nil && model.life.current == .baby)
        #expect(model.caption.unmarked == "Hello, little one.")
    }

    @Test @MainActor func yourPartnersPhoneMaySeeItOpenFirst() {
        let model = home([paired, chosen])
        model.receive([PetEvent(kind: .hatched, who: .partner, date: hours(3))], live: true)
        #expect(model.struck != nil && model.arrival == .egg(4))
    }

    @Test @MainActor func signingInAgainLeadsBackToTheHouse() {
        let model = home([], shared: false)
        #expect(model.arrival == .start)
        model.receive([paired, chosen, PetEvent(kind: .hatched, who: .partner, date: hours(2))], live: false)
        model.share()
        #expect(model.struck != nil && model.undelivered.isEmpty)
        model.finishHatching()
        #expect(model.arrival == nil)
    }

    @Test @MainActor func aMissedHatchingIsShownOnce() {
        let model = home([paired, chosen, PetEvent(kind: .hatched, who: .partner, date: hours(2))])
        #expect(model.arrival == .egg(4) && model.struck != nil)
        model.finishHatching()
        #expect(model.arrival == nil)
        model.arrive()
        #expect(model.arrival == nil)
    }

    @Test @MainActor func theEggDrawingLoads() throws {
        let shapes = try EggRenderer().shapes
        #expect(shapes.names.count == 7 && shapes.marks.count == 7)
        #expect(shapes.wrap(-1) == 6 && shapes.wrap(7) == 0)
        #expect(EggShapes.turn(from: 0, to: 6, count: 7) == -1)
        #expect(EggShapes.turn(from: 13, to: 1, count: 7) == 2)
    }

    @Test func theShellLeavesOnlyTheCupAndTheCap() throws {
        var shell = ShellBreak(try EggShapes.load())
        shell.advance(to: 0.5)
        #expect(!shell.bits.contains { $0.isLoose && $0.kind != nil })
        shell.advance(to: 1.5)
        #expect(shell.bits.contains { $0.isLoose && $0.kind == .chip })
        #expect(!shell.bits.contains { $0.isLoose && $0.kind == .plate })
        shell.advance(to: 6)
        #expect(Set(shell.bits.filter { !$0.isLoose }.map(\.kind)) == [.cup, .cap])
        #expect(shell.bits.allSatisfy { $0.height < 1 })
        #expect(ShellBreak.cracks(at: -1) == 0 && ShellBreak.cracks(at: 1.95) == 1)
    }
}

import Foundation
import SwiftUI
import Testing
@testable import Nanuchan

struct HomeTests {
    private func time(_ hour: Int, _ minute: Int = 0) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now)!
    }

    private func home(hour: Int) -> HomeModel {
        let date = time(hour)
        return HomeModel(store: emptyStore(), now: { date }, pause: { _ in })
    }

    private func emptyStore() -> PetStore { PetStore(file: URL.temporaryDirectory.appending(path: "\(UUID()).json")) }

    @Test func everyPictureAndMoodLoads() throws {
        _ = try Pictures()
        let miso = try Figure.load("Miso")
        let moods = Mood.allCases.map(\.rawValue)
        #expect(Set(miso.keys) == Set(moods + moods.map { "baby-\($0)" } + ["baby-playing", "baby-walking", "egg-whole", "egg-cracked", "egg-open"]))
    }

    @Test(arguments: [(9, 0.0, 0.0), (19, 0, 1), (23, 1, 1), (2, 1, 0)] as [(Double, Double, Double)])
    func lightFollowsTheHour(hour: Double, night: Double, dusk: Double) {
        #expect(Daylight(hour: hour).night == night)
        #expect(Daylight(hour: hour).dusk == dusk)
    }

    @Test func scrollReachesBackTwentyTwoHours() throws {
        let day = LastDay(now: time(19))
        #expect(day.position(of: time(19)) == 1)
        #expect(abs(try #require(day.position(of: day.latest(hour: 23))) - (1 - 20.0 / 22)) < 0.001)
        #expect(day.position(of: day.latest(hour: 20)) == nil)
        #expect(day.label(at: 1).day == "Now")
    }

    @Test func yourCareCanBeLookedBackAt() async throws {
        var date = time(9)
        let model = HomeModel(store: emptyStore(), now: { date }, pause: { _ in })
        await model.use(.feed)
        date = time(19)
        model.look(at: try #require(model.day.position(of: time(9))))
        #expect(model.foodShown.current)
        #expect(model.caption.unmarked == "You filled the bowl.")
        #expect(!model.letterShown)
        model.look(at: 0.97)
        model.release()
        #expect(model.isNow)
        #expect(!model.foodShown.current)
        #expect(model.mood.current == .hungry)
    }

    @Test(arguments: Care.allCases)
    func careEndsAndLeavesTheRoomTidy(care: Care) async {
        let model = home(hour: 19)
        await model.use(care)
        #expect(model.caring.current == nil)
        #expect(!model.foodShown.current)
        #expect(!model.yarnShown.current)
        #expect(model.mood.current == (care == .bathe ? .calm : .happy))
    }

    @Test(arguments: Care.allCases)
    func careWakesMiso(care: Care) async {
        let model = home(hour: 23)
        #expect(model.mood.current == .sleeping)
        await model.use(care)
        #expect(model.mood.current == (care == .bathe ? .calm : .happy))
    }

    @Test func touchWakesMisoAndNightBringsSleepBack() {
        var date = time(23)
        let model = HomeModel(store: emptyStore(), now: { date }, pause: { _ in })
        model.stroke()
        #expect(model.mood.current == .happy)
        model.followClock()
        #expect(model.mood.current == .happy)
        date += 601
        model.followClock()
        #expect(model.mood.current == .sleeping)
        model.touch()
        // Awake again, and nobody has fed Miso yet.
        #expect(model.mood.current == .hungry)
    }

    @Test func emptyReplyKeepsTheNote() {
        let model = home(hour: 19)
        model.receive([Note(who: .partner, text: "Back by eight", date: time(18))], live: false)
        model.reply("  ")
        #expect(model.noteWaiting.current)
        model.reply("Home by seven")
        #expect(!model.noteWaiting.current)
    }

    @Test func brokenPathIsRefused() {
        #expect(Path(vector: "M0 0L10") == nil)
        #expect(Path(vector: "M0 0L10 10Z") != nil)
    }
}

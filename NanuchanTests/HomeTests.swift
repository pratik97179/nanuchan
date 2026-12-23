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
        return HomeModel(now: { date }, pause: { _ in })
    }

    @Test func everyPictureAndMoodLoads() throws {
        _ = try Pictures()
        let miso = try Figure.load("Miso")
        #expect(Set(miso.keys) == Set(Mood.allCases.map(\.rawValue)))
    }

    @Test(arguments: [(9, 0.0, 0.0), (19, 0, 1), (23, 1, 1), (2, 1, 0)] as [(Double, Double, Double)])
    func lightFollowsTheHour(hour: Double, night: Double, dusk: Double) {
        #expect(Daylight(hour: hour).night == night)
        #expect(Daylight(hour: hour).dusk == dusk)
    }

    @Test func scrollReachesBackTwentyTwoHours() throws {
        let day = LastDay(now: time(19))
        #expect(day.position(ofHour: 19) == 1)
        #expect(abs(try #require(day.position(ofHour: 23)) - (1 - 20.0 / 22)) < 0.001)
        #expect(day.position(ofHour: 20) == nil)
        #expect(day.label(at: 1).day == "Now")
    }

    @Test func lookingBackShowsTheMomentAndComesHome() throws {
        let model = home(hour: 19)
        let breakfast = try #require(model.day.position(ofHour: 7))
        model.look(at: breakfast)
        #expect(model.foodShown.current)
        #expect(model.caption.contains("Breakfast"))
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
        let model = HomeModel(now: { date }, pause: { _ in })
        model.stroke()
        #expect(model.mood.current == .happy)
        model.followClock()
        #expect(model.mood.current == .happy)
        date += 601
        model.followClock()
        #expect(model.mood.current == .sleeping)
        model.touch()
        #expect(model.mood.current == .happy)
    }

    @Test func emptyReplyKeepsTheNote() {
        let model = home(hour: 19)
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

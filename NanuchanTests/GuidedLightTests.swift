import CoreGraphics
import Foundation
import Testing
@testable import Nanuchan

struct GuidedLightTests {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private let rest = CGPoint(x: 548, y: 196)

    /// Follows a finger that crosses the house in a second, and returns how far the light moves in each frame.
    private func steps(arrivals: [(sent: Double, arrives: Double)]) -> [Double] {
        var light = GuidedLight(), waiting = arrivals[...], places: [CGPoint] = []
        for frame in 0..<120 {
            let time = Double(frame) / 60
            while let next = waiting.first, next.arrives <= time {
                light.follow(CGPoint(x: 100 + 600 * next.sent, y: 200), at: start.addingTimeInterval(next.arrives))
                waiting.removeFirst()
            }
            if light.finger != nil { places.append(light.place(at: start.addingTimeInterval(time))) }
        }
        return zip(places, places.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }
    }

    @Test func neverJumpsWhenTouchesArriveUnevenly() {
        // The finger moves 10 points in a frame. The network holds four touches back, then delivers them all at once.
        let sent = stride(from: 0, through: 1, by: 0.05).map { $0 }
        let late = steps(arrivals: sent.map { ($0, (0.3..<0.5).contains($0) ? 0.55 : $0 + 0.05) })
        #expect(late.max()! < 30)
        // It neither turns back nor stands still while the finger keeps moving evenly.
        let even = steps(arrivals: sent.map { ($0, $0 + 0.05) })
        #expect(even[12..<58].allSatisfy { (6...14).contains($0) })
    }

    @Test func arrivesWhereTheFingerStops() {
        var light = GuidedLight()
        light.follow(CGPoint(x: 100, y: 100), at: start)
        #expect(light.place(at: start) == CGPoint(x: 100, y: 100))
        light.follow(CGPoint(x: 300, y: 200), at: start.addingTimeInterval(0.05))
        let place = light.place(at: start.addingTimeInterval(0.6), resting: rest)
        #expect(hypot(place.x - 300, place.y - 200) < 1)
    }

    @Test func leavesAndReturnsToItsRest() {
        var light = GuidedLight()
        #expect(light.place(at: start, resting: rest) == rest)
        light.follow(CGPoint(x: 100, y: 100), at: start)
        #expect(light.place(at: start, resting: rest) == rest)
        light.follow(nil, at: start.addingTimeInterval(1))
        let place = light.place(at: start.addingTimeInterval(2), resting: rest)
        #expect(hypot(place.x - rest.x, place.y - rest.y) < 1)
    }
}

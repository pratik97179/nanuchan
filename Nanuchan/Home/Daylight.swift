import SwiftUI

/// The light in the garden at an hour of the day, from 0 to 24.
nonisolated struct Daylight: Equatable {
    let hour: Double

    /// 0 by day, 1 in full night.
    var night: Double { max(1 - Self.ramp(3.6, 6.5, hour), Self.ramp(19.5, 21.5, hour)) }
    /// 0 in the morning, 1 at dusk.
    var dusk: Double { Self.ramp(12.4, 17.2, hour) }
    var isBedtime: Bool { hour < 5.4 || hour >= 21.5 }

    /// The painted sky: night, first light, midday, dusk, and night again.
    var sky: Color {
        let stops: [(hour: Double, color: [Double])] = [
            (3.6, [44, 62, 118]), (6.24, [255, 190, 160]), (8.44, [150, 202, 226]), (13.7, [150, 202, 226]),
            (18.1, [240, 150, 160]), (19.5, [240, 150, 160]), (21.5, [44, 62, 118]),
        ]
        guard let next = stops.firstIndex(where: { $0.hour > hour }), next > 0 else { return Self.color(stops[0].color) }
        let from = stops[next - 1], to = stops[next], p = (hour - from.hour) / (to.hour - from.hour)
        return Self.color(zip(from.color, to.color).map { $0 + ($1 - $0) * p })
    }

    private static func color(_ c: [Double]) -> Color { Color(.sRGB, red: c[0] / 255, green: c[1] / 255, blue: c[2] / 255) }

    private static func ramp(_ from: Double, _ to: Double, _ value: Double) -> Double {
        let p = min(1, max(0, (value - from) / (to - from)))
        return p * p * (3 - 2 * p)
    }
}

/// The last day, which the painted scroll looks back through. Position 0 is 22 hours ago and 1 is now.
nonisolated struct LastDay {
    static let hours = 22.0
    let now: Date
    var calendar = Calendar.current

    func date(at position: Double) -> Date { now.addingTimeInterval(-(1 - position) * Self.hours * 3600) }

    func daylight(at position: Double) -> Daylight { Daylight(hour: hour(of: date(at: position))) }

    func hour(of date: Date) -> Double {
        let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
        return Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60 + Double(parts.second ?? 0) / 3600
    }

    /// Where a date lies on the scroll, or nil if it is not on it.
    func position(of date: Date) -> Double? {
        let position = 1 - now.timeIntervalSince(date) / (Self.hours * 3600)
        return (0...1).contains(position) ? position : nil
    }

    /// The latest time the clock passed an hour.
    func latest(hour: Double) -> Date {
        now.addingTimeInterval(-(self.hour(of: now) - hour + 24).truncatingRemainder(dividingBy: 24) * 3600)
    }

    func label(at position: Double) -> (day: String, time: String) {
        let format = Date.FormatStyle(date: .omitted, time: .shortened, locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone)
        if position > 0.985 { return ("Now", now.formatted(format).lowercased()) }
        let date = date(at: position), hour = hour(of: date)
        let halfHour = Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 1800).rounded() * 1800)
        let day = if calendar.isDate(date, inSameDayAs: now) {
            hour < 5 ? "Last night" : hour < 12 ? "This morning" : "Today"
        } else {
            hour >= 18 ? "Last night" : "Yesterday"
        }
        return (day, halfHour.formatted(format).lowercased())
    }
}

import Foundation

/// One visit to a friend. Both phones work it out from the same events, so they agree on when the child is home.
nonisolated struct Outing: Equatable, Sendable {
    let id: UUID, friend: Animal, start: Date, planned: Date
    /// When one of you rang the bell.
    var called: Date?

    /// The way home takes a moment after the bell.
    var end: Date { called.map { min($0.addingTimeInterval(40), planned) } ?? planned }
    /// The bell ends a visit in the middle, so only half of a story comes home.
    var isCutShort: Bool { end < planned }
}

/// What the child has to tell after a visit.
nonisolated struct Tale: Equatable, Sendable {
    /// In the order in which they happen. Each has its scenes in `stories.js`.
    static let all = ["spoon"]
    static func title(_ story: String) -> String { ["spoon": "The borrowed spoon"][story] ?? "A story" }

    let outing: UUID, story: String, friend: Animal, isHalf: Bool
    /// The advice you gave, once one of you has heard it.
    let ending: String?
}

nonisolated enum StayReason: String, Sendable { case small, asleep, late, just }

extension Child {
    /// Oldest first. Of two departures at the same time the earlier one counts.
    var outings: [Outing] {
        var list: [Outing] = []
        for event in events {
            switch event.kind {
            case .left:
                let parts = event.detail?.split(separator: ":") ?? []
                guard parts.count == 2, let friend = Animal(rawValue: String(parts[0])), let minutes = Int(parts[1]), (1...240).contains(minutes) else { continue }
                if let last = list.last, event.date < last.end { continue }
                list.append(Outing(id: event.id, friend: friend, start: event.date, planned: event.date.addingTimeInterval(Double(minutes) * 60)))
            case .called:
                if let last = list.last, last.called == nil, event.date < last.end { list[list.count - 1].called = event.date }
            default: break
            }
        }
        return list
    }

    /// The visit the child is on right now.
    func outing(at now: Date) -> Outing? { outings.last.flatMap { $0.start <= now && now < $0.end ? $0 : nil } }

    /// Why the child cannot visit a friend now, or nil if it can. It is home again before the evening.
    func reasonToStay(at now: Date) -> StayReason? {
        guard age(at: now) >= .little else { return .small }
        guard (8..<19).contains(calendar.component(.hour, from: now)) else { return .late }
        guard outings.last.map({ now.timeIntervalSince($0.end) > 3600 }) ?? true else { return .just }
        return nil
    }

    /// The story of the latest visit. A story that was only half told comes again after the next one.
    func tale(at now: Date) -> Tale? {
        guard let outing = outings.last, outing.end <= now else { return nil }
        let told = events.filter { $0.kind == .told }.compactMap { event -> (story: String, ending: String, date: Date)? in
            let parts = event.detail?.split(separator: ":").map(String.init) ?? []
            return parts.count == 2 ? (parts[0], parts[1], event.date) : nil
        }
        let known = Set(told.filter { $0.date < outing.end && $0.ending != "half" }.map(\.story))
        guard let story = Tale.all.first(where: { !known.contains($0) }) else { return nil }
        return Tale(outing: outing.id, story: story, friend: outing.friend, isHalf: outing.isCutShort, ending: told.first { $0.story == story && $0.date >= outing.end }?.ending)
    }
}

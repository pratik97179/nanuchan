import Foundation

/// An event as it lies in the shared history. There, people are known by account, because "you" is somebody else on each phone.
nonisolated struct SharedEvent: Codable, Equatable, Sendable {
    let kind: String
    let who: String
    /// Milliseconds since 1970.
    let at: Int

    /// Only your own events are ever sent.
    init(_ event: PetEvent, by account: String) {
        kind = event.kind.rawValue
        who = account
        at = Int((event.date.timeIntervalSince1970 * 1000).rounded())
    }

    /// Nil for anything this version of the app does not understand.
    func event(id: String, on account: String) -> PetEvent? {
        guard let id = UUID(uuidString: id), let kind = PetEvent.Kind(rawValue: kind) else { return nil }
        return PetEvent(id: id, kind: kind, who: who == account ? .you : .partner, date: Date(timeIntervalSince1970: Double(at) / 1000))
    }
}

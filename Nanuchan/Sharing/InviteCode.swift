/// What one person reads out and the other types in to share one child.
nonisolated struct InviteCode: Equatable, Sendable {
    static let length = 8
    /// Without 0, O, 1, I and L, which are easily mixed up.
    private static let letters = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789")

    let text: String

    static func random() -> InviteCode {
        // The system generator is cryptographically secure, so codes cannot be predicted.
        var generator = SystemRandomNumberGenerator()
        return InviteCode(text: String((0..<length).map { _ in letters.randomElement(using: &generator)! }))
    }

    /// Accepts lower case, spaces and dashes. Nil if this cannot be a code.
    init?(typed: String) {
        let text = typed.uppercased().filter { !$0.isWhitespace && $0 != "-" }
        guard text.count == Self.length, text.allSatisfy(Self.letters.contains) else { return nil }
        self.text = text
    }

    private init(text: String) { self.text = text }

    /// In two halves, easier to read out.
    var spoken: String { "\(text.prefix(4)) \(text.suffix(4))" }
}

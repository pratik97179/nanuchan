import SwiftUI

extension Path {
    /// Reads path text made of absolute M, L, C, Q and Z commands. Returns nil if the text is malformed.
    nonisolated init?(vector text: String) {
        self.init()
        var command: Character = " "
        var numbers: [Double] = []
        var digits = ""

        func point(_ i: Int) -> CGPoint { CGPoint(x: numbers[i], y: numbers[i + 1]) }

        /// Takes the number just read, and draws once the command has all it needs.
        func endNumber() -> Bool {
            guard !digits.isEmpty else { return true }
            guard let value = Double(digits) else { return false }
            numbers.append(value)
            digits = ""
            switch (command, numbers.count) {
            case ("M", 2): move(to: point(0))
            case ("L", 2): addLine(to: point(0))
            case ("Q", 4): addQuadCurve(to: point(2), control: point(0))
            case ("C", 6): addCurve(to: point(4), control1: point(0), control2: point(2))
            case ("M", _), ("L", _), ("Q", _), ("C", _): return true
            default: return false
            }
            numbers.removeAll(keepingCapacity: true)
            return true
        }

        for character in text {
            if character.isLetter {
                guard endNumber(), numbers.isEmpty, "MLCQZ".contains(character) else { return nil }
                command = character
                if command == "Z" { closeSubpath() }
            } else if character == " " {
                guard endNumber() else { return nil }
            } else {
                digits.append(character)
            }
        }
        guard endNumber() else { return nil }
        guard numbers.isEmpty else { return nil }
    }
}

extension Color {
    /// A colour written as #RRGGBB.
    nonisolated init(hex: String) {
        let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
        self.init(
            .sRGB,
            red: Double(value >> 16 & 0xFF) / 255,
            green: Double(value >> 8 & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

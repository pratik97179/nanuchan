import JavaScriptCore
import Observation
import os
import SwiftUI

/// Runs the drawing code. The designs were made with it, so the app shows exactly what was designed.
final class StageScript {
    enum LoadError: Error { case missingFile(String), broken(String) }

    /// One picture, in the coordinates of a room: 1688 x 780.
    struct Frame {
        var room = "bedroom", zoom = 1.0, x = 844.0, y = 390.0
        /// 1 with the lamps out.
        var dark = 0.0
        /// 1 in the middle of a cut from one room to another.
        var cut = 0.0
        var play = Picture(), top = Picture(), page = Picture()
    }

    struct Spot: Decodable, Identifiable, Equatable { let id: String, words: String, x: Double, y: Double, w: Double, h: Double }

    static let files = ["room", "craft", "house", "rig", "widgets", "kit", "poses", "people", "words", "outside", "places", "live", "acts", "things", "book", "stories"]
    private static let log = Logger(subsystem: "com.pratik97179.nanuchan", category: "stage")

    let sprites = SpriteShop()
    /// Hears what happened on the stage, and may answer.
    var heard: (_ what: String, _ detail: String) -> String = { _, _ in "" }
    /// Says whether the picture of a room is there.
    var hasRoom: (String) -> Bool = { _ in true }
    private(set) var problem: String?

    private let context: JSContext
    private let shared: PictureReader.Shared
    private let calls: [String: JSValue]

    init(bundle: Bundle = .main) throws {
        guard let context = JSContext() else { throw LoadError.broken("no script engine") }
        self.context = context
        var failure: String?
        context.exceptionHandler = { _, error in failure = failure ?? error.map { "\($0) line \($0.objectForKeyedSubscript("line")?.toString() ?? "?")" } }
        let code = try Self.files.map { name in
            guard let url = bundle.url(forResource: name, withExtension: "js") else { throw LoadError.missingFile(name) }
            return try String(contentsOf: url, encoding: .utf8)
        }.joined(separator: "\n")
        context.evaluateScript("var hear = null, has = null; const native = { emit: (a, b) => hear(a, b), ready: a => has(a) };\n" + code + "\nvar STAGE = { frame, news, finger, art, defs, spots, activate, followPartner };")
        if let failure { throw LoadError.broken(failure) }
        let stage = context.objectForKeyedSubscript("STAGE")!
        calls = Dictionary(uniqueKeysWithValues: ["frame", "news", "finger", "art", "defs", "spots", "activate", "followPartner"].map { ($0, stage.objectForKeyedSubscript($0)!) })
        shared = PictureReader.Shared(calls["defs"]!.call(withArguments: [])!.toString())
        context.exceptionHandler = { [weak self] _, error in
            let words = error.map { "\($0) line \($0.objectForKeyedSubscript("line")?.toString() ?? "?")" } ?? "unknown"
            Self.log.error("The drawing code failed: \(words, privacy: .public)")
            MainActor.assumeIsolated { self?.problem = words }
        }
        let hear: @convention(block) (String, String) -> String = { [weak self] what, detail in MainActor.assumeIsolated { self?.heard(what, detail) ?? "" } }
        let has: @convention(block) (String) -> Bool = { [weak self] room in MainActor.assumeIsolated { self?.hasRoom(room) ?? true } }
        context.setObject(hear, forKeyedSubscript: "hear" as NSString)
        context.setObject(has, forKeyedSubscript: "has" as NSString)
        sprites.drawing = { [weak self] name in self?.drawing(name) }
    }

    private func drawing(_ name: String) -> Picture? {
        guard let text = calls["art"]!.call(withArguments: [name])?.toString(), !text.isEmpty else { return nil }
        return PictureReader.picture(text, shared: shared)
    }

    func tell(_ facts: String) { calls["news"]!.call(withArguments: [facts]) }
    /// A finger on this phone comes in screen coordinates (1688 x 780), your partner's in the room's.
    func finger(_ who: Person, at point: CGPoint, isDown: Bool) { calls["finger"]!.call(withArguments: [who == .you ? "me" : "two", point.x, point.y, isDown, who == .partner]) }
    func follow(room: String, act: String) { calls["followPartner"]!.call(withArguments: [room, act]) }
    func activate(_ id: String) { calls["activate"]!.call(withArguments: [id]) }
    var spots: [Spot] { (calls["spots"]!.call(withArguments: [])?.toString()).flatMap { try? JSONDecoder().decode([Spot].self, from: Data($0.utf8)) } ?? [] }

    /// Lets time pass and draws the next picture.
    func frame(after seconds: Double) -> Frame? {
        guard let result = calls["frame"]!.call(withArguments: [seconds]), result.isArray else { return nil }
        func number(_ i: Int) -> Double { result.atIndex(i).toDouble() }
        func picture(_ i: Int) -> Picture {
            let text = result.atIndex(i).toString() ?? ""
            return text.isEmpty ? Picture() : PictureReader.picture(text, shared: shared)
        }
        return Frame(room: result.atIndex(0).toString(), zoom: number(1), x: number(2), y: number(3), dark: number(4), cut: number(5), play: picture(6), top: picture(7), page: picture(8))
    }
}

/// The still part of each room. A few are kept ready; more would fill the memory.
@Observable
final class RoomShop {
    private var ready: [String: Image] = [:]
    @ObservationIgnored private var recent: [String] = []
    @ObservationIgnored private var loading: Set<String> = []

    subscript(_ room: String, _ phase: String) -> Image? { ready["\(room)-\(phase)"] }

    /// Starts loading if needed, and says whether day and night are both there.
    func has(_ room: String) -> Bool {
        let names = ["\(room)-day", "\(room)-night"], missing = names.filter { ready[$0] == nil }
        if missing.isEmpty {
            recent.removeAll { $0 == room }
            recent.append(room)
            return true
        }
        for name in missing where loading.insert(name).inserted {
            Task {
                let picture = await Self.load(name)
                loading.remove(name)
                guard let picture else { return }
                ready[name] = Image(uiImage: picture)
                recent.removeAll { $0 == room }
                recent.append(room)
                while recent.count > 3 {
                    let old = recent.removeFirst()
                    ready["\(old)-day"] = nil
                    ready["\(old)-night"] = nil
                }
            }
        }
        return false
    }

    @concurrent nonisolated private static func load(_ name: String) async -> UIImage? {
        guard let url = Bundle.main.url(forResource: "room-\(name)", withExtension: "webp"), let picture = UIImage(contentsOfFile: url.path) else { return nil }
        return await picture.byPreparingForDisplay()
    }
}

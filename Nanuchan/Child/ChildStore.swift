import Foundation
import os

/// Keeps the child's memory in one file on the phone.
nonisolated struct ChildStore: Sendable {
    enum LoadError: Error { case missingFile(String) }

    let file: URL
    private static let log = Logger(subsystem: "com.pratik97179.nanuchan", category: "memory")

    static let onPhone = ChildStore(file: URL.applicationSupportDirectory.appending(path: "child.json"))

    func load() -> Child {
        guard FileManager.default.fileExists(atPath: file.path) else { return Child() }
        do {
            return try JSONDecoder().decode(Child.self, from: Data(contentsOf: file))
        } catch {
            // Put the unreadable file aside, so saving does not destroy what may still be rescued.
            Self.log.error("Could not read the memory: \(error)")
            let aside = file.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date.now.timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: file, to: aside)
            return Child()
        }
    }

    func save(_ child: Child) {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(child).write(to: file, options: .atomic)
        } catch {
            Self.log.error("Could not save the memory: \(error)")
        }
    }
}

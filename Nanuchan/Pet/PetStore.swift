import Foundation
import os

/// Keeps Miso's memory in one file on the phone.
nonisolated struct PetStore: Sendable {
    let file: URL
    private static let log = Logger(subsystem: "com.pratik97179.nanuchan", category: "memory")

    static let onPhone = PetStore(file: URL.applicationSupportDirectory.appending(path: "miso.json"))

    func load() -> Pet {
        guard FileManager.default.fileExists(atPath: file.path) else { return Pet() }
        do {
            return try JSONDecoder().decode(Pet.self, from: Data(contentsOf: file))
        } catch {
            // Put the unreadable file aside, so saving does not destroy what may still be rescued.
            Self.log.error("Could not read the memory: \(error)")
            let aside = file.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date.now.timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: file, to: aside)
            return Pet()
        }
    }

    func save(_ pet: Pet) {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(pet).write(to: file, options: .atomic)
        } catch {
            Self.log.error("Could not save the memory: \(error)")
        }
    }
}

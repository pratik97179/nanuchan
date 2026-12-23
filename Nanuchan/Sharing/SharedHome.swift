import FirebaseAuth
import FirebaseCore
@preconcurrency import FirebaseDatabase
import Foundation
import Observation
import os

/// The connection to the history two people share. Without one, Miso lives on this phone alone.
@Observable
final class SharedHome {
    enum Problem: Error {
        /// The app was built without a Firebase project.
        case unavailable
        /// The code is mistyped, used or older than a day.
        case wrongCode
        /// Two people already share this Miso.
        case full
    }

    /// Whether the shared history has been read and is being followed.
    private(set) var isOpen = false

    @ObservationIgnored private var receive: ([PetEvent]) -> Void = { _ in }
    @ObservationIgnored private var couple: String?
    @ObservationIgnored private var sending: Set<UUID> = []
    private static let log = Logger(subsystem: "com.pratik97179.nanuchan", category: "sharing")

    /// Reopens the shared home if this phone belongs to one. Creates no account.
    func start(receive: @escaping ([PetEvent]) -> Void) {
        self.receive = receive
        guard Self.configure(), let account = Auth.auth().currentUser?.uid else { return }
        follow(account)
    }

    // MARK: Pairing

    /// Makes a code for your partner, and a shared home if you have none yet.
    func invite() async throws -> InviteCode {
        let account = try await signIn(), root = Database.database().reference()
        let couple: String
        if let own = try await root.child("users/\(account)/couple").getData().value as? String {
            couple = own
        } else {
            couple = root.child("couples").childByAutoId().key!
            try await root.child("couples/\(couple)/members/first").setValue(account)
            try await root.child("users/\(account)/couple").setValue(couple)
        }
        let code = InviteCode.random()
        try await root.child("invites/\(code.text)").setValue(["couple": couple, "created": ServerValue.timestamp()] as [String: Any])
        follow(account)
        return code
    }

    func join(with code: InviteCode) async throws {
        let account = try await signIn(), root = Database.database().reference()
        // The database compares this with the invite before it lets you in.
        try await root.child("users/\(account)/joining").setValue(code.text)
        guard let couple = try? await root.child("invites/\(code.text)/couple").getData().value as? String else { throw Problem.wrongCode }
        do {
            try await root.child("couples/\(couple)/members/second").setValue(account)
        } catch {
            // The other place is free if the person who made this home has left it.
            do { try await root.child("couples/\(couple)/members/first").setValue(account) } catch { throw Problem.full }
        }
        try await root.child("users/\(account)/couple").setValue(couple)
        // Used up. If this fails, the code still expires by itself.
        _ = try? await root.child("invites/\(code.text)").removeValue()
        _ = try? await root.child("users/\(account)/joining").removeValue()
        follow(account)
    }

    private func signIn() async throws -> String {
        guard Self.configure() else { throw Problem.unavailable }
        if let user = Auth.auth().currentUser { return user.uid }
        return try await Auth.auth().signInAnonymously().user.uid
    }

    private static func configure() -> Bool {
        if FirebaseApp.app() != nil { return true }
        guard Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist") != nil else { return false }
        FirebaseApp.configure()
        return true
    }

    // MARK: The shared history

    private func follow(_ account: String) {
        // Answers as soon as there is a connection, however long that takes.
        Database.database().reference().child("users/\(account)/couple").observeSingleEvent(of: .value) { [weak self] snapshot in
            let couple = snapshot.value as? String
            MainActor.assumeIsolated {
                guard let self, let couple, couple != self.couple else { return }
                self.couple = couple
                self.open(couple, as: account)
            }
        }
    }

    private func open(_ couple: String, as account: String) {
        let events = Database.database().reference().child("couples/\(couple)/events")
        events.observeSingleEvent(of: .value) { [weak self] snapshot in
            let history = snapshot.children.compactMap { ($0 as? DataSnapshot).flatMap { Self.event($0, on: account) } }
            MainActor.assumeIsolated {
                guard let self, self.couple == couple else { return }
                self.receive(history)
                self.isOpen = true
            }
            // Your own events also show up here before the database has accepted them, so only your partner's count.
            events.observe(.childAdded) { snapshot in
                guard let event = Self.event(snapshot, on: account), event.who == .partner else { return }
                MainActor.assumeIsolated { if let self, self.couple == couple { self.receive([event]) } }
            }
        }
    }

    /// Sends your care. Without signal it waits, and an event counts as delivered only once the database has accepted it.
    func send(_ events: [PetEvent]) {
        guard let couple, let account = Auth.auth().currentUser?.uid else { return }
        for event in events where sending.insert(event.id).inserted {
            let shared = SharedEvent(event, by: account)
            Task {
                defer { sending.remove(event.id) }
                do {
                    try await Database.database().reference().child("couples/\(couple)/events/\(event.id.uuidString)")
                        .setValue(["kind": shared.kind, "who": shared.who, "at": shared.at] as [String: Any])
                    receive([event])
                } catch {
                    // Stays undelivered and is tried again with the next care or the next start.
                    Self.log.error("Could not share an event: \(error)")
                }
            }
        }
    }

    nonisolated private static func event(_ snapshot: DataSnapshot, on account: String) -> PetEvent? {
        (try? snapshot.data(as: SharedEvent.self))?.event(id: snapshot.key, on: account)
    }
}

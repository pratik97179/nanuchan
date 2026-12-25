import FirebaseAuth
import FirebaseCore
@preconcurrency import FirebaseDatabase
import GoogleSignIn
import Observation
import os
import UIKit

/// The connection to the history two people share. Without one, the child lives on this phone alone.
@Observable
final class SharedHome {
    enum Problem: Error {
        /// The app was built without a Firebase project.
        case unavailable
        /// The code is mistyped, used or older than a day.
        case wrongCode
        case ownCode
        /// Two people already share this home.
        case full
    }

    nonisolated enum News: Sendable {
        /// Comes first, with a name that stays the same for this home.
        case opened(String)
        /// Both of you belong to this home.
        case together
        /// Live means it happened after this phone opened the home.
        case care([ChildEvent], live: Bool), notes([Note], live: Bool)
        case here(Bool), touch(CGPoint?)
        case choice(EggChoice)
        /// Your partner went to a room or began something there.
        case scene(room: String, act: String)
    }

    /// Whether the shared history has been read and is being followed.
    private(set) var isOpen = false
    private(set) var isSignedIn = false

    @ObservationIgnored private var tell: (News) -> Void = { _ in }
    @ObservationIgnored private var isHere = false
    @ObservationIgnored private var isPartnerHere = false
    @ObservationIgnored private var lastTouch = Date.distantPast
    @ObservationIgnored private var nextTouch: Task<Void, Never>?
    @ObservationIgnored private var couple: String?
    @ObservationIgnored private var sending: Set<UUID> = []
    private static let log = Logger(subsystem: "com.pratik97179.nanuchan", category: "sharing")

    /// Reopens the shared home if this phone belongs to one. Creates no account.
    func start(tell: @escaping (News) -> Void) {
        self.tell = tell
        guard Self.configure(), let account = Auth.auth().currentUser?.uid else { return }
        isSignedIn = true
        follow(account)
    }

    // MARK: Pairing

    /// Goes straight to the shared home if your account already has one with your partner in it.
    func enter() async throws {
        let account = try await signIn()
        if let own = try await home(of: account), await members(of: own) == 2 { follow(account) }
    }

    /// Makes a code for your partner, and a shared home if you have none yet. Nil if your partner is already in.
    /// Choosing together starts from the egg you liked.
    func invite(liking egg: Int) async throws -> InviteCode? {
        let account = try await signIn(), root = Database.database().reference()
        let couple: String
        if let own = try await home(of: account), let members = await members(of: own) {
            couple = own
            follow(account)
            if members == 2 { return nil }
        } else {
            couple = root.child("couples").childByAutoId().key!
            try await root.child("couples/\(couple)/members/first").setValue(account)
            try await root.child("users/\(account)/couple").setValue(couple)
            follow(account)
        }
        try await root.child("couples/\(couple)/child/choosing/turn").setValue(["egg": egg, "who": account] as [String: Any])
        let code = InviteCode.random()
        try await root.child("invites/\(code.text)").setValue(["couple": couple, "created": ServerValue.timestamp()] as [String: Any])
        return code
    }

    func join(with code: InviteCode) async throws {
        let account = try await signIn(), root = Database.database().reference()
        let own = try await home(of: account)
        // Signed in again after changing phones: your partner is still there.
        if let own, await members(of: own) == 2 { return follow(account) }
        // The database compares this with the invite before it lets you in.
        try await root.child("users/\(account)/joining").setValue(code.text)
        guard let couple = try? await root.child("invites/\(code.text)/couple").getData().value as? String else { throw Problem.wrongCode }
        guard couple != own else { throw Problem.ownCode }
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
        if let own { _ = try? await root.child("couples/\(own)/members/first").removeValue() }
        follow(account)
    }

    private func home(of account: String) async throws -> String? {
        try await Database.database().reference().child("users/\(account)/couple").getData().value as? String
    }

    /// Nil if you do not belong to this home any more.
    private func members(of couple: String) async -> Int? {
        try? await Int(Database.database().reference().child("couples/\(couple)/members").getData().childrenCount)
    }

    private func signIn() async throws -> String {
        guard Self.configure() else { throw Problem.unavailable }
        if let user = Auth.auth().currentUser { return user.uid }
        // Google stops the app if its way back into the app is missing, so check first.
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
        let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        guard let client = FirebaseApp.app()?.options.clientID, schemes.contains(client.split(separator: ".").reversed().joined(separator: ".")),
              let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first, let screen = window.rootViewController
        else { throw Problem.unavailable }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: client)
        let google = try await GIDSignIn.sharedInstance.signIn(withPresenting: screen).user
        guard let token = google.idToken?.tokenString else { throw Problem.unavailable }
        let credential = GoogleAuthProvider.credential(withIDToken: token, accessToken: google.accessToken.tokenString)
        let account = try await Auth.auth().signIn(with: credential).user.uid
        isSignedIn = true
        return account
    }

    /// Leaves the account but not the home: signing in again leads straight back. Returns whether it worked.
    func logOut() -> Bool {
        // Your partner sees you go, which only the account itself may tell them.
        nextTouch?.cancel()
        mine("touch")?.removeValue()
        mine("here")?.removeValue()
        do { try Auth.auth().signOut() } catch {
            Self.log.error("Could not log out: \(error)")
            announce()
            return false
        }
        GIDSignIn.sharedInstance.signOut()
        if let couple { close(couple) }
        couple = nil
        isPartnerHere = false
        isSignedIn = false
        return true
    }

    /// Coming back from Google's page.
    static func handle(_ url: URL) { GIDSignIn.sharedInstance.handle(url) }

    /// What to tell the person, or nil if they simply changed their mind.
    static func words(for error: any Error) -> String? {
        switch error {
        case Problem.unavailable: return "This version of the app cannot share a child yet."
        case Problem.wrongCode: return "That code does not work. Codes last one day."
        case Problem.ownCode: return "That is your own code. Your partner types it in."
        case Problem.full: return "Two people already share that home."
        case let error as GIDSignInError where error.code == .canceled: return nil
        default:
            log.error("Could not pair: \(error)")
            return "That did not work. Check your connection and try again."
        }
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
                // The answer may come after you logged out.
                guard let self, let couple, couple != self.couple, Auth.auth().currentUser?.uid == account else { return }
                if let old = self.couple { self.close(old) }
                self.couple = couple
                self.open(couple, as: account)
            }
        }
    }

    private func close(_ couple: String) {
        let home = Database.database().reference().child("couples/\(couple)")
        for name in ["child/events", "notes", "here", "touch", "members", "child/choosing", "child/scene"] { home.child(name).removeAllObservers() }
        Database.database().reference(withPath: ".info/connected").removeAllObservers()
        sending = []
        isOpen = false
    }

    private func open(_ couple: String, as account: String) {
        let home = Database.database().reference().child("couples/\(couple)")
        home.observeSingleEvent(of: .value) { [weak self] snapshot in
            func all<Item>(_ name: String, _ read: (DataSnapshot) -> Item?) -> [Item] {
                snapshot.childSnapshot(forPath: name).children.compactMap { ($0 as? DataSnapshot).flatMap(read) }
            }
            let events = all("child/events") { Self.event($0, on: account) }, notes = all("notes") { Self.note($0, on: account) }
            MainActor.assumeIsolated {
                guard let self, self.couple == couple else { return }
                self.tell(.opened(couple))
                self.tell(.care(events, live: false))
                self.tell(.notes(notes, live: false))
                self.isOpen = true
                self.followPartner(in: home, as: account)
            }
        }
    }

    private func followPartner(in home: DatabaseReference, as account: String) {
        // Your own events also show up here before the database has accepted them, so only your partner's count.
        home.child("child/events").observe(.childAdded) { [weak self] snapshot in
            guard let event = Self.event(snapshot, on: account), event.who == .partner else { return }
            MainActor.assumeIsolated { self?.tell(.care([event], live: true)) }
        }
        home.child("notes").observe(.childAdded) { [weak self] snapshot in
            guard let note = Self.note(snapshot, on: account), note.who == .partner else { return }
            MainActor.assumeIsolated { self?.tell(.notes([note], live: true)) }
        }
        home.child("members").observe(.value) { [weak self] snapshot in
            let count = snapshot.childrenCount
            MainActor.assumeIsolated { if count == 2 { self?.tell(.together) } }
        }
        home.child("child/choosing").observe(.value) { [weak self] snapshot in
            let choice = Self.choice(snapshot, on: account)
            MainActor.assumeIsolated { self?.tell(.choice(choice)) }
        }
        home.child("child/scene").observe(.value) { [weak self] snapshot in
            guard let scene = snapshot.value as? [String: String], let who = scene["who"], who != account, let room = scene["room"] else { return }
            MainActor.assumeIsolated { if self?.isPartnerHere == true { self?.tell(.scene(room: room, act: scene["act"] ?? "")) } }
        }
        home.child("here").observe(.value) { [weak self] snapshot in
            let here = snapshot.children.contains { ($0 as? DataSnapshot)?.key != account }
            MainActor.assumeIsolated { self?.partner(isHere: here) }
        }
        home.child("touch").observe(.value) { [weak self] snapshot in
            let touch = snapshot.children.compactMap { $0 as? DataSnapshot }.first { $0.key != account }?.value as? [String: Double]
            let point = touch.flatMap { touch in touch["x"].flatMap { x in touch["y"].map { CGPoint(x: x, y: $0) } } }
            MainActor.assumeIsolated { self?.tell(.touch(point)) }
        }
        // Also runs after every lost connection.
        Database.database().reference(withPath: ".info/connected").observe(.value) { [weak self] snapshot in
            let connected = snapshot.value as? Bool ?? false
            MainActor.assumeIsolated { if connected { self?.announce() } }
        }
    }

    private func partner(isHere: Bool) {
        isPartnerHere = isHere
        tell(.here(isHere))
    }

    // MARK: Choosing an egg

    /// Turns the row of eggs on both phones. What you liked before no longer counts.
    func turn(to egg: Int) {
        guard let couple, let account = Auth.auth().currentUser?.uid else { return }
        like(nil)
        Database.database().reference().child("couples/\(couple)/child/choosing/turn").setValue(["egg": egg, "who": account] as [String: Any])
    }

    func like(_ egg: Int?) {
        guard let couple, let account = Auth.auth().currentUser?.uid else { return }
        Database.database().reference().child("couples/\(couple)/child/choosing/likes/\(account)").setValue(egg)
    }

    nonisolated private static func choice(_ snapshot: DataSnapshot, on account: String) -> EggChoice {
        let turn = snapshot.childSnapshot(forPath: "turn"), likes = snapshot.childSnapshot(forPath: "likes").value as? [String: Int] ?? [:]
        var choice = EggChoice()
        if let egg = turn.childSnapshot(forPath: "egg").value as? Int { choice.egg = egg }
        choice.turnedByPartner = (turn.childSnapshot(forPath: "who").value as? String).map { $0 != account } ?? false
        choice.yours = likes[account]
        choice.partners = likes.first { $0.key != account }?.value
        return choice
    }

    // MARK: Being here

    /// Shows your partner that you are looking.
    func arrive() {
        isHere = true
        announce()
    }

    func leave() {
        isHere = false
        mine("touch")?.removeValue()
        mine("here")?.removeValue()
    }

    /// Where your finger is, or nil once it is lifted. Sent only while your partner can see it.
    func touch(_ point: CGPoint?) {
        nextTouch?.cancel()
        guard isPartnerHere, let place = mine("touch") else { return }
        guard let point else {
            lastTouch = .distantPast
            place.removeValue()
            return
        }
        let wait = Self.touchGap - Date.now.timeIntervalSince(lastTouch)
        guard wait > 0 else {
            lastTouch = .now
            place.setValue(["x": point.x.rounded(), "y": point.y.rounded()])
            return
        }
        // Too soon after the last one, but a finger that stops here says nothing more.
        nextTouch = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            if !Task.isCancelled { self?.touch(point) }
        }
    }
    /// Seconds between two touches sent.
    private static let touchGap = 0.05

    /// Which room you are in and what you are doing there, so your partner can join in.
    func show(room: String, act: String) {
        guard isOpen, let couple, let account = Auth.auth().currentUser?.uid else { return }
        Database.database().reference().child("couples/\(couple)/child/scene").setValue(["room": room, "act": act, "who": account])
    }

    private func announce() {
        guard isHere, let here = mine("here"), let touch = mine("touch") else { return }
        // The database clears these by itself when the connection breaks.
        here.onDisconnectRemoveValue()
        touch.onDisconnectRemoveValue()
        here.setValue(true)
    }

    private func mine(_ name: String) -> DatabaseReference? {
        guard isOpen, let couple, let account = Auth.auth().currentUser?.uid else { return nil }
        return Database.database().reference().child("couples/\(couple)/\(name)/\(account)")
    }

    // MARK: Sending

    /// Sends your care and notes. Without signal they wait, and count as delivered only once the database has accepted them.
    func send(_ events: [ChildEvent], _ notes: [Note]) {
        guard let account = Auth.auth().currentUser?.uid else { return }
        for event in events {
            let shared = SharedEvent(event, by: account)
            var value: [String: Any] = ["kind": shared.kind, "who": shared.who, "at": shared.at]
            value["egg"] = shared.egg
            value["detail"] = shared.detail
            deliver(event.id, to: "child/events", value, accepted: .care([event], live: false))
        }
        for note in notes {
            let shared = SharedNote(note, by: account)
            deliver(note.id, to: "notes", ["text": shared.text, "who": shared.who, "at": shared.at], accepted: .notes([note], live: false))
        }
    }

    private func deliver(_ id: UUID, to list: String, _ value: [String: Any], accepted: News) {
        guard let couple, sending.insert(id).inserted else { return }
        Database.database().reference().child("couples/\(couple)/\(list)/\(id.uuidString)").setValue(value) { [weak self] error, _ in
            MainActor.assumeIsolated {
                // The answer may come after you moved to your partner's home.
                guard let self, self.couple == couple else { return }
                self.sending.remove(id)
                if let error {
                    // Stays undelivered and is tried again with the next care or the next start.
                    Self.log.error("Could not share: \(error)")
                } else {
                    self.tell(accepted)
                }
            }
        }
    }

    nonisolated private static func event(_ snapshot: DataSnapshot, on account: String) -> ChildEvent? {
        (try? snapshot.data(as: SharedEvent.self))?.event(id: snapshot.key, on: account)
    }

    nonisolated private static func note(_ snapshot: DataSnapshot, on account: String) -> Note? {
        (try? snapshot.data(as: SharedNote.self))?.note(id: snapshot.key, on: account)
    }
}

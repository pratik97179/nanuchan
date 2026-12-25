import SwiftUI

struct HomeView: View {
    enum Dialog { case light, note, name, stats }
    private struct SendTrigger: Equatable { let open: Bool, care: [ChildEvent], notes: [Note] }

    @State private var model = Self.home()
    @State private var shared = SharedHome()
    @State private var art = Result { (script: try StageScript(), eggs: try EggRenderer()) }
    @State private var rooms = RoomShop()
    @State private var chime = Chime()
    @State private var dialog: Dialog?
    @State private var isLoggingOut = false
    @State private var room = "nursery"
    @State private var step: HomeControls.Step?
    @AppStorage("myName") private var name = "You"
    @AppStorage("myLight") private var motion = LightMotion.steady
    @Environment(\.scenePhase) private var phase

    private static func home() -> HomeModel {
        #if DEBUG
        if let rehearsal = HomeModel.rehearsal() { return rehearsal }
        #endif
        return HomeModel()
    }
    /// A rehearsal never touches the real home.
    private var isRehearsal: Bool { UserDefaults.standard.string(forKey: "Rehearsal") != nil }

    var body: some View {
        switch art {
        case .success(let art): house(art.script, art.eggs)
        case .failure(let error): Text("The house could not be opened. \(String(describing: error))").padding()
        }
    }

    private func house(_ script: StageScript, _ eggs: EggRenderer) -> some View {
        ZStack {
            scenery(script, eggs)
            if model.arrival == nil, dialog == nil {
                HomeControls(facts: model.facts, growth: model.growth, room: room, step: step, partnerHere: model.partnerHere, hasNote: model.hasNote, face: script.sprites["face:\(model.facts.kind):\(model.facts.age):\(model.facts.asleep ? "asleep" : (model.facts.needs.min() ?? 1) < 0.3 ? "low" : "happy")"]?.image, motion: motion, act: { script.activate($0) }, open: { dialog = $0 })
                    .transition(.opacity)
            }
            if dialog == .stats { StatsView(name: model.name, report: model.report(), close: close).transition(.scale(scale: 0.94).combined(with: .opacity)) }
        }
        .animation(.spring(duration: 0.35), value: dialog)
    }

    private func scenery(_ script: StageScript, _ eggs: EggRenderer) -> some View {
        GeometryReader { proxy in
            let stage = Stage(filling: proxy.size)
            ZStack {
                if let arrival = model.arrival {
                    ArrivalView(arrival: arrival, model: model, shared: shared, rooms: rooms, eggs: eggs, stage: stage)
                        .id(ObjectIdentifier(model))
                        .transition(.opacity)
                        .zIndex(1)
                } else {
                    StageView(script: script, rooms: rooms, night: model.facts.night)
                        .blur(radius: dialog == nil ? 0 : 5, opaque: true)
                        .colorMultiply(Color(white: dialog == nil ? 1 : 0.62))
                    dialogs(on: stage)
                }
                if shared.isSignedIn, model.arrival != nil || dialog == .light { logOutButton(on: stage).zIndex(2) }
            }
            .animation(.easeInOut(duration: 0.9), value: model.arrival == nil)
            .animation(.easeOut(duration: 0.3), value: dialog)
        }
        .ignoresSafeArea()
        .background(Color(hex: "#241A48"))
        .persistentSystemOverlays(.hidden)
        .sensoryFeedback(.impact(weight: .medium), trigger: model.knocks)
        .onAppear {
            connect(script)
            #if DEBUG
            rehearse(script)
            #endif
        }
        .onChange(of: model.facts, initial: true) { script.tell(model.facts.text) }
        .onChange(of: model.isNameless, initial: true) { if model.isNameless { askForName() } }
        // One answer is enough for both of you. An old answer left open here would replace the new name.
        .onChange(of: model.partnersNaming) { if dialog == .name { dialog = nil } }
        .onChange(of: phase) { old, new in
            if new == .background {
                model.leave()
                shared.leave()
            }
            if old == .background {
                model.arrive()
                shared.arrive()
            }
        }
        .task {
            guard !isRehearsal else { return }
            shared.start { news in
                switch news {
                case .opened(let home): model.open(home: home)
                case .together: model.share()
                case .care(let events, _): model.receive(events)
                case .notes(let notes, _): model.receive(notes)
                case .here(let isHere):
                    model.partner(isHere: isHere)
                    if !isHere { script.finger(.partner, at: .zero, isDown: false) }
                case .touch(let point):
                    model.partner(touches: point)
                case .choice(let choice): model.receive(choice)
                case .scene(let room, let act): script.follow(room: room, act: act)
                }
            }
            shared.arrive()
        }
        .onOpenURL { SharedHome.handle($0) }
        .onChange(of: SendTrigger(open: shared.isOpen, care: model.undelivered, notes: model.undeliveredNotes)) { _, new in
            if new.open { shared.send(new.care, new.notes) }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                model.refresh()
            }
        }
        // Your partner's finger glides on the stage as it does on the egg.
        .task(id: model.partnerLight.finger == nil) {
            guard model.arrival == nil, model.partnerLight.finger != nil else { return script.finger(.partner, at: model.partnerLight.place(at: .now), isDown: false) }
            while !Task.isCancelled {
                script.finger(.partner, at: model.partnerLight.place(at: .now), isDown: true)
                try? await Task.sleep(for: .seconds(1.0 / 60))
            }
        }
    }

    // MARK: The stage tells what happens

    private func connect(_ script: StageScript) {
        script.hasRoom = { [rooms] in rooms.has($0) }
        _ = rooms.has("nursery")
        script.heard = { what, detail in
            switch what {
            case "did": return "[" + model.did(detail).map { "[\"\($0.skill)\",\($0.by)]" }.joined(separator: ",") + "]"
            case "wake": model.wake()
            case "bell": model.callHome()
            case "heard": model.hearTale()
            // Told while a picture is being drawn, when nothing on screen may change yet.
            case "at": Task { room = detail }
            case "step":
                let parts = detail.split(separator: "/", maxSplits: 2).map(String.init)
                let next = parts.count == 3 ? HomeControls.Step(index: Int(parts[0]) ?? 0, count: Int(parts[1]) ?? 1, words: parts[2]) : nil
                Task { step = next }
            case "say": AccessibilityNotification.Announcement(detail).post()
            case "note": chime.play(Int(detail) ?? 0)
            case "open": Task { open(detail) }
            case "finger":
                let point = detail.split(separator: ",").compactMap { Double($0) }
                shared.touch(point.count == 2 ? CGPoint(x: point[0], y: point[1]) : nil)
            case "room":
                shared.show(room: detail, act: "")
            case "act":
                shared.show(room: room, act: detail)
            default: break
            }
            return "[]"
        }
    }

    private func open(_ what: String) {
        switch what {
        case "light": dialog = .light
        case "stats": dialog = .stats
        case "note": dialog = .note
        case "name": askForName()
        default: break
        }
    }

    private func askForName() { dialog = .name }

    // MARK: In front

    @ViewBuilder private func dialogs(on stage: Stage) -> some View {
        if let dialog {
            Color.clear.contentShape(.rect).onTapGesture { close() }
                .accessibilityLabel("Close").accessibilityAddTraits(.isButton)
            if dialog == .name || dialog == .light {
                Color.clear.glassEffect(.regular.tint(Color(hex: "#150D30").opacity(0.7)), in: .rect(cornerRadius: 30 * stage.scale))
                    .placed(x: 212, y: dialog == .name ? 84 : 78, width: 420, height: dialog == .name ? 218 : 292, on: stage)
                    .environment(\.colorScheme, .dark)
            }
            Group {
                switch dialog {
                case .light: LightEditor(name: $name, motion: $motion, stage: stage)
                case .note:
                    NoteLeaf(note: model.note, stage: stage) { words in
                        close()
                        model.reply(words)
                    }
                case .name:
                    NameEditor(name: model.name, isNew: model.isNameless, stage: stage) {
                        model.give(name: $0)
                        close()
                    }
                case .stats: EmptyView()
                }
            }
            .transition(.opacity)
            .accessibilityAction(.escape) { close() }
        }
    }

    private func close() {
        // A child needs a name. Leaving it as it is means the one it came with.
        if dialog == .name, model.isNameless { model.give(name: model.name) }
        dialog = nil
    }

    // MARK: Logging out, for testing

    private func logOutButton(on stage: Stage) -> some View {
        Button { isLoggingOut = true } label: {
            Text("Log out").font(stage.pixels(13)).foregroundStyle(Color.words).wordShade()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .placed(x: 62, y: 334, width: 80, height: 44, on: stage)
        .alert("Log out?", isPresented: $isLoggingOut) {
            Button("Log out", role: .destructive, action: logOut)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(model.undelivered.isEmpty && model.undeliveredNotes.isEmpty
                ? "\(model.name) stays with your partner. Sign in again to come back."
                : "Something you did has not reached your partner yet. It will be lost.")
        }
    }

    /// The memory belongs to the account, so the phone starts over without it.
    private func logOut() {
        guard shared.logOut() else { return }
        dialog = nil
        ChildStore.onPhone.save(Child())
        model = HomeModel()
    }

    #if DEBUG
    /// Goes somewhere and does things without fingers: `-go tub -next 2`.
    private func rehearse(_ script: StageScript) {
        guard isRehearsal else { return }
        Task {
            try? await Task.sleep(for: .seconds(3))
            for id in UserDefaults.standard.string(forKey: "go")?.split(separator: ",") ?? [] {
                if id.hasPrefix("open:") { open(String(id.dropFirst(5))) } else { script.activate(String(id)) }
                try? await Task.sleep(for: .seconds(2.5))
            }
        }
    }
    #endif
}

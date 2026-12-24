import SwiftUI

struct HomeView: View {
    static let space = "house"

    private enum Dialog { case light, note }
    private struct SendTrigger: Equatable { let open: Bool, care: [PetEvent], notes: [Note] }

    @State private var model = HomeModel()
    @State private var shared = SharedHome()
    @State private var art = Result { (pictures: try Pictures(), miso: try Figure.load("Miso"), eggs: try EggRenderer()) }
    @State private var finger = CGPoint(x: 424, y: 190)
    @State private var touching = Change(false)
    @State private var strokeLength = 0.0
    @State private var lastTouch: CGPoint?
    @State private var held: HeldTool?
    @State private var dialog: Dialog?
    @State private var isLoggingOut = false
    @AppStorage("myName") private var name = "You"
    @AppStorage("myLight") private var motion = LightMotion.steady
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var phase

    var body: some View {
        switch art {
        case .success(let art): house(art.pictures, art.miso, art.eggs)
        case .failure(let error): Text("The house could not be opened. \(String(describing: error))").padding()
        }
    }

    private func house(_ pictures: Pictures, _ miso: [String: Figure], _ eggs: EggRenderer) -> some View {
        GeometryReader { proxy in
            let stage = Stage(filling: proxy.size)
            ZStack {
                if let arrival = model.arrival {
                    ArrivalView(arrival: arrival, model: model, shared: shared, pictures: pictures, eggs: eggs, stage: stage)
                        .id(ObjectIdentifier(model))
                        .transition(.opacity)
                        .zIndex(1)
                } else {
                    world(pictures, miso, on: stage)
                        .blur(radius: dialog == nil ? 0 : 5, opaque: true)
                        .colorMultiply(Color(white: dialog == nil ? 1 : 0.62))
                        .scaleEffect(dialog == nil ? 1 : 1.045, anchor: UnitPoint(x: 0.5, y: 0.6))
                    widgets(pictures, miso, on: stage)
                        .opacity(dialog == nil ? 1 : 0)
                        .allowsHitTesting(dialog == nil)
                        .accessibilityHidden(dialog != nil)
                    heldTool(pictures, on: stage)
                    dialogs(on: stage)
                }
                if shared.isSignedIn, dialog == nil { logOutButton(on: stage).zIndex(2) }
            }
            .animation(.easeInOut(duration: 0.9), value: model.arrival == nil)
            .animation(still ? nil : .timingCurve(0.25, 0.9, 0.3, 1, duration: 0.48), value: dialog)
            .coordinateSpace(.named(Self.space))
        }
        .ignoresSafeArea()
        .background(Color(hex: "#26323C"))
        .persistentSystemOverlays(.hidden)
        .sensoryFeedback(.impact(weight: .light), trigger: model.strokes)
        .sensoryFeedback(.impact(weight: .medium), trigger: model.knocks)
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
            shared.start { news in
                switch news {
                case .opened(let home): model.open(home: home)
                case .together: model.share()
                case .care(let events, let live): model.receive(events, live: live)
                case .notes(let notes, let live): model.receive(notes, live: live)
                case .here(let isHere): model.partner(isHere: isHere)
                case .touch(let point): model.partner(touches: point)
                case .choice(let choice): model.receive(choice)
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
                model.followClock()
            }
        }
    }

    /// For testing.
    private func logOutButton(on stage: Stage) -> some View {
        Button { isLoggingOut = true } label: {
            word("Log out", on: stage)
                .padding(.horizontal, 8 * stage.scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // Care that is still going on would be saved after the memory was cleared.
        .disabled(model.caring.current != nil)
        .placed(x: 54, y: model.arrival == nil ? 144 : 334, width: 80, height: 44, on: stage)
        .alert("Log out?", isPresented: $isLoggingOut) {
            Button("Log out", role: .destructive, action: logOut)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(model.undelivered.isEmpty && model.undeliveredNotes.isEmpty
                ? "Miso stays with your partner. Sign in again to come back."
                : "Something you did has not reached your partner yet. It will be lost.")
        }
    }

    /// Miso's memory belongs to the account, so the phone starts over without it.
    private func logOut() {
        guard shared.logOut() else { return }
        PetStore.onPhone.save(Pet())
        model = HomeModel()
    }

    // MARK: The centre

    private func world(_ pictures: Pictures, _ miso: [String: Figure], on stage: Stage) -> some View {
        TimelineView(.animation) { timeline in
            let scene = GardenScene(pictures: pictures, miso: miso, model: model, date: timeline.date, finger: finger, touching: touching, still: still)
            Canvas(opaque: true) { context, _ in
                context.translateBy(x: stage.origin.x, y: stage.origin.y)
                context.scaleBy(x: stage.scale, y: stage.scale)
                scene.draw(in: context)
            }
        }
        .contentShape(.rect)
        .gesture(stroking(on: stage))
        .accessibilityElement()
        .accessibilityLabel(model.life.current.isEgg ? "Egg" : "Miso")
        .accessibilityValue(model.moodWord)
        .accessibilityHint(model.life.current.isEgg ? "" : "Strokes Miso")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.stroke() }
    }

    private func stroking(on stage: Stage) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { touch in
                finger = stage.toDesign(touch.location)
                shared.touch(finger)
                touching.set(true, at: .now)
                guard HomeModel.misoArea.contains(stage.toDesign(touch.startLocation)) else { return }
                if let lastTouch { strokeLength += hypot(finger.x - lastTouch.x, finger.y - lastTouch.y) }
                lastTouch = finger
                if strokeLength > 130 {
                    strokeLength = -260
                    model.stroke()
                }
            }
            .onEnded { _ in
                if lastTouch != nil, abs(strokeLength) <= 10 { model.touch() }
                lastTouch = nil
                strokeLength = 0
                touching.set(false, at: .now)
                shared.touch(nil)
            }
    }

    // MARK: The edges

    private func widgets(_ pictures: Pictures, _ miso: [String: Figure], on stage: Stage) -> some View {
        let s = stage.scale
        return ZStack {
            Button { dialog = .light } label: {
                HStack(spacing: 8 * s) {
                    PersonLight(color: .coral, size: 11 * s, motion: motion)
                    word(name.isEmpty ? "You" : name, on: stage)
                }
                .padding(.horizontal, 8 * s)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .accessibilityLabel("\(name). Change your light and name.")
            .placed(x: 54, y: 12, width: 160, height: 44, on: stage)

            Button { model.toggleTraces() } label: {
                HStack(spacing: 8 * s) {
                    word(model.partnerHere ? "Here now" : "Away", color: model.tracesShown ? .aqua : .words, on: stage)
                    PersonLight(color: .aqua, size: 11 * s).opacity(model.partnerHere ? 1 : 0.35)
                }
                .padding(.horizontal, 8 * s)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                .contentShape(.rect)
            }
            .accessibilityLabel("Your partner is \(model.partnerHere ? "here" : "away"). Show what they left today.")
            .accessibilityAddTraits(model.tracesShown ? .isSelected : [])
            .placed(x: 690, y: 6, width: 100, height: 44, on: stage)

            Button { dialog = .note } label: {
                HStack(spacing: 5 * s) {
                    word(model.noteWaiting.current ? "Left a note" : "Write a note", on: stage)
                    pictures[.note].resizable().frame(width: 22.4 * s, height: 16.3 * s).rotationEffect(.degrees(5))
                }
                .padding(.trailing, 4 * s)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                .contentShape(.rect)
            }
            .accessibilityLabel(model.noteWaiting.current ? "Open the note from your partner" : "Write your partner a note")
            .placed(x: 680, y: 50, width: 110, height: 32, on: stage)

            DayScroll(model: model, stage: stage)
            MoodSlot(model: model, miso: miso, pictures: pictures, stage: stage, still: still)
            CareHanging(model: model, pictures: pictures, stage: stage, held: $held)
            PlaceDoors(model: model, pictures: pictures, stage: stage)
            if model.tracesShown { traces(on: stage).transition(.opacity) }

            MoodText(words: model.caption, mood: model.mood.current, size: stage.letterSize(18.5), purring: touching.current && model.mood.current == .happy)
                .foregroundStyle(Color.words)
                .wordShade()
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .placed(x: 226, y: 306, width: 392, height: 66, on: stage)
                .allowsHitTesting(false)
                .onChange(of: model.caption) { AccessibilityNotification.Announcement(model.caption.unmarked).post() }
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.38), value: model.tracesShown)
    }

    private func word(_ words: String, color: Color = .words, on stage: Stage) -> some View {
        Text(words).font(stage.font(13)).foregroundStyle(color).wordShade().fixedSize()
    }

    private func traces(on stage: Stage) -> some View {
        ForEach(model.traces, id: \.words) { trace in
            VStack(spacing: 4 * stage.scale) {
                Ellipse().stroke(Color.aqua, lineWidth: 1).frame(width: 22 * stage.scale, height: 7 * stage.scale).shadow(color: .aqua.opacity(0.7), radius: 6)
                Text(trace.words).font(stage.font(12.5)).foregroundStyle(Color(hex: "#E9FCFF")).wordShade().fixedSize()
            }
            .placed(x: trace.x - 100, y: trace.y, width: 200, height: 30, on: stage)
        }
        .allowsHitTesting(false)
    }

    // MARK: In front

    @ViewBuilder private func heldTool(_ pictures: Pictures, on stage: Stage) -> some View {
        if let held, let size = CareHanging.sizes[held.care], let object = CareHanging.objects[held.care] {
            let width = size.width * 0.55 * stage.scale, height = size.height * 0.55 * stage.scale
            Group {
                if held.care == .feed { FoodJar(pictures: pictures, left: model.foodLeft) } else { pictures[object].resizable() }
            }
            .frame(width: width, height: height)
            .shadow(color: Color(hex: "#080C14").opacity(0.45), radius: 4, y: 8)
            .scaleEffect(held.isNearMiso ? 1.15 : 1)
            .rotationEffect(.degrees(held.isNearMiso ? -8 : 0))
            .animation(.easeOut(duration: 0.2), value: held.isNearMiso)
            // Held a little above the finger, so it stays in sight.
            .position(stage.toScreen(CGPoint(x: held.point.x, y: held.point.y - size.height * 0.2)))
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder private func dialogs(on stage: Stage) -> some View {
        if dialog != nil {
            Color.clear.contentShape(.rect).onTapGesture { dialog = nil }
                .accessibilityLabel("Close").accessibilityAddTraits(.isButton)
        }
        if dialog == .light {
            LightEditor(name: $name, motion: $motion, stage: stage)
                .transition(.opacity)
                .accessibilityAction(.escape) { dialog = nil }
        }
        if dialog == .note {
            NoteLeaf(note: model.note, stage: stage) { words in
                dialog = nil
                model.reply(words)
            }
            .transition(.scale(scale: 0.08).combined(with: .offset(x: 313 * stage.scale, y: -129 * stage.scale)).combined(with: .opacity))
            .accessibilityAction(.escape) { dialog = nil }
        }
    }
}

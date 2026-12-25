import SwiftUI

/// The way in: pick an egg, find each other, choose one egg together and open it.
/// Laid out on an 874 x 404 picture that covers the same area as the design.
struct ArrivalView: View {
    /// Handed in, so that this view keeps its last state while it fades into the garden house.
    let arrival: Arrival
    let model: HomeModel
    let shared: SharedHome
    let rooms: RoomShop
    let eggs: EggRenderer
    let stage: Stage

    private enum Step: Equatable { case welcome, signIn, choice, code(InviteCode), typing }
    @State private var step = Step.welcome
    @State private var typed = ""
    @State private var busy = false
    @State private var problem: String?
    @FocusState private var typing: Bool
    /// Position in the endless row of eggs.
    @State private var index = 1
    /// The arrow your partner just used.
    @State private var partnersTurn: Int?
    @State private var finger: CGPoint?
    @State private var nudged: Date?
    @State private var hasOpened = false
    @Environment(\.accessibilityReduceMotion) private var still

    private static let unit = Stage.bounds.width / 874
    private var shapes: EggShapes { eggs.shapes }
    private var egg: Int { shapes.wrap(index) }
    private var isInBasket: Bool { if case .egg = arrival { true } else { false } }
    /// Nobody can be asked anything while the eggs are out of sight.
    private var showsEggs: Bool { arrival != .start || step == .welcome }
    private var light: Daylight { LastDay(now: .now).daylight(at: 1) }

    var body: some View {
        let s = stage.scale
        ZStack {
            ArrivalRoom(rooms: rooms, light: light, stage: stage, near: isInBasket ? 1 : 0)
                .animation(.easeInOut(duration: still ? 0.3 : 0.95).delay(0.5), value: isInBasket)
            Color.clear.contentShape(.rect).gesture(touching)
                .accessibilityElement()
                .accessibilityLabel("\(shapes.names[egg]) egg")
                .accessibilityHint(isInBasket ? "Holds the egg for ten seconds" : "")
                .accessibilityAction { if isInBasket { holdForAWhile() } }
                .accessibilityHidden(!showsEggs)
            EggLayer(renderer: eggs, show: EggShow(index: index, isVisible: showsEggs, isInBasket: isInBasket, struck: model.struck, nudged: nudged, still: still, dim: 1 - 0.2 * light.night))
                .frame(width: Stage.bounds.width * s, height: Stage.bounds.height * s)
                .position(stage.toScreen(CGPoint(x: Stage.bounds.midX, y: Stage.bounds.midY)))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            Marks(arrival: arrival, model: model, egg: egg, finger: finger, stage: stage, still: still)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            Group {
                switch arrival {
                case .start: gettingStarted
                case .choosing: choosing
                case .egg: words
                }
            }
            .transition(.opacity)
            // The keyboard covers the lower half, so everything moves up while you type.
            .offset(y: typing ? -72 * s : 0)
        }
        .animation(.easeOut(duration: 0.3), value: step)
        .animation(.easeOut(duration: 0.25), value: typing)
        .animation(.easeOut(duration: 0.3), value: arrival)
        .onChange(of: problem) { if let problem { AccessibilityNotification.Announcement(problem).post() } }
        .onChange(of: model.choice, initial: true) { follow(model.choice) }
        .onChange(of: arrival, initial: true) { _, arrival in
            typing = false
            if case .egg(let egg) = arrival { index += EggShapes.turn(from: index, to: egg, count: shapes.names.count) }
            if arrival == .choosing { follow(model.choice) }
        }
        // A finger that was already down when your partner came is news to them.
        .onChange(of: model.partnerHere) { if model.partnerHere, let finger { shared.touch(finger) } }
        .task(id: model.struck) { await open() }
        .task(id: partnersTurn) {
            try? await Task.sleep(for: .seconds(0.7))
            if !Task.isCancelled { partnersTurn = nil }
        }
    }

    // MARK: Getting started

    @ViewBuilder private var gettingStarted: some View {
        if busy {
            title("One moment", y: 176)
        } else {
            switch step {
            case .welcome:
                title("Raise a child together", y: 24)
                hint("It starts with an egg. Which one do you like?", y: 58)
                arrows
                row
                button("Get started", y: 338) { step = shared.isSignedIn ? .choice : .signIn }
            case .signIn:
                title("Keep this egg safe", y: 122)
                hint("Sign in, so your partner can find you.", y: 157)
                button("Continue with Google", y: 206) {
                    attempt {
                        try await shared.enter()
                        step = .choice
                    }
                }
            case .choice:
                title("It takes two", y: 122)
                hint("One of you makes a code, the other types it in.", y: 157)
                HStack(spacing: 26 * stage.scale) {
                    FoldButton(words: "Make a code", mine: true, stage: stage) {
                        let egg = egg
                        attempt { if let code = try await shared.invite(liking: egg) { step = .code(code) } }
                    }
                    FoldButton(words: "I have a code", mine: false, stage: stage) {
                        problem = nil
                        step = .typing
                        typing = true
                    }
                }
                .placed(x: 172, y: 206, width: 500, height: 48, on: stage)
            case .code(let code):
                title("Your partner types this in", y: 96)
                hint("It works once, for one day.", y: 131)
                Text(code.spoken)
                    .font(stage.font(38)).foregroundStyle(Color.coral)
                    .textSelection(.enabled)
                    .accessibilityLabel(code.text.map(String.init).joined(separator: " "))
                    .placed(x: 172, y: 166, width: 500, height: 60, on: stage)
                ShareLink(item: "Raise a child with me in Nanuchan. My code is \(code.spoken)") { FoldLabel(words: "Send it", mine: true, stage: stage) }
                    .buttonStyle(.plain)
                    .placed(x: 172, y: 236, width: 500, height: 48, on: stage)
                hint("Waiting for them", y: 292)
            case .typing:
                title("Your partner's code", y: 116)
                hint("Eight letters and numbers.", y: 152)
                TextField("", text: $typed, prompt: Text("ABCD EFGH").foregroundStyle(Color.words.opacity(0.35)))
                    .font(stage.font(32)).foregroundStyle(Color(hex: "#FAF6EC"))
                    .multilineTextAlignment(.center)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .submitLabel(.join)
                    .focused($typing)
                    .onSubmit(join)
                    .onChange(of: typed) { typed = String(typed.prefix(12)) }
                    .accessibilityLabel("Your partner's code")
                    .overlay(alignment: .bottom) { Rectangle().fill(Color.aqua.opacity(0.75)).frame(height: 2) }
                    .placed(x: 302, y: 194, width: 240, height: 46, on: stage)
                if !typing { button("Join", mine: false, y: 262, action: join) }
            }
            if step != .welcome {
                Button { step = step == .signIn || step == .choice ? .welcome : .choice; problem = nil; typing = false } label: {
                    Text("Back").font(stage.font(13)).foregroundStyle(Color.words).wordShade()
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .placed(x: 62, y: 16, width: 90, height: 44, on: stage)
            }
        }
    }

    private func join() {
        guard let code = InviteCode(typed: typed) else {
            problem = "A code has eight letters and numbers."
            return
        }
        attempt { try await shared.join(with: code) }
    }

    /// The next step comes by itself once both of you are in.
    private func attempt(_ work: @escaping () async throws -> Void) {
        typing = false
        busy = true
        problem = nil
        Task {
            do { try await work() } catch { problem = SharedHome.words(for: error) }
            busy = false
        }
    }

    // MARK: Choosing together

    @ViewBuilder private var choosing: some View {
        let choice = model.choice, mine = choice.yours == choice.egg, theirs = choice.partners == choice.egg
        title("Choose your egg together", y: 24)
        hint(mine ? "Waiting for your partner to like it too." : theirs ? "Your partner likes this one." : model.partnerHere ? "Either of you can turn them. You both see the same egg." : "Your partner is away. They will see what you like.", y: 58)
        arrows
        row
        button(mine ? "Not this one" : "This one", y: 338) { shared.like(mine ? nil : choice.egg) }
    }

    private func turn(by step: Int) {
        switch arrival {
        case .start where self.step == .welcome: index += step
        case .choosing:
            index += step
            shared.turn(to: egg)
        default: break
        }
    }

    /// The row on this phone turns with your partner's.
    private func follow(_ choice: EggChoice) {
        guard arrival == .choosing else { return }
        let step = EggShapes.turn(from: index, to: choice.egg, count: shapes.names.count)
        guard step != 0 else { return }
        index += step
        if choice.turnedByPartner { partnersTurn = step.signum() }
    }

    // MARK: Opening it together

    private var words: some View {
        let line = if model.struck != nil { hasOpened ? "*Hello,* little one." : "" }
            else if finger != nil { "It moved. It wants you *both.*" }
            else if model.partnerLight.finger != nil { "Your partner is *holding* it. Hold it too." }
            else { model.partnerHere ? "Touch it *together.*" : "It waits for you *both.*" }
        return MoodText(words: line, mood: hasOpened ? .happy : .curious, size: stage.letterSize(18.5))
            .foregroundStyle(Color.words)
            .wordShade()
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .placed(x: 172, y: 306, width: 500, height: 66, on: stage)
            .allowsHitTesting(false)
            .onChange(of: line) { AccessibilityNotification.Announcement(line.unmarked).post() }
    }

    /// Knocks for every strike, then hands over to the garden house.
    private func open() async {
        hasOpened = false
        guard let struck = model.struck else { return }
        for time in ShellBreak.strikes.map(\.at) + [ShellBreak.opens] {
            try? await Task.sleep(for: .seconds(max(0, struck.addingTimeInterval(time).timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }
            finger = nil
            model.knock()
        }
        try? await Task.sleep(for: .seconds(0.55))
        guard !Task.isCancelled else { return }
        hasOpened = true
        try? await Task.sleep(for: .seconds(3.4))
        guard !Task.isCancelled else { return }
        shared.touch(nil)
        model.finishHatching()
    }

    private var touching: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { touch in
                guard isInBasket, model.struck == nil, HomeModel.isOnEgg(stage.toDesign(touch.startLocation)) else { return }
                let point = stage.toDesign(touch.location)
                if finger == nil {
                    nudged = .now
                    // Your partner hears about your touch before the shell can open on it.
                    shared.touch(point)
                    model.hold(true)
                }
                finger = point
                shared.touch(point)
            }
            .onEnded { touch in
                if finger != nil || isInBasket {
                    finger = nil
                    model.hold(false)
                    shared.touch(nil)
                } else if abs(touch.translation.width) > 40 {
                    turn(by: touch.translation.width > 0 ? -1 : 1)
                }
            }
    }

    /// For VoiceOver, where a finger cannot stay on the egg.
    private func holdForAWhile() {
        let egg = CGPoint(x: 422, y: 241)
        Task {
            finger = egg
            nudged = .now
            shared.touch(egg)
            model.hold(true)
            try? await Task.sleep(for: .seconds(10))
            finger = nil
            model.hold(false)
            shared.touch(nil)
        }
    }

    // MARK: Pieces

    private func title(_ words: String, y: Double) -> some View {
        Text(words).font(stage.font(21)).foregroundStyle(Color(hex: "#FAF6EC")).wordShade()
            .accessibilityAddTraits(.isHeader)
            .placed(x: 142, y: y, width: 560, height: 34, on: stage)
    }

    private func hint(_ words: String, y: Double) -> some View {
        Text(problem ?? words).font(stage.font(12.5)).foregroundStyle(problem == nil ? Color(hex: "#F6E3DC") : .coral).wordShade()
            .placed(x: 142, y: y, width: 560, height: 26, on: stage)
    }

    private func button(_ words: String, mine: Bool = true, y: Double, action: @escaping () -> Void) -> some View {
        FoldButton(words: words, mine: mine, stage: stage, action: action).placed(x: 172, y: y, width: 500, height: 48, on: stage)
    }

    private var arrows: some View {
        ForEach([-1, 1], id: \.self) { way in
            Button { turn(by: way) } label: {
                Arrow().fill(partnersTurn == way ? Color.aqua : Color(hex: "#FAF6EC"))
                    .frame(width: 27 * stage.scale, height: 42 * stage.scale)
                    .offset(x: partnersTurn == way ? -6 * stage.scale : 0)
                    .scaleEffect(x: way > 0 ? -1 : 1)
                    .shadow(color: .black.opacity(0.45), radius: 5, y: 2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .animation(.easeOut(duration: 0.15), value: partnersTurn)
            .accessibilityLabel(way < 0 ? "Previous egg" : "Next egg")
            .placed(x: way < 0 ? 52 : 703, y: 131, width: 89, height: 128, on: stage)
        }
    }

    /// One small mark per egg, so you know how many there are.
    private var row: some View {
        HStack(spacing: 9 * stage.scale) {
            ForEach(shapes.marks.indices, id: \.self) { i in
                Ellipse().fill(Color(hex: shapes.marks[i]))
                    .frame(width: 7.7 * stage.scale, height: 10 * stage.scale)
                    .scaleEffect(i == egg ? 1.55 : 1)
                    .opacity(i == egg ? 1 : 0.6)
            }
        }
        .animation(.easeOut(duration: 0.2), value: egg)
        .accessibilityHidden(true)
        .placed(x: 272, y: 318, width: 300, height: 16, on: stage)
    }

    private struct Arrow: Shape {
        private nonisolated static let brush = Path(vector: "M27.5 5.2C22 13.4 15.6 21 8.4 28.2C7.2 29.5 7.3 31 8.5 32.2C15.2 39.2 21.2 46.7 26.8 54.8C28.4 56.7 32.1 54.4 31.2 51.9C27.6 43.8 22.7 36.6 16.9 30.3C22.9 23.7 28.3 16.5 32.2 8.3C33 5.6 29.3 3 27.5 5.2Z") ?? Path()
        nonisolated func path(in rect: CGRect) -> Path {
            Self.brush.applying(CGAffineTransform(scaleX: rect.width / 40, y: rect.height / 60))
        }
    }
}

/// The garden house behind it all: far and blurred while you talk, near and clear around the basket.
private struct ArrivalRoom: View, Animatable {
    let rooms: RoomShop
    let light: Daylight
    let stage: Stage
    var near: Double

    var animatableData: Double {
        get { near }
        set { near = newValue }
    }

    var body: some View {
        Canvas(opaque: true) { context, _ in
            let u = Stage.bounds.width / 874, zoom = 1.06 + 0.69 * near
            context.translateBy(x: stage.origin.x, y: stage.origin.y)
            context.scaleBy(x: stage.scale, y: stage.scale)
            context.translateBy(x: near * (437 - 422 * 1.75) * u, y: near * (340 - 330 * 1.75) * u)
            context.scaleBy(x: zoom, y: zoom)
            if let day = rooms["nursery", "day"] { context.draw(day, in: Stage.bounds) }
            if light.night > 0, let dark = rooms["nursery", "night"] {
                context.opacity = light.night
                context.draw(dark, in: Stage.bounds)
            }
        }
        .blur(radius: 7 * stage.scale * (1 - near), opaque: true)
        .colorMultiply(Color(white: 0.52 + 0.48 * near))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The two lights, and the brush strokes that jump off the shell when it is struck.
private struct Marks: View {
    let arrival: Arrival
    let model: HomeModel
    let egg: Int
    let finger: CGPoint?
    let stage: Stage
    let still: Bool

    var body: some View {
        TimelineView(.animation(paused: model.struck == nil && arrival != .choosing && model.partnerLight.finger == nil)) { timeline in
            let u = Stage.bounds.width / 874
            let struck = model.struck.map { timeline.date.timeIntervalSince($0) } ?? -1
            ZStack {
                Canvas { context, _ in
                    guard struck >= 0 else { return }
                    context.translateBy(x: stage.origin.x, y: stage.origin.y)
                    context.scaleBy(x: stage.scale * u, y: stage.scale * u)
                    let opened = struck >= ShellBreak.opens
                    guard let last = opened ? ShellBreak.strikes.count : ShellBreak.strikes.lastIndex(where: { $0.at <= struck }) else { return }
                    let age = (struck - (opened ? ShellBreak.opens : ShellBreak.strikes[last].at)) / (opened ? 0.34 : 0.19)
                    guard age < 1 else { return }
                    context.opacity = 0.95 * min(1, (1 - age) / 0.4)
                    context.fill(ShellStrokes.path(for: last), with: .color(Color(hex: "#FFF3DF")))
                }
                ForEach([Person.you, .partner], id: \.self) { who in
                    let spot = spot(of: who, at: timeline.date)
                    if let spot, struck < 0.5 {
                        PersonLight(color: who == .you ? .coral : .aqua, size: 20 * stage.scale)
                            .position(stage.toScreen(spot))
                            .transition(.opacity)
                    }
                }
            }
        }
        .animation(.easeOut(duration: 0.2), value: finger == nil)
        .animation(.easeOut(duration: 0.2), value: model.partnerLight.finger == nil)
        .animation(.easeOut(duration: 0.2), value: model.choice)
    }

    /// Beside the egg you like, or where a finger holds it.
    private func spot(of who: Person, at date: Date) -> CGPoint? {
        if arrival == .choosing {
            guard (who == .you ? model.choice.yours : model.choice.partners) == model.choice.egg else { return nil }
            let time = still ? 0 : date.timeIntervalSinceReferenceDate
            return CGPoint(x: who == .you ? 316 : 528, y: 170 + sin(time * 2 + (who == .you ? 0 : 1)) * 4)
        }
        guard case .egg = arrival else { return nil }
        return who == .you ? finger : model.partnerLight.finger.map { _ in model.partnerLight.place(at: date) }
    }
}

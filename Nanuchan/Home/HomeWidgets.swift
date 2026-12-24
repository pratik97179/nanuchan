import SwiftUI

/// Miso's eyes behind a slot in the wall, with one word for the mood.
struct MoodSlot: View {
    let model: HomeModel
    let miso: [String: Figure]
    let pictures: Pictures
    let stage: Stage
    let still: Bool

    var body: some View {
        let s = stage.scale
        Button(action: model.askWhy) {
            VStack(alignment: .leading, spacing: 8 * s) {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { timeline in
                    Canvas { context, _ in
                        context.scaleBy(x: s, y: s)
                        if case .egg(let egg) = model.life.current {
                            guard let egg, pictures.nests.indices.contains(egg) else { return context.draw(pictures[.basket], in: CGRect(x: -34, y: -3, width: 126, height: 77)) }
                            return context.draw(pictures.nests[egg], in: CGRect(x: -36, y: -22, width: 130, height: 105))
                        }
                        guard let figure = model.figure.flatMap({ miso[$0] }) else { return }
                        context.translateBy(x: -3 + 104 * 0.3077, y: -0.5 + 332 * 0.3077)
                        context.scaleBy(x: 0.3077, y: 0.3077)
                        // Brings the eyes to where the grown cat has them. Asleep, the head lies lower and to the side.
                        let shift: (x: Double, y: Double) = switch (model.life.current, model.mood.current) {
                        case (.baby, _) where model.figure == "baby-playing": (x: -48.0, y: -191.0)
                        case (.baby, .sleeping): (x: 52, y: -194)
                        case (.baby, _): (x: 0, y: -158)
                        case (.grown, .sleeping): (x: 70, y: -197)
                        case (.grown, _), (.egg, _): (x: 0, y: 0)
                        }
                        context.translateBy(x: shift.x, y: shift.y)
                        let time = still ? 0 : timeline.date.timeIntervalSinceReferenceDate
                        figure.draw(in: context) { IdleMotion.pose(of: $0, at: time, gaze: .zero, attention: 0) }
                    }
                }
                .frame(width: 58 * s, height: 23 * s)
                .background(Color(hex: "#C9713A"))
                .clipShape(.rect(cornerRadius: 12 * s))
                .overlay {
                    RoundedRectangle(cornerRadius: 12 * s)
                        .strokeBorder(Color(hex: "#2B2420").shadow(.drop(color: Color(hex: "#0C0A0E").opacity(0.6), radius: 2, y: 2)), lineWidth: 1.5 * s)
                }
                .shadow(color: Color(hex: "#0A0E14").opacity(0.4), radius: 1, y: 2)
                MoodText(words: model.moodWord, mood: model.mood.current, size: stage.letterSize(18), alignment: .leading).foregroundStyle(model.mood.current.ink).wordShade()
                    .background {
                        // A thin wash of ink, so the colour reads against pale paper and sky.
                        Capsule().fill(Color(hex: "#1D1A1C").opacity(0.5)).padding(.horizontal, -8 * s).blur(radius: 7 * s)
                    }
                    // Longer words run on to the right instead of pushing the slot aside.
                    .fixedSize().frame(width: 0, alignment: .leading)
            }
            .padding(EdgeInsets(top: 16 * s, leading: 8 * s, bottom: 4 * s, trailing: 0))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(model.life.current.isEgg ? "The egg: \(model.moodWord). Ask why." : "Miso's mood: \(model.moodWord). Ask why.")
        .placed(x: 54, y: 62, width: 76, height: 72, on: stage)
    }
}

/// The cloth on the wall with a pocket for each thing Miso needs. Tap one, or drop it on Miso.
struct CareHanging: View {
    let model: HomeModel
    let pictures: Pictures
    let stage: Stage
    @Binding var held: HeldTool?

    static let sizes: [Care: CGSize] = [.feed: CGSize(width: 60, height: 77), .bathe: CGSize(width: 74, height: 71), .groom: CGSize(width: 39, height: 92), .play: CGSize(width: 52, height: 52)]
    static let objects: [Care: Pictures.Object] = [.feed: .jar, .bathe: .pail, .groom: .comb, .play: .yarn]
    private static let boxes: [Care: CGRect] = [
        .feed: CGRect(x: 749.4, y: 112.7, width: 25.2, height: 32.3), .bathe: CGRect(x: 746.5, y: 163.2, width: 31.1, height: 29.8),
        .groom: CGRect(x: 753.4, y: 209.5, width: 17.2, height: 40.5), .play: CGRect(x: 749, y: 262, width: 26, height: 26),
    ]

    var body: some View {
        ZStack {
            cloth(.cloth).shadow(color: Color(hex: "#080A10").opacity(0.4), radius: 5, x: -4, y: 6)
                .placed(x: 724, y: 82, width: 75.8, height: 243.8, on: stage)
            ForEach(Care.allCases) { care in
                let box = Self.boxes[care]!
                tool(care)
                    .shadow(color: Color(hex: "#0A0E14").opacity(0.4), radius: 1.5, y: 3)
                    .opacity(held?.care == care ? 0 : 1)
                    .placed(x: box.minX, y: box.minY, width: box.width, height: box.height, on: stage)
            }
            cloth(.pockets).shadow(color: Color(hex: "#080C12").opacity(0.35), radius: 1, y: -1)
                .placed(x: 737.4, y: 138.6, width: 49.4, height: 170.9, on: stage)
            ForEach(Array(Care.allCases.enumerated()), id: \.element) { i, care in
                label(care)
                    .foregroundStyle(Color(hex: "#EFE7D6"))
                    .fixedSize()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 2 * stage.scale)
                    .contentShape(.rect)
                    .onTapGesture { Task { await model.use(care) } }
                    .gesture(carrying(care))
                    .accessibilityElement()
                    .accessibilityLabel("\(care.word) Miso")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { Task { await model.use(care) } }
                    .placed(x: 734, y: 115 + 48 * Double(i), width: 56, height: 48, on: stage)
            }
        }
    }

    /// The name of what Miso wants right now will not sit still.
    @ViewBuilder private func label(_ care: Care) -> some View {
        let wanted: Care? = switch model.mood.current {
        case .hungry: .feed
        case .mischievous: .play
        default: nil
        }
        if care == wanted {
            MoodText(words: care.word, mood: .hungry, size: stage.letterSize(11.5))
        } else {
            Text(care.word).font(stage.font(11.5))
        }
    }

    private func cloth(_ part: Pictures.Object) -> some View {
        pictures[part].resizable().saturation(0.72).colorMultiply(Color(white: 0.88)).allowsHitTesting(false)
    }

    @ViewBuilder private func tool(_ care: Care) -> some View {
        switch care {
        case .feed: FoodJar(pictures: pictures, left: model.foodLeft)
        case .bathe:
            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                let wet = model.bathed.map { timeline.date.timeIntervalSince($0) < 14 } ?? false
                pictures[.pail].resizable().saturation(wet ? 1.2 : 1).colorMultiply(Color(white: wet ? 0.78 : 1))
            }
        case .groom: pictures[.comb].resizable()
        case .play: pictures[.yarn].resizable().opacity(model.caring.current == .play ? 0 : 1)
        }
    }

    private func carrying(_ care: Care) -> some Gesture {
        DragGesture(minimumDistance: 9, coordinateSpace: .named(HomeView.space))
            .onChanged { touch in
                guard model.caring.current == nil else { return }
                if held == nil { model.pickUp() }
                held = HeldTool(care: care, point: stage.toDesign(touch.location))
            }
            .onEnded { touch in
                guard held != nil else { return }
                held = nil
                let point = stage.toDesign(touch.location)
                if point.x > 260, point.x < 550, point.y > 110 { Task { await model.use(care) } } else { model.putBack() }
            }
    }
}

/// A glass jar whose food goes down as Miso eats.
struct FoodJar: View {
    let pictures: Pictures
    let left: Double

    var body: some View {
        GeometryReader { proxy in
            let h = proxy.size.height, w = proxy.size.width, lid = 0.28 * h, top = lid + 0.72 * h * (1 - left)
            pictures[.jar].resizable()
                .mask {
                    Path { path in
                        path.addRect(CGRect(x: 0, y: 0, width: w, height: lid))
                        path.addRect(CGRect(x: 0, y: top, width: w, height: h - top))
                    }
                }
            UnevenRoundedRectangle(topLeadingRadius: 0.06 * h, bottomLeadingRadius: 0.17 * h, bottomTrailingRadius: 0.17 * h, topTrailingRadius: 0.06 * h)
                .fill(LinearGradient(stops: [
                    .init(color: .white.opacity(0.45), location: 0), .init(color: .white.opacity(0.05), location: 0.14), .init(color: .white.opacity(0.05), location: 0.74),
                    .init(color: .white.opacity(0.28), location: 0.86), .init(color: .white.opacity(0.08), location: 1),
                ], startPoint: .leading, endPoint: .trailing))
                .strokeBorder(.white.opacity(0.4), lineWidth: 0.5)
                .frame(width: w * 0.883, height: h * 0.714)
                .offset(x: w * 0.058, y: h * 0.234)
        }
    }
}

/// A thing from the hanging while it is carried to Miso.
struct HeldTool: Equatable {
    let care: Care
    let point: CGPoint
    var isNearMiso: Bool { point.x > 270 && point.x < 540 && point.y > 120 }
}

/// Three small sliding doors. The open one is where you are.
struct PlaceDoors: View {
    let model: HomeModel
    let pictures: Pictures
    let stage: Stage

    private static let misoShape: Path = Path(vector: "M-78 -170C-110 -200 -104 -268 -86 -290L-92 -384L-34 -332C-12 -338 12 -338 34 -332L92 -384L86 -290C104 -268 110 -200 78 -170C40 -146 -40 -146 -78 -170Z") ?? Path()

    var body: some View {
        ForEach(Array(Place.allCases.enumerated()), id: \.element) { i, place in
            Button { model.open(place) } label: { door(place) }
                .buttonStyle(.plain)
                .accessibilityAddTraits(place == .home ? .isSelected : [])
                .placed(x: 52 + 58 * Double(i), y: 302, width: 56, height: 74, on: stage)
        }
    }

    private func door(_ place: Place) -> some View {
        let s = stage.scale, here = place == .home
        return ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                view(of: place)
                    .saturation(here ? 1 : 0.7)
                    .colorMultiply(Color(white: here ? 1 : 0.62))
                if here {
                    Canvas { context, _ in
                        context.scaleBy(x: s * 13 / 240, y: s * 13 / 240)
                        context.translateBy(x: 120, y: 400)
                        context.fill(Self.misoShape, with: .color(Color(hex: "#E79A58")))
                    }
                    .frame(width: 13 * s, height: 14 * s)
                    .shadow(color: Color(hex: "#140E0A").opacity(0.8), radius: 1)
                    .offset(x: 9.5 * s, y: 35 * s)
                }
                pictures[.door].resizable().frame(width: 34.3 * s, height: 48.9 * s).offset(x: (here ? 33.3 : 8.4) * s, y: -s)
            }
            .frame(width: 32 * s, height: 47 * s, alignment: .topLeading)
            .clipped()
            .shadow(color: Color(hex: "#080A10").opacity(0.45), radius: 2.5, y: 2)
            .offset(x: 12 * s, y: 5 * s)
            pictures[.screen].resizable().frame(width: 36.4 * s, height: 52 * s).offset(x: 10 * s, y: 2 * s)
            Text(place.word)
                .font(stage.font(12))
                .foregroundStyle(Color.words)
                .wordShade()
                .opacity(here ? 1 : 0.75)
                .fixedSize()
                .frame(width: 56 * s)
                .offset(y: 57 * s)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(.rect)
    }

    @ViewBuilder private func view(of place: Place) -> some View {
        let s = stage.scale
        switch place {
        case .home: pictures[.garden, .dusk].resizable().scaledToFill().frame(width: 32 * s, height: 47 * s).clipped()
        case .path: pictures[.path].resizable().scaledToFill().frame(width: 32 * s, height: 47 * s).clipped()
        case .memories: pictures[.wall].resizable().frame(width: 298 * s, height: 77.5 * s).offset(x: -33 * s, y: -11 * s)
        }
    }
}

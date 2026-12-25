import Charts
import SwiftUI

extension Font {
    /// Pixel letters. Their grid is a sixteenth of the size, so the size moves to the nearest one whose grid lands on whole pixels of a 3x screen.
    static func pixel(_ size: Double) -> Font {
        let step = 16.0 / 3
        return .custom(Lettering.pixels, size: max(2, (size * Lettering.pixelScale / step).rounded()) * step)
    }
}

extension Need {
    var symbol: String { ["fork.knife", "bolt.fill", "drop.fill", "gamecontroller.fill", "heart.fill"][rawValue] }
    var colors: [Color] {
        [[Color(hex: "#FFD36E"), Color(hex: "#FF8A3D")], [Color(hex: "#D3B8FF"), Color(hex: "#8A6BFF")], [Color(hex: "#9BE9FF"), Color(hex: "#3AA0FF")], [Color(hex: "#C6F78C"), Color(hex: "#3CCB7F")], [Color(hex: "#FFB3C7"), Color(hex: "#FF5C86")]][rawValue]
    }
}

extension Ability {
    var symbol: String { ["lightbulb.fill", "figure.run", "heart.fill", "paintpalette.fill", "house.fill"][rawValue] }
    var colors: [Color] {
        [[Color(hex: "#9BE9FF"), Color(hex: "#3AA0FF")], [Color(hex: "#FFD36E"), Color(hex: "#FF8A3D")], [Color(hex: "#FFB3C7"), Color(hex: "#FF5C86")], [Color(hex: "#D3B8FF"), Color(hex: "#8A6BFF")], [Color(hex: "#C6F78C"), Color(hex: "#3CCB7F")]][rawValue]
    }
}

/// Slanted cuts side by side, filling the width.
nonisolated struct Cuts: Shape {
    /// How many; nil fits as many as the height suggests.
    var count: Int?

    func path(in rect: CGRect) -> Path {
        let count = count ?? max(1, Int(rect.width / (rect.height * 1.25)))
        let lean = rect.height * 0.5, gap = count > 1 ? 1.8 : 0
        let width = (rect.width - lean - gap * Double(count - 1)) / Double(count)
        return Path { path in
            for i in 0..<count {
                let x = rect.minX + Double(i) * (width + gap)
                path.addLines([CGPoint(x: x + lean, y: rect.minY), CGPoint(x: x + lean + width, y: rect.minY), CGPoint(x: x + width, y: rect.maxY), CGPoint(x: x, y: rect.maxY)])
                path.closeSubpath()
            }
        }
    }
}

/// A row of lit cuts. The light glides to its value; a low one breathes.
struct GlowBar: View {
    let value: Double
    let colors: [Color]
    var height = 6.0
    /// The part that is new, shown brighter at the end.
    var gain = 0.0
    var count: Int?
    @State private var breathes = false
    @Environment(\.accessibilityReduceMotion) private var still
    private var isLow: Bool { value < 0.3 }

    var body: some View {
        let cuts = Cuts(count: count), dims = isLow && breathes
        cuts.fill(.black.opacity(0.45)).overlay { cuts.fill(.white.opacity(0.2)) }
            .overlay {
                GeometryReader { proxy in
                    LinearGradient(colors: colors.reversed(), startPoint: .leading, endPoint: .trailing)
                        .overlay(alignment: .trailing) { if gain > 0 { Color.white.opacity(0.55).frame(width: max(2, proxy.size.width * gain)) } }
                        .frame(width: proxy.size.width * min(1, max(0, value)))
                }
                .mask { cuts }
                .shadow(color: colors[1].opacity(dims ? 1 : 0.7), radius: dims ? 7 : 3)
                .opacity(dims ? 0.62 : 1)
            }
            .frame(height: height)
            .animation(.spring(duration: 0.7, bounce: 0.2), value: value)
            .onAppear { if !still { withAnimation(.easeInOut(duration: 1).repeatForever()) { breathes = true } } }
    }
}

/// A line of light under what is chosen.
struct ChosenLine: View {
    var body: some View { Rectangle().fill(Color.aqua).frame(height: 2).shadow(color: .aqua, radius: 5) }
}

/// What floats over the house: how the child is, where to go, who is here. Out of the way while you do something together.
struct HomeControls: View {
    struct Step: Equatable { let index: Int, count: Int, words: String }

    let facts: HomeModel.Facts
    let growth: HomeModel.Growth
    let room: String
    let step: Step?
    let partnerHere: Bool
    let hasNote: Bool
    let face: Image?
    let motion: LightMotion
    let act: (String) -> Void
    let open: (HomeView.Dialog) -> Void
    @Namespace private var places

    private static let rooms = [("bedroom", "bed.double.fill", "Bedroom"), ("bath", "shower.fill", "Bathroom"), ("kitchen", "fork.knife", "Kitchen"), ("study", "book.fill", "Study"), ("hall", "door.left.hand.open", "Hall"), ("outside", "tree.fill", "Outside")]
    private var here: String { ["nursery": "bedroom", "garden": "outside", "park": "outside"][room] ?? room }

    var body: some View {
        ZStack {
            if step == nil { shade(.top, 128); shade(.bottom, 104) } else { corners }
            if let step {
                progress(step).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).transition(.move(edge: .top).combined(with: .opacity))
            } else {
                status.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).transition(.move(edge: .top).combined(with: .opacity))
                HStack(spacing: 8) { people; tools }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).transition(.move(edge: .top).combined(with: .opacity))
                rail.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.top, 10)
        .animation(.spring(duration: 0.45, bounce: 0.15), value: step == nil)
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    /// The edge of the screen darkens softly, so words and symbols stay readable over any room.
    private func shade(_ edge: VerticalEdge, _ height: Double) -> some View {
        let isTop = edge == .top, dusk = Color(hex: "#150D30")
        return LinearGradient(colors: [dusk.opacity(0.94), dusk.opacity(0.84), dusk.opacity(0.5), .clear], startPoint: isTop ? .top : .bottom, endPoint: isTop ? .bottom : .top)
            .frame(height: height).padding(.horizontal, -140).padding(isTop ? .top : .bottom, -30)
            .frame(maxHeight: .infinity, alignment: isTop ? .top : .bottom)
            .allowsHitTesting(false)
    }

    /// During an activity only the two corners darken, so nothing dims what you do together.
    private var corners: some View {
        let dusk = Color(hex: "#150D30")
        return HStack {
            RadialGradient(colors: [dusk.opacity(0.9), dusk.opacity(0.6), .clear], center: .topLeading, startRadius: 0, endRadius: 300).frame(width: 300, height: 300)
            Spacer()
            RadialGradient(colors: [dusk.opacity(0.9), dusk.opacity(0.7), .clear], center: .topTrailing, startRadius: 0, endRadius: 210).frame(width: 210, height: 210)
        }
        .padding(.horizontal, -70).padding(.top, -20)
        .frame(maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
    }

    // MARK: How the child is

    private var status: some View {
        HStack(spacing: 11) {
            Button { open(.stats) } label: {
                ZStack {
                    Circle().fill(RadialGradient(colors: [Color(hex: "#5B4A8E"), Color(hex: "#251B4A")], center: .top, startRadius: 2, endRadius: 34))
                    face?.resizable().scaledToFit().padding(6)
                    Circle().stroke(.black.opacity(0.4), lineWidth: 3)
                    Circle().trim(from: 0, to: max(0.02, growth.all)).stroke(AngularGradient(colors: [Color(hex: "#7DE8F2"), Color(hex: "#FF8A73"), Color(hex: "#7DE8F2")], center: .center), style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90)).shadow(color: Color.aqua.opacity(0.8), radius: 3)
                }
                .frame(width: 44, height: 44)
            }
            .accessibilityLabel("\(facts.name), day \(facts.day). \(Int(growth.all * 100)) percent of the way to the next age. Opens statistics.")
            Button { open(.name) } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text(facts.name).font(.pixel(18)).lineLimit(1)
                    Text(facts.away.map(\.back) ?? "Day \(facts.day)").font(.pixel(12)).foregroundStyle(.white.opacity(0.65))
                }
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
            }
            .accessibilityLabel(facts.away.map { "\(facts.name) is \($0.words), \($0.back). Change the name" } ?? "Change the name")
            HStack(spacing: 9) {
                ForEach(Need.allCases, id: \.self) { need in
                    let value = facts.needs[need.rawValue]
                    Button { act("need:\(need.rawValue)") } label: {
                        VStack(spacing: 5) {
                            Image(systemName: need.symbol).font(.system(size: 13, weight: .bold)).foregroundStyle(LinearGradient(colors: need.colors, startPoint: .top, endPoint: .bottom))
                            GlowBar(value: value, colors: need.colors, height: 7)
                        }
                        .frame(width: 48, height: 44)
                        .contentShape(.rect)
                    }
                    .accessibilityLabel("\(need.name), \(Int(value * 100)) percent")
                    .accessibilityHint("Helps with it")
                }
            }
        }
        .padding(.leading, 6).padding(.trailing, 15).padding(.vertical, 5)
    }

    // MARK: Who is here, and more

    private var people: some View {
        Button { open(.light) } label: {
            HStack(spacing: 7) {
                PersonLight(color: .coral, size: 12, motion: motion)
                Rectangle().fill(LinearGradient(colors: [.coral, partnerHere ? .aqua : .white.opacity(0.2)], startPoint: .leading, endPoint: .trailing)).frame(width: 16, height: 2).opacity(0.8)
                PersonLight(color: .aqua, size: 12).opacity(partnerHere ? 1 : 0.28)
                Text(partnerHere ? "Together" : "Just you").font(.pixel(13)).foregroundStyle(.white.opacity(partnerHere ? 1 : 0.7))
            }
            .padding(.horizontal, 13).frame(height: 38)
        }
        .accessibilityLabel(partnerHere ? "Your partner is here. Change your light." : "Your partner is away. Change your light.")
    }

    private var tools: some View {
        HStack(spacing: 0) {
            Button { open(.stats) } label: { Image(systemName: "chart.bar.xaxis").font(.system(size: 15, weight: .semibold)).frame(width: 42, height: 38).contentShape(.rect) }.accessibilityLabel("Statistics")
            Button { open(.note) } label: {
                Image(systemName: hasNote ? "envelope.badge.fill" : "envelope.fill").font(.system(size: 15, weight: .semibold)).symbolRenderingMode(.palette).foregroundStyle(hasNote ? Color.aqua : .white, .white).frame(width: 42, height: 38).contentShape(.rect)
            }
            .accessibilityLabel(hasNote ? "Read the note from your partner" : "Write a note")
        }
    }

    // MARK: Where to go

    private var rail: some View {
        HStack(spacing: 2) {
            ForEach(Self.rooms, id: \.0) { id, symbol, name in
                let isHere = here == id
                Button { act("room:\(id)") } label: {
                    HStack(spacing: 6) {
                        Image(systemName: symbol).font(.system(size: 14, weight: .semibold))
                        if isHere { Text(name).font(.pixel(14)).fixedSize() }
                    }
                    .foregroundStyle(isHere ? Color.aqua : .white.opacity(0.82))
                    .padding(.horizontal, isHere ? 14 : 0).frame(minWidth: 44, minHeight: 36)
                    .overlay(alignment: .bottom) { if isHere { ChosenLine().matchedGeometryEffect(id: "here", in: places) } }
                    .contentShape(.rect)
                }
                .accessibilityLabel(name).accessibilityAddTraits(isHere ? .isSelected : [])
            }
        }
        .padding(4)
        .animation(.spring(duration: 0.4, bounce: 0.2), value: here)
    }

    // MARK: While you do something

    private func progress(_ step: Step) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                Text(step.words).font(.pixel(15)).lineLimit(1).fixedSize()
                HStack(spacing: 4) {
                    ForEach(0..<max(1, step.count), id: \.self) { i in GlowBar(value: i < step.index ? 1 : i == step.index ? 0.5 : 0.001, colors: [Color(hex: "#C9FBFF"), .aqua], height: 7, count: 1).frame(width: max(14, 130 / Double(max(1, step.count)))).opacity(i <= step.index ? 1 : 0.45) }
                }
                .accessibilityElement().accessibilityLabel("Step \(step.index + 1) of \(step.count)")
            }
            .padding(.top, 8)
            Spacer()
            Button { act("leave") } label: { Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).frame(width: 44, height: 44).contentShape(.rect) }.accessibilityLabel("Stop")
        }
    }
}

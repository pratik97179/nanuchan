import SwiftUI

/// The note from your partner. Turn it over to write back. Without one, it is a fresh page of your own.
struct NoteLeaf: View {
    let note: (text: String, detail: String)?
    let stage: Stage
    let send: (String) -> Void
    @State private var turned = false
    @State private var reply = ""
    @FocusState private var writing: Bool

    private static let ink = Color(hex: "#24303D")

    var body: some View {
        let s = stage.scale
        ZStack {
            if let note { face(front(note)).modifier(Flip(angle: isTurned ? 180 : 0, showsFront: true)) }
            face(back).modifier(Flip(angle: isTurned ? 180 : 0, showsFront: false))
        }
        .animation(.timingCurve(0.4, 0.1, 0.2, 1, duration: 0.6), value: turned)
        .onAppear { if note == nil { writing = true } }
        .frame(width: 360 * s, height: 232 * s)
        // The keyboard covers the lower half, so the page moves up while you write.
        .offset(y: writing ? -66 * s : -6 * s)
        .animation(.easeOut(duration: 0.25), value: writing)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    private var isTurned: Bool { turned || note == nil }

    private func front(_ note: (text: String, detail: String)) -> some View {
        VStack(alignment: .leading, spacing: 10 * stage.scale) {
            Text(note.text).font(stage.font(23))
            Text(note.detail).font(stage.font(13)).foregroundStyle(Color(hex: "#5D605E"))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .bottomTrailing) {
            FoldButton(words: "Write back", mine: false, stage: stage) {
                turned = true
                writing = true
            }
            .padding(EdgeInsets(top: 0, leading: 0, bottom: -30 * stage.scale, trailing: -32 * stage.scale))
        }
    }

    private var back: some View {
        TextField("", text: $reply, prompt: Text(note == nil ? "Write a note" : "Write on the back").foregroundStyle(Color(hex: "#6C6A66")), axis: .vertical)
            .font(stage.font(22))
            .lineLimit(1...4)
            .focused($writing)
            .submitLabel(.done)
            .accessibilityLabel(note == nil ? "Your note" : "Your reply")
            .onChange(of: reply) {
                // Return puts the keyboard away instead of starting a new line.
                if reply.contains("\n") { writing = false }
                reply = String(reply.replacing("\n", with: "").prefix(120))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .overlay(alignment: .bottomTrailing) {
                FoldButton(words: "Fold and send", mine: true, stage: stage) {
                    writing = false
                    send(reply)
                }
                .padding(EdgeInsets(top: 0, leading: 0, bottom: -30 * stage.scale, trailing: -32 * stage.scale))
            }
    }

    private func face(_ content: some View) -> some View {
        let s = stage.scale
        return content
            .foregroundStyle(Self.ink)
            .padding(EdgeInsets(top: 30 * s, leading: 32 * s, bottom: 30 * s, trailing: 32 * s))
            .background {
                ZStack {
                    Color(hex: "#F7F1E3")
                    RadialGradient(colors: [Color(hex: "#FFFAF0"), Color(hex: "#FFFAF0").opacity(0)], center: UnitPoint(x: 0.2, y: 0.1), startRadius: 0, endRadius: 200 * s)
                    LinearGradient(stops: [
                        .init(color: .clear, location: 0.496), .init(color: Color(hex: "#786042").opacity(0.16), location: 0.5), .init(color: .clear, location: 0.514),
                    ], startPoint: .leading, endPoint: .trailing)
                }
                .shadow(color: Color(hex: "#060A12").opacity(0.5), radius: 15, y: 18)
            }
    }
}

/// Turns a page around its middle and shows only the side that faces you.
private struct Flip: ViewModifier, Animatable {
    nonisolated var angle: Double
    let showsFront: Bool
    nonisolated var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        let visible = (angle < 90) == showsFront
        content
            .rotation3DEffect(.degrees(showsFront ? angle : angle - 180), axis: (0, 1, 0), perspective: 0.35)
            .opacity(visible ? 1 : 0)
            .allowsHitTesting(visible)
            .accessibilityHidden(!visible)
    }
}

/// A folded corner of paper that acts as the button.
struct FoldButton: View {
    let words: String
    let mine: Bool
    let stage: Stage
    let action: () -> Void

    var body: some View {
        Button(action: action) { FoldLabel(words: words, mine: mine, stage: stage) }.buttonStyle(.plain)
    }
}

struct FoldLabel: View {
    let words: String
    let mine: Bool
    let stage: Stage

    var body: some View {
        let s = stage.scale
        Text(words)
            .font(stage.font(14))
            .foregroundStyle(Color(hex: mine ? "#4A1D14" : "#14343A"))
            .padding(.leading, 30 * s)
            .padding(.trailing, 22 * s)
            .frame(minHeight: 48 * s)
            .background(
                LinearGradient(colors: mine ? [Color(hex: "#F6B3A3"), Color(hex: "#FBCFC3")] : [Color(hex: "#A9DDE2"), Color(hex: "#C9EEF0")], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: Fold(cut: 16 * s)
            )
            .contentShape(.rect)
    }

    private struct Fold: Shape {
        let cut: Double
        nonisolated func path(in rect: CGRect) -> Path {
            Path { path in
                path.addLines([CGPoint(x: cut, y: 0), CGPoint(x: rect.maxX, y: 0), CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: 0, y: rect.maxY)])
                path.closeSubpath()
            }
        }
    }
}

/// Your own light: its name, and how it moves.
struct LightEditor: View {
    @Binding var name: String
    @Binding var motion: LightMotion
    let stage: Stage
    @FocusState private var naming: Bool

    var body: some View {
        let s = stage.scale
        ZStack {
            PersonLight(color: .coral, size: 44 * s, motion: motion)
                .shadow(color: .coral.opacity(0.5), radius: 30 * s)
                .placed(x: 400, y: 112, width: 44, height: 44, on: stage)
            VStack(spacing: 4 * s) {
                Text("Your name").font(stage.pixels(13)).foregroundStyle(Color(hex: "#F6E3DC"))
                TextField("You", text: $name)
                    .font(stage.pixels(25))
                    .foregroundStyle(Color(hex: "#FAF6EC"))
                    .multilineTextAlignment(.center)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($naming)
                    .onChange(of: name) { name = String(name.prefix(14)) }
                    .padding(.bottom, 3 * s)
                    .overlay(alignment: .bottom) { Rectangle().fill(Color.coral.opacity(0.75)).frame(height: 2) }
                    .frame(width: 230 * s)
            }
            .placed(x: 307, y: 200, width: 230, height: 70, on: stage)
            HStack(spacing: 16 * s) {
                ForEach(LightMotion.allCases) { option in
                    Button { motion = option } label: {
                        VStack(spacing: 9 * s) {
                            PersonLight(color: .coral, size: 12 * s, motion: option)
                            Text(option.rawValue.capitalized).font(stage.pixels(13)).foregroundStyle(motion == option ? Color.coral : .words)
                        }
                        .frame(width: 84 * s, height: 66 * s)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .opacity(motion == option ? 1 : 0.72)
                    .accessibilityAddTraits(motion == option ? .isSelected : [])
                }
            }
            .placed(x: 222, y: 300, width: 400, height: 66, on: stage)
        }
        // The keyboard covers the lower half, so the name moves up while you type.
        .offset(y: naming ? -96 * s : 0)
        .animation(.easeOut(duration: 0.25), value: naming)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}

/// The two of you choose the name. The one the child came with is offered.
struct NameEditor: View {
    let isNew: Bool
    let stage: Stage
    let give: (String) -> Void
    @State private var name: String
    @FocusState private var writing: Bool

    init(name: String, isNew: Bool, stage: Stage, give: @escaping (String) -> Void) {
        (self.isNew, self.stage, self.give) = (isNew, stage, give)
        _name = State(initialValue: name)
    }

    var body: some View {
        ZStack {
            Text(isNew ? "What is its name?" : "Its name").font(stage.pixels(21)).foregroundStyle(Color(hex: "#FAF6EC")).wordShade()
                .placed(x: 172, y: 112, width: 500, height: 36, on: stage)
            TextField("", text: $name, prompt: Text("Name").foregroundStyle(Color.words.opacity(0.35)))
                .font(stage.pixels(32)).foregroundStyle(Color(hex: "#FAF6EC"))
                .multilineTextAlignment(.center)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($writing)
                .onSubmit { give(name) }
                .onChange(of: name) { name = String(name.prefix(12)) }
                .accessibilityLabel("Name")
                .overlay(alignment: .bottom) { Rectangle().fill(Color.coral.opacity(0.75)).frame(height: 2) }
                .placed(x: 302, y: 160, width: 240, height: 48, on: stage)
            Button { give(name) } label: {
                Text(isNew ? "That is the name" : "Done").font(stage.pixels(15)).foregroundStyle(Color(hex: "#1B1238"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(LinearGradient(colors: [Color(hex: "#C9FBFF"), .aqua], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 9))
                    .shadow(color: .aqua.opacity(0.6), radius: 9)
            }
            .buttonStyle(.plain)
            .placed(x: 337, y: 234, width: 170, height: 42, on: stage)
        }
        
        .accessibilityAddTraits(.isModal)
    }
}

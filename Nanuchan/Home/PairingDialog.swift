import SwiftUI

/// Two lights waiting for each other: make a code for your partner, or type in theirs.
struct PairingDialog: View {
    let shared: SharedHome
    let stage: Stage

    private enum Step: Equatable { case choice, code(InviteCode), typing }
    @State private var step = Step.choice
    @State private var typed = ""
    @State private var busy = false
    @State private var problem: String?
    @FocusState private var typing: Bool

    var body: some View {
        let s = stage.scale
        ZStack {
            PersonLight(color: .coral, size: 26 * s).placed(x: 384, y: 74, width: 26, height: 26, on: stage)
            PersonLight(color: .aqua, size: 26 * s).opacity(0.55).placed(x: 434, y: 74, width: 26, height: 26, on: stage)
            Text(title)
                .font(stage.font(25)).foregroundStyle(Color(hex: "#FAF6EC"))
                .placed(x: 172, y: 116, width: 500, height: 36, on: stage)
            Text(problem ?? hint)
                .font(stage.font(14)).foregroundStyle(problem == nil ? Color(hex: "#F6E3DC") : .coral)
                .multilineTextAlignment(.center)
                .placed(x: 172, y: 152, width: 500, height: 40, on: stage)
            Group {
                if busy {
                    Text("One moment").font(stage.font(16)).foregroundStyle(Color.words)
                        .placed(x: 172, y: 224, width: 500, height: 48, on: stage)
                } else {
                    controls
                }
            }
        }
        // The keyboard covers the lower half, so everything moves up while you type.
        .offset(y: typing ? -72 * s : 0)
        .animation(.easeOut(duration: 0.25), value: typing)
        .onChange(of: problem) { if let problem { AccessibilityNotification.Announcement(problem).post() } }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    private var title: String {
        switch step {
        case .choice: "Raise Miso together"
        case .code: "Your partner types this in"
        case .typing: "Your partner's code"
        }
    }

    private var hint: String {
        switch step {
        case .choice: "One of you makes a code, the other types it in. You both sign in with Google."
        case .code: "It works once, for one day."
        case .typing: "Eight letters and numbers."
        }
    }

    @ViewBuilder private var controls: some View {
        let s = stage.scale
        switch step {
        case .choice:
            HStack(spacing: 28 * s) {
                FoldButton(words: "Make a code", mine: true, stage: stage) {
                    attempt { if let code = try await shared.invite() { step = .code(code) } }
                }
                FoldButton(words: "I have a code", mine: false, stage: stage) {
                    problem = nil
                    step = .typing
                    typing = true
                }
            }
            .placed(x: 172, y: 224, width: 500, height: 48, on: stage)
        case .code(let code):
            Text(code.spoken)
                .font(stage.font(46)).foregroundStyle(Color.coral)
                .textSelection(.enabled)
                .accessibilityLabel(code.text.map(String.init).joined(separator: " "))
                .placed(x: 172, y: 196, width: 500, height: 60, on: stage)
            ShareLink(item: "Raise Miso with me in Nanuchan. My code is \(code.spoken)") { FoldLabel(words: "Send it", mine: true, stage: stage) }
                .buttonStyle(.plain)
                .placed(x: 172, y: 272, width: 500, height: 48, on: stage)
        case .typing:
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
            if !typing {
                FoldButton(words: "Join", mine: false, stage: stage, action: join)
                    .placed(x: 172, y: 262, width: 500, height: 48, on: stage)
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

    /// The dialog closes by itself once both of you are in.
    private func attempt(_ work: @escaping () async throws -> Void) {
        typing = false
        busy = true
        problem = nil
        Task {
            do { try await work() } catch { problem = SharedHome.words(for: error) }
            busy = false
        }
    }
}

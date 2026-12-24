import SwiftUI

/// A character drawing: a tree of filled and stroked shapes, some of which move on their own.
nonisolated struct Figure: Sendable {
    enum Part: String, Decodable, Sendable {
        case blink, earR, earL, sway, head, look
        /// Only in the egg and the baby.
        case wag, peek, reach, wiggle, stepA, stepB
        /// The letters over a sleeping Miso, fading in and out.
        case doze = "tw"
    }

    private struct Source: Decodable {
        var transform: [Double]?
        var clip: String?
        var opacity: Double?
        var motion: Part?
        var children: [Source]?
        var path: String?
        var fill: String?
        var stroke: String?
        var width: Double?
    }

    private struct Node: Sendable {
        var transform: CGAffineTransform?
        var clip: Path?
        var opacity: Double
        var motion: Part?
        var children: [Node]
        var path: Path?
        var fill: Color?
        var stroke: Color?
        var width: Double
    }

    enum LoadError: Error {
        case missingFile(String)
        case badPath(String)
    }

    private let root: Node

    /// Loads every figure in a bundled file, keyed by name.
    static func load(_ name: String, from bundle: Bundle = .main) throws -> [String: Figure] {
        guard let url = bundle.url(forResource: name, withExtension: "json") else { throw LoadError.missingFile(name) }
        return try JSONDecoder().decode([String: Source].self, from: Data(contentsOf: url))
            .mapValues { Figure(root: try node($0)) }
    }

    private static func node(_ source: Source) throws -> Node {
        func path(_ text: String?) throws -> Path? {
            guard let text else { return nil }
            guard let path = Path(vector: text) else { throw LoadError.badPath(text) }
            return path
        }
        return Node(
            transform: source.transform.map { CGAffineTransform(a: $0[0], b: $0[1], c: $0[2], d: $0[3], tx: $0[4], ty: $0[5]) },
            clip: try path(source.clip),
            opacity: source.opacity ?? 1,
            motion: source.motion,
            children: try (source.children ?? []).map(node),
            path: try path(source.path),
            fill: source.fill.map(Color.init(hex:)),
            stroke: source.stroke.map(Color.init(hex:)),
            width: source.width ?? 1
        )
    }

    func draw(in context: GraphicsContext, motion: (Part) -> IdleMotion.Pose) {
        draw(root, in: context, motion: motion)
    }

    private func draw(_ node: Node, in parent: GraphicsContext, motion: (Part) -> IdleMotion.Pose) {
        var context = parent
        if let transform = node.transform { context.concatenate(transform) }
        if let part = node.motion {
            let pose = motion(part)
            context.concatenate(pose.transform)
            context.opacity *= pose.opacity
        }
        if let clip = node.clip { context.clip(to: clip) }
        context.opacity *= node.opacity
        if let path = node.path {
            if let fill = node.fill { context.fill(path, with: .color(fill)) }
            if let stroke = node.stroke {
                context.stroke(path, with: .color(stroke), style: StrokeStyle(lineWidth: node.width, lineCap: .round, lineJoin: .round))
            }
        }
        for child in node.children { draw(child, in: context, motion: motion) }
    }
}

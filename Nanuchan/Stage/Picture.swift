import SwiftUI

/// A picture as the drawing code writes it (a small part of SVG), read into shapes that can be drawn again and again.
struct Picture {
    enum Ink {
        case color(Color)
        case radial(Gradient, center: CGPoint, radius: Double, squeeze: CGAffineTransform)
        case linear(Gradient, from: CGPoint, to: CGPoint, squeeze: CGAffineTransform)
    }

    indirect enum Node {
        case fill(Path, Ink)
        case stroke(Path, Ink, StrokeStyle)
        /// An ellipse with a blurred edge. Drawn as a gradient, because real blurring is slow.
        case soft(center: CGPoint, radii: CGSize, blur: Double, Color)
        /// Something that is painted once and then used as a finished image.
        case sprite(String)
        case group([Node], Group)
    }

    struct Group {
        var transform = CGAffineTransform.identity
        var opacity = 1.0
        var clip: Path?
        var blur = 0.0
        var blend = GraphicsContext.BlendMode.normal

        var isPlain: Bool { transform.isIdentity && opacity == 1 && clip == nil && blur == 0 && blend == .normal }
    }

    var nodes: [Node] = []

    func draw(in context: GraphicsContext, sprites: SpriteShop) { Self.draw(nodes, in: context, sprites) }

    private static func draw(_ nodes: [Node], in context: GraphicsContext, _ sprites: SpriteShop) {
        for node in nodes {
            switch node {
            case .fill(let path, let ink):
                paint(ink, in: context) { $0.fill(path.applying($2), with: $1) }
            case .stroke(let path, let ink, let style):
                paint(ink, in: context) { layer, shading, _ in layer.stroke(path, with: shading, style: style) }
            case .soft(let center, let radii, let blur, let color):
                shade(center, radii, blur, color, in: context)
            case .sprite(let name):
                if let sprite = sprites[name] { context.draw(sprite.image, in: sprite.box) }
            case .group(let children, let group):
                var layer = context
                layer.concatenate(group.transform)
                if let clip = group.clip { layer.clip(to: clip) }
                if group.opacity == 1, group.blur == 0, group.blend == .normal {
                    draw(children, in: layer, sprites)
                } else {
                    layer.opacity *= group.opacity
                    layer.blendMode = group.blend
                    if group.blur > 0 { layer.addFilter(.blur(radius: group.blur)) }
                    layer.drawLayer { draw(children, in: $0, sprites) }
                }
            }
        }
    }

    /// A gradient may be squeezed. The shape then has to be stretched by as much, so it keeps its form.
    private static func paint(_ ink: Ink, in context: GraphicsContext, _ work: (GraphicsContext, GraphicsContext.Shading, CGAffineTransform) -> Void) {
        switch ink {
        case .color(let color):
            work(context, .color(color), .identity)
        case .radial(let gradient, let center, let radius, let squeeze):
            var layer = context
            if !squeeze.isIdentity { layer.concatenate(squeeze) }
            work(layer, .radialGradient(gradient, center: center, startRadius: 0, endRadius: radius), squeeze.isIdentity ? .identity : squeeze.inverted())
        case .linear(let gradient, let from, let to, let squeeze):
            var layer = context
            if !squeeze.isIdentity { layer.concatenate(squeeze) }
            work(layer, .linearGradient(gradient, startPoint: from, endPoint: to), squeeze.isIdentity ? .identity : squeeze.inverted())
        }
    }

    private static func shade(_ center: CGPoint, _ radii: CGSize, _ blur: Double, _ color: Color, in context: GraphicsContext) {
        let wide = radii.width + blur * 2, high = radii.height + blur * 2, edge = max(0, (radii.width - blur * 2) / wide)
        let stops = (0...6).map { i in
            let t = Double(i) / 6
            return Gradient.Stop(color: color.opacity(1 - t * t * (3 - 2 * t)), location: edge + (1 - edge) * t)
        }
        var layer = context
        layer.translateBy(x: center.x, y: center.y)
        layer.scaleBy(x: 1, y: high / wide)
        layer.fill(Path(ellipseIn: CGRect(x: -wide, y: -wide, width: wide * 2, height: wide * 2)), with: .radialGradient(Gradient(stops: stops), center: .zero, startRadius: 0, endRadius: wide))
    }

    /// How much room the picture takes.
    func box(sprites: SpriteShop) -> CGRect { Self.box(nodes, sprites) }

    private static func box(_ nodes: [Node], _ sprites: SpriteShop) -> CGRect {
        nodes.reduce(CGRect.null) { all, node in
            let box: CGRect = switch node {
            case .fill(let path, _): path.boundingRect
            case .stroke(let path, _, let style): path.boundingRect.insetBy(dx: -style.lineWidth, dy: -style.lineWidth)
            case .soft(let center, let radii, let blur, _): CGRect(x: center.x, y: center.y, width: 0, height: 0).insetBy(dx: -radii.width - blur * 2, dy: -radii.height - blur * 2)
            case .sprite(let name): sprites[name]?.box ?? .null
            case .group(let children, let group): {
                var inner = Self.box(children, sprites)
                if inner.isNull { return inner }
                inner = inner.insetBy(dx: -group.blur * 3, dy: -group.blur * 3)
                if let clip = group.clip { inner = inner.intersection(clip.boundingRect) }
                return inner.isNull ? inner : inner.applying(group.transform)
            }()
            }
            return all.union(box)
        }
    }
}

/// Paints each fixed thing once, the first time it is needed.
final class SpriteShop {
    struct Sprite { let image: Image, box: CGRect }

    private var finished: [String: Sprite?] = [:]
    /// Gives the drawing for a name.
    var drawing: (String) -> Picture? = { _ in nil }

    subscript(_ name: String) -> Sprite? {
        if let known = finished[name] { return known }
        finished[name] = .some(nil)
        guard let picture = drawing(name) else { return nil }
        let box = picture.box(sprites: self).intersection(CGRect(x: -2000, y: -2000, width: 6000, height: 6000)).insetBy(dx: -2, dy: -2)
        guard !box.isNull, box.width > 0, box.height > 0 else { return nil }
        let renderer = ImageRenderer(content: Canvas { context, _ in
            var context = context
            context.translateBy(x: -box.minX, y: -box.minY)
            picture.draw(in: context, sprites: self)
        }.frame(width: box.width, height: box.height))
        // Light laid over a whole room is all soft edges.
        renderer.scale = name.hasPrefix("light:") ? 0.5 : max(box.width, box.height) > 700 ? 2 : 3
        guard let image = renderer.uiImage else { return nil }
        let sprite = Sprite(image: Image(uiImage: image), box: box)
        finished[name] = sprite
        return sprite
    }

    func forget() { finished = [:] }
}

import CoreText
import SwiftUI

/// Reads the drawing code's text. It runs for every picture on screen, so it works on bytes and copies nothing.
struct PictureReader {
    fileprivate enum Definition { case ink(Picture.Ink), clip(Path) }
    private enum Name: Int {
        case id, d, x, y, cx, cy, r, rx, ry, width, height, x1, y1, x2, y2, fill, stroke, strokeWidth, cap, join, dash, dashOffset, pathLength, opacity, fillOpacity, transform, clip, filter, style, offset, stopColor, stopOpacity, gradientTransform, fontSize, anchor, paintOrder, href, family
        private static let words: [String: Name] = [
            "id": .id, "d": .d, "x": .x, "y": .y, "cx": .cx, "cy": .cy, "r": .r, "rx": .rx, "ry": .ry, "width": .width, "height": .height, "x1": .x1, "y1": .y1, "x2": .x2, "y2": .y2,
            "fill": .fill, "stroke": .stroke, "stroke-width": .strokeWidth, "stroke-linecap": .cap, "stroke-linejoin": .join, "stroke-dasharray": .dash, "stroke-dashoffset": .dashOffset, "pathLength": .pathLength,
            "opacity": .opacity, "fill-opacity": .fillOpacity, "transform": .transform, "clip-path": .clip, "filter": .filter, "style": .style, "offset": .offset, "stop-color": .stopColor, "stop-opacity": .stopOpacity,
            "gradientTransform": .gradientTransform, "font-size": .fontSize, "text-anchor": .anchor, "paint-order": .paintOrder, "href": .href, "font-family": .family,
        ]
        static let all: [UInt64: Name] = {
            var all: [UInt64: Name] = [:]
            for (word, name) in words {
                var hash = seed
                for byte in word.utf8 { hash = (hash ^ UInt64(byte)) &* prime }
                all[hash] = name
            }
            return all
        }()
        static let seed: UInt64 = 0xcbf2_9ce4_8422_2325, prime: UInt64 = 0x100_0000_01b3
    }

    private var definitions: [String: Definition]
    private var bytes = UnsafeBufferPointer<UInt8>(start: nil, count: 0)
    private var at = 0
    private var values = [(from: Int, to: Int)](repeating: (0, 0), count: 40)
    private var present: UInt64 = 0

    private init(definitions: [String: Definition]) { self.definitions = definitions }

    /// Gradients that many pictures share.
    struct Shared {
        fileprivate var definitions: [String: Definition] = [:]
        init() {}
        init(_ text: String) {
            var reader = PictureReader(definitions: [:])
            _ = reader.read(text)
            definitions = reader.definitions
        }
    }

    static func picture(_ text: String, shared: Shared = Shared()) -> Picture {
        var reader = PictureReader(definitions: shared.definitions)
        return reader.read(text)
    }

    private mutating func read(_ text: String) -> Picture {
        var text = text
        return text.withUTF8 { buffer in
            bytes = buffer
            at = 0
            return Picture(nodes: children(blur: 0))
        }
    }

    // MARK: Elements

    private enum Tag { case group, path, ellipse, circle, rect, text, use, defs, clip, linear, radial, stop, other }

    /// Reads until the end of the element that is open.
    private mutating func children(blur: Double) -> [Picture.Node] {
        var nodes: [Picture.Node] = []
        while let start = next("<") {
            at = start + 1
            guard at < bytes.count else { break }
            if bytes[at] == UInt8(ascii: "/") {
                at = (next(">") ?? bytes.count - 1) + 1
                return nodes
            }
            let (tag, isEmpty) = open()
            switch tag {
            case .group:
                var group = Picture.Group()
                if has(.transform) { group.transform = transform(.transform) }
                group.opacity = number(.opacity, or: 1)
                if let name = reference(.clip), case .clip(let path)? = definitions[name] { group.clip = path }
                let filter = reference(.filter).flatMap { Double($0.dropFirst()) } ?? 0
                group.blend = blend()
                let inner = isEmpty ? [] : children(blur: filter > 0 ? filter : blur)
                guard !inner.isEmpty, group.opacity > 0 else { continue }
                // Blurred ellipses blur themselves.
                if filter > 0, !Self.isSoft(inner) { group.blur = filter }
                if group.isPlain { nodes += inner } else { nodes.append(.group(inner, group)) }
            case .path: shape(path(.d), blur: 0, into: &nodes)
            case .ellipse, .circle:
                let center = CGPoint(x: number(.cx, or: 0), y: number(.cy, or: 0)), across = tag == .circle ? number(.r, or: 0) : number(.rx, or: 0), down = tag == .circle ? across : number(.ry, or: 0)
                guard across > 0, down > 0 else { continue }
                if blur > 0, !has(.stroke), !has(.transform), case .color(let color)? = ink(.fill, fade: number(.opacity, or: 1)) {
                    nodes.append(.soft(center: center, radii: CGSize(width: across, height: down), blur: blur, color))
                } else {
                    shape(Path(ellipseIn: CGRect(x: center.x - across, y: center.y - down, width: across * 2, height: down * 2)), blur: blur, into: &nodes)
                }
            case .rect:
                let box = CGRect(x: number(.x, or: 0), y: number(.y, or: 0), width: number(.width, or: 0), height: number(.height, or: 0)), corner = number(.rx, or: 0)
                shape(corner > 0 ? Path(roundedRect: box, cornerRadius: corner) : Path(box), blur: blur, into: &nodes)
            case .text:
                let end = next("<") ?? bytes.count, words = isEmpty ? "" : String(decoding: bytes[at..<end], as: UTF8.self)
                at = (next(">") ?? bytes.count - 1) + 1
                letters(words, into: &nodes)
            case .use:
                if let name = string(.href) { place([.sprite(String(name.dropFirst()))], into: &nodes) }
            case .clip:
                let name = string(.id) ?? ""
                var hole = Path()
                if !isEmpty {
                    for case .fill(let path, _) in children(blur: 0) { hole.addPath(path) }
                }
                definitions[name] = .clip(hole)
            case .linear, .radial: gradient(tag, isEmpty: isEmpty)
            case .defs, .other: if !isEmpty { nodes += children(blur: blur) }
            case .stop: break
            }
        }
        return nodes
    }

    private static func isSoft(_ nodes: [Picture.Node]) -> Bool {
        nodes.allSatisfy { node in
            switch node {
            case .soft: true
            case .group(let inner, _): isSoft(inner)
            default: false
            }
        }
    }

    /// Puts something where its own transform and opacity want it.
    private mutating func place(_ things: [Picture.Node], into nodes: inout [Picture.Node]) {
        var group = Picture.Group()
        if has(.transform) { group.transform = transform(.transform) }
        group.opacity = number(.opacity, or: 1)
        if group.isPlain { nodes += things } else if group.opacity > 0 { nodes.append(.group(things, group)) }
    }

    private mutating func shape(_ path: Path, blur: Double, into nodes: inout [Picture.Node]) {
        let fade = number(.opacity, or: 1)
        guard fade > 0 else { return }
        var things: [Picture.Node] = []
        if let ink = ink(.fill, fallback: .black, fade: fade * number(.fillOpacity, or: 1)) { things.append(.fill(path, ink)) }
        if has(.stroke), let ink = ink(.stroke, fade: fade) {
            var style = StrokeStyle(lineWidth: number(.strokeWidth, or: 1), lineCap: .butt, lineJoin: .miter, miterLimit: 4), line = path
            switch first(.cap) { case UInt8(ascii: "r"): style.lineCap = .round; case UInt8(ascii: "s"): style.lineCap = .square; default: break }
            switch first(.join) { case UInt8(ascii: "r"): style.lineJoin = .round; case UInt8(ascii: "b"): style.lineJoin = .bevel; default: break }
            if has(.style), string(.style)?.contains("linecap:butt") == true { style.lineCap = .butt }
            if has(.dash) {
                let dash = numbers(.dash)
                if has(.pathLength) {
                    // A line that is still being drawn.
                    line = path.trimmedPath(from: 0, to: min(1, max(0, dash.first ?? 1)))
                } else {
                    style.dash = dash.map { CGFloat($0) }
                    style.dashPhase = number(.dashOffset, or: 0)
                }
            }
            things.append(.stroke(line, ink, style))
        }
        if has(.transform) { nodes.append(.group(things, Picture.Group(transform: transform(.transform)))) } else { nodes += things }
    }

    private mutating func letters(_ words: String, into nodes: inout [Picture.Node]) {
        guard !words.isEmpty else { return }
        let size = number(.fontSize, or: 16), (outline, width) = (string(.family) == "Pixel" ? Glyphs.pixels : Glyphs.brush)[words]
        let anchor = first(.anchor), shift = anchor == UInt8(ascii: "m") ? -width / 2 : anchor == UInt8(ascii: "e") ? -width : 0
        let path = outline.applying(CGAffineTransform(translationX: number(.x, or: 0), y: number(.y, or: 0)).scaledBy(x: size, y: size).translatedBy(x: shift, y: 0))
        var things: [Picture.Node] = []
        shape(path, blur: 0, into: &things)
        if has(.paintOrder), case .group(let inner, let group)? = things.first { things = [.group(inner.reversed(), group)] } else if has(.paintOrder) { things.reverse() }
        nodes += things
    }

    private mutating func gradient(_ tag: Tag, isEmpty: Bool) {
        let name = string(.id) ?? "", squeeze = has(.gradientTransform) ? transform(.gradientTransform) : .identity
        let from = CGPoint(x: number(.x1, or: 0), y: number(.y1, or: 0)), to = CGPoint(x: number(.x2, or: 0), y: number(.y2, or: 0))
        let center = CGPoint(x: number(.cx, or: 0), y: number(.cy, or: 0)), radius = number(.r, or: 0)
        var stops: [Gradient.Stop] = []
        while !isEmpty, let start = next("<") {
            at = start + 1
            if bytes[at] == UInt8(ascii: "/") {
                at = (next(">") ?? bytes.count - 1) + 1
                break
            }
            guard open().tag == .stop else { continue }
            stops.append(Gradient.Stop(color: color(.stopColor, fade: number(.stopOpacity, or: 1)) ?? .clear, location: number(.offset, or: 0)))
        }
        let gradient = Gradient(stops: stops)
        definitions[name] = .ink(tag == .radial ? .radial(gradient, center: center, radius: radius, squeeze: squeeze) : .linear(gradient, from: from, to: to, squeeze: squeeze))
    }

    // MARK: Bytes

    private func next(_ character: Unicode.Scalar) -> Int? {
        let wanted = UInt8(ascii: character)
        var i = at
        while i < bytes.count {
            if bytes[i] == wanted { return i }
            i += 1
        }
        return nil
    }

    /// Reads a tag with everything written in it.
    private mutating func open() -> (tag: Tag, isEmpty: Bool) {
        let start = at
        while at < bytes.count, bytes[at] > 0x20, bytes[at] != UInt8(ascii: ">"), bytes[at] != UInt8(ascii: "/") { at += 1 }
        let length = at - start, letter = bytes[start]
        let tag: Tag = switch (letter, length) {
        case (UInt8(ascii: "g"), 1): .group
        case (UInt8(ascii: "p"), 4): .path
        case (UInt8(ascii: "e"), 7): .ellipse
        case (UInt8(ascii: "c"), 6): .circle
        case (UInt8(ascii: "r"), 4): .rect
        case (UInt8(ascii: "t"), 4): .text
        case (UInt8(ascii: "u"), 3): .use
        case (UInt8(ascii: "d"), 4): .defs
        case (UInt8(ascii: "c"), 8): .clip
        case (UInt8(ascii: "l"), 14): .linear
        case (UInt8(ascii: "r"), 14): .radial
        case (UInt8(ascii: "s"), 4): .stop
        default: .other
        }
        present = 0
        while at < bytes.count {
            let byte = bytes[at]
            if byte == UInt8(ascii: ">") {
                at += 1
                return (tag, false)
            }
            if byte == UInt8(ascii: "/") {
                at = (next(">") ?? bytes.count - 1) + 1
                return (tag, true)
            }
            if byte <= 0x20 {
                at += 1
                continue
            }
            var hash = Name.seed
            while at < bytes.count, bytes[at] != UInt8(ascii: "="), bytes[at] > 0x20, bytes[at] != UInt8(ascii: ">") {
                hash = (hash ^ UInt64(bytes[at])) &* Name.prime
                at += 1
            }
            guard at < bytes.count, bytes[at] == UInt8(ascii: "=") else { continue }
            at += 2
            let from = at
            while at < bytes.count, bytes[at] != UInt8(ascii: "\"") { at += 1 }
            if let name = Name.all[hash] {
                values[name.rawValue] = (from, at)
                present |= 1 << UInt64(name.rawValue)
            }
            at += 1
        }
        return (tag, true)
    }

    private func has(_ name: Name) -> Bool { present & (1 << UInt64(name.rawValue)) != 0 }
    private func first(_ name: Name) -> UInt8? { has(name) && values[name.rawValue].from < values[name.rawValue].to ? bytes[values[name.rawValue].from] : nil }
    private func string(_ name: Name) -> String? { has(name) ? String(decoding: bytes[values[name.rawValue].from..<values[name.rawValue].to], as: UTF8.self) : nil }

    /// The name in `url(#name)`.
    private func reference(_ name: Name) -> String? {
        guard has(name) else { return nil }
        let (from, to) = values[name.rawValue]
        return to - from > 6 ? String(decoding: bytes[(from + 5)..<(to - 1)], as: UTF8.self) : nil
    }

    private func blend() -> GraphicsContext.BlendMode {
        guard let style = string(.style) else { return .normal }
        return style.contains("multiply") ? .multiply : style.contains("screen") ? .screen : style.contains("soft-light") ? .softLight : style.contains("hard-light") ? .hardLight : .normal
    }

    // MARK: Colours

    private func ink(_ name: Name, fallback: Color? = nil, fade: Double = 1) -> Picture.Ink? {
        guard has(name) else { return fallback.map { .color($0.opacity(fade)) } }
        if first(name) == UInt8(ascii: "u") {
            guard let reference = reference(name), case .ink(let ink)? = definitions[reference] else { return nil }
            guard fade < 1 else { return ink }
            func faded(_ gradient: Gradient) -> Gradient { Gradient(stops: gradient.stops.map { Gradient.Stop(color: $0.color.opacity(fade), location: $0.location) }) }
            return switch ink {
            case .color(let color): .color(color.opacity(fade))
            case .radial(let gradient, let center, let radius, let squeeze): .radial(faded(gradient), center: center, radius: radius, squeeze: squeeze)
            case .linear(let gradient, let from, let to, let squeeze): .linear(faded(gradient), from: from, to: to, squeeze: squeeze)
            }
        }
        return color(name, fade: fade).map { .color($0) }
    }

    private func color(_ name: Name, fade: Double) -> Color? {
        let (from, to) = values[name.rawValue]
        guard has(name), to > from else { return nil }
        guard bytes[from] == UInt8(ascii: "#") else { return bytes[from] == UInt8(ascii: "w") ? .white.opacity(fade) : nil }
        func digit(_ i: Int) -> Double {
            let byte = bytes[i]
            return Double(byte <= UInt8(ascii: "9") ? byte - UInt8(ascii: "0") : (byte | 0x20) - UInt8(ascii: "a") + 10)
        }
        if to - from == 4 { return Color(.sRGB, red: digit(from + 1) / 15, green: digit(from + 2) / 15, blue: digit(from + 3) / 15, opacity: fade) }
        guard to - from >= 7 else { return nil }
        return Color(.sRGB, red: (digit(from + 1) * 16 + digit(from + 2)) / 255, green: (digit(from + 3) * 16 + digit(from + 4)) / 255, blue: (digit(from + 5) * 16 + digit(from + 6)) / 255, opacity: fade)
    }

    // MARK: Numbers

    private struct Numbers {
        let bytes: UnsafeBufferPointer<UInt8>
        var at: Int
        let end: Int

        mutating func skip() { while at < end, bytes[at] <= 0x20 || bytes[at] == UInt8(ascii: ",") { at += 1 } }
        var startsNumber: Bool { at < end && (bytes[at] >= UInt8(ascii: "0") && bytes[at] <= UInt8(ascii: "9") || bytes[at] == UInt8(ascii: "-") || bytes[at] == UInt8(ascii: ".") || bytes[at] == UInt8(ascii: "+")) }

        mutating func next() -> Double? {
            skip()
            guard startsNumber else { return nil }
            var sign = 1.0, value = 0.0, place = 1.0
            if bytes[at] == UInt8(ascii: "-") { sign = -1; at += 1 } else if bytes[at] == UInt8(ascii: "+") { at += 1 }
            while at < end, bytes[at] >= UInt8(ascii: "0"), bytes[at] <= UInt8(ascii: "9") { value = value * 10 + Double(bytes[at] - UInt8(ascii: "0")); at += 1 }
            if at < end, bytes[at] == UInt8(ascii: ".") {
                at += 1
                while at < end, bytes[at] >= UInt8(ascii: "0"), bytes[at] <= UInt8(ascii: "9") { place /= 10; value += Double(bytes[at] - UInt8(ascii: "0")) * place; at += 1 }
            }
            if at + 1 < end, bytes[at] == UInt8(ascii: "e") {
                at += 1
                let power = next() ?? 0
                value *= pow(10, power)
            }
            return sign * value
        }
        /// The two switches of an arc are single digits.
        mutating func flag() -> Bool {
            skip()
            defer { at += 1 }
            return at < end && bytes[at] == UInt8(ascii: "1")
        }
    }

    private func reader(_ name: Name) -> Numbers { Numbers(bytes: bytes, at: values[name.rawValue].from, end: values[name.rawValue].to) }

    private func number(_ name: Name, or other: Double) -> Double {
        guard has(name) else { return other }
        var numbers = reader(name)
        return numbers.next() ?? other
    }

    private func numbers(_ name: Name) -> [Double] {
        var numbers = reader(name), all: [Double] = []
        while let number = numbers.next() { all.append(number) }
        return all
    }

    private func transform(_ name: Name) -> CGAffineTransform {
        var result = CGAffineTransform.identity, numbers = reader(name)
        while true {
            numbers.skip()
            guard numbers.at < numbers.end else { return result }
            let kind = bytes[numbers.at], second = numbers.at + 4 < numbers.end ? bytes[numbers.at + 4] : 0
            while numbers.at < numbers.end, bytes[numbers.at] != UInt8(ascii: "(") { numbers.at += 1 }
            numbers.at += 1
            var values: (Double, Double?, Double?, Double?, Double?, Double?) = (numbers.next() ?? 0, numbers.next(), nil, nil, nil, nil)
            values.2 = numbers.next(); values.3 = numbers.next(); values.4 = numbers.next(); values.5 = numbers.next()
            while numbers.at < numbers.end, bytes[numbers.at] != UInt8(ascii: ")") { numbers.at += 1 }
            numbers.at += 1
            switch kind {
            case UInt8(ascii: "t"): result = result.translatedBy(x: values.0, y: values.1 ?? 0)
            case UInt8(ascii: "r"):
                let x = values.1 ?? 0, y = values.2 ?? 0
                result = result.translatedBy(x: x, y: y).rotated(by: values.0 * .pi / 180).translatedBy(x: -x, y: -y)
            case UInt8(ascii: "m"): result = CGAffineTransform(a: values.0, b: values.1 ?? 0, c: values.2 ?? 0, d: values.3 ?? 1, tx: values.4 ?? 0, ty: values.5 ?? 0).concatenating(result)
            default:
                if second == UInt8(ascii: "X") { result = CGAffineTransform(a: 1, b: 0, c: tan(values.0 * .pi / 180), d: 1, tx: 0, ty: 0).concatenating(result) }
                else if second == UInt8(ascii: "Y") { result = CGAffineTransform(a: 1, b: tan(values.0 * .pi / 180), c: 0, d: 1, tx: 0, ty: 0).concatenating(result) }
                else { result = result.scaledBy(x: values.0, y: values.1 ?? values.0) }
            }
        }
    }

    // MARK: Lines

    private func path(_ name: Name) -> Path {
        guard has(name) else { return Path() }
        var numbers = reader(name), path = Path(), command = UInt8(ascii: "M"), here = CGPoint.zero, start = CGPoint.zero, bend: CGPoint?, isCurve = false
        while true {
            numbers.skip()
            guard numbers.at < numbers.end else { return path }
            if !numbers.startsNumber {
                command = bytes[numbers.at]
                numbers.at += 1
                if command | 0x20 == UInt8(ascii: "z") {
                    path.closeSubpath()
                    here = start
                    bend = nil
                    continue
                }
            }
            let isRelative = command >= UInt8(ascii: "a"), before = numbers.at
            func point(_ numbers: inout Numbers) -> CGPoint {
                let x = numbers.next() ?? 0, y = numbers.next() ?? 0
                return isRelative ? CGPoint(x: here.x + x, y: here.y + y) : CGPoint(x: x, y: y)
            }
            switch command & 0xDF {
            case UInt8(ascii: "M"):
                here = point(&numbers)
                start = here
                path.move(to: here)
                command = isRelative ? UInt8(ascii: "l") : UInt8(ascii: "L")
                bend = nil
            case UInt8(ascii: "L"):
                here = point(&numbers)
                path.addLine(to: here)
                bend = nil
            case UInt8(ascii: "H"):
                here.x = (numbers.next() ?? 0) + (isRelative ? here.x : 0)
                path.addLine(to: here)
                bend = nil
            case UInt8(ascii: "V"):
                here.y = (numbers.next() ?? 0) + (isRelative ? here.y : 0)
                path.addLine(to: here)
                bend = nil
            case UInt8(ascii: "Q"):
                let control = point(&numbers), end = point(&numbers)
                path.addQuadCurve(to: end, control: control)
                (here, bend, isCurve) = (end, control, false)
            case UInt8(ascii: "T"):
                let control = !isCurve ? bend.map { CGPoint(x: here.x * 2 - $0.x, y: here.y * 2 - $0.y) } ?? here : here, end = point(&numbers)
                path.addQuadCurve(to: end, control: control)
                (here, bend, isCurve) = (end, control, false)
            case UInt8(ascii: "C"):
                let first = point(&numbers), second = point(&numbers), end = point(&numbers)
                path.addCurve(to: end, control1: first, control2: second)
                (here, bend, isCurve) = (end, second, true)
            case UInt8(ascii: "S"):
                let first = isCurve ? bend.map { CGPoint(x: here.x * 2 - $0.x, y: here.y * 2 - $0.y) } ?? here : here, second = point(&numbers), end = point(&numbers)
                path.addCurve(to: end, control1: first, control2: second)
                (here, bend, isCurve) = (end, second, true)
            case UInt8(ascii: "A"):
                let across = numbers.next() ?? 0, down = numbers.next() ?? 0, turn = numbers.next() ?? 0, isLarge = numbers.flag(), sweeps = numbers.flag(), end = point(&numbers)
                Self.arc(from: here, to: end, across, down, turn: turn * .pi / 180, isLarge, sweeps, into: &path)
                here = end
                bend = nil
            default: return path
            }
            // Something unreadable: better a missing line than an endless loop.
            if numbers.at == before { return path }
        }
    }

    private static func arc(from: CGPoint, to: CGPoint, _ across: Double, _ down: Double, turn: Double, _ isLarge: Bool, _ sweeps: Bool, into path: inout Path) {
        var rx = abs(across), ry = abs(down)
        guard rx > 0, ry > 0, from != to else { return path.addLine(to: to) }
        let c = cos(turn), s = sin(turn), dx = (from.x - to.x) / 2, dy = (from.y - to.y) / 2, a = c * dx + s * dy, b = -s * dx + c * dy
        let excess = a * a / (rx * rx) + b * b / (ry * ry)
        if excess > 1 { rx *= excess.squareRoot(); ry *= excess.squareRoot() }
        let under = rx * rx * b * b + ry * ry * a * a, k = (isLarge == sweeps ? -1.0 : 1) * max(0, (rx * rx * ry * ry - under) / max(under, 1e-12)).squareRoot()
        let cx = k * rx * b / ry, cy = -k * ry * a / rx, x = c * cx - s * cy + (from.x + to.x) / 2, y = s * cx + c * cy + (from.y + to.y) / 2
        let first = atan2((b - cy) / ry, (a - cx) / rx)
        var sweep = atan2((-b - cy) / ry, (-a - cx) / rx) - first
        if sweeps, sweep < 0 { sweep += 2 * .pi } else if !sweeps, sweep > 0 { sweep -= 2 * .pi }
        let pieces = max(1, Int((abs(sweep) / (.pi / 2) - 1e-6).rounded(.up))), step = sweep / Double(pieces), pull = 4 / 3 * tan(step / 4)
        func point(_ u: Double, _ v: Double) -> CGPoint { CGPoint(x: x + c * rx * u - s * ry * v, y: y + s * rx * u + c * ry * v) }
        for i in 0..<pieces {
            let u = first + Double(i) * step, v = u + step
            path.addCurve(to: point(cos(v), sin(v)), control1: point(cos(u) - pull * sin(u), sin(u) + pull * cos(u)), control2: point(cos(v) + pull * sin(v), sin(v) - pull * cos(v)))
        }
    }
}

/// Outlines of written words, one point high, so letters can be painted like everything else.
private final class Glyphs {
    static let brush = Glyphs(Lettering.name), pixels = Glyphs(Lettering.pixels, scale: Lettering.pixelScale)
    private var known: [String: (Path, Double)] = [:]
    private let font: CTFont

    private init(_ name: String, scale: Double = 1) { font = CTFontCreateWithName(name as CFString, 100 * scale, nil) }

    subscript(_ words: String) -> (Path, Double) {
        if let outline = known[words] { return outline }
        let plain = words.replacing("&amp;", with: "&").replacing("&#39;", with: "'")
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: plain, attributes: [.font: font])), outline = CGMutablePath()
        for case let run as CTRun in CTLineGetGlyphRuns(line) as NSArray {
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count), places = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &places)
            let attributes = CTRunGetAttributes(run) as NSDictionary
            let used = attributes[kCTFontAttributeName as String].map { $0 as! CTFont } ?? font
            for (glyph, place) in zip(glyphs, places) {
                if let letter = CTFontCreatePathForGlyph(used, glyph, nil) { outline.addPath(letter, transform: CGAffineTransform(translationX: place.x, y: place.y)) }
            }
        }
        let flip = CGAffineTransform(scaleX: 0.01, y: -0.01), result = (Path(outline).applying(flip), CTLineGetTypographicBounds(line, nil, nil, nil) / 100)
        if known.count > 400 { known = [:] }
        known[words] = result
        return result
    }
}

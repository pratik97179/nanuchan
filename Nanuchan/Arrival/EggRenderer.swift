import MetalKit
import SwiftUI

/// What the 3D layer should show. Changes glide or play out by themselves.
nonisolated struct EggShow: Equatable {
    /// Position in an endless row of eggs.
    var index: Int
    var isVisible = true
    var isInBasket = false
    /// When the shell is first struck.
    var struck: Date?
    /// When somebody last touched the egg alone.
    var nudged: Date?
    /// True when the person asked the phone for less motion.
    var still = false
    var dim = 1.0
}

/// The floating eggs, the egg in its basket and the shell coming apart, on a clear background.
struct EggLayer: UIViewRepresentable {
    let renderer: EggRenderer
    let show: EggShow

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: renderer.device)
        view.delegate = renderer
        view.colorPixelFormat = EggRenderer.colors
        view.depthStencilPixelFormat = EggRenderer.depths
        view.sampleCount = EggRenderer.samples
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        view.isOpaque = false
        view.isUserInteractionEnabled = false
        renderer.show = show
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) { renderer.show = show }
}

final class EggRenderer: NSObject, MTKViewDelegate {
    enum Failure: Error { case noGraphics, missing(String) }

    static let colors = MTLPixelFormat.bgra8Unorm, depths = MTLPixelFormat.depth32Float, samples = 4

    /// Laid out as in `Eggs.metal`.
    private struct Solid {
        var turn: simd_float3x3
        var middle: SIMD3<Float>
        var tint = SIMD3<Float>(1, 1, 1)
        var cracks: Float = 0, heat: Float = 0, glow: Float = 0, dim: Float = 1, sharpness: Float = 1
        var surface = Surface.painted.rawValue
    }
    private enum Surface: Int32 { case painted, bare, flat }
    private struct Picture { var middle: SIMD3<Float>, size: SIMD2<Float>, opacity: Float, dim: Float }

    let device: any MTLDevice
    let shapes: EggShapes
    var show = EggShow(index: 1)

    private let queue: any MTLCommandQueue
    private let shellPipeline: any MTLRenderPipelineState, picturePipeline: any MTLRenderPipelineState
    private let writesDepth: any MTLDepthStencilState, readsDepth: any MTLDepthStencilState
    private let corners: any MTLBuffer
    private let paints: [any MTLTexture], reliefs: [any MTLTexture]
    private let cracks: any MTLTexture, room: any MTLTexture
    private let back: any MTLTexture, front: any MTLTexture, peeks: [(wide: any MTLTexture, happy: any MTLTexture)], shade: any MTLTexture, glow: any MTLTexture

    private var before: Date?
    /// Where the row of eggs stands on its way to `show.index`.
    private var cursor = 1.0
    private var shown = 0.0
    private var chosen: Date?
    /// From floating in front of you, 0, to lying in the basket, 1.
    private var landed = 0.0
    private var shell: (break: ShellBreak, struck: Date?)?

    init(bundle: Bundle = .main) throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(), let library = device.makeDefaultLibrary() else { throw Failure.noGraphics }
        (self.device, self.queue) = (device, queue)
        shapes = try EggShapes.load(from: bundle)

        func file(_ name: String, _ type: String) throws -> URL {
            guard let url = bundle.url(forResource: name, withExtension: type) else { throw Failure.missing(name) }
            return url
        }
        let data = try Data(contentsOf: file("eggs", "bin"))
        guard let corners = data.withUnsafeBytes({ $0.baseAddress.flatMap { device.makeBuffer(bytes: $0, length: data.count) } }) else { throw Failure.noGraphics }
        self.corners = corners

        let layout = MTLVertexDescriptor()
        for (i, (format, offset)) in [(MTLVertexFormat.short4Normalized, 0), (.char4Normalized, 8), (.ushort2Normalized, 12)].enumerated() {
            layout.attributes[i].format = format
            layout.attributes[i].offset = offset
        }
        layout.layouts[0].stride = 16
        func pipeline(_ vertex: String, _ fragment: String, _ layout: MTLVertexDescriptor?) throws -> any MTLRenderPipelineState {
            let plan = MTLRenderPipelineDescriptor()
            plan.vertexFunction = library.makeFunction(name: vertex)
            plan.fragmentFunction = library.makeFunction(name: fragment)
            plan.vertexDescriptor = layout
            plan.rasterSampleCount = Self.samples
            plan.depthAttachmentPixelFormat = Self.depths
            let color = plan.colorAttachments[0]!
            color.pixelFormat = Self.colors
            color.isBlendingEnabled = layout == nil
            // Pictures come with their colour already multiplied by how solid they are.
            (color.sourceRGBBlendFactor, color.sourceAlphaBlendFactor) = (.one, .one)
            (color.destinationRGBBlendFactor, color.destinationAlphaBlendFactor) = (.oneMinusSourceAlpha, .oneMinusSourceAlpha)
            return try device.makeRenderPipelineState(descriptor: plan)
        }
        shellPipeline = try pipeline("shellCorner", "shellColor", layout)
        picturePipeline = try pipeline("pictureCorner", "pictureColor", nil)
        func depth(writes: Bool) throws -> any MTLDepthStencilState {
            let plan = MTLDepthStencilDescriptor()
            plan.depthCompareFunction = .lessEqual
            plan.isDepthWriteEnabled = writes
            guard let state = device.makeDepthStencilState(descriptor: plan) else { throw Failure.noGraphics }
            return state
        }
        writesDepth = try depth(writes: true)
        readsDepth = try depth(writes: false)

        func texture(_ pixels: CGContext, _ format: MTLPixelFormat, mips: Bool) throws -> any MTLTexture {
            let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: pixels.width, height: pixels.height, mipmapped: mips)
            guard let texture = device.makeTexture(descriptor: plan), let bytes = pixels.data else { throw Failure.noGraphics }
            texture.replace(region: MTLRegionMake2D(0, 0, pixels.width, pixels.height), mipmapLevel: 0, withBytes: bytes, bytesPerRow: pixels.bytesPerRow)
            if mips, let commands = queue.makeCommandBuffer(), let copy = commands.makeBlitCommandEncoder() {
                copy.generateMipmaps(for: texture)
                copy.endEncoding()
                commands.commit()
            }
            return texture
        }
        func canvas(_ width: Int, _ height: Int, clear: Bool) throws -> CGContext {
            let alpha: CGImageAlphaInfo = clear ? .premultipliedLast : .noneSkipLast
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: alpha.rawValue) else { throw Failure.noGraphics }
            return context
        }
        func image(_ name: String, _ type: String = "webp", _ format: MTLPixelFormat = .rgba8Unorm, clear: Bool = false, mips: Bool = true) throws -> any MTLTexture {
            guard let picture = UIImage(contentsOfFile: try file(name, type).path)?.cgImage else { throw Failure.missing(name) }
            let context = try canvas(picture.width, picture.height, clear: clear)
            context.interpolationQuality = .none
            context.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
            return try texture(context, format, mips: mips)
        }
        func soft(_ stops: [(Double, SIMD4<Double>)]) throws -> any MTLTexture {
            let context = try canvas(128, 128, clear: true), space = context.colorSpace!
            let colors = stops.map { CGColor(colorSpace: space, components: [$0.1.x, $0.1.y, $0.1.z, $0.1.w])! }
            let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: stops.map { CGFloat($0.0) })!
            context.drawRadialGradient(gradient, startCenter: CGPoint(x: 64, y: 64), startRadius: 0, endCenter: CGPoint(x: 64, y: 64), endRadius: 64, options: [])
            return try texture(context, .rgba8Unorm, mips: false)
        }
        paints = try shapes.names.indices.map { try image("paint-\($0)", "webp", .rgba8Unorm_srgb) }
        reliefs = try shapes.names.indices.map { try image("relief-\($0)") }
        cracks = try image("cracks", "png", mips: false)
        back = try image("nest-back", clear: true)
        front = try image("nest-front", clear: true)
        peeks = try shapes.names.indices.map { (try image("peek-\($0)-wide", clear: true), try image("peek-\($0)-happy", clear: true)) }
        shade = try soft([(0, [0.063, 0.043, 0.11, 0.75]), (0.45, [0.063, 0.043, 0.11, 0.32]), (1, [0.063, 0.043, 0.11, 0])])
        glow = try soft([(0, [1, 0.886, 0.667, 1]), (0.45, [1, 0.667, 0.314, 0.35]), (1, [1, 0.667, 0.314, 0])])

        let plan = MTLTextureDescriptor()
        (plan.textureType, plan.pixelFormat, plan.width, plan.height, plan.arrayLength) = (.type2DArray, .rgba16Float, 64, 32, 3)
        guard let room = device.makeTexture(descriptor: plan) else { throw Failure.noGraphics }
        try Data(contentsOf: file("light", "bin")).withUnsafeBytes { bytes in
            for slice in 0..<3 {
                room.replace(region: MTLRegionMake2D(0, 0, 64, 32), mipmapLevel: 0, slice: slice, withBytes: bytes.baseAddress! + slice * 64 * 32 * 8, bytesPerRow: 64 * 8, bytesPerImage: 0)
            }
        }
        self.room = room
        super.init()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    // MARK: One frame

    func draw(in view: MTKView) {
        let now = Date.now, elapsed = before.map { min(0.05, max(0, now.timeIntervalSince($0))) }
        before = now
        move(by: elapsed, at: now)
        guard let plan = view.currentRenderPassDescriptor, let drawable = view.currentDrawable, let commands = queue.makeCommandBuffer(), let encoder = commands.makeRenderCommandEncoder(descriptor: plan) else { return }
        encoder.setFragmentTexture(cracks, index: 2)
        encoder.setFragmentTexture(room, index: 3)
        encoder.setVertexBuffer(corners, offset: 0, index: 0)
        encoder.setRenderPipelineState(shellPipeline)
        encoder.setDepthStencilState(writesDepth)
        let sharpness = Float(view.drawableSize.width / 874 / 2)
        let time = show.still ? 0 : now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
        let hatching = show.struck.map { now.timeIntervalSince($0) } ?? -1
        if let shell { drawShell(shell.break, at: hatching, now: now, sharpness: sharpness, with: encoder) } else { drawRow(at: time, now: now, sharpness: sharpness, with: encoder) }
        encoder.setRenderPipelineState(picturePipeline)
        encoder.setDepthStencilState(readsDepth)
        drawPictures(at: hatching, with: encoder)
        encoder.endEncoding()
        commands.present(drawable)
        commands.commit()
    }

    /// Nil on the first frame, where everything starts in its place.
    private func move(by elapsed: Double?, at now: Date) {
        guard let elapsed else {
            cursor = Double(show.index)
            shown = show.isVisible ? 1 : 0
            landed = show.isInBasket ? 1 : 0
            return
        }
        cursor += (Double(show.index) - cursor) * (1 - exp(-elapsed * 9))
        shown = min(1, max(0, shown + (show.isVisible ? 1 : -1) * elapsed / 0.3))
        guard show.isInBasket else { return (landed, chosen, shell) = (0, nil, nil) }
        if chosen == nil { chosen = now }
        // A small jump for joy first.
        if let chosen, now.timeIntervalSince(chosen) > 0.5 { landed = min(1, landed + elapsed / 0.95) }
        guard landed == 1 else { return }
        if shell == nil || shell?.struck != show.struck { shell = (ShellBreak(shapes), show.struck) }
        if let struck = show.struck { shell?.break.advance(to: min(now.timeIntervalSince(struck), 12)) }
    }

    private static func ease(_ t: Double) -> Double { let t = min(1, max(0, t)); return t * t * (3 - 2 * t) }
    private static func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

    /// From a point on the 874 x 404 picture to the same spot in the scene, at any depth.
    private static func place(_ x: Double, _ y: Double, _ z: Double = 0) -> SIMD3<Float> {
        let k = (1100 - z) / 1100
        return SIMD3(Float((x - 437) * k), Float((202 - y) * k), Float(z))
    }

    // MARK: Shells

    private func paint(_ egg: Int, with encoder: any MTLRenderCommandEncoder) {
        encoder.setFragmentTexture(paints[egg], index: 0)
        encoder.setFragmentTexture(reliefs[egg], index: 1)
    }

    private func draw(_ range: EggShapes.Range, bare: Bool = false, _ solid: Solid, with encoder: any MTLRenderCommandEncoder) {
        var solid = solid
        encoder.setVertexBytes(&solid, length: MemoryLayout<Solid>.stride, index: 1)
        encoder.setFragmentBytes(&solid, length: MemoryLayout<Solid>.stride, index: 1)
        let first = bare ? range.first + range.painted : range.first, count = bare ? range.count - range.painted : range.painted
        encoder.drawIndexedPrimitives(type: .triangle, indexCount: count, indexType: .uint16, indexBuffer: corners, indexBufferOffset: shapes.corners * 16 + first * 2, instanceCount: 1, baseVertex: range.base, baseInstance: 0)
    }

    /// The chosen egg in front, its neighbours further back.
    private func drawRow(at time: Double, now: Date, sharpness: Float, with encoder: any MTLRenderCommandEncoder) {
        let near = Int(cursor.rounded()), down = Self.ease(landed), still = show.still
        let joy = chosen.map { still ? 0 : sin(min(1, now.timeIntervalSince($0) / 0.5) * .pi) * 14 } ?? 0
        for k in near - 2...near + 2 {
            let d = Double(k) - cursor, away = abs(d), isMain = k == near, own = Double(k)
            let size = (isMain ? Self.mix(94, 66, down) : 94 * Self.mix(1, 0.62, min(1, away)) * min(1, max(0, 2.1 - away)) * (1 - min(1, landed * 3))) * Self.ease(shown)
            guard size > 14 * shown + 0.5 else { continue }
            let bob = still ? 0 : sin(time * 1.5 + own * 1.7) * 5, yaw = (still ? 0.35 : sin(time * 0.55 + own) * 0.55) + d * 1.5
            let tilt = 0.2 + (still ? 0 : sin(time * 0.9 + own) * 0.05) * (1 - down), roll = (still ? 0 : sin(time * 1.1 + own * 2) * 0.06) * (1 - down)
            let turn = simd_quatf(angle: Float(tilt), axis: [1, 0, 0]) * simd_quatf(angle: Float(yaw * (1 - down)), axis: [0, 1, 0]) * simd_quatf(angle: Float(roll), axis: [0, 0, 1])
            let middle = Self.place(437 + sin(min(1.5, max(-1.5, d * 0.62))) * 330, Self.mix(203 + bob - joy + away * 8, 248, down), -away * 90 * (1 - down))
            paint(shapes.wrap(k), with: encoder)
            draw(shapes.whole, Solid(turn: simd_float3x3(turn) * Float(size), middle: middle, tint: SIMD3(repeating: Float(Self.mix(1, 0.42, min(1, away)))), dim: Float(show.dim), sharpness: sharpness), with: encoder)
        }
    }

    private func drawShell(_ shell: ShellBreak, at time: Double, now: Date, sharpness: Float, with encoder: any MTLRenderCommandEncoder) {
        var shake = ShellBreak.shake(at: time)
        if time < 0, let nudged = show.nudged {
            let since = now.timeIntervalSince(nudged)
            if since < 1 { shake.sway = sin(since * 2 * .pi * 7) * exp(-since * 5) * 0.5 }
        }
        if show.still { shake = (shake.sway * 0.15, 0) }
        let body = ShellBreak.body(sway: shake.sway, hop: shake.hop), warm = pow(min(1, max(0, (time - 1.3) / 0.65)), 2)
        let base = Solid(turn: body.turn, middle: body.place, cracks: Float(ShellBreak.cracks(at: time)), heat: Float(warm * 0.16), dim: Float(show.dim), sharpness: sharpness)
        paint(shapes.wrap(show.index), with: encoder)
        if time < ShellBreak.opens {
            // Dark inside until the light comes through.
            var hollow = base
            hollow.turn = body.turn * 0.93
            hollow.tint = SIMD3(0.024, 0.008, 0.012) + SIMD3(1, 0.5, 0.16) * Float(warm * 0.2)
            hollow.surface = Surface.flat.rawValue
            draw(shapes.whole, hollow, with: encoder)
        }
        for bit in shell.bits where bit.isShown {
            var solid = base
            if bit.kind == .cap, time >= ShellBreak.opens {
                let since = time - ShellBreak.opens, rise = rise(since)
                solid.middle = Self.place(441, 164 + rise.y * 0.9 - rise.breath - sin(min(1, since / 0.5) * .pi) * 22, 6)
                solid.turn = simd_float3x3(simd_quatf(angle: 0.16, axis: [1, 0, 0]) * simd_quatf(angle: Float(-0.16 + sin(since * 13) * exp(-since * 4) * 0.2), axis: [0, 0, 1])) * ShellBreak.size
            } else if bit.isLoose {
                (solid.middle, solid.turn) = (bit.place, bit.turn)
            } else {
                (solid.middle, solid.turn) = (body.place + body.turn * bit.place, body.turn * bit.turn)
            }
            draw(bit.range, solid, with: encoder)
            solid.surface = Surface.bare.rawValue
            solid.tint = SIMD3(0.8148, 0.7157, 0.5776)
            solid.glow = Float(min(1, max(0, (time - 0.5) / 1.4)) * 0.5)
            draw(bit.range, bare: true, solid, with: encoder)
        }
    }

    /// How far Miso still has to come up, in points, and its breathing.
    private func rise(_ since: Double) -> (y: Double, breath: Double) {
        let up = show.still ? Self.ease(since / 0.4) : 1 - exp(-since * 8.5) * cos(since * 12)
        return (92 * (1 - up), show.still ? 0 : sin(since * 2.2) * 1.2)
    }

    // MARK: Pictures

    private func drawPictures(at time: Double, with encoder: any MTLRenderCommandEncoder) {
        let dim = Float(show.dim), down = Self.ease(landed), basket = Self.ease((landed - 0.25) / 0.5)
        func draw(_ texture: any MTLTexture, _ x: Double, _ y: Double, _ width: Double, _ height: Double, z: Double = 0, opacity: Double = 1) {
            guard opacity > 0.001 else { return }
            let k = (1100 - z) / 1100
            var picture = Picture(middle: Self.place(x, y, z), size: SIMD2(Float(width * k), Float(height * k)), opacity: Float(opacity), dim: dim)
            encoder.setVertexBytes(&picture, length: MemoryLayout<Picture>.stride, index: 0)
            encoder.setFragmentBytes(&picture, length: MemoryLayout<Picture>.stride, index: 0)
            encoder.setFragmentTexture(texture, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }
        draw(shade, 437, 318, 170, 26, z: -120, opacity: 0.6 * (1 - down) * shown)
        draw(back, 437, 296.6, 254.2, 156.24, z: -88, opacity: basket)
        // The egg darkens the bottom of the basket where it rests.
        draw(shade, 437, 287, 172, 62, z: -80, opacity: basket * 0.95)
        let since = time - ShellBreak.opens
        if shell != nil, since >= 0 {
            let burst = 1 - pow(1 - min(1, since * 5), 3), rise = rise(since)
            draw(glow, 437, 235, 520 * (0.6 + 0.4 * burst), 420 * (0.6 + 0.4 * burst), opacity: exp(-since * 2.4) * 0.8 + 0.1)
            let peek = peeks[shapes.wrap(show.index)]
            draw(since > 1.15 ? peek.happy : peek.wide, 437, 209.6 + rise.y - rise.breath, 248, 235.6)
        }
        draw(front, 437, 296.6, 254.2, 156.24, z: 92, opacity: basket)
        for bit in shell?.break.bits ?? [] where bit.isLoose {
            let size = 10 + sqrt(bit.size) * 0.75, z = Double(bit.place.z) - 2
            var picture = Picture(middle: SIMD3(bit.place.x, Float(ShellBreak.floor(at: Double(bit.place.z))), Float(z)), size: SIMD2(Float(size * 2 + bit.height * 0.1), Float(size * 0.8)), opacity: Float(0.5 * max(0, 1 - bit.height / 120)), dim: dim)
            encoder.setVertexBytes(&picture, length: MemoryLayout<Picture>.stride, index: 0)
            encoder.setFragmentBytes(&picture, length: MemoryLayout<Picture>.stride, index: 0)
            encoder.setFragmentTexture(shade, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }
    }
}

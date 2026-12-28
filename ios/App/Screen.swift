import GTACore
import MetalKit
import UIKit
#if canImport(MetalFX) && !targetEnvironment(simulator)
import MetalFX
#endif

/// Same layout as `Frame` in Shaders.metal.
struct FrameUniforms {
    var viewProjection = Mat4.identity
    var shadow = (Mat4.identity, Mat4.identity)
    var eye = Float4(0, 0, 0, 0), sun = Float4(0, 0, 0, 0), sunColor = Float4(0, 0, 0, 0)
    var skyLight = Float4(0, 0, 0, 0), groundLight = Float4(0, 0, 0, 0), fog = Float4(0, 0, 0, 0)
    var right = Float4(0, 0, 0, 0), up = Float4(0, 0, 0, 0), forward = Float4(0, 0, 0, 0)
    var soil = Float4(0, 0, 0, 0), cover = Float4(0, 0, 0, 0)
    var rings = (Float4(0, 0, 0, 0), Float4(0, 0, 0, 0), Float4(0, 0, 0, 0), Float4(0, 0, 0, 0))
    var sky = Float4(1, 0, 0, 0), lamp = Float4(0, 0, 0, 0), glow = Float4(0, 0, 0, 0), water = Float4(0, 0, 0, 0)
    var origin = Float4(0, 0, 0, 0), roads = Float4(0, 0, 0, 0)
    /// The breeze under a clear sky, for which every loop was made.
    var air = Float4(1, 0, 1, 0), weather = Float4(0, 0, 0, 0), roof = Float4(0, 0, 0, 0)
    var porch = Float4(0, 0, 0, 0), yard = Float4(0, 0, 0, 0), eaves = Float4(0, 0, 0, 0)
    var noon = Float4(-0.7869, 0.5798, -0.2112, 0), dusk = Float4(-0.9094, 0.2387, 0.3410, 0), moon = Float4(0.6130, 0.2473, 0.7504, 0)
    var doorway = Float4(0, 0, 0, 0), daylight = Float4(0, 0, 0, 0), grace = Float4(0, 0, 0, 0), blaze = Float4(0, 0, 0, 0)
    var edge = Float4(0, 0, 0, 0), dust = Float4(0, 0, 0, 0)

    /// Metres from the hero to the edge of each map of shadows, as in `sunlight` of Shaders.metal.
    static let halves: [Float] = [24, 110]

    /// How much of the sun a metre of air throws towards the eye at the ground, when the dust shows most.
    static let dustiness: Float = 0.0031
    /// So much more a metre of the air of a room throws, whatever the hour: against its dark walls a shaft shows at noon too.
    static let roomDust: Float = 5.8

    /// The sun is half a degree wide. So the edge of a shadow is 0.93 cm wide for each metre from what casts it, half of that to each side of its middle.
    /// Four times as much made blots of the leaves of a palm and of an olive tree, and wiped out a rope and the strips of sun in a room.
    static let sunHalf: Float = 0.0047
    /// The widest edge to each side of its middle in metres, and how far around a place what casts its shadow is looked for.
    static let widestEdge: Float = 0.12
    static func edge(_ s: QualitySettings) -> Float4 { Float4(Float(s.edgeLooks), Float(s.edgeSamples), sunHalf, widestEdge) }

    /// Camera, sun and time. `detail` stretches the distances at which the scenery changes.
    init(_ c: CameraPose, aspect: Float, hero at: Point3, toSun: Float3, shadowMap: Int, time: Double, detail: Double) {
        let eye = c.eye.float3, target = c.target.float3, hero = at.float3
        let fov = Float(c.fov * .pi / 180), reach = tan(fov / 2)
        let ahead = normalized(target - eye), side = normalized(GTACore.cross(ahead, Float3(0, 1, 0))), above = GTACore.cross(side, ahead) * reach
        // The matrices start near the eye. The point changes every 256 m, so that the texels of the shadows stay where they are.
        let start = Float3((eye.x / 256).rounded() * 256, 0, (eye.z / 256).rounded() * 256), across = side * (reach * aspect)
        origin = Float4(start.x, start.y, start.z, 0)
        viewProjection = Mat4.perspective(fovY: fov, aspect: aspect, near: 0.1) * Mat4.look(from: eye - start, to: target - start)
        shadow = (Self.sunMatrix(toSun, around: hero - start, half: Self.halves[0], texels: shadowMap),
                  Self.sunMatrix(toSun, around: hero - start, half: Self.halves[1], texels: shadowMap))
        self.eye = Float4(eye.x, eye.y, eye.z, Float(time))
        air.y = Float(time)
        sun = Float4(toSun.x, toSun.y, toSun.z, Float(shadowMap))
        right = Float4(across.x, across.y, across.z, hero.x)
        up = Float4(above.x, above.y, above.z, hero.z)
        forward = Float4(ahead.x, ahead.y, ahead.z, Float(detail))
    }

    /// Orthographic box that moves in whole texels, so the edges of the shadows do not crawl.
    private static func sunMatrix(_ toSun: Float3, around p: Float3, half: Float, texels: Int) -> Mat4 {
        let turn = Mat4.look(from: toSun, to: Float3(0, 0, 0)), texel = 2 * half / Float(texels)
        var c = turn.point(p)
        c.x = (c.x / texel).rounded() * texel
        c.y = (c.y / texel).rounded() * texel
        return Mat4.orthographic(halfWidth: half, halfHeight: half, near: 1, far: 300) * Mat4.translation(Float3(-c.x, -c.y, -c.z - 150)) * turn
    }

    /// Half width and half height of the picture at one metre, and the nearest plane: what `finish` of the screen needs.
    var lens: Float4 {
        func length(_ v: Float4) -> Float { (v.x * v.x + v.y * v.y + v.z * v.z).squareRoot() }
        return Float4(length(right), length(up), 0.1, 0)
    }

    /// What the camera sees, and what each map of shadows holds.
    var view: Volume { Volume(viewProjection, origin, reversed: true) }
    var shadows: [Volume] { [shadow.0, shadow.1].map { Volume($0, origin, reversed: false) } }
}

extension Point3 { var float3: Float3 { Float3(Float(x), Float(y), Float(z)) } }

/// The space inside a camera or a map of shadows, to leave out what is not there.
struct Volume {
    /// Up to six planes side by side, each with a normal of length 1. The lanes that are left hold everything.
    private var x = SIMD8<Float>(repeating: 0), y = SIMD8<Float>(repeating: 0), z = SIMD8<Float>(repeating: 0), w = SIMD8<Float>(repeating: .infinity)
    private var rim = SIMD8<Float>(repeating: 0)
    /// The planes are measured from here: far from the middle of the world its numbers have no millimetres.
    private let origin: Float3

    init(_ m: Mat4, _ origin: Float4, reversed: Bool) {
        func row(_ i: Int) -> Float4 { Float4(m.c0[i], m.c1[i], m.c2[i], m.c3[i]) }
        let a = row(0), b = row(1), c = row(2), d = row(3)
        self.origin = Float3(origin.x, origin.y, origin.z)
        for (i, p) in ([d + a, d - a, d + b, d - b, d - c] + (reversed ? [] : [c])).enumerated() {
            let long = (p.x * p.x + p.y * p.y + p.z * p.z).squareRoot()
            guard long > 0 else { continue }
            (x[i], y[i], z[i]) = (p.x / long, p.y / long, p.z / long)
            w[i] = p.w / long
            if i < 4 { rim[i] = 0.06 / long }
        }
    }

    /// How far inside each plane, and how far it reaches towards each of them.
    private func depth(_ b: Bulk) -> (at: SIMD8<Float>, reach: SIMD8<Float>) {
        let c = b.center - origin, box = x.magnitudes * b.half.x + y.magnitudes * b.half.y + z.magnitudes * b.half.z
        return (x * c.x + y * c.y + z * c.z + w, pointwiseMin(box, SIMD8(repeating: b.radius)))
    }

    /// Is any part of it inside?
    func shows(_ b: Bulk) -> Bool {
        let (at, reach) = depth(b)
        return all(at .>= -reach)
    }

    /// The same for what sweeps along `way`: only what stays outside of one plane all the way is left out.
    func shows(_ b: Bulk, along way: Float3) -> Bool {
        let (here, reach) = depth(b), there = here + x * way.x + y * way.y + z * way.z
        return all(pointwiseMax(here, there) .>= -reach)
    }

    /// Is all of it inside this map of shadows, away from its rim? Nothing that reads the wider map needs it there:
    /// a shadow has the same place in the map as what casts it, and `castLight` of Shaders.metal leaves this map only at 0.97 of the way to the rim.
    func holds(_ b: Bulk) -> Bool {
        let (at, reach) = depth(b)
        return all(at .>= rim + reach)
    }
}

private extension SIMD8 where Scalar == Float { var magnitudes: Self { pointwiseMax(self, -self) } }

/// What has to be drawn into the maps of shadows: the wide one leaves out what the near one holds, and both what throws its shade where nobody looks.
struct Shade {
    private let maps, views: [Volume], fall: Float3, low: Float, veils: [Veil]

    /// `views` are the camera and, if there is one, its picture in the water. No ground around here lies below `low`. `veils` tell for each map
    /// what stands in the shadow of a wall and adds nothing to it.
    init(_ u: FrameUniforms, views: [Volume], low: Float, veils: [Veil] = []) {
        (maps, self.views, self.low, self.veils) = (u.shadows, views, low, veils)
        // For each metre down to the ground a shadow goes this far.
        let up = max(u.sun.y, 0.02)
        fall = Float3(-u.sun.x / up, -1, -u.sun.z / up)
    }

    var count: Int { maps.count }

    func reaches(_ cascade: Int) -> (Bulk) -> Bool {
        { b in
            guard maps[cascade].shows(b), cascade == 0 || !maps[0].holds(b) else { return false }
            let way = fall * max(0, b.center.y + min(b.radius, b.half.y) - low)
            return views.contains { $0.shows(b, along: way) } && !(cascade < veils.count && veils[cascade].hides(b))
        }
    }
}

extension MTLRenderCommandEncoder {
    /// Says what the next draw shows, for the count of ios/tools/previa. The app itself is built without a word of it.
    @inline(__always) func note(_ what: @autoclosure () -> String) {
        #if PREVIA
        if Preview.counts { Preview.shown = what() }
        #endif
    }
}

/// Builds the pipelines of a renderer.
struct PipelineMaker {
    let device: MTLDevice, samples: Int
    private let library: MTLLibrary

    init(_ device: MTLDevice, samples: Int) throws {
        guard let library = device.makeDefaultLibrary() else { throw LoadError("Os shaders não estão no app.") }
        (self.device, self.samples, self.library) = (device, samples, library)
    }

    /// `cutout`, `mirror`, `reflecting` and `shaded` are the function constants of Shaders.metal.
    func make(_ vertex: String, _ fragment: String?, _ format: MTLPixelFormat, depth: MTLPixelFormat = .invalid, samples: Int = 1, blend: Bool = false,
              add: Bool = false, cutout: Bool = false, mirror: Bool = false, reflecting: Bool = false, shaded: Bool = false) throws -> MTLRenderPipelineState {
        let d = MTLRenderPipelineDescriptor()
        d.label = fragment ?? vertex
        d.vertexFunction = library.makeFunction(name: vertex)
        if let fragment {
            let constants = MTLFunctionConstantValues()
            for (i, value) in [cutout, mirror, reflecting, shaded].enumerated() {
                var value = value
                constants.setConstantValue(&value, type: .bool, index: i)
            }
            d.fragmentFunction = try library.makeFunction(name: fragment, constantValues: constants)
            d.isAlphaToCoverageEnabled = cutout && samples > 1
        }
        d.colorAttachments[0].pixelFormat = format
        d.depthAttachmentPixelFormat = depth
        d.rasterSampleCount = samples
        if blend, let c = d.colorAttachments[0] {
            c.isBlendingEnabled = true
            c.sourceRGBBlendFactor = .sourceAlpha
            c.destinationRGBBlendFactor = add ? .one : .oneMinusSourceAlpha
            c.sourceAlphaBlendFactor = .one
            c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }
        return try device.makeRenderPipelineState(descriptor: d)
    }

    func scene(_ vertex: String, _ fragment: String, blend: Bool = false, add: Bool = false, cutout: Bool = false, reflecting: Bool = false) throws -> MTLRenderPipelineState {
        try make(vertex, fragment, .rgba16Float, depth: .depth32Float, samples: samples, blend: blend, add: add, cutout: cutout, reflecting: reflecting)
    }

    /// For the reflection of the lake.
    func mirror(_ vertex: String, _ fragment: String, cutout: Bool = false) throws -> MTLRenderPipelineState {
        try make(vertex, fragment, .rgba16Float, depth: .depth32Float, cutout: cutout, mirror: true)
    }

    func shadow(_ vertex: String, _ fragment: String? = nil) throws -> MTLRenderPipelineState { try make(vertex, fragment, .invalid, depth: .depth32Float) }

    func depth(_ compare: MTLCompareFunction, write: Bool) throws -> MTLDepthStencilState {
        let d = MTLDepthStencilDescriptor()
        d.depthCompareFunction = compare
        d.isDepthWriteEnabled = write
        guard let s = device.makeDepthStencilState(descriptor: d) else { throw LoadError("O Metal recusou o teste de profundidade.") }
        return s
    }

    func shadowMap(_ size: Int) throws -> MTLTexture {
        let map = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: size, height: size, mipmapped: false)
        map.textureType = .type2DArray
        map.arrayLength = FrameUniforms.halves.count
        map.usage = [.renderTarget, .shaderRead]
        map.storageMode = .private
        guard let made = device.makeTexture(descriptor: map) else { throw LoadError("Memória insuficiente para a imagem.") }
        return made
    }

    /// One for each frame that may be on its way.
    func ring(_ length: Int) throws -> [MTLBuffer] {
        let made = (0..<Screen.inFlight).compactMap { _ in device.makeBuffer(length: length, options: .storageModeShared) }
        guard made.count == Screen.inFlight else { throw LoadError("Memória insuficiente para a imagem.") }
        return made
    }
}

/// Where a renderer draws: the pictures of the scene, the film curve, the scaler and the pace of the frames.
@MainActor final class Screen: NSObject {
    nonisolated static let inFlight = 3

    struct Targets {
        fileprivate let output: (width: Int, height: Int)
        fileprivate let color, depth, resolved, screen: MTLTexture
        fileprivate let shade: Shade?
        let mirror: (color: MTLTexture, depth: MTLTexture)?
        #if canImport(MetalFX) && !targetEnvironment(simulator)
        fileprivate var scaler: MTLFXSpatialScaler?
        fileprivate var upscaled: MTLTexture?
        #endif
    }

    /// The depth of one sample, and the light that reaches each place with the sun in the air before it, before and after `gather`.
    fileprivate struct Shade { let depth, raw, soft: MTLTexture }

    private final class Timing: @unchecked Sendable {
        private let lock = NSLock()
        private var gpu = 0.0, frames = 0, since = CACurrentMediaTime(), told: String?
        /// The last fault that the graphics processor told, if it ever told one.
        var fault: String? { lock.lock(); defer { lock.unlock() }; return told }
        func add(_ seconds: Double, _ error: Error?) -> (Double, Double)? {
            lock.lock()
            defer { lock.unlock() }
            if let error { told = error.localizedDescription }
            gpu += seconds
            frames += 1
            let now = CACurrentMediaTime()
            guard now - since >= 1 else { return nil }
            let result = (gpu / Double(frames) * 1000, Double(frames) / (now - since))
            gpu = 0
            frames = 0
            since = now
            return result
        }
    }

    private let device: MTLDevice, queue: MTLCommandQueue
    /// As loaded, and what of it the phone can do now. Textures and shadows stay as loaded.
    private let own: QualitySettings
    private(set) var settings: QualitySettings
    private var pace: QualityPace
    private let hasMirror: Bool
    private let tone, shadedTone, occlusion, gather, copy, metering: MTLRenderPipelineState
    /// How bright the place was to the eye in the frame before, and in this one.
    private var meters: [MTLTexture] = [], isDazzled = true, step = 1.0 / 60
    /// Only where the card cannot resolve depth by itself.
    private let settle: MTLRenderPipelineState?
    private let always: MTLDepthStencilState
    private let gate = DispatchSemaphore(value: Screen.inFlight), timing = Timing()
    private var last: CFTimeInterval?
    private var shutter = OpenShutter()
    /// The player wants what runs past the camera drawn out.
    var drawsOut = true
    private var targets: Targets?
    private weak var view: MTKView?
    /// Which buffer of each ring belongs to this frame.
    private(set) var index = 0
    private(set) var renderSize = (width: 0, height: 0)
    /// Mean GPU milliseconds and frames per second of the last second.
    private var onMeasure: ((_ gpu: Double, _ fps: Double) -> Void)?
    private var onPace: ((_ gpu: Double, _ fps: Double) -> Void)?

    init(_ view: MTKView, make: PipelineMaker, queue: MTLCommandQueue, settings: QualitySettings, mirror: Bool) throws {
        (device, self.queue, own, self.settings, hasMirror) = (make.device, queue, settings, settings, mirror)
        pace = QualityPace(settings.tier)
        tone = try make.make("screenVertex", "toneFragment", .bgra8Unorm)
        shadedTone = try make.make("screenVertex", "toneFragment", .bgra8Unorm, shaded: true)
        occlusion = try make.make("screenVertex", "occlusionFragment", .rgba16Float)
        gather = try make.make("screenVertex", "gatherFragment", .rgba16Float)
        copy = try make.make("screenVertex", "copyFragment", .bgra8Unorm)
        metering = try make.make("screenVertex", "meterFragment", .r16Float)
        let one = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r16Float, width: 1, height: 1, mipmapped: false)
        one.usage = [.renderTarget, .shaderRead]
        one.storageMode = .private
        meters = (0..<2).compactMap { _ in make.device.makeTexture(descriptor: one) }
        guard meters.count == 2 else { throw LoadError("Memória insuficiente para a imagem.") }
        settle = make.device.supportsFamily(.apple3) ? nil : try make.make("screenVertex", "settleFragment", .invalid, depth: .depth32Float)
        always = try make.depth(.always, write: true)
        super.init()
        view.device = device
        view.colorPixelFormat = .bgra8Unorm
        view.depthStencilPixelFormat = .invalid
        view.framebufferOnly = true
        NotificationCenter.default.addObserver(self, selector: #selector(heatChanged), name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(heatChanged), name: .NSProcessInfoPowerStateDidChange, object: nil)
        self.view = view
        onPace = { [weak self] gpu, fps in if let self, self.pace.measured(gpu: gpu, fps: fps) { self.adapt() } }
        adapt()
    }

    @objc nonisolated private func heatChanged() { Task { @MainActor in self.adapt() } }

    /// What the player chooses counts at once, except for what comes with the loading.
    func choose(_ tier: QualityTier) {
        pace.chosen = tier
        adapt()
    }

    private func adapt() {
        let phone = ProcessInfo.processInfo
        pace.heat = QualityPace.Heat(rawValue: phone.thermalState.rawValue) ?? .critical
        pace.savesPower = phone.isLowPowerModeEnabled
        settings = pace.settings
        view?.preferredFramesPerSecond = settings.framesPerSecond
        targets = nil
    }

    func resized() { targets = nil }

    /// Tells the pace of the last second, the memory that is left and the heat, once a second.
    func report(_ show: @escaping (String) -> Void) {
        onMeasure = { [weak self] gpu, fps in
            guard let self else { return }
            let line = String(format: "%.0f FPS · GPU %.1f ms · %d×%d · %@", fps, gpu, self.renderSize.width, self.renderSize.height, String(describing: self.settings.tier))
            show([line, Phone.state, self.timing.fault.map { "GPU: " + $0 }].compactMap { $0 }.joined(separator: "\n"))
        }
    }

    private func makeTargets(_ width: Int, _ height: Int) -> Targets? {
        let size = settings.renderSize(width: width, height: height)
        func texture(_ format: MTLPixelFormat, _ w: Int, _ h: Int, samples: Int = 1, usage: MTLTextureUsage = [.renderTarget, .shaderRead], kept: Bool = false) -> MTLTexture? {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: w, height: h, mipmapped: false)
            d.usage = usage
            d.storageMode = .private
            if samples > 1 {
                d.textureType = .type2DMultisample
                d.sampleCount = samples
                d.usage = kept ? [.renderTarget, .shaderRead] : .renderTarget
                #if !targetEnvironment(simulator)
                if !kept { d.storageMode = .memoryless }
                #endif
            }
            return device.makeTexture(descriptor: d)
        }
        guard let color = texture(.rgba16Float, size.width, size.height, samples: own.msaaSamples),
              let depth = texture(.depth32Float, size.width, size.height, samples: own.msaaSamples, kept: own.contactShade && settle != nil),
              let resolved = texture(.rgba16Float, size.width, size.height),
              let screen = texture(.bgra8Unorm, size.width, size.height) else { return nil }
        var mirror: (color: MTLTexture, depth: MTLTexture)?
        if hasMirror && own.mirrorScale > 0 {
            let w = max(16, Int(Double(size.width) * own.mirrorScale)), h = max(16, Int(Double(size.height) * own.mirrorScale))
            guard let color = texture(.rgba16Float, w, h), let depth = texture(.depth32Float, w, h, usage: .renderTarget) else { return nil }
            mirror = (color, depth)
        }
        var shade: Shade?
        if own.contactShade {
            let w = (size.width + 1) / 2, h = (size.height + 1) / 2
            guard let depth = texture(.depth32Float, size.width, size.height), let raw = texture(.rgba16Float, w, h), let soft = texture(.rgba16Float, w, h) else { return nil }
            shade = Shade(depth: depth, raw: raw, soft: soft)
        }
        renderSize = size
        #if canImport(MetalFX) && !targetEnvironment(simulator)
        var made = Targets(output: (width, height), color: color, depth: depth, resolved: resolved, screen: screen, shade: shade, mirror: mirror)
        if size.width < width, MTLFXSpatialScalerDescriptor.supportsDevice(device) {
            let d = MTLFXSpatialScalerDescriptor()
            d.inputWidth = size.width
            d.inputHeight = size.height
            d.outputWidth = width
            d.outputHeight = height
            d.colorTextureFormat = .bgra8Unorm
            d.outputTextureFormat = .bgra8Unorm
            d.colorProcessingMode = .perceptual
            // Each scaler says which usage its textures need, so ask instead of assuming.
            if let scaler = d.makeSpatialScaler(device: device),
               let input = texture(.bgra8Unorm, size.width, size.height, usage: [scaler.colorTextureUsage, .renderTarget, .shaderRead]),
               let output = texture(.bgra8Unorm, width, height, usage: [scaler.outputTextureUsage, .shaderRead]) {
                made = Targets(output: (width, height), color: color, depth: depth, resolved: resolved, screen: input, shade: shade, mirror: mirror)
                scaler.colorTexture = input
                scaler.outputTexture = output
                made.scaler = scaler
                made.upscaled = output
            }
        }
        return made
        #else
        return Targets(output: (width, height), color: color, depth: depth, resolved: resolved, screen: screen, shade: shade, mirror: mirror)
        #endif
    }

    // MARK: A frame

    /// Seconds since the last one.
    func tick() -> Double {
        let now = CACurrentMediaTime()
        defer { last = now }
        step = last.map { min(0.1, now - $0) } ?? 1.0 / 60
        return step
    }

    /// Waits until the buffers of `index` are free.
    func begin(_ width: Int, _ height: Int) -> (commands: MTLCommandBuffer, targets: Targets)? {
        if targets?.output.width != width || targets?.output.height != height { targets = makeTargets(width, height) }
        guard let targets, let commands = queue.makeCommandBuffer() else { return nil }
        gate.wait()
        let measure = onMeasure, keep = onPace
        commands.addCompletedHandler { [gate, timing] done in
            if let (gpu, fps) = timing.add(done.gpuEndTime - done.gpuStartTime, done.error) { DispatchQueue.main.async { keep?(gpu, fps); measure?(gpu, fps) } }
            gate.signal()
        }
        index = (index + 1) % Self.inFlight
        return (commands, targets)
    }

    /// The shade between things that touch, the colours of film, the full size of the screen, and out. `lens` is that of the camera, and
    /// `film` how much the picture takes of the deep print of the day, of what the eye sees by the moon, of the veil before eyes that hardly see, and of a cloud that the camera falls through.
    /// `air` holds the numbers of the frame, its shadows, and the colour of a metre of dust in the sun. `moving` is what the shutter needs: the camera, what
    /// goes along with it, and the height of the lake where there is one.
    func finish(_ commands: MTLCommandBuffer, _ targets: Targets, lens: Float4, film: Float4, air: (frame: MTLBuffer, shadows: MTLTexture, light: Float3),
                moving: (camera: CameraPose, along: [SharpRoom]?, lake: Double?), in view: MTKView) {
        // The eye takes a second to open for the dark, and closes faster. The first picture finds it ready.
        let pace = isDazzled ? Float4(1, 1, 0, 0) : Float4(Float(1 - exp(-step / 0.8)), Float(1 - exp(-step / 0.35)), 0, 0)
        isDazzled = false
        fullScreen(commands, metering, from: [targets.resolved, meters[0]], to: meters[1], lens: pace, label: "Olho")
        meters.swapAt(0, 1)
        let samples = drawsOut && !UIAccessibility.isReduceMotionEnabled ? settings.blurSamples : 0
        let drawn = shutter.follow(moving.camera, aspect: Double(targets.output.width) / Double(targets.output.height), step: step, samples: samples, rooms: moving.along, lake: moving.lake)
        if let shade = targets.shade {
            if let settle { settleDepth(commands, settle, from: targets.depth, to: shade.depth) }
            fullScreen(commands, occlusion, from: [shade.depth, air.shadows], to: shade.raw, lens: lens, frame: air.frame, label: "Contato")
            fullScreen(commands, gather, from: [shade.raw], to: shade.soft, label: "Contato suave")
            fullScreen(commands, shadedTone, from: [targets.resolved, shade.soft, shade.depth], to: targets.screen, lens: lens, film: film, dust: Float4(air.light.x, air.light.y, air.light.z, 0),
                       shutter: drawn ?? OpenShutter.shut, meter: meters[0], label: "Tons")
        } else {
            fullScreen(commands, tone, from: [targets.resolved], to: targets.screen, film: film, meter: meters[0], label: "Tons")
        }
        var final = targets.screen
        #if canImport(MetalFX) && !targetEnvironment(simulator)
        if let scaler = targets.scaler, let output = targets.upscaled {
            scaler.encode(commandBuffer: commands)
            final = output
        }
        #endif
        if let drawable = view.currentDrawable {
            fullScreen(commands, copy, from: [final], to: drawable.texture, label: "Tela")
            commands.present(drawable)
        }
        commands.commit()
    }

    /// The pass that draws the world. Depth is reversed.
    func scenePass(_ commands: MTLCommandBuffer, _ t: Targets) -> MTLRenderCommandEncoder? {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = t.color
        pass.colorAttachments[0].resolveTexture = t.resolved
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.depthAttachment.texture = t.depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        if let shade = t.shade {
            if settle == nil {
                pass.depthAttachment.resolveTexture = shade.depth
                pass.depthAttachment.storeAction = .multisampleResolve
            } else {
                pass.depthAttachment.storeAction = .store
            }
        }
        pass.depthAttachment.clearDepth = 0
        let e = commands.makeRenderCommandEncoder(descriptor: pass)
        e?.label = "Cena"
        e?.setFrontFacing(.counterClockwise)
        return e
    }

    /// How much further than it stands `shadowPass` writes a wall into the map, for each unit of slope over the map, and the most of it.
    static func shadowSlack(_ texels: Int) -> (slope: Float, most: Float) { (1.8 * 2 / Float(texels), 0.01) }

    static func shadowPass(_ commands: MTLCommandBuffer, _ map: MTLTexture, cascade: Int) -> MTLRenderCommandEncoder? {
        let pass = MTLRenderPassDescriptor()
        pass.depthAttachment.texture = map
        pass.depthAttachment.slice = cascade
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .store
        pass.depthAttachment.clearDepth = 1
        guard let e = commands.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        e.label = "Sombra \(cascade)"
        e.setDepthBias(1.2, slopeScale: 1.8, clamp: 0.01)
        var c = UInt32(cascade)
        e.setVertexBytes(&c, length: 4, index: 6)
        return e
    }

    private func settleDepth(_ commands: MTLCommandBuffer, _ pipeline: MTLRenderPipelineState, from: MTLTexture, to: MTLTexture) {
        let pass = MTLRenderPassDescriptor()
        pass.depthAttachment.texture = to
        pass.depthAttachment.loadAction = .dontCare
        pass.depthAttachment.storeAction = .store
        guard let e = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        e.label = "Profundidade"
        e.setRenderPipelineState(pipeline)
        e.setDepthStencilState(always)
        e.setFragmentTexture(from, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.endEncoding()
    }

    private func fullScreen(_ commands: MTLCommandBuffer, _ pipeline: MTLRenderPipelineState, from: [MTLTexture], to: MTLTexture, lens: Float4? = nil, film: Float4? = nil,
                            frame: MTLBuffer? = nil, dust: Float4? = nil, shutter: [Float4]? = nil, meter: MTLTexture? = nil, label: String) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = to
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let e = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        e.label = label
        e.setRenderPipelineState(pipeline)
        for (i, t) in from.enumerated() { e.setFragmentTexture(t, index: i) }
        if let meter { e.setFragmentTexture(meter, index: 3) }
        if var lens { e.setFragmentBytes(&lens, length: 16, index: 0) }
        if var grade = film { e.setFragmentBytes(&grade, length: 16, index: 1) }
        if let frame { e.setFragmentBuffer(frame, offset: 0, index: 1) }
        if var dust { e.setFragmentBytes(&dust, length: 16, index: 2) }
        if let shutter { e.setFragmentBytes(shutter, length: 16 * shutter.count, index: 3) }
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.endEncoding()
    }
}

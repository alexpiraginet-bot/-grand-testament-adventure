import GTACore
import MetalKit
#if canImport(MetalFX) && !targetEnvironment(simulator)
import MetalFX
#endif

/// Same layout as `Frame` in Shaders.metal.
private struct FrameUniforms {
    var viewProjection = Mat4.identity
    var shadow = (Mat4.identity, Mat4.identity)
    var eye = Float4(0, 0, 0, 0), sun = Float4(0, 0, 0, 0), sunColor = Float4(0, 0, 0, 0)
    var skyLight = Float4(0, 0, 0, 0), groundLight = Float4(0, 0, 0, 0), fog = Float4(0, 0, 0, 0)
    var right = Float4(0, 0, 0, 0), up = Float4(0, 0, 0, 0), forward = Float4(0, 0, 0, 0)
    var soil = Float4(0, 0, 0, 0), cover = Float4(0, 0, 0, 0)
    var rings = (Float4(0, 0, 0, 0), Float4(0, 0, 0, 0), Float4(0, 0, 0, 0), Float4(0, 0, 0, 0))
    var sky = Float4(1, 0, 0, 0), lamp = Float4(0, 0, 0, 0), glow = Float4(0, 0, 0, 0), water = Float4(0, 0, 0, 0)
    var origin = Float4(0, 0, 0, 0), roads = Float4(0, 0, 0, 0)
}

struct FrameState {
    struct Hero {
        var position: Point3, heading, walkTime, walkWeight: Double
        /// The bones of this frame, from his place in the street, and the vertices of the tunic that the saddle moves.
        var joints: [Mat4], folds: [HeroTunic.Fold]
    }
    var camera: CameraPose
    var time: Double
    var hero: Hero
    var doors: [Obstacle]
    var rings: [Float4]
    var objects: ObjectPhysics
    var people: Townspeople
    var light: DayLight
    var life: Household
    var work: Handwork?
    var net: NetPicture?
    var boats: BoatPicture
    var shore: ShorePicture
    var crew: FishingCrew?
    var animals: [AnimalPicture]
    /// The winch of the well while he works there.
    var winch: WellDraw.Rig?
    /// The lever of the mill that he holds.
    var lever: (house: Int, axis: Point3)?
    /// The region around the lake, the boats at its piers and the skiff that sails between them. Nil while it is closed.
    var region: OpenRegion?
    var cargo: [(boat: CargoBoat, pose: BoatPose)] = []
    var ride: BoatRide?
    var sail: VoyageSail?
}

final class Renderer: NSObject, MTKViewDelegate {
    private static let inFlight = 3
    private static let maxDoors = 96
    private static let halves: [Float] = [24, 110]
    private static let doorOffset = 1024
    private static let maxCover = 8192, coverOffset = doorOffset + maxDoors * SceneryFile.instanceStride
    private static let maxPeople = 160, personStride = 2304, personPlace = 31 * 64
    private static let peopleOffset = (coverOffset + maxCover * MemoryLayout<CoverInstance>.stride + 255) & ~255
    private static let basketOffset = peopleOffset + maxPeople * personStride
    private static let maxMoved = 1024, movedOffset = basketOffset + maxPeople * 64
    private static let maxCords = 1280, cordOffset = movedOffset + maxMoved * SceneryFile.instanceStride
    private static let maxWake = 512 + SwimWake.mostVertices, wakeOffset = (cordOffset + maxCords * MemoryLayout<CordSegment>.stride + 255) & ~255
    private static let mirrorOffset = (wakeOffset + maxWake * MemoryLayout<BoatWake.Vertex>.stride + 255) & ~255
    private static let clothOffset = mirrorOffset + 1024, clothRoom = 16384

    private let assets: SceneAssets
    /// Lowered while the phone is hot; the textures and shadows stay as loaded.
    private var settings: QualitySettings
    var tier: QualityTier { settings.tier }
    /// Seconds since the last picture, and width by height of this one.
    private let frame: (Double, Double) -> FrameState?
    private let haloPipeline, cordPipeline, cordShadow, ripplePipeline, wakePipeline: MTLRenderPipelineState
    private var cords = 0
    /// Where the matrices of this frame start. It changes every 256 m, so that the texels of the shadows stay where they are.
    private var origin = Float3(0, 0, 0)
    private var halos: [Hearths.Halo] = []
    private var ripples: [WaterRipple]?
    /// Foam on the lake: vertices of the bow, of the oars and of the swimmer, and the light on each.
    private var foam: [(count: Int, light: SIMD4<Float>)] = []
    private let living: LivingBodies, well: WellView
    private let region: RegionView?
    /// The moving things of the piers, in the buffer of `moved`, and the sail with the place of its instance there.
    private var landed: [LoosePieces.Run] = []
    private var sail: (cloth: SailCloth, instance: Int)?
    private let landPipeline, mirrorLand, distantPipeline, mirrorDistant: MTLRenderPipelineState
    private let lakePipeline, skyPipeline, tonePipeline, copyPipeline: MTLRenderPipelineState
    private let solidPipeline, leafPipeline, blendPipeline, addPipeline, coverPipeline, contactPipeline: MTLRenderPipelineState
    private let mirrorSolid, mirrorLeaf, mirrorSky: MTLRenderPipelineState
    private let shore: LakeShore
    private let skinnedShadow, solidShadow, leafShadow, coverShadow, staticShadow: MTLRenderPipelineState
    private let personPipeline, fadingPipeline, basketPipeline, mirrorPerson, mirrorBasket: MTLRenderPipelineState
    /// The residents of this frame, and where the matrices of each kind of basket start.
    private var crowd: [DrawnPerson] = []
    private var baskets: [(mesh: DrawMesh, start: Int, count: Int)] = []
    /// The things out of their place, and what the baked list still has to learn once no frame in flight reads it.
    private var moved: [LoosePieces.Run] = []
    private var rewrites: [(frame: Int, index: Int, instance: SceneryInstance)] = []
    private var frameCount = 0
    private let cover: GroundCover
    /// Version of the ground cover in each buffer of the ring, and the pieces of each kind there.
    private var coverRuns: [(version: Int, runs: [Range<Int>])] = .init(repeating: (0, []), count: Renderer.inFlight)
    private let writeDepth, testDepth, shadowDepth: MTLDepthStencilState
    private let shadowMap: MTLTexture
    private let ring: [MTLBuffer]
    private let identity: MTLBuffer
    private let gate = DispatchSemaphore(value: Renderer.inFlight)
    private var index = 0
    private var last: CFTimeInterval?

    private var targets: Targets?
    private(set) var renderSize = (width: 0, height: 0)
    /// Mean GPU milliseconds and frames per second of the last second.
    var onMeasure: ((_ gpu: Double, _ fps: Double) -> Void)?
    private let timing = Timing()

    private struct Targets {
        let output: (width: Int, height: Int)
        let color, depth, resolved, screen: MTLTexture
        let mirror: (color: MTLTexture, depth: MTLTexture)?
        #if canImport(MetalFX) && !targetEnvironment(simulator)
        var scaler: MTLFXSpatialScaler?
        var upscaled: MTLTexture?
        #endif
    }

    private final class Timing: @unchecked Sendable {
        private let lock = NSLock()
        private var gpu = 0.0, frames = 0, since = CACurrentMediaTime()
        func add(_ seconds: Double) -> (Double, Double)? {
            lock.lock()
            defer { lock.unlock() }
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

    init(view: MTKView, assets: SceneAssets, frame: @escaping (Double, Double) -> FrameState?) throws {
        self.assets = assets
        settings = assets.settings
        self.frame = frame
        let device = assets.device
        guard let library = device.makeDefaultLibrary() else { throw LoadError("Os shaders não estão no app.") }
        func pipeline(_ vertex: String, _ fragment: String?, _ format: MTLPixelFormat, depth: MTLPixelFormat = .invalid,
                      samples: Int = 1, blend: Bool = false, add: Bool = false, cutout: Bool = false, mirror: Bool = false) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.label = fragment ?? vertex
            d.vertexFunction = library.makeFunction(name: vertex)
            if let fragment {
                var cut = cutout, mirrored = mirror
                let constants = MTLFunctionConstantValues()
                constants.setConstantValue(&cut, type: .bool, index: 0)
                constants.setConstantValue(&mirrored, type: .bool, index: 1)
                d.fragmentFunction = try library.makeFunction(name: fragment, constantValues: constants)
                d.isAlphaToCoverageEnabled = cut && samples > 1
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
        let samples = assets.settings.msaaSamples
        landPipeline = try pipeline("landVertex", "landFragment", .rgba16Float, depth: .depth32Float, samples: samples)
        distantPipeline = try pipeline("staticVertex", "distantFragment", .rgba16Float, depth: .depth32Float, samples: samples)
        lakePipeline = try pipeline("lakeVertex", "lakeFragment", .rgba16Float, depth: .depth32Float, samples: samples, blend: true)
        skyPipeline = try pipeline("screenVertex", "skyFragment", .rgba16Float, depth: .depth32Float, samples: samples)
        tonePipeline = try pipeline("screenVertex", "toneFragment", .bgra8Unorm)
        copyPipeline = try pipeline("screenVertex", "copyFragment", .bgra8Unorm)
        func village(_ blend: Bool, add: Bool = false, cutout: Bool = false) throws -> MTLRenderPipelineState {
            try pipeline("sceneryVertex", "sceneryFragment", .rgba16Float, depth: .depth32Float, samples: samples, blend: blend, add: add, cutout: cutout)
        }
        solidPipeline = try village(false)
        leafPipeline = try village(false, cutout: true)
        blendPipeline = try village(true)
        addPipeline = try village(true, add: true)
        func mirror(_ vertex: String, _ fragment: String, cutout: Bool = false) throws -> MTLRenderPipelineState {
            try pipeline(vertex, fragment, .rgba16Float, depth: .depth32Float, cutout: cutout, mirror: true)
        }
        mirrorLand = try mirror("landVertex", "landFragment")
        mirrorDistant = try mirror("staticVertex", "distantFragment")
        mirrorSolid = try mirror("sceneryVertex", "sceneryFragment")
        mirrorLeaf = try mirror("sceneryVertex", "sceneryFragment", cutout: true)
        mirrorSky = try mirror("screenVertex", "skyFragment")
        shore = LakeShore(assets.terrain)
        solidShadow = try pipeline("sceneryShadow", nil, .invalid, depth: .depth32Float)
        coverPipeline = try pipeline("coverVertex", "coverFragment", .rgba16Float, depth: .depth32Float, samples: samples)
        haloPipeline = try pipeline("haloVertex", "haloFragment", .rgba16Float, depth: .depth32Float, samples: samples, blend: true, add: true)
        cordPipeline = try pipeline("cordVertex", "basketFragment", .rgba16Float, depth: .depth32Float, samples: samples)
        cordShadow = try pipeline("cordShadow", nil, .invalid, depth: .depth32Float)
        ripplePipeline = try pipeline("rippleVertex", "rippleFragment", .rgba16Float, depth: .depth32Float, samples: samples, blend: true)
        wakePipeline = try pipeline("wakeVertex", "wakeFragment", .rgba16Float, depth: .depth32Float, samples: samples, blend: true)
        contactPipeline = try pipeline("contactVertex", "contactFragment", .rgba16Float, depth: .depth32Float, samples: samples, blend: true)
        coverShadow = try pipeline("coverShadow", nil, .invalid, depth: .depth32Float)
        cover = GroundCover(assets.coverField, plantRange: assets.settings.plantRange, dryRange: assets.settings.dryRange)
        leafShadow = try pipeline("sceneryShadow", "sceneryShadowCutout", .invalid, depth: .depth32Float)
        skinnedShadow = try pipeline("skinnedShadow", nil, .invalid, depth: .depth32Float)
        staticShadow = try pipeline("staticShadow", nil, .invalid, depth: .depth32Float)
        personPipeline = try pipeline("personVertex", "personFragment", .rgba16Float, depth: .depth32Float, samples: samples)
        fadingPipeline = try pipeline("personVertex", "personFragment", .rgba16Float, depth: .depth32Float, samples: samples, cutout: true)
        basketPipeline = try pipeline("basketVertex", "basketFragment", .rgba16Float, depth: .depth32Float, samples: samples)
        mirrorPerson = try mirror("personVertex", "personFragment")
        mirrorBasket = try mirror("basketVertex", "basketFragment")
        living = try LivingBodies(assets, look: .init(
            scene: pipeline("skinnedVertex", "heroFragment", .rgba16Float, depth: .depth32Float, samples: samples), shadow: skinnedShadow, mirror: mirror("skinnedVertex", "heroFragment"),
            pad: pipeline("padVertex", "padFragment", .rgba16Float, depth: .depth32Float, samples: samples), padMirror: mirror("padVertex", "padFragment")), frames: Self.inFlight)
        well = try WellView(assets, look: .init(
            rope: pipeline("wellRopeVertex", "sceneryFragment", .rgba16Float, depth: .depth32Float, samples: samples),
            ropeShadow: pipeline("wellRopeShadow", nil, .invalid, depth: .depth32Float),
            water: pipeline("wellWaterVertex", "wellWaterFragment", .rgba16Float, depth: .depth32Float, samples: samples, blend: true)), frames: Self.inFlight)
        region = try assets.region.map { own in
            try RegionView(own, device: device, look: .init(
                grove: pipeline("groveVertex", "sceneryFragment", .rgba16Float, depth: .depth32Float, samples: samples),
                groveLeaf: pipeline("groveVertex", "sceneryFragment", .rgba16Float, depth: .depth32Float, samples: samples, cutout: true),
                groveBlend: pipeline("groveVertex", "sceneryFragment", .rgba16Float, depth: .depth32Float, samples: samples, blend: true),
                groveShadow: pipeline("groveShadow", nil, .invalid, depth: .depth32Float),
                groveLeafShadow: pipeline("groveShadow", "sceneryShadowCutout", .invalid, depth: .depth32Float),
                mirrorGrove: mirror("groveVertex", "sceneryFragment"), mirrorLeaf: mirror("groveVertex", "sceneryFragment", cutout: true)), frames: Self.inFlight)
        }

        func depthState(_ compare: MTLCompareFunction, write: Bool) throws -> MTLDepthStencilState {
            let d = MTLDepthStencilDescriptor()
            d.depthCompareFunction = compare
            d.isDepthWriteEnabled = write
            guard let s = device.makeDepthStencilState(descriptor: d) else { throw LoadError("O Metal recusou o teste de profundidade.") }
            return s
        }
        writeDepth = try depthState(.greater, write: true)
        testDepth = try depthState(.greaterEqual, write: false)
        shadowDepth = try depthState(.less, write: true)

        let size = assets.settings.shadowMapSize
        let map = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: size, height: size, mipmapped: false)
        map.textureType = .type2DArray
        map.arrayLength = Self.halves.count
        map.usage = [.renderTarget, .shaderRead]
        map.storageMode = .private
        let length = Self.clothOffset + Self.clothRoom
        let buffers = (0..<Self.inFlight).compactMap { _ in device.makeBuffer(length: length, options: .storageModeShared) }
        var unit = Mat4.identity
        guard let shadow = device.makeTexture(descriptor: map), buffers.count == Self.inFlight,
              let one = device.makeBuffer(bytes: &unit, length: 64, options: .storageModeShared)
        else { throw LoadError("Memória insuficiente para a imagem.") }
        shadowMap = shadow
        ring = buffers
        identity = one
        super.init()

        view.device = device
        view.colorPixelFormat = .bgra8Unorm
        view.depthStencilPixelFormat = .invalid
        view.framebufferOnly = true
        view.delegate = self
        NotificationCenter.default.addObserver(self, selector: #selector(heatChanged), name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
        self.view = view
        cool()
    }

    private weak var view: MTKView?

    @objc nonisolated private func heatChanged() { Task { @MainActor in self.cool() } }

    private func cool() {
        let heat = ProcessInfo.processInfo.thermalState, own = assets.settings
        let hot = heat == .serious || heat == .critical
        let next = QualitySettings(hot ? own.tier.lower : own.tier)
        settings.tier = next.tier
        settings.renderScale = next.renderScale
        settings.maxPixels = next.maxPixels
        view?.preferredFramesPerSecond = heat == .critical ? 30 : next.framesPerSecond
        targets = nil
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { targets = nil }

    private func makeTargets(_ width: Int, _ height: Int) -> Targets? {
        let device = assets.device
        let size = settings.renderSize(width: width, height: height)
        func texture(_ format: MTLPixelFormat, _ w: Int, _ h: Int, samples: Int = 1, usage: MTLTextureUsage = [.renderTarget, .shaderRead]) -> MTLTexture? {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: w, height: h, mipmapped: false)
            d.usage = usage
            d.storageMode = .private
            if samples > 1 {
                d.textureType = .type2DMultisample
                d.sampleCount = samples
                d.usage = .renderTarget
                #if !targetEnvironment(simulator)
                d.storageMode = .memoryless
                #endif
            }
            return device.makeTexture(descriptor: d)
        }
        let samples = assets.settings.msaaSamples
        guard let color = texture(.rgba16Float, size.width, size.height, samples: samples),
              let depth = texture(.depth32Float, size.width, size.height, samples: samples),
              let resolved = texture(.rgba16Float, size.width, size.height),
              let screen = texture(.bgra8Unorm, size.width, size.height) else { return nil }
        var mirror: (color: MTLTexture, depth: MTLTexture)?
        if assets.settings.mirrorScale > 0 {
            let w = max(16, Int(Double(size.width) * assets.settings.mirrorScale)), h = max(16, Int(Double(size.height) * assets.settings.mirrorScale))
            guard let color = texture(.rgba16Float, w, h), let depth = texture(.depth32Float, w, h, usage: .renderTarget) else { return nil }
            mirror = (color, depth)
        }
        renderSize = size
        #if canImport(MetalFX) && !targetEnvironment(simulator)
        var made = Targets(output: (width, height), color: color, depth: depth, resolved: resolved, screen: screen, mirror: mirror)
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
                made = Targets(output: (width, height), color: color, depth: depth, resolved: resolved, screen: input, mirror: mirror)
                scaler.colorTexture = input
                scaler.outputTexture = output
                made.scaler = scaler
                made.upscaled = output
            }
        }
        return made
        #else
        return Targets(output: (width, height), color: color, depth: depth, resolved: resolved, screen: screen, mirror: mirror)
        #endif
    }

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = last.map { min(0.1, now - $0) } ?? 1.0 / 60
        last = now
        let width = Int(view.drawableSize.width), height = Int(view.drawableSize.height)
        guard width > 0, height > 0, let state = frame(dt, Double(width) / Double(height)) else { return }
        if targets?.output.width != width || targets?.output.height != height { targets = makeTargets(width, height) }
        guard let targets, let commands = assets.queue.makeCommandBuffer() else { return }

        gate.wait()
        let measure = onMeasure
        commands.addCompletedHandler { [gate, timing] done in
            if let (gpu, fps) = timing.add(done.gpuEndTime - done.gpuStartTime), let measure { DispatchQueue.main.async { measure(gpu, fps) } }
            gate.signal()
        }
        index = (index + 1) % Self.inFlight
        let buffer = ring[index]
        let doors = min(state.doors.count, Self.maxDoors)
        cover.update(Vec2(state.hero.position.x, state.hero.position.z), dt)
        writeCover(to: buffer)
        writePeople(state.people, state.crew, state.region?.yards, to: buffer)
        writeMoved(state, to: buffer)
        if let open = state.region { region?.follow(open, hero: Vec2(state.hero.position.x, state.hero.position.z), eye: state.camera.eye, detail: settings.detail, index: index) }
        living.write(state, frame: index)
        let mirror = targets.mirror != nil && state.camera.eye.y > 0.05 && state.camera.eye.y < LakeShore.range && shore.near(state.camera.eye.x, state.camera.eye.z)
        let uniforms = write(state, doors: doors, aspect: Float(width) / Float(height), mirror: mirror, to: buffer)

        let x = Float(state.hero.position.x), z = Float(state.hero.position.z), detail = Float(settings.detail)
        let near = assets.village.draws.filter { $0.chunk.exists(x: x, z: z, detail: detail) && ($0.chunk.glow == 0 || state.light.sky.x < 0.98) }
        drawShadows(commands, buffer, uniforms, near, doors: doors)
        if mirror { drawMirror(commands, buffer, uniforms, targets, near) }
        drawScene(commands, buffer, uniforms, targets, near, doors: doors)
        fullScreen(commands, tonePipeline, from: targets.resolved, to: targets.screen, label: "Tons")
        var final = targets.screen
        #if canImport(MetalFX) && !targetEnvironment(simulator)
        if let scaler = targets.scaler, let output = targets.upscaled {
            scaler.encode(commandBuffer: commands)
            final = output
        }
        #endif
        if let drawable = view.currentDrawable {
            fullScreen(commands, copyPipeline, from: final, to: drawable.texture, label: "Tela")
            commands.present(drawable)
        }
        commands.commit()
    }

    // MARK: Frame data

    private func write(_ s: FrameState, doors: Int, aspect: Float, mirror: Bool, to buffer: MTLBuffer) -> FrameUniforms {
        let eye = Float3(Float(s.camera.eye.x), Float(s.camera.eye.y), Float(s.camera.eye.z))
        let target = Float3(Float(s.camera.target.x), Float(s.camera.target.y), Float(s.camera.target.z))
        let fov = Float(s.camera.fov * .pi / 180), reach = tan(fov / 2)
        let forward = normalized(target - eye), right = normalized(GTACore.cross(forward, Float3(0, 1, 0))), up = GTACore.cross(right, forward)
        let hero = Float3(Float(s.hero.position.x), Float(s.hero.position.y), Float(s.hero.position.z))
        let settings = assets.settings, map = Float(settings.shadowMapSize)

        var u = FrameUniforms()
        origin = Float3((eye.x / 256).rounded() * 256, 0, (eye.z / 256).rounded() * 256)
        u.origin = Float4(origin.x, origin.y, origin.z, s.region == nil ? 0 : 1)
        if let roads = assets.roads { u.roads = Float4(Float(roads.page), Float(roads.count), Float(roads.resolution), Float(roads.stride)) }
        u.viewProjection = Mat4.perspective(fovY: fov, aspect: aspect, near: 0.1) * Mat4.look(from: eye - origin, to: target - origin)
        let day = s.light, first = DayLight()
        u.shadow = (sunMatrix(day.direction, around: hero - origin, half: Self.halves[0]), sunMatrix(day.direction, around: hero - origin, half: Self.halves[1]))
        u.eye = Float4(eye.x, eye.y, eye.z, Float(s.time))
        u.sun = Float4(day.direction.x, day.direction.y, day.direction.z, map)
        func light(_ c: Float3, _ w: Float) -> Float4 { Float4(c.x, c.y, c.z, w) }
        u.sunColor = light(day.sun * day.power, Float(settings.shadowSamples).squareRoot())
        // The sky light of the morning was matched by eye with the web version. The other hours change it by the same
        // proportion as the ambient light and the photographed surroundings of the original.
        let fill = (day.ambient + day.environment) / (first.ambient + first.environment)
        func tinted(_ hex: UInt32, _ now: Float3, _ then: Float3, _ strength: Float) -> Float3 {
            let c = linearColor(hex)
            return Float3(c.x * now.x / then.x, c.y * now.y / then.y, c.z * now.z / then.z) * strength
        }
        u.skyLight = light(tinted(0xcfe0f5, day.zenith, first.zenith, 1.36 * fill), Float(assets.terrainSize))
        u.groundLight = light(tinted(0x7d6c4f, day.bounce, first.bounce, 1.36 * fill), Float(assets.heights.width))
        u.fog = light(tinted(0x9daab9, day.haze, first.haze, 1), mirror ? 1 : 0)
        u.sky = light(day.sky, 0)
        u.water = light(day.water, settings.mirrorScale > 0 ? 1 : 0)
        let place = Vec2(s.hero.position.x, s.hero.position.z), glow = Hearths.glow(day, time: s.time)
        u.glow = light(glow, 0)
        halos = assets.hearths.pierHalos(glow.z, hero: place)
        if let fire = assets.hearths.light(s.life, hero: place, time: s.time) {
            u.lamp = light(fire.at, fire.strength)
            halos.append(fire.halo)
        }
        let across = right * (reach * aspect), above = up * reach
        u.right = Float4(across.x, across.y, across.z, hero.x)
        u.up = Float4(above.x, above.y, above.z, hero.z)
        u.forward = Float4(forward.x, forward.y, forward.z, Float(settings.detail))
        let soil = assets.soil
        u.soil = Float4(Float(soil.x), Float(soil.z), Float(soil.width), Float(soil.depth))
        u.cover = Float4(Float(cover.wake.x), Float(cover.wake.z), Float(cover.plantRange), Float(cover.dryRange))
        if s.rings.count == 4 { u.rings = (s.rings[0], s.rings[1], s.rings[2], s.rings[3]) }
        buffer.contents().storeBytes(of: u, as: FrameUniforms.self)
        if mirror { buffer.contents().storeBytes(of: mirrored(u), toByteOffset: Self.mirrorOffset, as: FrameUniforms.self) }

        let leaves = (buffer.contents() + Self.doorOffset).bindMemory(to: Village.Instance.self, capacity: Self.maxDoors)
        for i in 0..<doors {
            let d = s.doors[i]
            leaves[i] = Village.Instance(x: Float(d.x), y: Float(d.bottom), z: Float(d.z), turn: Float(remainder(d.rot, 2 * .pi)))
        }
        return u
    }

    /// The same view with the world upside down under the lake.
    private func mirrored(_ u: FrameUniforms) -> FrameUniforms {
        var m = u
        m.viewProjection.c1 = m.viewProjection.c1 * -1
        m.eye.y *= -1
        m.right.y *= -1
        m.up.y *= -1
        m.forward.y *= -1
        // The pieces are drawn where they are and the matrix turns them over, so the light sees the real eye below the water.
        return m
    }

    private func writeCover(to buffer: MTLBuffer) {
        guard coverRuns[index].version != cover.version else { return }
        var start = 0, runs: [Range<Int>] = []
        for pieces in cover.pieces {
            let n = min(pieces.count, Self.maxCover - start), stride = MemoryLayout<CoverInstance>.stride
            pieces.withUnsafeBytes { if n > 0 { memcpy(buffer.contents() + Self.coverOffset + start * stride, $0.baseAddress!, n * stride) } }
            runs.append(start..<start + n)
            start += n
        }
        coverRuns[index] = (cover.version, runs)
    }

    private func writePeople(_ people: Townspeople, _ crew: FishingCrew?, _ yards: LakeQuays?, to buffer: MTLBuffer) {
        crowd = Array(((crew?.drawn ?? []) + (yards?.people ?? []) + people.drawn).prefix(Self.maxPeople))
        var held: [Cargo: [[Mat4]]] = [:]
        for (i, p) in crowd.enumerated() {
            let at = buffer.contents() + Self.peopleOffset + i * Self.personStride
            let joints = p.id < 0 ? crew?.joints(of: p.id) : p.id >= LakeQuays.firstPerson ? yards?.joints(of: p.id) : people.joints(of: p.id)
            (joints ?? []).withUnsafeBytes { if let from = $0.baseAddress { at.copyMemory(from: from, byteCount: min($0.count, Self.personPlace)) } }
            at.storeBytes(of: p.root, toByteOffset: Self.personPlace, as: Mat4.self)
            let dye = personDye(palette: p.palette, male: assets.people.figures[p.figure]?.male ?? true)
            at.storeBytes(of: Float4(dye.x, dye.y, dye.z, p.fade), toByteOffset: Self.personPlace + 64, as: Float4.self)
            if let b = p.basket { held[b.kind, default: [[], [], []]][b.level].append(b.transform) }
        }
        baskets = []
        var start = 0
        let all = (buffer.contents() + Self.basketOffset).bindMemory(to: Mat4.self, capacity: Self.maxPeople)
        for kind in Cargo.allCases {
            for (level, list) in (held[kind] ?? []).enumerated() where !list.isEmpty {
                guard let mesh = assets.people.baskets[kind]?[level] else { continue }
                for (i, m) in list.enumerated() { all[start + i] = m }
                baskets.append((mesh, start, list.count))
                start += list.count
            }
        }
    }

    private func writeMoved(_ s: FrameState, to buffer: MTLBuffer) {
        frameCount += 1
        rewrites += (assets.loose.follow(s.objects.takeChanges(), s.objects) + well.follow(s, frame: index)).map { (frameCount, $0.index, $0.instance) }
        let baked = assets.village.instances.contents().bindMemory(to: SceneryInstance.self, capacity: assets.village.instances.length / SceneryFile.instanceStride)
        let ready = rewrites.prefix { frameCount - $0.frame >= Self.inFlight }
        for r in ready { baked[r.index] = r.instance }
        rewrites.removeFirst(ready.count)
        let now = assets.loose.drawn(s.objects, hero: Vec2(s.hero.position.x, s.hero.position.z), detail: settings.detail, limit: Self.maxMoved)
        let hero = Vec2(s.hero.position.x, s.hero.position.z)
        let homes = assets.hearths.drawn(s.life, hero: hero, time: s.time, range: 39 * settings.detail, limit: Self.maxMoved - now.instances.count, lever: s.lever)
        var all = now.instances + homes.instances
        moved = now.runs + homes.runs.map { $0.after(now.instances.count) }
        if let work = s.work, let shapes = assets.crafts {
            let crafts = shapes.drawn(work, s.net, hero: hero, detail: settings.detail, limit: Self.maxMoved - all.count)
            moved += crafts.runs.map { $0.after(all.count) }
            all += crafts.instances
        }
        let boats = assets.boats.drawn(s.boats, hero: hero, detail: settings.detail, limit: Self.maxMoved - all.count)
        moved += boats.runs.map { $0.after(all.count) }
        all += boats.instances
        let shore = assets.shore.drawn(s.shore, limit: Self.maxMoved - all.count)
        moved += shore.runs.map { $0.after(all.count) }
        all += shore.instances
        let water = well.drawn(limit: Self.maxMoved - all.count)
        moved += water.runs.map { $0.after(all.count) }
        all += water.instances
        let food = assets.food.drawn(s.animals, limit: Self.maxMoved - all.count)
        moved += food.runs.map { $0.after(all.count) }
        all += food.instances
        (landed, sail) = ([], nil)
        if let own = assets.region, let yards = s.region?.yards {
            let piers = own.landings.drawn(yards, s.cargo, s.ride, s.sail, hero: hero, detail: settings.detail, limit: Self.maxMoved - all.count)
            landed = piers.runs.map { $0.after(all.count) }
            all += piers.instances
            if let hoisted = s.sail, all.count < Self.maxMoved {
                let cloth = hoisted.cloth()
                if cloth.vertices.count <= Self.clothRoom {
                    _ = cloth.vertices.withUnsafeBytes { memcpy(buffer.contents() + Self.clothOffset, $0.baseAddress!, $0.count) }
                    sail = (cloth, all.count)
                    all.append(hoisted.yard)
                }
            }
        }
        all.withUnsafeBytes { if $0.count > 0 { memcpy(buffer.contents() + Self.movedOffset, $0.baseAddress!, $0.count) } }
        ripples = s.net?.ripples
        let net = ((s.net?.cords ?? []) + s.boats.ropes + (s.sail?.sheets ?? [])).prefix(Self.maxCords)
        let light = SIMD4<Float>(repeating: Float(s.boats.light)), tint = s.shore.tint
        foam.removeAll(keepingCapacity: true)
        var room = Self.maxWake
        for (strip, tone) in [(s.boats.wake, 0.15 + 1.26 * light), (s.boats.swirls, 0.18 + 1.28 * light), (s.shore.foam, SIMD4(tint.x, tint.y, tint.z, 0))] {
            let n = min(strip.count, room), start = Self.wakeOffset + (Self.maxWake - room) * MemoryLayout<BoatWake.Vertex>.stride
            strip.withUnsafeBytes { if n > 0 { memcpy(buffer.contents() + start, $0.baseAddress!, n * MemoryLayout<BoatWake.Vertex>.stride) } }
            foam.append((n, tone))
            room -= n
        }
        cords = net.count
        net.withUnsafeBytes { if $0.count > 0 { memcpy(buffer.contents() + Self.cordOffset, $0.baseAddress!, $0.count) } }
    }

    /// The threads of the net, each a thin prism.
    private func drawCords(_ e: MTLRenderCommandEncoder, _ buffer: MTLBuffer, _ pipeline: MTLRenderPipelineState) {
        if cords == 0 { return }
        e.setRenderPipelineState(pipeline)
        e.setVertexBuffer(buffer, offset: Self.cordOffset, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 18, instanceCount: cords)
    }

    /// `fading` picks only those who are whole or only those who come into view; nil draws everyone.
    private func drawPeople(_ e: MTLRenderCommandEncoder, _ buffer: MTLBuffer, _ volume: [Float4], shadow: Bool = false, fading: Bool? = nil) {
        for (i, p) in crowd.enumerated() where !shadow || p.castsShadow {
            if let fading, fading != (p.fade < 1) { continue }
            let c = Float3(Float(p.position.x), Float(p.position.y) + 0.9, Float(p.position.z))
            guard visible(c, 1.3, volume), let figure = assets.people.figures[p.figure], let level = figure.levels[p.level] else { continue }
            let at = Self.peopleOffset + i * Self.personStride
            e.setVertexBuffer(buffer, offset: at, index: 4)
            if shadow { e.setVertexBuffer(buffer, offset: at + Self.personPlace, index: 2) }
            for (surface, isBody) in [(level.body, true), (level.face, false)] {
                if !shadow {
                    var part = SIMD2<Float>(isBody ? 0.945 : 0.78, isBody ? 1 : 0)
                    e.setVertexBytes(&part, length: 8, index: 6)
                    e.setVertexBuffer(surface.dye, offset: 0, index: 5)
                    e.setFragmentTexture(isBody ? figure.body : figure.face, index: 0)
                    e.setFragmentTexture(isBody ? figure.normal : assets.people.flat, index: 1)
                    e.setFragmentTexture(isBody ? figure.orm : assets.people.blank, index: 3)
                }
                e.setVertexBuffer(surface.vertices, offset: 0, index: 0)
                e.drawIndexedPrimitives(type: .triangle, indexCount: surface.count, indexType: .uint32, indexBuffer: surface.indices,
                                        indexBufferOffset: 0, instanceCount: 1)
            }
        }
    }

    private func drawBaskets(_ e: MTLRenderCommandEncoder, _ buffer: MTLBuffer) {
        for b in baskets {
            e.setVertexBuffer(buffer, offset: Self.basketOffset + b.start * 64, index: 2)
            draw(e, b.mesh, instances: b.count)
        }
    }

    /// Needs `bind` of the same scene before.
    private func drawMoved(_ e: MTLRenderCommandEncoder, _ buffer: MTLBuffer, _ runs: [LoosePieces.Run], of scene: Village, shadow: Bool = false, blended: Bool = false, mirror: Bool = false) {
        for run in runs {
            guard let d = scene.movable[run.chunk], !shadow || d.chunk.castsShadow, (d.pass == .blended) == blended else { continue }
            if mirror {
                // Small things are not worth a second drawing.
                if max(d.chunk.size.x, d.chunk.size.y, d.chunk.size.z) < 0.6 { continue }
                e.setRenderPipelineState(d.pass == .cutout ? mirrorLeaf : mirrorSolid)
                e.setCullMode(d.pass == .opaque ? .back : .none)
            } else if shadow { e.setRenderPipelineState(d.pass == .cutout ? leafShadow : solidShadow) }
            else if blended {
                e.setRenderPipelineState(blendPipeline)
                e.setCullMode(.none)
            } else {
                e.setRenderPipelineState(d.pass == .cutout ? leafPipeline : solidPipeline)
                e.setCullMode(d.pass == .opaque ? .back : .none)
            }
            if !shadow { bindMaps(e, d.chunk.material, of: scene) } else if d.pass == .cutout { e.setFragmentTexture(scene.maps[d.chunk.material].color, index: 0) }
            e.setVertexBuffer(buffer, offset: Self.movedOffset + run.instances.lowerBound * SceneryFile.instanceStride, index: 2)
            scene.encode(d, e, instances: run.instances.count)
        }
    }

    private func drawCover(_ e: MTLRenderCommandEncoder, _ buffer: MTLBuffer, shadow: Bool = false) {
        e.setVertexBuffer(assets.village.vertices, offset: 0, index: 0)
        e.setVertexBuffer(assets.village.pieces, offset: 0, index: 3)
        for (kind, run) in zip(CoverKind.allCases, coverRuns[index].runs) where !run.isEmpty {
            let shape = assets.village.cover[kind.rawValue]
            if shadow && !shape.chunk.castsShadow { continue }
            var which = SIMD2<UInt32>(UInt32(shape.piece), kind.isPlant ? 1 : 0)
            e.setVertexBytes(&which, length: 8, index: 4)
            e.setVertexBuffer(buffer, offset: Self.coverOffset + run.lowerBound * MemoryLayout<CoverInstance>.stride, index: 2)
            e.drawIndexedPrimitives(type: .triangle, indexCount: shape.chunk.indexCount, indexType: .uint16, indexBuffer: assets.village.indices,
                                    indexBufferOffset: shape.chunk.indexStart * 2, instanceCount: run.count, baseVertex: 0, baseInstance: 0)
        }
    }

    private func drawContacts(_ e: MTLRenderCommandEncoder, _ buffer: MTLBuffer) {
        for (kind, run) in zip(CoverKind.allCases, coverRuns[index].runs) where !run.isEmpty && kind != .straw {
            var which = SIMD2<UInt32>(kind == .stone ? 0 : 1, kind.isPlant ? 1 : 0)
            e.setVertexBytes(&which, length: 8, index: 4)
            e.setVertexBuffer(buffer, offset: Self.coverOffset + run.lowerBound * MemoryLayout<CoverInstance>.stride, index: 2)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: run.count)
        }
    }

    /// Orthographic box that moves in whole texels, so the edges of the shadows do not crawl.
    private func sunMatrix(_ toSun: Float3, around p: Float3, half: Float) -> Mat4 {
        let turn = Mat4.look(from: toSun, to: Float3(0, 0, 0))
        var c = turn.point(p)
        let texel = 2 * half / Float(assets.settings.shadowMapSize)
        c.x = (c.x / texel).rounded() * texel
        c.y = (c.y / texel).rounded() * texel
        return Mat4.orthographic(halfWidth: half, halfHeight: half, near: 1, far: 300) * Mat4.translation(Float3(-c.x, -c.y, -c.z - 150)) * turn
    }

    /// Is any part of the sphere inside the volume of this matrix?
    private func visible(_ center: Float3, _ radius: Float, _ planes: [Float4]) -> Bool {
        let place = center - origin
        return planes.allSatisfy { p in
            let n = Float3(p.x, p.y, p.z)
            return GTACore.dot(n, place) + p.w >= -radius * GTACore.dot(n, n).squareRoot()
        }
    }

    private func planes(_ m: Mat4, reversed: Bool) -> [Float4] {
        func row(_ i: Int) -> Float4 { Float4(m.c0[i], m.c1[i], m.c2[i], m.c3[i]) }
        let x = row(0), y = row(1), z = row(2), w = row(3)
        return [w + x, w - x, w + y, w - y, w - z] + (reversed ? [] : [z])
    }

    // MARK: Passes

    private func drawShadows(_ commands: MTLCommandBuffer, _ buffer: MTLBuffer, _ u: FrameUniforms, _ near: [Village.Draw], doors: Int) {
        for (cascade, matrix) in [u.shadow.0, u.shadow.1].enumerated() {
            let pass = MTLRenderPassDescriptor()
            pass.depthAttachment.texture = shadowMap
            pass.depthAttachment.slice = cascade
            pass.depthAttachment.loadAction = .clear
            pass.depthAttachment.storeAction = .store
            pass.depthAttachment.clearDepth = 1
            guard let e = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
            e.label = "Sombra \(cascade)"
            e.setDepthStencilState(shadowDepth)
            e.setDepthBias(1.2, slopeScale: 1.8, clamp: 0.01)
            e.setVertexBuffer(buffer, offset: 0, index: 1)
            var c = UInt32(cascade)
            e.setVertexBytes(&c, length: 4, index: 6)
            let volume = planes(matrix, reversed: false)
            // A jar in the far cascade is smaller than one texel of the map.
            let smallest: Float = cascade == 0 ? 0 : 0.5
            func cast(_ draws: [Village.Draw], of scene: Village) {
                bind(scene, e)
                e.setRenderPipelineState(solidShadow)
                var cutting = false, material = -1
                for d in draws where d.chunk.castsShadow && d.pass.rawValue <= Village.Pass.cutout.rawValue
                    && max(d.chunk.size.x, d.chunk.size.y, d.chunk.size.z) >= smallest && visible(d.chunk.center, d.chunk.radius, volume) {
                    if d.pass == .cutout {
                        if !cutting { e.setRenderPipelineState(leafShadow); cutting = true }
                        if d.chunk.material != material { material = d.chunk.material; e.setFragmentTexture(scene.maps[material].color, index: 0) }
                    }
                    scene.encode(d, e)
                }
            }
            if let region {
                let scene = region.assets.baked
                cast(region.draws, of: scene)
                region.drawGrove(e, .shadow) { e.setFragmentTexture(scene.maps[$0].color, index: 0) }
                drawMoved(e, buffer, landed, of: scene, shadow: true)
                e.setRenderPipelineState(solidShadow)
                if let sail { region.drawSail(e, buffer, cloth: Self.clothOffset, instance: Self.movedOffset + sail.instance * SceneryFile.instanceStride, sail.cloth) }
                bindStill(e, scene)
                region.drawHouses(e, shadow: true, maps: { _ in }) { visible($0, $1, volume) }
            }
            cast(near, of: assets.village)
            if doors > 0, let door = assets.village.door {
                e.setRenderPipelineState(solidShadow)
                e.setVertexBuffer(buffer, offset: Self.doorOffset, index: 2)
                assets.village.encode(door, e, instances: doors)
            }
            if cascade == 0 {
                drawMoved(e, buffer, moved, of: assets.village, shadow: true)
                drawCords(e, buffer, cordShadow)
                well.drawRopes(e, shadow: true) { _ in }
                e.setRenderPipelineState(coverShadow)
                drawCover(e, buffer, shadow: true)
                e.setRenderPipelineState(skinnedShadow)
                drawPeople(e, buffer, volume, shadow: true)
                e.setRenderPipelineState(staticShadow)
                drawBaskets(e, buffer)
            }
            if cascade == 0 { living.draw(e, .shadow) { [self] in visible($0, $1, volume) } }
            e.endEncoding()
        }
    }

    /// Slots shared by the shadow and colour passes of a baked scene.
    private func bind(_ v: Village, _ e: MTLRenderCommandEncoder) {
        e.setVertexBuffer(v.vertices, offset: 0, index: 0)
        e.setVertexBuffer(v.instances, offset: 0, index: 2)
        e.setVertexBuffer(v.pieces, offset: 0, index: 3)
        e.setVertexBuffer(v.materials, offset: 0, index: 5)
        e.setFragmentBuffer(v.materials, offset: 0, index: 5)
    }

    private func drawVillage(_ e: MTLRenderCommandEncoder, _ draws: some Sequence<Village.Draw>, of scene: Village, mirror: Bool = false) {
        bind(scene, e)
        var pass: Village.Pass?, material = -1
        for d in draws {
            if d.pass != pass {
                pass = d.pass
                switch d.pass {
                case .opaque, .twoSided: e.setRenderPipelineState(mirror ? mirrorSolid : solidPipeline)
                case .cutout: e.setRenderPipelineState(mirror ? mirrorLeaf : leafPipeline)
                case .blended: e.setRenderPipelineState(blendPipeline)
                case .added: e.setRenderPipelineState(addPipeline)
                }
                e.setCullMode(d.pass == .opaque ? .back : .none)
                e.setDepthStencilState(d.pass.rawValue < Village.Pass.blended.rawValue ? writeDepth : testDepth)
            }
            if d.chunk.material != material { material = d.chunk.material; bindMaps(e, material, of: scene) }
            scene.encode(d, e)
        }
    }

    /// One white instance at the origin, for what is built where it stands.
    private func bindStill(_ e: MTLRenderCommandEncoder, _ v: Village) {
        e.setVertexBuffer(v.instances, offset: v.instances.length - SceneryFile.instanceStride, index: 2)
    }

    private func bindMaps(_ e: MTLRenderCommandEncoder, _ material: Int, of scene: Village) {
        let maps = scene.maps[material]
        e.setFragmentTexture(maps.color, index: 0)
        e.setFragmentTexture(maps.normal, index: 1)
        e.setFragmentTexture(maps.roughness, index: 3)
    }

    /// What the lake reflects: the shore within its range, the hero, the land and the sky.
    private func drawMirror(_ commands: MTLCommandBuffer, _ buffer: MTLBuffer, _ u: FrameUniforms, _ t: Targets, _ near: [Village.Draw]) {
        guard let mirror = t.mirror else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = mirror.color
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = mirror.depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 0
        guard let e = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        e.label = "Reflexo do lago"
        // Turned over, every triangle winds the other way.
        e.setFrontFacing(.clockwise)
        e.setCullMode(.back)
        e.setDepthStencilState(writeDepth)
        e.setVertexBuffer(buffer, offset: Self.mirrorOffset, index: 1)
        e.setFragmentBuffer(buffer, offset: Self.mirrorOffset, index: 1)
        e.setFragmentTexture(shadowMap, index: 2)
        let volume = planes(mirrored(u).viewProjection, reversed: true), eye = Float3(u.eye.x, u.eye.y, u.eye.z)
        living.draw(e, .mirror) { [self] in visible($0, $1, volume) }
        e.setCullMode(.none)
        e.setRenderPipelineState(mirrorPerson)
        drawPeople(e, buffer, volume)
        e.setRenderPipelineState(mirrorBasket)
        drawBaskets(e, buffer)
        func reflected(_ d: Village.Draw) -> Bool {
            let c = d.chunk, away = c.center - eye, reach = Float(LakeShore.range) + c.radius
            return d.pass.rawValue < Village.Pass.blended.rawValue && max(c.size.x, c.size.y, c.size.z) > 0.6 && GTACore.dot(away, away) < reach * reach
                && visible(c.center, c.radius, volume)
        }
        drawVillage(e, near.lazy.filter(reflected), of: assets.village, mirror: true)
        bind(assets.village, e)
        drawMoved(e, buffer, moved, of: assets.village, mirror: true)
        if let region {
            let scene = region.assets.baked
            drawVillage(e, region.draws.lazy.filter(reflected), of: scene, mirror: true)
            e.setDepthStencilState(writeDepth)
            region.drawGrove(e, .mirror) { [self] in bindMaps(e, $0, of: scene) }
            drawMoved(e, buffer, landed, of: scene, mirror: true)
            e.setRenderPipelineState(mirrorSolid)
            e.setCullMode(.none)
            if let sail {
                bindMaps(e, region.assets.scenery.linen, of: scene)
                region.drawSail(e, buffer, cloth: Self.clothOffset, instance: Self.movedOffset + sail.instance * SceneryFile.instanceStride, sail.cloth)
            }
            e.setCullMode(.back)
            bindStill(e, scene)
            region.drawHouses(e, maps: { [self] in bindMaps(e, $0, of: scene) }) { [self] c, r in
                let d = c - eye, reach = Float(LakeShore.range) + r
                return GTACore.dot(d, d) < reach * reach && visible(c, r, volume)
            }
        }
        e.setCullMode(.back)
        e.setDepthStencilState(writeDepth)
        e.setRenderPipelineState(mirrorLand)
        bindGround(e)
        for m in assets.ground where visible(m.center, m.radius, volume) { draw(e, m) }
        region?.drawLand(e, near: eye) { [self] in visible($0, $1, volume) }
        if let distant = assets.distant {
            e.setRenderPipelineState(mirrorDistant)
            draw(e, distant)
        }
        e.setCullMode(.none)
        e.setDepthStencilState(testDepth)
        e.setRenderPipelineState(mirrorSky)
        e.setFragmentTexture(assets.sky, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.endEncoding()
    }

    private func bindGround(_ e: MTLRenderCommandEncoder) {
        for (i, map) in [assets.albedo, assets.detail, shadowMap, assets.soilMap, assets.gravel, assets.gravelNormal, assets.gravelRoughness,
                               assets.roadPages, assets.roadMap].enumerated() {
            e.setFragmentTexture(map, index: i)
        }
        e.setVertexBuffer(identity, offset: 0, index: 2)
    }

    private func drawScene(_ commands: MTLCommandBuffer, _ buffer: MTLBuffer, _ u: FrameUniforms, _ t: Targets, _ near: [Village.Draw], doors: Int) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = t.color
        pass.colorAttachments[0].resolveTexture = t.resolved
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.depthAttachment.texture = t.depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 0
        guard let e = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        e.label = "Cena"
        e.setFrontFacing(.counterClockwise)
        e.setCullMode(.back)
        e.setDepthStencilState(writeDepth)
        e.setVertexBuffer(buffer, offset: 0, index: 1)
        e.setFragmentBuffer(buffer, offset: 0, index: 1)
        e.setFragmentTexture(shadowMap, index: 2)

        let volume = planes(u.viewProjection, reversed: true)
        living.draw(e, .scene) { [self] in visible($0, $1, volume) }
        let shown = near.filter { visible($0.chunk.center, $0.chunk.radius, volume) }
        drawVillage(e, shown.lazy.filter { $0.pass.rawValue < Village.Pass.blended.rawValue }, of: assets.village)
        if doors > 0, let door = assets.village.door {
            e.setRenderPipelineState(solidPipeline)
            e.setCullMode(.none)
            bindMaps(e, door.chunk.material, of: assets.village)
            e.setVertexBuffer(buffer, offset: Self.doorOffset, index: 2)
            assets.village.encode(door, e, instances: doors)
        }
        e.setDepthStencilState(writeDepth)
        drawMoved(e, buffer, moved, of: assets.village)
        e.setCullMode(.back)
        well.drawRopes(e) { [self] in bindMaps(e, $0, of: assets.village) }
        let towns = region.map { r in r.draws.filter { visible($0.chunk.center, $0.chunk.radius, volume) } } ?? []
        if let region {
            let scene = region.assets.baked
            drawVillage(e, towns.lazy.filter { $0.pass.rawValue < Village.Pass.blended.rawValue }, of: scene)
            e.setDepthStencilState(writeDepth)
            drawMoved(e, buffer, landed, of: scene)
            e.setRenderPipelineState(solidPipeline)
            e.setCullMode(.none)
            if let sail {
                bindMaps(e, region.assets.scenery.linen, of: scene)
                region.drawSail(e, buffer, cloth: Self.clothOffset, instance: Self.movedOffset + sail.instance * SceneryFile.instanceStride, sail.cloth)
            }
            e.setCullMode(.back)
            bindStill(e, scene)
            region.drawHouses(e, maps: { [self] in bindMaps(e, $0, of: scene) }) { [self] in visible($0, $1, volume) }
            bind(scene, e)
            region.drawGrove(e, .solid) { [self] in bindMaps(e, $0, of: scene) }
        }
        e.setCullMode(.none)
        e.setRenderPipelineState(personPipeline)
        drawPeople(e, buffer, volume, fading: false)
        if crowd.contains(where: { $0.fade < 1 }) {
            e.setRenderPipelineState(fadingPipeline)
            drawPeople(e, buffer, volume, fading: true)
        }
        e.setRenderPipelineState(basketPipeline)
        drawBaskets(e, buffer)
        drawCords(e, buffer, cordPipeline)
        e.setRenderPipelineState(coverPipeline)
        drawCover(e, buffer)
        e.setCullMode(.back)
        e.setRenderPipelineState(landPipeline)
        bindGround(e)
        let eye = Float3(u.eye.x, u.eye.y, u.eye.z)
        func away(_ m: DrawMesh) -> Float { GTACore.dot(m.center - eye, m.center - eye) }
        for m in assets.ground.filter({ visible($0.center, $0.radius, volume) }).sorted(by: { away($0) < away($1) }) { draw(e, m) }
        region?.drawLand(e, near: eye) { [self] in visible($0, $1, volume) }
        if let distant = assets.distant {
            e.setRenderPipelineState(distantPipeline)
            draw(e, distant)
        }

        e.setCullMode(.none)
        e.setDepthStencilState(testDepth)
        e.setRenderPipelineState(skyPipeline)
        e.setFragmentTexture(assets.sky, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.setRenderPipelineState(lakePipeline)
        e.setVertexTexture(assets.heights, index: 0)
        e.setFragmentTexture(assets.heights, index: 0)
        e.setFragmentTexture(assets.waves, index: 1)
        e.setFragmentTexture(t.mirror?.color ?? assets.waves, index: 3)
        e.setFragmentTexture(assets.sky, index: 4)
        e.setVertexTexture(assets.regionHeights, index: 5)
        e.setFragmentTexture(assets.regionHeights, index: 5)
        draw(e, assets.lake)
        e.setRenderPipelineState(contactPipeline)
        drawContacts(e, buffer)
        // Stains, contact shadows and lights, also the ones of the hulls on the water.
        if let region {
            let scene = region.assets.baked
            bind(scene, e)
            region.drawGrove(e, .blended) { [self] in bindMaps(e, $0, of: scene) }
            drawVillage(e, towns.lazy.filter { $0.pass.rawValue >= Village.Pass.blended.rawValue }, of: scene)
            drawMoved(e, buffer, landed, of: scene, blended: true)
        }
        drawVillage(e, shown.lazy.filter { $0.pass.rawValue >= Village.Pass.blended.rawValue }, of: assets.village)
        drawMoved(e, buffer, moved, of: assets.village, blended: true)
        well.drawWater(e)
        if foam.contains(where: { $0.count > 0 }) {
            e.setCullMode(.none)
            e.setRenderPipelineState(wakePipeline)
            e.setVertexBuffer(buffer, offset: Self.wakeOffset, index: 0)
            var start = 0
            for (strip, texture) in zip(foam, [assets.wake, assets.swirl, assets.strokes]) {
                var light = strip.light
                e.setFragmentBytes(&light, length: 16, index: 2)
                e.setFragmentTexture(texture, index: 0)
                if strip.count > 0 { e.drawPrimitives(type: .triangle, vertexStart: start, vertexCount: strip.count) }
                start += strip.count
            }
        }
        if let ripples, !ripples.isEmpty {
            e.setCullMode(.none)
            e.setRenderPipelineState(ripplePipeline)
            e.setVertexBytes(ripples, length: ripples.count * MemoryLayout<WaterRipple>.stride, index: 2)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 54 * 6, instanceCount: ripples.count)
        }
        if !halos.isEmpty {
            e.setCullMode(.none)
            e.setRenderPipelineState(haloPipeline)
            e.setVertexBytes(halos, length: min(halos.count, 100) * MemoryLayout<Hearths.Halo>.stride, index: 2)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: min(halos.count, 100))
        }
        e.endEncoding()
    }

    private func draw(_ e: MTLRenderCommandEncoder, _ m: DrawMesh, instances: Int = 1) {
        e.setVertexBuffer(m.vertices, offset: 0, index: 0)
        e.drawIndexedPrimitives(type: .triangle, indexCount: m.count, indexType: .uint32, indexBuffer: m.indices, indexBufferOffset: 0, instanceCount: instances)
    }

    private func fullScreen(_ commands: MTLCommandBuffer, _ pipeline: MTLRenderPipelineState, from: MTLTexture, to: MTLTexture, label: String) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = to
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let e = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        e.label = label
        e.setRenderPipelineState(pipeline)
        e.setFragmentTexture(from, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.endEncoding()
    }
}

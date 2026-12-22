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
    var right = Float4(0, 0, 0, 0), up = Float4(0, 0, 0, 0), forward = Float4(0, 0, 0, 0), mask = Float4(0, 0, 0, 0)
}

struct FrameState {
    var camera: CameraPose
    var time: Double
    var hero: (position: Point3, heading: Double, walkTime: Double, walkWeight: Double)
    var doors: [Obstacle]
}

final class Renderer: NSObject, MTKViewDelegate {
    private static let inFlight = 3
    private static let maxDoors = 96
    private static let halves: [Float] = [24, 110]
    private static let jointOffset = 512, modelOffset = 512 + 128 * 64
    private static let sunDirection = normalized(Float3(0.68, 0.86, 0.45))

    private let assets: SceneAssets
    /// Lowered while the phone is hot; the textures and shadows stay as loaded.
    private var settings: QualitySettings
    var tier: QualityTier { settings.tier }
    private let frame: (Double, Bool) -> FrameState?
    private let staticPipeline, skinnedPipeline, lakePipeline, skyPipeline, tonePipeline, copyPipeline: MTLRenderPipelineState
    private let staticShadow, skinnedShadow: MTLRenderPipelineState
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

    init(view: MTKView, assets: SceneAssets, frame: @escaping (Double, Bool) -> FrameState?) throws {
        self.assets = assets
        settings = assets.settings
        self.frame = frame
        let device = assets.device
        guard let library = device.makeDefaultLibrary() else { throw LoadError("Os shaders não estão no app.") }
        func pipeline(_ vertex: String, _ fragment: String?, _ format: MTLPixelFormat, depth: MTLPixelFormat = .invalid,
                      samples: Int = 1, blend: Bool = false) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.label = fragment ?? vertex
            d.vertexFunction = library.makeFunction(name: vertex)
            d.fragmentFunction = fragment.flatMap { library.makeFunction(name: $0) }
            d.colorAttachments[0].pixelFormat = format
            d.depthAttachmentPixelFormat = depth
            d.rasterSampleCount = samples
            if blend, let c = d.colorAttachments[0] {
                c.isBlendingEnabled = true
                c.sourceRGBBlendFactor = .sourceAlpha
                c.destinationRGBBlendFactor = .oneMinusSourceAlpha
                c.sourceAlphaBlendFactor = .one
                c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try device.makeRenderPipelineState(descriptor: d)
        }
        let samples = assets.settings.msaaSamples
        staticPipeline = try pipeline("staticVertex", "surfaceFragment", .rgba16Float, depth: .depth32Float, samples: samples)
        skinnedPipeline = try pipeline("skinnedVertex", "heroFragment", .rgba16Float, depth: .depth32Float, samples: samples)
        lakePipeline = try pipeline("lakeVertex", "lakeFragment", .rgba16Float, depth: .depth32Float, samples: samples, blend: true)
        skyPipeline = try pipeline("screenVertex", "skyFragment", .rgba16Float, depth: .depth32Float, samples: samples)
        tonePipeline = try pipeline("screenVertex", "toneFragment", .bgra8Unorm)
        copyPipeline = try pipeline("screenVertex", "copyFragment", .bgra8Unorm)
        staticShadow = try pipeline("staticShadow", nil, .invalid, depth: .depth32Float)
        skinnedShadow = try pipeline("skinnedShadow", nil, .invalid, depth: .depth32Float)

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
        let length = Self.modelOffset + (Self.maxDoors + 1) * 64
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
        renderSize = size
        #if canImport(MetalFX) && !targetEnvironment(simulator)
        var made = Targets(output: (width, height), color: color, depth: depth, resolved: resolved, screen: screen)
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
                made = Targets(output: (width, height), color: color, depth: depth, resolved: resolved, screen: input)
                scaler.colorTexture = input
                scaler.outputTexture = output
                made.scaler = scaler
                made.upscaled = output
            }
        }
        return made
        #else
        return Targets(output: (width, height), color: color, depth: depth, resolved: resolved, screen: screen)
        #endif
    }

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = last.map { min(0.1, now - $0) } ?? 1.0 / 60
        last = now
        let width = Int(view.drawableSize.width), height = Int(view.drawableSize.height)
        guard width > 0, height > 0, let state = frame(dt, height > width) else { return }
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
        let uniforms = write(state, doors: doors, aspect: Float(width) / Float(height), to: buffer)

        drawShadows(commands, buffer, uniforms, doors: doors)
        drawScene(commands, buffer, uniforms, targets, doors: doors)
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

    private func write(_ s: FrameState, doors: Int, aspect: Float, to buffer: MTLBuffer) -> FrameUniforms {
        let eye = Float3(Float(s.camera.eye.x), Float(s.camera.eye.y), Float(s.camera.eye.z))
        let target = Float3(Float(s.camera.target.x), Float(s.camera.target.y), Float(s.camera.target.z))
        let fov = Float(s.camera.fov * .pi / 180), reach = tan(fov / 2)
        let forward = normalized(target - eye), right = normalized(GTACore.cross(forward, Float3(0, 1, 0))), up = GTACore.cross(right, forward)
        let hero = Float3(Float(s.hero.position.x), Float(s.hero.position.y), Float(s.hero.position.z))
        let settings = assets.settings, map = Float(settings.shadowMapSize)

        var u = FrameUniforms()
        u.viewProjection = Mat4.perspective(fovY: fov, aspect: aspect, near: 0.1) * Mat4.look(from: eye, to: target)
        u.shadow = (sunMatrix(around: hero, half: Self.halves[0]), sunMatrix(around: hero, half: Self.halves[1]))
        u.eye = Float4(eye.x, eye.y, eye.z, Float(s.time))
        u.sun = Float4(Self.sunDirection.x, Self.sunDirection.y, Self.sunDirection.z, map)
        func light(_ hex: UInt32, _ strength: Float, _ w: Float) -> Float4 {
            let c = linearColor(hex) * strength
            return Float4(c.x, c.y, c.z, w)
        }
        u.sunColor = light(0xffe8c7, 3.24, Float(settings.shadowSamples).squareRoot())
        u.skyLight = light(0xcfe0f5, 1.36, Float(assets.terrainSize))
        u.groundLight = light(0x7d6c4f, 1.36, Float(assets.heights.width))
        u.fog = light(0x9daab9, 1, 0)
        u.right = Float4(right.x, right.y, right.z, 0) * (reach * aspect)
        u.up = Float4(up.x, up.y, up.z, 0) * reach
        u.forward = Float4(forward.x, forward.y, forward.z, 0)
        u.mask = Float4(Float(assets.mask.x0), Float(assets.mask.z0), Float(PathMask.metres), 0)
        buffer.contents().storeBytes(of: u, as: FrameUniforms.self)

        let models = (buffer.contents() + Self.modelOffset).bindMemory(to: Mat4.self, capacity: Self.maxDoors + 1)
        if let model = assets.hero?.model {
            let pose = model.jointMatrices(time: Float(s.hero.walkTime.truncatingRemainder(dividingBy: Double(model.duration))), walk: Float(s.hero.walkWeight))
            let joints = (buffer.contents() + Self.jointOffset).bindMemory(to: Mat4.self, capacity: 128)
            for (i, m) in pose.prefix(128).enumerated() { joints[i] = m }
            // The mesh was delivered facing +Z; the game walks towards -Z at heading 0.
            models[0] = Mat4.translation(hero + Float3(0, model.standingOffset, 0)) * Mat4.rotationY(.pi - Float(s.hero.heading))
        }
        for i in 0..<doors {
            let d = s.doors[i]
            models[i + 1] = Mat4.translation(Float3(Float(d.x), Float(d.bottom), Float(d.z))) * Mat4.rotationY(Float(d.rot))
        }
        return u
    }

    /// Orthographic box that moves in whole texels, so the edges of the shadows do not crawl.
    private func sunMatrix(around p: Float3, half: Float) -> Mat4 {
        let turn = Mat4.look(from: Self.sunDirection, to: Float3(0, 0, 0))
        var c = turn.point(p)
        let texel = 2 * half / Float(assets.settings.shadowMapSize)
        c.x = (c.x / texel).rounded() * texel
        c.y = (c.y / texel).rounded() * texel
        return Mat4.orthographic(halfWidth: half, halfHeight: half, near: 1, far: 300) * Mat4.translation(Float3(-c.x, -c.y, -c.z - 150)) * turn
    }

    /// Is any part of the sphere inside the volume of this matrix?
    private func visible(_ m: DrawMesh, _ planes: [Float4]) -> Bool {
        planes.allSatisfy { p in
            let n = Float3(p.x, p.y, p.z)
            return GTACore.dot(n, m.center) + p.w >= -m.radius * GTACore.dot(n, n).squareRoot()
        }
    }

    private func planes(_ m: Mat4, reversed: Bool) -> [Float4] {
        func row(_ i: Int) -> Float4 { Float4(m.c0[i], m.c1[i], m.c2[i], m.c3[i]) }
        let x = row(0), y = row(1), z = row(2), w = row(3)
        return [w + x, w - x, w + y, w - y, w - z] + (reversed ? [] : [z])
    }

    // MARK: Passes

    private func drawShadows(_ commands: MTLCommandBuffer, _ buffer: MTLBuffer, _ u: FrameUniforms, doors: Int) {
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
            e.setVertexBytes(&c, length: 4, index: 3)
            e.setRenderPipelineState(staticShadow)
            e.setVertexBuffer(identity, offset: 0, index: 2)
            let volume = planes(matrix, reversed: false)
            for m in assets.houses where visible(m, volume) { draw(e, m) }
            if doors > 0 {
                e.setVertexBuffer(buffer, offset: Self.modelOffset + 64, index: 2)
                draw(e, assets.door, instances: doors)
            }
            if let hero = assets.hero, cascade == 0 {
                e.setRenderPipelineState(skinnedShadow)
                e.setVertexBuffer(buffer, offset: Self.modelOffset, index: 2)
                e.setVertexBuffer(buffer, offset: Self.jointOffset, index: 4)
                draw(e, hero.mesh)
            }
            e.endEncoding()
        }
    }

    private func drawScene(_ commands: MTLCommandBuffer, _ buffer: MTLBuffer, _ u: FrameUniforms, _ t: Targets, doors: Int) {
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

        if let hero = assets.hero {
            e.setRenderPipelineState(skinnedPipeline)
            e.setVertexBuffer(buffer, offset: Self.modelOffset, index: 2)
            e.setVertexBuffer(buffer, offset: Self.jointOffset, index: 4)
            e.setFragmentTexture(hero.baseColor, index: 0)
            e.setFragmentTexture(hero.normalMap, index: 1)
            e.setFragmentTexture(hero.roughness, index: 3)
            draw(e, hero.mesh)
        }
        e.setRenderPipelineState(staticPipeline)
        e.setFragmentTexture(assets.albedo, index: 0)
        e.setFragmentTexture(assets.detail, index: 1)
        e.setFragmentTexture(assets.pathMask, index: 3)
        if doors > 0 {
            e.setVertexBuffer(buffer, offset: Self.modelOffset + 64, index: 2)
            draw(e, assets.door, instances: doors)
        }
        e.setVertexBuffer(identity, offset: 0, index: 2)
        let volume = planes(u.viewProjection, reversed: true)
        let eye = Float3(u.eye.x, u.eye.y, u.eye.z)
        func near(_ m: DrawMesh) -> Float { GTACore.dot(m.center - eye, m.center - eye) }
        for m in assets.houses.filter({ visible($0, volume) }).sorted(by: { near($0) < near($1) }) { draw(e, m) }
        for m in assets.ground.filter({ visible($0, volume) }).sorted(by: { near($0) < near($1) }) { draw(e, m) }
        draw(e, assets.distant)

        e.setCullMode(.none)
        e.setDepthStencilState(testDepth)
        e.setRenderPipelineState(skyPipeline)
        e.setFragmentTexture(assets.clouds, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.setRenderPipelineState(lakePipeline)
        e.setVertexTexture(assets.heights, index: 0)
        e.setFragmentTexture(assets.heights, index: 0)
        draw(e, assets.lake)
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

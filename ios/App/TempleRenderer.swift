import GTACore
import MetalKit

/// The court of the Temple on the GPU. People and hero are the ones already loaded for Galilee.
final class TempleAssets: @unchecked Sendable {
    let device: MTLDevice, queue: MTLCommandQueue
    let settings: QualitySettings
    let court: Village
    let shapes: TempleShapes
    let sky, around: MTLTexture
    let light: TempleLight
    let people: PeopleAssets
    let hero: HeroAssets?, walks: WalkLibrary

    init(_ file: SceneryFile, _ galilee: SceneAssets) throws {
        (device, queue, settings, people, hero, walks) = (galilee.device, galilee.queue, galilee.settings, galilee.people, galilee.hero, galilee.walks)
        let device = device, images = TextureLoader(device: device, queue: queue)
        court = try Village(file, images: images, halfTextures: settings.tier == .essencial) { bytes in
            guard let start = bytes.baseAddress, let b = device.makeBuffer(bytes: start, length: bytes.count, options: .storageModeShared)
            else { throw LoadError("Memória insuficiente para o pátio do Templo.") }
            return b
        }
        shapes = try TempleShapes(file)
        let wide = settings.tier >= .ultra
        sky = try images.texture(Resource.data("clouds-background.webp"), width: wide ? 4096 : 2048, height: wide ? 2048 : 1024, color: true, smooth: true)
        let surroundings = try Resource.data("clouds-environment.webp"), small = (width: 64, height: 32)
        around = try images.texture(surroundings, width: 512, height: 256, color: true, smooth: true)
        light = TempleLight(around: try images.pixels(surroundings, width: small.width, height: small.height), width: small.width, height: small.height)
        try images.finish()
    }
}

/// What the court shows in one frame.
struct TempleFrame {
    let camera: CameraPose
    let hero: FrameState.Hero?
    /// Where he stands, even when he is not drawn.
    let place: Point3
    let time: Double
    let pieces: (instances: [SceneryInstance], runs: [LoosePieces.Run])
    let people: [DrawnPerson]
    let joints: (Int) -> [Mat4]
}

@MainActor final class TempleRenderer: NSObject, MTKViewDelegate {
    /// Furniture, goods, coins, leaves of the door and the shade under everybody.
    static let maxPieces = 512
    private static let piecesOffset = 1024

    let screen: Screen
    private let assets: TempleAssets
    private let frame: (Double, Double) -> TempleFrame?
    private let scenery: SceneryPainter, people: CrowdPainter, living: LivingBodies
    private let sky: MTLRenderPipelineState
    private let shadowDepth: MTLDepthStencilState
    private let shadowMap: MTLTexture
    private let ring: [MTLBuffer]
    /// The room of each of the pieces.
    private var rooms: [Bulk] = []

    init(view: MTKView, assets: TempleAssets, frame: @escaping (Double, Double) -> TempleFrame?) throws {
        (self.assets, self.frame) = (assets, frame)
        let settings = assets.settings, make = try PipelineMaker(assets.device, samples: settings.msaaSamples)
        screen = try Screen(view, make: make, queue: assets.queue, settings: settings, mirror: false)
        scenery = try SceneryPainter(make, reflecting: true)
        people = try CrowdPainter(assets.people, make)
        living = try LivingBodies(assets.device, hero: assets.hero, animals: nil, look: .init(
            scene: make.scene("skinnedVertex", "heroFragment"), leaving: make.scene("skinnedVertex", "heroFragment", cutout: true), shadow: make.shadow("skinnedShadow"), mirror: make.mirror("skinnedVertex", "heroFragment"),
            hair: make.scene("skinnedVertex", "hairFragment", cutout: true), hairMirror: make.mirror("skinnedVertex", "hairFragment", cutout: true),
            pad: make.scene("padVertex", "padFragment"), padMirror: make.mirror("padVertex", "padFragment")), frames: Screen.inFlight)
        sky = try make.scene("screenVertex", "courtSkyFragment")
        shadowDepth = try make.depth(.less, write: true)
        shadowMap = try make.shadowMap(settings.shadowMapSize)
        ring = try make.ring(Self.piecesOffset + Self.maxPieces * SceneryFile.instanceStride)
        super.init()
        view.delegate = self
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { screen.resized() }

    func draw(in view: MTKView) {
        let width = Int(view.drawableSize.width), height = Int(view.drawableSize.height), dt = screen.tick()
        guard width > 0, height > 0, let state = frame(dt, Double(width) / Double(height)), let (commands, targets) = screen.begin(width, height) else { return }
        let buffer = ring[screen.index], u = uniforms(state, aspect: Float(width) / Float(height))
        buffer.contents().storeBytes(of: u, as: FrameUniforms.self)
        state.pieces.instances.withUnsafeBytes { if $0.count > 0 { memcpy(buffer.contents() + Self.piecesOffset, $0.baseAddress!, $0.count) } }
        rooms = state.pieces.instances.map { Bulk(Float3($0.x, $0.y, $0.z), 0) }
        for run in state.pieces.runs { if let chunk = assets.court.movable[run.chunk]?.chunk { for i in run.instances { rooms[i] = chunk.room(state.pieces.instances[i]) } } }
        scenery.strainer.begin(screen.index)
        people.write(state.people.clear(of: state.camera), frame: screen.index, joints: state.joints)
        scenery.sieve.begin(screen.index, hero: Vec2(state.place.x, state.place.z), detail: 1)
        living.write(state.hero, [], [], frame: screen.index)
        drawShadows(commands, buffer, u, state.pieces.runs)
        drawScene(commands, buffer, u, targets, state.pieces.runs)
        screen.finish(commands, targets, lens: u.lens, film: Float4(0.45, 0, 0, 0), air: (buffer, shadowMap, TempleLight.sun * (FrameUniforms.dustiness * DayLight.dust(sunAt: TempleLight.toSun.y))),
                      moving: (state.camera, state.hero.map { [SharpRoom.of(Vec2($0.position.x, $0.position.z), feet: $0.position.y, heading: $0.heading)] } ?? [], nil), in: view)
    }

    private func uniforms(_ s: TempleFrame, aspect: Float) -> FrameUniforms {
        let settings = assets.settings, light = assets.light, sun = TempleLight.sun
        var u = FrameUniforms(s.camera, aspect: aspect, hero: s.place, toSun: TempleLight.toSun, shadowMap: settings.shadowMapSize, time: s.time, detail: 1)
        u.sunColor = Float4(sun.x, sun.y, sun.z, Float(settings.shadowSamples).squareRoot())
        u.edge = FrameUniforms.edge(screen.settings)
        u.dust = Float4(Float(screen.settings.airLooks), 1, 0, Float(s.place.y))
        u.skyLight = Float4(light.sky.x, light.sky.y, light.sky.z, 0)
        u.groundLight = Float4(light.ground.x, light.ground.y, light.ground.z, 0)
        // The haze of the hills, far beyond the walls.
        let haze = linearColor(0xbfc9d2)
        u.fog = Float4(haze.x, haze.y, haze.z, 0)
        u.sky = Float4(TempleLight.turn, TempleLight.share, 0, 0)
        return u
    }

    private func drawShadows(_ commands: MTLCommandBuffer, _ buffer: MTLBuffer, _ u: FrameUniforms, _ runs: [LoosePieces.Run]) {
        // The court is flat, and its stairs go down less than this.
        let shade = Shade(u, views: [u.view], low: -12)
        for cascade in 0..<shade.count {
            let reaches = shade.reaches(cascade)
            guard let e = Screen.shadowPass(commands, shadowMap, cascade: cascade) else { return }
            e.setDepthStencilState(shadowDepth)
            e.setVertexBuffer(buffer, offset: 0, index: 1)
            scenery.cast(e, assets.court.draws, of: assets.court, smallest: cascade == 0 ? 0 : 0.5, reaches: reaches)
            scenery.draw(e, buffer, Self.piecesOffset, runs, rooms, of: assets.court, .shadow, visible: reaches)
            if cascade == 0 {
                people.draw(e, .shadow, visible: reaches)
                living.draw(e, .shadow, visible: reaches)
            }
            e.endEncoding()
        }
    }

    private func drawScene(_ commands: MTLCommandBuffer, _ buffer: MTLBuffer, _ u: FrameUniforms, _ t: Screen.Targets, _ runs: [LoosePieces.Run]) {
        guard let e = screen.scenePass(commands, t) else { return }
        e.setCullMode(.back)
        e.setDepthStencilState(scenery.writeDepth)
        e.setVertexBuffer(buffer, offset: 0, index: 1)
        e.setFragmentBuffer(buffer, offset: 0, index: 1)
        e.setFragmentTexture(shadowMap, index: 2)
        e.setFragmentTexture(assets.around, index: 4)
        let volume = u.view
        living.draw(e, .scene, visible: volume.shows)
        scenery.draw(e, assets.court.draws.lazy.filter { $0.pass.isSolid }, of: assets.court, visible: volume.shows)
        e.setDepthStencilState(scenery.writeDepth)
        scenery.draw(e, buffer, Self.piecesOffset, runs, rooms, of: assets.court, visible: volume.shows)
        people.draw(e, .scene, visible: volume.shows)

        e.setCullMode(.none)
        e.setDepthStencilState(scenery.testDepth)
        e.setRenderPipelineState(sky)
        e.setFragmentTexture(assets.sky, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        scenery.draw(e, assets.court.draws.lazy.filter { !$0.pass.isSolid }, of: assets.court, visible: volume.shows)
        e.setDepthStencilState(scenery.testDepth)
        scenery.draw(e, buffer, Self.piecesOffset, runs, rooms, of: assets.court, .blended, visible: volume.shows)
        e.endEncoding()
    }
}

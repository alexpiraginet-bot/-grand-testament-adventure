import GTACore
import MetalKit
import UIKit
struct FrameState {
    struct Hero {
        var position: Point3, heading, walkTime, walkWeight: Double
        /// The bones of this frame, from his place in the street, and the vertices of the tunic that the saddle moves.
        var joints: [Mat4], folds: [HeroTunic.Fold]
        /// 1 is all of him. With the eye too near he leaves the picture, but not the shadows and the water.
        var seen = 1.0
        /// How far he is down on the ground: there his robe covers his legs, and they are not drawn.
        var seated = 0.0
    }
    var camera: CameraPose
    var time: Double
    var hero: Hero
    var doors: [Obstacle]
    var rings: [Float4]
    var objects: ObjectPhysics
    var people: Townspeople
    /// The light of the hour under the clouds of now.
    var light: DayLight
    var air = Air()
    /// The house where he is, with its open court, and whether a roof is over him there.
    var roof: Dwelling?
    var isCovered = false
    var life: Household
    /// His bed, when his house is there.
    var bed: BedRest?
    var work: Handwork?
    var net: NetPicture?
    var boats: BoatPicture
    var shore: ShorePicture
    var crew: FishingCrew?
    var animals: [AnimalPicture]
    /// Those who were called or are at their nets, and the nets, the boat and the water around them.
    var friends: [Disciple] = [], calling: Calling.Picture?
    /// The people of a mission, with the cords of what they carry.
    var stage = StagePicture()
    /// The halves of the loaf in his hands.
    var bread: [Mat4] = []
    /// The light of the moment in which he heals: where, and how strong, 0...1.
    var grace: (at: Point3, strength: Double)?
    /// What the feet left in sand and dust.
    var prints = Footprints()
    /// The dust that steps have just lifted, for `puffVertex`.
    var dust: [SIMD8<Float>] = []
    /// How little the eyes see through which the player looks, 0...1.
    var haze = 0.0
    /// 1 inside the cloud from which the camera comes down.
    var cloud = 0.0
    /// What keeps its place before the camera while it moves. Nil draws nothing out, however it moves.
    var along: [SharpRoom]? = []
    /// The winch of the well while he works there.
    var winch: WellDraw.Rig?
    /// The lever of the mill that he holds.
    var lever: (house: Int, axis: Point3)?
    /// The region around the lake, the boats at its piers and the skiff that sails between them. Nil while it is closed.
    var region: OpenRegion?
    var cargo: [(boat: CargoBoat, pose: BoatPose)] = []
    var ride: BoatRide?
    var sail: VoyageSail?

    /// The middle of what is drawn finely: he, or what the camera shows while it looks at something far away from him.
    var middle: Vec2 {
        let at = Vec2(hero.position.x, hero.position.z)
        return hypot(camera.eye.x - at.x, camera.eye.z - at.z) > 40 ? Vec2(camera.target.x, camera.target.z) : at
    }
}

@MainActor final class Renderer: NSObject, MTKViewDelegate {
    private static let maxDoors = 96
    private static let doorOffset = 1024
    private static let maxCover = 8192, coverOffset = doorOffset + maxDoors * SceneryFile.instanceStride
    private static let maxMoved = 1024, movedOffset = (coverOffset + maxCover * MemoryLayout<CoverInstance>.stride + 255) & ~255
    private static let maxCords = 4096, cordOffset = movedOffset + maxMoved * SceneryFile.instanceStride
    private static let maxWake = 2048 + 4 * SwimWake.mostVertices + 5 * FootSplash.mostVertices, wakeOffset = (cordOffset + maxCords * MemoryLayout<CordSegment>.stride + 255) & ~255
    private static let maxSpray = 5 * FootSplash.mostSpray, sprayOffset = (wakeOffset + maxWake * MemoryLayout<BoatWake.Vertex>.stride + 255) & ~255
    private static let mirrorOffset = (sprayOffset + maxSpray * MemoryLayout<WaterPuff>.stride + 255) & ~255
    private static let clothOffset = mirrorOffset + 1024, clothRoom = 16384
    private static let printOffset = (clothOffset + clothRoom + 255) & ~255

    private let assets: SceneAssets
    let screen: Screen
    private var settings: QualitySettings { screen.settings }
    private var index: Int { screen.index }
    private let scenery: SceneryPainter, people: CrowdPainter
    /// Seconds since the last picture, and width by height of this one.
    private let frame: (Double, Double) -> FrameState?
    private let haloPipeline, cordPipeline, cordShadow, ripplePipeline, wakePipeline, lacePipeline, sprayPipeline: MTLRenderPipelineState
    private var cords = 0
    private var halos: [Hearths.Halo] = []
    private var dusts: [SIMD8<Float>] = [], sunDust: Float = 0
    private var ripples: [WaterRipple]?
    /// Foam on the lake: vertices of the bow, of the oars and of the swimmer, and the light on each.
    private var foam: [(count: Int, light: SIMD4<Float>)] = [], puffs = 0
    private let living: LivingBodies, well: WellView
    private let region: RegionView?
    private let houses: HouseView, bed: BedView?
    private let veils = (eye: Veil(), water: Veil(), near: Veil(), wide: Veil())
    /// For which sun, walls and place the pictures of the walls from the sun were made.
    private var sunlit: [(sun: Float3, walls: Int, x: Float, z: Float)?] = [nil, nil]
    private let meadow: MeadowView
    private let plants: PlantView
    private let gloom: GloomView
    private var glooms: [Gloom] = []
    private let soft: SoftView
    private var hulls: HullView
    /// The moving things of the piers, in the buffer of `moved`, and the sail with the place of its instance there.
    private var landed: [LoosePieces.Run] = []
    private var sail: (cloth: SailCloth, instance: Int)?
    private let landPipeline, mirrorLand, distantPipeline, mirrorDistant: MTLRenderPipelineState
    private let lakePipeline, skyPipeline, mirrorSky, coverPipeline, contactPipeline, coverShadow: MTLRenderPipelineState
    private let rainPipeline, splashPipeline, dustPipeline, puffPipeline, motePipeline: MTLRenderPipelineState
    private let shore: LakeShore
    /// How much of the street shows in its puddles.
    private var puddles = 0.0
    /// The lowest ground of the maps of shadows, and where he was when it was looked for.
    private var hollow: (x: Float, z: Float, low: Float)?
    /// The things out of their place.
    private var moved: [LoosePieces.Run] = []
    /// The room of each instance of `moved` and `landed`, and of each leaf of a door.
    private var movedRooms: [Bulk] = [], doorRooms: [Bulk] = []
    private let cover: GroundCover
    /// Version of the ground cover in each buffer of the ring, and the pieces of each kind there.
    private var coverRuns: [(version: Int, runs: [Range<Int>])] = .init(repeating: (0, []), count: Screen.inFlight)
    private let shadowDepth: MTLDepthStencilState
    private let shadowMap: MTLTexture
    private let ring: [MTLBuffer]
    private let identity: MTLBuffer

    init(view: MTKView, assets: SceneAssets, frame: @escaping (Double, Double) -> FrameState?) throws {
        self.assets = assets
        self.frame = frame
        let device = assets.device, make = try PipelineMaker(device, samples: assets.settings.msaaSamples)
        screen = try Screen(view, make: make, queue: assets.queue, settings: assets.settings, mirror: true)
        scenery = try SceneryPainter(make)
        people = try CrowdPainter(assets.people, make)
        landPipeline = try make.scene("landVertex", "landFragment")
        distantPipeline = try make.scene("staticVertex", "distantFragment")
        lakePipeline = try make.scene("lakeVertex", "lakeFragment", blend: true)
        skyPipeline = try make.scene("screenVertex", "skyFragment")
        mirrorLand = try make.mirror("landVertex", "landFragment")
        mirrorDistant = try make.mirror("staticVertex", "distantFragment")
        mirrorSky = try make.mirror("screenVertex", "skyFragment")
        shore = LakeShore(assets.terrain)
        coverPipeline = try make.scene("coverVertex", "coverFragment")
        haloPipeline = try make.scene("haloVertex", "haloFragment", blend: true, add: true)
        cordPipeline = try make.scene("cordVertex", "cordFragment")
        cordShadow = try make.shadow("cordShadow")
        ripplePipeline = try make.scene("rippleVertex", "rippleFragment", blend: true)
        wakePipeline = try make.scene("wakeVertex", "wakeFragment", blend: true)
        lacePipeline = try make.scene("wakeVertex", "laceFragment", blend: true)
        sprayPipeline = try make.scene("sprayVertex", "sprayFragment", blend: true)
        rainPipeline = try make.scene("rainVertex", "rainFragment", blend: true)
        splashPipeline = try make.scene("splashVertex", "splashFragment", blend: true)
        dustPipeline = try make.scene("dustVertex", "dustFragment", blend: true)
        puffPipeline = try make.scene("puffVertex", "puffFragment", blend: true)
        motePipeline = try make.scene("moteVertex", "moteFragment", blend: true, add: true)
        contactPipeline = try make.scene("contactVertex", "contactFragment", blend: true)
        coverShadow = try make.shadow("coverShadow")
        cover = GroundCover(assets.coverField, plantRange: assets.settings.plantRange, dryRange: assets.settings.dryRange)
        living = try LivingBodies(device, hero: assets.hero, friends: assets.friends, animals: assets.animals, look: .init(
            scene: make.scene("skinnedVertex", "heroFragment"), leaving: make.scene("skinnedVertex", "heroFragment", cutout: true), shadow: make.shadow("skinnedShadow"), mirror: make.mirror("skinnedVertex", "heroFragment"),
            hair: make.scene("skinnedVertex", "hairFragment", cutout: true), hairMirror: make.mirror("skinnedVertex", "hairFragment", cutout: true),
            pad: make.scene("padVertex", "padFragment"), padMirror: make.mirror("padVertex", "padFragment")), frames: Screen.inFlight)
        well = try WellView(assets, look: .init(
            rope: make.scene("wellRopeVertex", "sceneryFragment"),
            ropeShadow: make.shadow("wellRopeShadow"),
            water: make.scene("wellWaterVertex", "wellWaterFragment", blend: true)), frames: Screen.inFlight)
        region = try assets.region.map { own in
            try RegionView(own, device: device, look: .init(
                grove: make.scene("groveVertex", "sceneryFragment"),
                groveLeaf: make.scene("groveVertex", "sceneryFragment", cutout: true),
                groveBlend: make.scene("groveVertex", "sceneryFragment", blend: true),
                groveShadow: make.shadow("groveShadow"),
                groveLeafShadow: make.shadow("groveShadow", "sceneryShadowCutout"),
                mirrorGrove: make.mirror("groveVertex", "sceneryFragment"), mirrorLeaf: make.mirror("groveVertex", "sceneryFragment", cutout: true)), frames: Screen.inFlight)
        }

        meadow = try MeadowView(make, assets.settings)
        plants = try PlantView(make, assets.settings, assets.planted, device: assets.device)
        gloom = try GloomView(make)
        houses = HouseView(assets.houses, device: device, look: .init(scene: try make.scene("houseVertex", "houseFragment"), mirror: try make.mirror("houseVertex", "houseFragment"),
                                                                      shadow: try make.shadow("houseShadow")), frames: Screen.inFlight)
        bed = BedView(assets.home, hero: assets.hero?.model, device: device)
        hulls = try HullView(device: device, look: .init(scene: make.scene("hullVertex", "houseFragment"), mirror: make.mirror("hullVertex", "houseFragment"), shadow: make.shadow("hullShadow")))
        soft = SoftView(assets.soft, look: .init(
            cloth: try make.scene("softVertex", "sceneryFragment"), net: try make.scene("softVertex", "sceneryFragment", cutout: true),
            clothMirror: try make.mirror("softVertex", "sceneryFragment"), netMirror: try make.mirror("softVertex", "sceneryFragment", cutout: true),
            clothShadow: try make.shadow("softShadow"), netShadow: try make.shadow("softShadow", "sceneryShadowCutout")))
        shadowDepth = try make.depth(.less, write: true)
        shadowMap = try make.shadowMap(assets.settings.shadowMapSize)
        ring = try make.ring(Self.printOffset + PrintField.stride)
        var unit = Mat4.identity
        guard let one = device.makeBuffer(bytes: &unit, length: 64, options: .storageModeShared) else { throw LoadError("Memória insuficiente para a imagem.") }
        identity = one
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(memoryIsShort), name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
        view.delegate = self
    }

    @objc nonisolated func memoryIsShort() { Task { @MainActor in self.houses.economize() } }
    #if PREVIA
    func finishWalls() { houses.finish() }
    #endif

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { screen.resized() }

    func draw(in view: MTKView) {
        let width = Int(view.drawableSize.width), height = Int(view.drawableSize.height), dt = screen.tick()
        guard width > 0, height > 0, let state = frame(dt, Double(width) / Double(height)), let (commands, targets) = screen.begin(width, height) else { return }
        let buffer = ring[index]
        let doors = min(state.doors.count, Self.maxDoors)
        cover.update(Vec2(state.hero.position.x, state.hero.position.z), dt)
        writeCover(to: buffer)
        write(state)
        writeMoved(state, to: buffer)
        houses.follow(Vec2(state.hero.position.x, state.hero.position.z), hatch: state.stage.hatch, dt)
        if let made = bed?.update(state) { houses.blanket = made }
        hulls.follow(Shipwright.inSight(state.boats, landed: state.calling?.boats ?? [], cargo: state.cargo, beached: assets.beached, hero: Vec2(state.hero.position.x, state.hero.position.z), detail: settings.detail))
        soft.pose(Vec2(state.hero.position.x, state.hero.position.z), eye: state.camera.eye, detail: settings.detail, air: state.air, cast: state.calling?.cast)
        if let open = state.region { region?.follow(open, hero: Vec2(state.hero.position.x, state.hero.position.z), eye: state.camera.eye, detail: settings.detail, index: index) }
        living.write(state.hero, state.friends, state.animals, camera: state.camera, frame: index)
        var mirror = targets.mirror == nil ? nil : water(state, dt)
        var uniforms = write(state, doors: doors, aspect: Float(width) / Float(height), mirror: mirror, to: buffer)

        let x = Float(state.hero.position.x), z = Float(state.hero.position.z), detail = Float(settings.detail)
        scenery.strainer.begin(index)
        scenery.sieve.begin(index, hero: Vec2(state.hero.position.x, state.hero.position.z), detail: settings.detail)
        let near = assets.village.near(x: x, z: z, detail: detail).filter { $0.chunk.glow == 0 || state.light.sky.x < 0.98 }
        raiseVeils(uniforms, width: width, height: height) { shows in
            guard let m = mirror else { return false }
            // In a room, behind houses and with the back to the lake nobody sees what it mirrors.
            if m.street > 0 || shore.shows(from: state.camera.eye.x, state.camera.eye.z, rough: WorldMeshes.lakeReach(uniforms.air.z), shows) { return true }
            (mirror, uniforms.fog.w) = (nil, 0)
            buffer.contents().storeBytes(of: uniforms, as: FrameUniforms.self)
            return false
        }
        let shade = Shade(uniforms, views: [uniforms.view] + (mirror == nil ? [] : [mirrored(uniforms).view]), low: lowest(x, z), veils: [veils.near, veils.wide])
        drawShadows(commands, buffer, shade, uniforms, near)
        if mirror != nil { drawMirror(commands, buffer, uniforms, targets, near) }
        drawScene(commands, buffer, uniforms, targets, near)
        screen.finish(commands, targets, lens: uniforms.lens, film: Float4(state.light.sky.x + 0.55 * state.light.sky.y, state.light.sky.z, Float(state.haze), Float(state.cloud)),
                      air: (buffer, shadowMap, state.light.sun * (state.light.power * FrameUniforms.dustiness * state.light.dust(state.air))),
                      moving: (state.camera, state.along, 0), in: view)
    }

    // MARK: Frame data

    /// The height of the water that shows the world in this frame: the lake, or else the puddles before him while the streets are wet.
    /// `street` is 0 for the lake and otherwise how much of the street shows in them, from almost nothing to 1.
    private func water(_ s: FrameState, _ dt: Double) -> (height: Double, street: Float)? {
        let eye = s.camera.eye, isWet = s.air.wet > 0.3
        let toHero = Vec2(s.hero.position.x - eye.x, s.hero.position.z - eye.z), far = max(hypot(toHero.x, toHero.z), 0.01)
        func ahead(_ d: Double) -> Vec2 { Vec2(s.hero.position.x + toHero.x / far * d, s.hero.position.z + toHero.z / far * d) }
        var ground = 0.0, isStreet = false
        if isWet || puddles > 0 {
            let p = ahead(3)
            ground = renderedGroundHeight(assets.terrain, p.x, p.z)
            // The lake itself gives up its mirror from 47 m on, so further inland the puddles may have it.
            isStreet = isWet && !s.isCovered && eye.y > ground + 0.3 && eye.y < ground + 8 && assets.meadow.inland(Vec2(eye.x, eye.z)) > 47
                && [3.0, 12, 25].contains { let q = ahead($0); return assets.meadow.grown(q) < 0.4 && assets.terrain.slopeAt(q.x, q.z) < 0.19 }
        }
        puddles = min(1, max(0, puddles + (isStreet ? dt : -dt) / 0.5))
        if puddles > 0 { return (ground, Float(puddles)) }
        // Under a roof the lake is at most a strip in the doorway, which shows the sky as well as its mirror would.
        return !s.isCovered && eye.y > 0.05 && eye.y < LakeShore.range && shore.near(eye.x, eye.z) ? (0, 0) : nil
    }

    private func write(_ s: FrameState, doors: Int, aspect: Float, mirror: (height: Double, street: Float)?, to buffer: MTLBuffer) -> FrameUniforms {
        let settings = assets.settings, day = s.light, first = DayLight(.morning, asWeb: true)
        var u = FrameUniforms(s.camera, aspect: aspect, hero: s.hero.position, toSun: day.direction, shadowMap: settings.shadowMapSize, time: s.time, detail: screen.settings.detail)
        u.origin.w = s.region == nil ? 0 : 1
        if let roads = assets.roads { u.roads = Float4(Float(roads.page), Float(roads.count), Float(roads.resolution), Float(roads.stride)) }
        func light(_ c: Float3, _ w: Float) -> Float4 { Float4(c.x, c.y, c.z, w) }
        u.sunColor = light(day.sun * day.power, Float(settings.shadowSamples).squareRoot())
        u.edge = FrameUniforms.edge(screen.settings)
        u.dust = Float4(day.dust(s.air) > 0.01 ? Float(screen.settings.airLooks) : 0, FrameUniforms.roomDust / DayLight.dust(sunAt: day.direction.y), screen.settings.lightThrough ? 1 : 0, Float(s.hero.position.y))
        // The sky light of the morning was matched by eye with the web version. The other hours change it by the same
        // proportion as the ambient light and the photographed surroundings of the original.
        let fill = (day.ambient + day.environment) / (first.ambient + first.environment)
        func tinted(_ hex: UInt32, _ now: Float3, _ then: Float3, _ strength: Float) -> Float3 {
            let c = linearColor(hex)
            return Float3(c.x * now.x / then.x, c.y * now.y / then.y, c.z * now.z / then.z) * strength
        }
        u.skyLight = light(tinted(0xcfe0f5, day.zenith, first.zenith, 1.36 * fill), Float(assets.terrainSize))
        u.groundLight = light(tinted(0x7d6c4f, day.bounce, first.bounce, 1.36 * fill), Float(assets.heights.width))
        u.fog = light(tinted(0x9daab9, day.haze, first.haze, 1), mirror.map { $0.street > 0 ? 2 + $0.street : 1 } ?? 0)
        u.sky = light(day.sky, Float(mirror?.height ?? 0))
        u.water = light(day.water, settings.mirrorScale > 0 ? 1 : 0)
        (u.noon, u.dusk, u.moon) = (light(day.noon, Float(s.hero.seated)), light(day.dusk, day.dawn), light(day.moon, 0))
        let place = Vec2(s.hero.position.x, s.hero.position.z), glow = Hearths.glow(day, time: s.time)
        u.glow = light(glow, 0)
        halos = assets.hearths.pierHalos(glow.z, hero: place) + assets.hearths.farHalos(glow.z, s.stage.lamps, eye: Vec2(s.camera.eye.x, s.camera.eye.z))
        let fire = assets.hearths.light(s.life, hero: s.middle, time: s.time, stands: s.stage.lamps)
        if let fire {
            u.lamp = light(fire.at, fire.strength)
            halos.append(fire.halo)
        }
        let blaze = assets.hearths.blaze(s.life, s.stage.lamps, hero: place, time: s.time)
        if let blaze {
            u.blaze = light(blaze.at, blaze.strength)
            halos.append(blaze.halo)
        }
        halos += assets.hearths.fires(s.stage.lamps, hero: place, time: s.time)
        if let grace = s.grace, grace.strength > 0.004 {
            // Soft, from above both of them, so that it lies on the faces as on the hands and burns on neither. By day it is hardly
            // seen, and close to a lamp that burns there is no need of it.
            let at: Float3 = grace.at.float3
            var away = 9.0
            for flame: Float3? in [fire?.at, blaze?.at] {
                if let flame { away = min(away, hypot(Double(flame.x - at.x), Double(flame.z - at.z))) }
            }
            u.grace = light(at + Float3(0, 0.78, 0), Float(1.15 * grace.strength * smoothstep(away, 1.2, 2.8)))
        }
        let soil = assets.soil
        u.soil = Float4(Float(soil.x), Float(soil.z), Float(soil.width), Float(soil.depth))
        u.cover = Float4(Float(cover.wake.x), Float(cover.wake.z), Float(cover.plantRange), Float(cover.dryRange))
        if s.rings.count == 4 { u.rings = (s.rings[0], s.rings[1], s.rings[2], s.rings[3]) }
        u.air = Float4(Float(s.air.sway), Float(s.air.clock), Float(s.air.chop), Float(s.air.rain))
        u.weather = Float4(Float(s.air.cloud), Float(s.air.wet), Float(s.air.flash), Float(s.roof?.plan.rot ?? 0))
        if let home = s.roof {
            // The rear rooms and the porch have a roof. The court between them is open to the rain.
            let plan = home.plan, slabs = home.roofs.map { solid(plan, $0) }
            u.yard = Float4(Float(plan.x), Float(plan.z), Float(plan.w / 2), Float(plan.d / 2))
            u.eaves.z = Float(plan.y)
            if let door = home.doorway(for: place) {
                // The sky over the yard, and its walls in the sun.
                // The first sun comes in low and reaches the bed.
                u.doorway = light(door.float3, 1.9 * (1 + 1.3 * day.dawn * day.sky.y))
                u.daylight = (u.skyLight + u.groundLight) * 0.5 + u.sunColor * (0.12 * max(0.2, day.direction.y))
            }
            if let o = slabs.first {
                u.roof = Float4(Float(o.x), Float(o.z), Float(o.hx), Float(o.hz))
                (u.eaves.x, u.eaves.w) = (Float(o.bottom), Float(o.top))
            }
            if slabs.count > 1 {
                u.porch = Float4(Float(slabs[1].x), Float(slabs[1].z), Float(slabs[1].hx), Float(slabs[1].hz))
                u.eaves.y = Float(slabs[1].bottom)
            }
        }
        buffer.contents().storeBytes(of: u, as: FrameUniforms.self)
        let ahead = s.camera.target, eye = s.camera.eye, far = max(0.01, hypot(ahead.x - eye.x, ahead.z - eye.z))
        (dusts, sunDust) = (StepDust.newest(s.dust, most: screen.settings.stepDust), day.dust(s.air))
        s.prints.field(eye: Vec2(eye.x, eye.z), toward: Vec2((ahead.x - eye.x) / far, (ahead.z - eye.z) / far), time: s.time, most: screen.settings.footprints)
            .write(to: buffer.contents() + Self.printOffset)
        if mirror != nil { buffer.contents().storeBytes(of: mirrored(u), toByteOffset: Self.mirrorOffset, as: FrameUniforms.self) }

        let leaves = (buffer.contents() + Self.doorOffset).bindMemory(to: Village.Instance.self, capacity: Self.maxDoors)
        for i in 0..<doors {
            let d = s.doors[i]
            leaves[i] = Village.Instance(x: Float(d.x), y: Float(d.bottom), z: Float(d.z), turn: Float(remainder(d.rot, 2 * .pi)))
        }
        doorRooms = assets.village.door.map { door in (0..<doors).map { door.chunk.room(leaves[$0]) } } ?? []
        return u
    }

    /// The same view with the world upside down under the water.
    private func mirrored(_ u: FrameUniforms) -> FrameUniforms {
        var m = u
        m.viewProjection.c3 = m.viewProjection.c3 + m.viewProjection.c1 * (2 * (u.sky.w - u.origin.y))
        m.viewProjection.c1 = m.viewProjection.c1 * -1
        m.eye.y = 2 * u.sky.w - m.eye.y
        // The puddles down the street show feet that stand lower than the mirror.
        if u.fog.w > 1.5 { m.sky.w -= 1.6 }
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

    private func write(_ s: FrameState) {
        let street = s.people, crew = s.crew, yards = s.region?.yards
        let own = s.stage.people + (s.calling?.people ?? []) + (crew?.drawn ?? []) + (yards?.people ?? [])
        people.write(own.clear(of: s.camera) + street.drawn.clear(of: s.camera, passes: true), bread: s.bread, gust: s.air.chop, frame: index) { id in
            if let joints = s.stage.joints[id] ?? s.calling?.joints[id] { return joints }
            return (id < 0 ? crew?.joints(of: id) : id >= LakeQuays.firstPerson ? yards?.joints(of: id) : street.joints(of: id)) ?? []
        }
    }

    private func writeMoved(_ s: FrameState, to buffer: MTLBuffer) {
        assets.village.rewrite((assets.loose.follow(s.objects.takeChanges(), s.objects) + well.follow(s, frame: index)).map { ($0.index, $0.instance) })
        let now = assets.loose.drawn(s.objects, hero: Vec2(s.hero.position.x, s.hero.position.z), detail: settings.detail, limit: Self.maxMoved)
        let hero = Vec2(s.hero.position.x, s.hero.position.z)
        let homes = assets.hearths.drawn(s.life, hero: s.middle, time: s.time, range: 39 * settings.detail, limit: Self.maxMoved - now.instances.count, lever: s.lever, stands: s.stage.lamps, goods: s.stage.goods)
        var all = now.instances + homes.instances
        moved = now.runs + homes.runs.map { $0.after(now.instances.count) }
        if let work = s.work, let shapes = assets.crafts {
            let crafts = shapes.drawn(work, s.net, s.objects, hero: hero, detail: settings.detail, limit: Self.maxMoved - all.count)
            moved += crafts.runs.map { $0.after(all.count) }
            all += crafts.instances
        }
        let boats = assets.boats.drawn(s.boats, landed: s.calling?.boats ?? [], hero: s.middle, detail: settings.detail, limit: Self.maxMoved - all.count)
        moved += boats.runs.map { $0.after(all.count) }
        all += boats.instances
        var beach = s.shore
        beach.drops += s.calling?.drops ?? []
        let shore = assets.shore.drawn(beach, limit: Self.maxMoved - all.count)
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
        movedRooms = all.map { Bulk(Float3($0.x, $0.y, $0.z), 0) }
        for (runs, scene) in [(moved, assets.village), (landed, region?.assets.baked ?? assets.village)] {
            for run in runs { if let chunk = scene.movable[run.chunk]?.chunk { for i in run.instances { movedRooms[i] = chunk.room(all[i]) } } }
        }
        ripples = s.net?.ripples
        glooms = s.stage.glooms
        var lines = s.stage.cords
        for more in [s.net?.cords, s.calling?.nets, s.boats.ropes, s.sail?.sheets] { lines += more ?? [] }
        let net = lines.prefix(Self.maxCords)
        let light = SIMD4<Float>(repeating: Float(s.boats.light)), tint = s.shore.tint
        foam.removeAll(keepingCapacity: true)
        var room = Self.maxWake
        for (strip, tone) in [(s.boats.wake, 0.15 + 1.26 * light), (s.boats.swirls, 0.18 + 1.28 * light), (s.shore.foam + (s.calling?.foam ?? []), SIMD4(tint.x, tint.y, tint.z, 0)), (s.shore.lace + (s.calling?.lace ?? []), SIMD4(tint.x, tint.y, tint.z, 0))] {
            let n = min(strip.count, room), start = Self.wakeOffset + (Self.maxWake - room) * MemoryLayout<BoatWake.Vertex>.stride
            strip.withUnsafeBytes { if n > 0 { memcpy(buffer.contents() + start, $0.baseAddress!, n * MemoryLayout<BoatWake.Vertex>.stride) } }
            foam.append((n, tone))
            room -= n
        }
        let mist = (s.shore.spray + (s.calling?.spray ?? [])).prefix(Self.maxSpray)
        puffs = mist.count
        mist.withUnsafeBytes { if $0.count > 0 { memcpy(buffer.contents() + Self.sprayOffset, $0.baseAddress!, $0.count) } }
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

    /// Needs the buffers of the village and the pipeline.
    private func drawDoors(_ e: MTLRenderCommandEncoder, _ buffer: MTLBuffer, _ door: Village.Draw, _ visible: (Bulk) -> Bool) {
        let stride = SceneryFile.instanceStride
        let count = scenery.strainer.bind(e, buffer, offset: Self.doorOffset, stride: stride, count: doorRooms.count) { visible(doorRooms[$0]) }
        if count > 0 { assets.village.encode(door, e, instances: count) }
    }

    private func drawCover(_ e: MTLRenderCommandEncoder, _ buffer: MTLBuffer, shadow: Bool = false) {
        e.setVertexBuffer(assets.village.vertices, offset: 0, index: 0)
        e.setVertexBuffer(assets.village.pieces, offset: 0, index: 3)
        for (kind, run) in zip(CoverKind.allCases, coverRuns[index].runs) where !run.isEmpty {
            let shape = assets.village.cover[kind.rawValue]
            if shadow && !shape.chunk.castsShadow { continue }
            var which = SIMD2<UInt32>(UInt32(shape.look), kind.isPlant ? 1 : 0)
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

    // MARK: Passes

    /// What the walls hide from the eye, from its picture in the water and from the sun.
    /// `isMirrored` learns what the eye sees before anything is done for the mirror.
    private func raiseVeils(_ u: FrameUniforms, width: Int, height: Int, isMirrored: ((Bulk) -> Bool) -> Bool) {
        let long = 256, wide = width >= height ? long : max(64, long * width / height), high = width >= height ? max(64, long * height / width) : long
        let start = Float3(u.origin.x, u.origin.y, u.origin.z)
        veils.eye.begin(u.viewProjection, origin: start, columns: wide, rows: high)
        let volume = u.view
        houses.fill(veils.eye, within: 70, shows: volume.shows)
        if isMirrored({ volume.shows($0) && !veils.eye.hides($0) }) {
            let m = mirrored(u)
            // Of a wall that stands in the water only what is over it shows there.
            veils.water.begin(m.viewProjection, origin: start, columns: wide, rows: high, over: m.sky.w)
            houses.fill(veils.water, within: 50, shows: m.view.shows)
        }
        // Seen from the sun, which turns in steps, the walls stay as they are. Each picture brings its own place along and answers the same
        // until the sun or the walls change; what he has come nearer to since then is only not hidden yet.
        let sun = Float3(u.sun.x, u.sun.y, u.sun.z), x = u.right.w, z = u.up.w
        for (k, veil, map, far, walk) in [(0, veils.near, u.shadow.0, 34.0, Float(1.5)), (1, veils.wide, u.shadow.1, 70, 5)] {
            if let s = sunlit[k], s.sun == sun, s.walls == houses.changes, hypot(s.x - x, s.z - z) < walk { continue }
            sunlit[k] = (sun, houses.changes, x, z)
            veil.begin(map, origin: start, columns: 384, rows: 384, slack: Screen.shadowSlack(settings.shadowMapSize))
            houses.fill(veil, within: far, shows: u.shadows[k].shows)
        }
    }

    /// The lowest ground that a map of shadows can hold around him.
    private func lowest(_ x: Float, _ z: Float) -> Float {
        if let hollow, hypot(hollow.x - x, hollow.z - z) < 12 { return hollow.low }
        var low = Double.infinity
        for i in -8...8 { for j in -8...8 { low = min(low, assets.terrain.heightAt(Double(x) + Double(i) * 20, Double(z) + Double(j) * 20)) } }
        // Between the marks it may be a little lower.
        hollow = (x, z, Float(low) - 3)
        return hollow!.low
    }

    private func drawShadows(_ commands: MTLCommandBuffer, _ buffer: MTLBuffer, _ shade: Shade, _ u: FrameUniforms, _ near: [Village.Draw]) {
        for cascade in 0..<shade.count {
            let reaches = shade.reaches(cascade)
            guard let e = Screen.shadowPass(commands, shadowMap, cascade: cascade) else { return }
            e.setDepthStencilState(shadowDepth)
            e.setVertexBuffer(buffer, offset: 0, index: 1)
            // A jar in the far cascade is smaller than one texel of the map.
            let smallest: Float = cascade == 0 ? 0 : 0.5
            if let region {
                let scene = region.assets.baked
                scenery.cast(e, region.draws, of: scene, smallest: smallest, reaches: reaches)
                region.drawGrove(e, .shadow) { e.setFragmentTexture(scene.maps[$0].color, index: 0) }
                scenery.draw(e, buffer, Self.movedOffset, landed, movedRooms, of: scene, .shadow, visible: reaches)
                e.setRenderPipelineState(scenery.solidShadow)
                if let sail { region.drawSail(e, buffer, cloth: Self.clothOffset, instance: Self.movedOffset + sail.instance * SceneryFile.instanceStride, sail.cloth) }
            }
            scenery.cast(e, near, of: assets.village, smallest: smallest, reaches: reaches)
            if let door = assets.village.door {
                e.setRenderPipelineState(scenery.solidShadow)
                drawDoors(e, buffer, door, reaches)
            }
            if cascade == 0 {
                scenery.draw(e, buffer, Self.movedOffset, moved, movedRooms, of: assets.village, .shadow, visible: reaches)
                drawCords(e, buffer, cordShadow)
                well.drawRopes(e, shadow: true) { _ in }
                e.setRenderPipelineState(coverShadow)
                drawCover(e, buffer, shadow: true)
                people.draw(e, .shadow, visible: reaches)
                living.draw(e, .shadow, visible: reaches)
            }
            houses.draw(e, cascade == 0 ? .shadow : .wideShadow, visible: reaches)
            hulls.draw(e, .shadow, visible: reaches)
            plants.draw(e, .shadow, eye: Float3(u.eye.x, u.eye.y, u.eye.z), lists: scenery.strainer, visible: reaches)
            if cascade == 0 { plants.drawWild(e, .shadow, region?.shrubs) }
            soft.draw(e, .shadow, lists: scenery.strainer, visible: reaches) { [self] in e.setFragmentTexture(assets.village.maps[$0].color, index: 0) }
            e.endEncoding()
        }
    }

    /// What the lake or a wet street reflects: the shore within its range, the hero, the land and the sky.
    private func drawMirror(_ commands: MTLCommandBuffer, _ buffer: MTLBuffer, _ u: FrameUniforms, _ t: Screen.Targets, _ near: [Village.Draw]) {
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
        e.label = "Reflexo da água"
        // Turned over, every triangle winds the other way.
        e.setFrontFacing(.clockwise)
        e.setCullMode(.back)
        e.setDepthStencilState(scenery.writeDepth)
        e.setVertexBuffer(buffer, offset: Self.mirrorOffset, index: 1)
        e.setFragmentBuffer(buffer, offset: Self.mirrorOffset, index: 1)
        e.setFragmentTexture(shadowMap, index: 2)
        let seen = mirrored(u), volume = seen.view, veil = veils.water, eye = Float3(u.eye.x, u.eye.y, u.eye.z)
        // The shaders leave out what lies more than 1 cm under the water.
        func shows(_ b: Bulk) -> Bool { b.top > seen.sky.w - 0.02 && volume.shows(b) && !veil.hides(b) }
        func reflected(_ b: Bulk) -> Bool {
            let away = b.center - eye, reach = Float(LakeShore.range) + b.radius
            return GTACore.dot(away, away) < reach * reach && shows(b)
        }
        // In a wet street whoever stands before the houses ends where they end, and so do the boats behind them. On the lake they are seen from farther.
        let isStreet = seen.fog.w >= 2
        func stands(_ b: Bulk) -> Bool { isStreet ? reflected(b) : shows(b) }
        living.draw(e, .mirror, visible: stands)
        people.draw(e, .mirror, visible: stands)
        plants.draw(e, .mirror, eye: eye, lists: scenery.strainer, visible: shows)
        func isWorthIt(_ d: Village.Draw) -> Bool { d.pass.isSolid && max(d.chunk.size.x, d.chunk.size.y, d.chunk.size.z) > 0.6 }
        scenery.draw(e, near.lazy.filter(isWorthIt), of: assets.village, mirror: true, visible: reflected)
        scenery.bind(assets.village, e)
        if let door = assets.village.door {
            e.setRenderPipelineState(scenery.mirrorSolid)
            e.setCullMode(.none)
            scenery.bindMaps(e, door.chunk.material, of: assets.village)
            drawDoors(e, buffer, door, shows)
            e.setCullMode(.back)
        }
        scenery.draw(e, buffer, Self.movedOffset, moved, movedRooms, of: assets.village, .mirror, visible: stands)
        if let region {
            let scene = region.assets.baked
            scenery.draw(e, region.draws.lazy.filter(isWorthIt), of: scene, mirror: true, visible: reflected)
            e.setDepthStencilState(scenery.writeDepth)
            region.drawGrove(e, .mirror) { [self] in scenery.bindMaps(e, $0, of: scene) }
            scenery.draw(e, buffer, Self.movedOffset, landed, movedRooms, of: scene, .mirror, visible: shows)
            e.setRenderPipelineState(scenery.mirrorSolid)
            e.setCullMode(.none)
            if let sail {
                scenery.bindMaps(e, region.assets.scenery.linen, of: scene)
                region.drawSail(e, buffer, cloth: Self.clothOffset, instance: Self.movedOffset + sail.instance * SceneryFile.instanceStride, sail.cloth)
            }
            e.setCullMode(.back)
        }
        e.setDepthStencilState(scenery.writeDepth)
        houses.draw(e, .mirror, visible: reflected)
        hulls.draw(e, .mirror, visible: stands)
        e.setFragmentBuffer(assets.village.materials, offset: 0, index: 5)
        soft.draw(e, .mirror, lists: scenery.strainer, visible: stands) { [self] in scenery.bindMaps(e, $0, of: assets.village) }
        e.setCullMode(.back)
        e.setDepthStencilState(scenery.writeDepth)
        e.setRenderPipelineState(mirrorLand)
        bindGround(e, buffer, mirror: nil)
        draw(e, assets.ground.mesh, assets.ground.parts, visible: shows)
        region?.drawLand(e, near: eye, visible: shows)
        if let distant = assets.distant {
            e.setRenderPipelineState(mirrorDistant)
            draw(e, distant)
        }
        e.setCullMode(.none)
        e.setDepthStencilState(scenery.testDepth)
        e.setRenderPipelineState(mirrorSky)
        e.setFragmentTexture(assets.sky, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.endEncoding()
    }

    private func bindGround(_ e: MTLRenderCommandEncoder, _ buffer: MTLBuffer, mirror: MTLTexture?) {
        for (i, map) in [assets.albedo, assets.detail, shadowMap, assets.soilMap, assets.gravel, assets.gravelNormal, assets.gravelRoughness,
                         assets.roadPages, assets.roadMap, assets.stones, assets.stoneRelief, assets.waves, assets.sky, mirror ?? assets.waves,
                         assets.houses.colors, assets.houses.forms, assets.heights, assets.regionHeights].enumerated() {
            e.setFragmentTexture(map, index: i)
        }
        e.setVertexBuffer(identity, offset: 0, index: 2)
        e.setFragmentBuffer(buffer, offset: Self.printOffset, index: 2)
    }

    private func drawScene(_ commands: MTLCommandBuffer, _ buffer: MTLBuffer, _ u: FrameUniforms, _ t: Screen.Targets, _ near: [Village.Draw]) {
        guard let e = screen.scenePass(commands, t) else { return }
        e.setCullMode(.back)
        e.setDepthStencilState(scenery.writeDepth)
        e.setVertexBuffer(buffer, offset: 0, index: 1)
        e.setFragmentBuffer(buffer, offset: 0, index: 1)
        e.setFragmentTexture(shadowMap, index: 2)

        let volume = u.view, veil = veils.eye
        func shows(_ b: Bulk) -> Bool { volume.shows(b) && !veil.hides(b) }
        living.draw(e, .scene, visible: shows)
        scenery.draw(e, near.lazy.filter { $0.pass.isSolid }, of: assets.village, visible: shows)
        if let door = assets.village.door {
            e.setRenderPipelineState(scenery.solid)
            e.setCullMode(.none)
            scenery.bindMaps(e, door.chunk.material, of: assets.village)
            drawDoors(e, buffer, door, shows)
        }
        e.setDepthStencilState(scenery.writeDepth)
        scenery.draw(e, buffer, Self.movedOffset, moved, movedRooms, of: assets.village, visible: shows)
        e.setCullMode(.back)
        well.drawRopes(e) { [self] in scenery.bindMaps(e, $0, of: assets.village) }
        if let region {
            let scene = region.assets.baked
            scenery.draw(e, region.draws.lazy.filter { $0.pass.isSolid }, of: scene, visible: shows)
            e.setDepthStencilState(scenery.writeDepth)
            scenery.draw(e, buffer, Self.movedOffset, landed, movedRooms, of: scene, visible: shows)
            e.setRenderPipelineState(scenery.solid)
            e.setCullMode(.none)
            if let sail {
                scenery.bindMaps(e, region.assets.scenery.linen, of: scene)
                region.drawSail(e, buffer, cloth: Self.clothOffset, instance: Self.movedOffset + sail.instance * SceneryFile.instanceStride, sail.cloth)
            }
            e.setCullMode(.back)
            scenery.bind(scene, e)
            region.drawGrove(e, .solid) { [self] in scenery.bindMaps(e, $0, of: scene) }
        }
        e.setCullMode(.back)
        houses.draw(e, .scene, visible: shows)
        hulls.draw(e, .scene, visible: shows)
        e.setFragmentBuffer(assets.village.materials, offset: 0, index: 5)
        soft.draw(e, .scene, lists: scenery.strainer, visible: shows) { [self] in scenery.bindMaps(e, $0, of: assets.village) }
        e.setCullMode(.back)
        people.draw(e, .scene, visible: shows)
        drawCords(e, buffer, cordPipeline)
        e.setRenderPipelineState(coverPipeline)
        drawCover(e, buffer)
        meadow.draw(e, assets, eye: Float3(u.eye.x, u.eye.y, u.eye.z), visible: shows)
        plants.draw(e, .scene, eye: Float3(u.eye.x, u.eye.y, u.eye.z), lists: scenery.strainer, visible: shows)
        plants.drawWild(e, .scene, region?.shrubs)
        e.setCullMode(.back)
        e.setRenderPipelineState(landPipeline)
        bindGround(e, buffer, mirror: t.mirror?.color)
        let eye = Float3(u.eye.x, u.eye.y, u.eye.z)
        draw(e, assets.ground.mesh, assets.ground.parts, visible: shows)
        region?.drawLand(e, near: eye, visible: shows)
        if let distant = assets.distant {
            e.setRenderPipelineState(distantPipeline)
            draw(e, distant)
        }

        e.setCullMode(.none)
        e.setDepthStencilState(scenery.testDepth)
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
        // `lakeVertex` lays the points round the whole metre under the eye.
        let rough = WorldMeshes.lakeReach(u.air.z), under = Float3(eye.x.rounded(.down), 0, eye.z.rounded(.down))
        draw(e, assets.lake.mesh, assets.lake.parts.moved(by: under, thicker: Float3(0, rough, 0)), visible: shows)
        e.setRenderPipelineState(contactPipeline)
        drawContacts(e, buffer)
        // Stains, contact shadows and lights, also the ones of the hulls on the water.
        if let region {
            let scene = region.assets.baked
            scenery.bind(scene, e)
            region.drawGrove(e, .blended) { [self] in scenery.bindMaps(e, $0, of: scene) }
            scenery.draw(e, region.draws.lazy.filter { !$0.pass.isSolid }, of: scene, visible: shows)
            scenery.draw(e, buffer, Self.movedOffset, landed, movedRooms, of: scene, .blended, visible: shows)
        }
        scenery.draw(e, near.lazy.filter { !$0.pass.isSolid }, of: assets.village, visible: shows)
        scenery.draw(e, buffer, Self.movedOffset, moved, movedRooms, of: assets.village, .blended, visible: shows)
        well.drawWater(e)
        if foam.contains(where: { $0.count > 0 }) {
            e.setCullMode(.none)
            e.setRenderPipelineState(wakePipeline)
            e.setVertexBuffer(buffer, offset: Self.wakeOffset, index: 0)
            var start = 0
            for (i, (strip, texture)) in zip(foam, [assets.wake, assets.swirl, assets.strokes, assets.lace]).enumerated() {
                if i == 3 { e.setRenderPipelineState(lacePipeline) }
                var light = strip.light
                e.setFragmentBytes(&light, length: 16, index: 2)
                e.setFragmentTexture(texture, index: 0)
                if strip.count > 0 { e.drawPrimitives(type: .triangle, vertexStart: start, vertexCount: strip.count) }
                start += strip.count
            }
        }
        if puffs > 0, var light = foam.last?.light {
            e.setCullMode(.none)
            e.setRenderPipelineState(sprayPipeline)
            e.setVertexBuffer(buffer, offset: Self.sprayOffset, index: 0)
            e.setFragmentBytes(&light, length: 16, index: 2)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: puffs)
        }
        if let ripples, !ripples.isEmpty {
            e.setCullMode(.none)
            e.setRenderPipelineState(ripplePipeline)
            e.setVertexBytes(ripples, length: ripples.count * MemoryLayout<WaterRipple>.stride, index: 2)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 54 * 6, instanceCount: ripples.count)
        }
        gloom.draw(e, glooms, visible: shows)
        if !halos.isEmpty {
            e.setCullMode(.none)
            e.setRenderPipelineState(haloPipeline)
            // Metal takes 4096 bytes in this way.
            let n = min(halos.count, 4096 / MemoryLayout<Hearths.Halo>.stride)
            e.setVertexBytes(halos, length: n * MemoryLayout<Hearths.Halo>.stride, index: 2)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: n)
        }
        if u.air.w > 0.01 { drawRain(e, u.air.w) } else if u.air.z > 1.35, u.weather.y < 0.25 { drawDust(e) }
        drawPuffs(e)
        e.endEncoding()
    }

    /// What steps lift from dry ground, and motes where the sun comes in between shades. Both read only the map of the shadows.
    private func drawPuffs(_ e: MTLRenderCommandEncoder) {
        e.setCullMode(.none)
        if !dusts.isEmpty {
            e.setRenderPipelineState(puffPipeline)
            e.setVertexBytes(dusts, length: dusts.count * MemoryLayout<SIMD8<Float>>.stride, index: 2)
            e.setVertexTexture(shadowMap, index: 2)
            e.setVertexTexture(assets.soilMap, index: 3)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: dusts.count)
        }
        if sunDust > 0.02, screen.settings.motes > 0 {
            e.setRenderPipelineState(motePipeline)
            e.setVertexBytes(&sunDust, length: 4, index: 2)
            e.setVertexTexture(shadowMap, index: 2)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: screen.settings.motes)
        }
    }

    private func drawDust(_ e: MTLRenderCommandEncoder) {
        e.setCullMode(.none)
        e.setVertexTexture(assets.heights, index: 0)
        e.setVertexTexture(assets.soilMap, index: 3)
        e.setVertexTexture(assets.regionHeights, index: 5)
        e.setRenderPipelineState(dustPipeline)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: settings.raindrops > 2000 ? 90 : 45)
    }

    /// Drops in the air around the eye, and where they strike the ground around him. Everything comes from their numbers.
    private func drawRain(_ e: MTLRenderCommandEncoder, _ rain: Float) {
        let most = Float(settings.raindrops)
        e.setCullMode(.none)
        e.setVertexTexture(assets.heights, index: 0)
        e.setVertexTexture(assets.regionHeights, index: 5)
        e.setRenderPipelineState(splashPipeline)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: Int(most * 0.16 * rain) + 1)
        e.setRenderPipelineState(rainPipeline)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: Int(most * rain) + 1)
    }

    private func draw(_ e: MTLRenderCommandEncoder, _ m: DrawMesh, _ parts: MeshParts, visible: (Bulk) -> Bool) {
        e.setVertexBuffer(m.vertices, offset: 0, index: 0)
        // The ground is cheap to work out.
        parts.runs(gap: 6000, visible) { e.drawIndexedPrimitives(type: .triangle, indexCount: $0.count, indexType: .uint32, indexBuffer: m.indices, indexBufferOffset: $0.lowerBound * 4, instanceCount: 1) }
    }

    private func draw(_ e: MTLRenderCommandEncoder, _ m: DrawMesh, instances: Int = 1) {
        e.setVertexBuffer(m.vertices, offset: 0, index: 0)
        e.drawIndexedPrimitives(type: .triangle, indexCount: m.count, indexType: .uint32, indexBuffer: m.indices, indexBufferOffset: 0, instanceCount: instances)
    }
}

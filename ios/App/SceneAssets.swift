import Accelerate
import CoreGraphics
import CryptoKit
import Foundation
import GTACore
import ImageIO
import Metal

struct LoadError: LocalizedError {
    let errorDescription: String?
    init(_ text: String) { errorDescription = text }
}

struct DrawMesh {
    let vertices: MTLBuffer
    let indices: MTLBuffer
    let count: Int
    let bulk: Bulk
    var center: Float3 { bulk.center }
    var radius: Float { bulk.radius }

    init(vertices: MTLBuffer, indices: MTLBuffer, count: Int, bulk: Bulk) { (self.vertices, self.indices, self.count, self.bulk) = (vertices, indices, count, bulk) }
    init(vertices: MTLBuffer, indices: MTLBuffer, count: Int, center: Float3, radius: Float) { self.init(vertices: vertices, indices: indices, count: count, bulk: Bulk(center, radius)) }
}

struct HeroAssets {
    let model: SkinnedModel
    let mesh: DrawMesh
    let baseColor, normalMap, roughness: MTLTexture
}

/// Everything the renderer draws. Built off the main thread and only read afterwards.
final class SceneAssets: @unchecked Sendable {
    let device: MTLDevice
    let queue: MTLCommandQueue
    let settings: QualitySettings
    /// The village, all of it in one list.
    let ground: (mesh: DrawMesh, parts: MeshParts)
    /// The hills around the village while the region is closed.
    let distant: DrawMesh?
    let village: Village
    let region: RegionAssets?
    let houses: HouseAssets
    /// Where he lives.
    let home: Dwelling?
    let soft: SoftAssets
    /// Pages and coverage of the roads, and the relief of the region. One pixel each while it is closed.
    let roadPages, roadMap, regionHeights: MTLTexture
    let roads: RoadField?
    /// Round the eye.
    let lake: (mesh: DrawMesh, parts: MeshParts)
    let albedo, detail, gravel, gravelNormal, gravelRoughness, stones, stoneRelief, soilMap, heights, sky, waves: MTLTexture
    let soil: SceneryFile.Soil
    let terrain: Terrain
    /// Where the spring grass grows.
    let meadow: Meadow
    /// Reeds, crops and vines.
    let planted: (plants: [SIMD4<Float>], beds: [PlantBed])
    var terrainSize: Double { terrain.size }
    let hero: HeroAssets?
    /// Those of the four whose private model is in this app.
    let friends: [Disciple.Name: HeroAssets]
    /// How people really walk, for him and for the four.
    let walks: WalkLibrary
    let animals: AnimalAssets
    let food: AnimalFoodShapes
    let well: WellPicture
    /// Material of the ropes of the wells.
    let wellRope: Int
    let coverField: CoverField
    let loose: LoosePieces
    let hearths: Hearths
    let crafts: CraftShapes?
    let boats: BoatShapes
    /// Boats that never leave the sand.
    let beached: [Shipwright.Beached]
    let shore: ShoreShapes
    /// Foam left by the bow, by the blades of the oars and by the arms and legs.
    let wake, swirl, strokes, lace: MTLTexture
    let people: PeopleAssets

    init(device: MTLDevice, settings: QualitySettings, world: Cafarnaum, scenery: SceneryFile, objects: ObjectPhysics, catalog: PersonCatalog,
         wells: [Station], hero data: Data?, friends called: [Disciple.Name: Data] = [:], animals files: [AnimalKind: Data], region towns: GalileeScenery? = nil) throws {
        guard let queue = device.makeCommandQueue() else { throw LoadError("O Metal não abriu a fila de comandos.") }
        self.device = device
        self.queue = queue
        self.settings = settings
        terrain = world.terrain
        loose = try LoosePieces(scenery, world.dressing, objects)
        hearths = try Hearths(scenery, homes: world.homes)
        crafts = try CraftShapes(scenery)
        boats = try BoatShapes(scenery)
        shore = try ShoreShapes(scenery)
        food = try AnimalFoodShapes(scenery)
        well = try WellPicture(scenery, wells: wells, loose: loose)
        guard let rope = scenery.chunks.first(where: { $0.name == "Poço / volta" }) else { throw LoadError("Falta a corda do poço no cenário.") }
        wellRope = rope.material
        var site = scenery.solids.cover(world.routes)
        site.obstacles += world.physics.halls.flatMap(\.cover)
        coverField = CoverField(world.terrain, site, region: world.galilee)
        func copy(_ bytes: UnsafeRawBufferPointer) throws -> MTLBuffer {
            guard let start = bytes.baseAddress, let b = device.makeBuffer(bytes: start, length: bytes.count, options: .storageModeShared)
            else { throw LoadError("Memória insuficiente para o cenário.") }
            return b
        }
        func buffer<T>(_ items: [T]) throws -> MTLBuffer { try items.withUnsafeBytes(copy) }
        func mesh(_ c: MeshChunk) throws -> DrawMesh {
            DrawMesh(vertices: try buffer(c.vertices), indices: try buffer(c.indices), count: c.indices.count, bulk: c.bulk)
        }
        let floor = WorldMeshes.ground(world.terrain)
        let land = WorldMeshes.land(floor, world.terrain).reduce(into: (vertices: [LandVertex](), indices: [UInt32]())) { all, piece in
            let first = UInt32(all.vertices.count)
            all.vertices += piece.vertices
            all.indices += piece.indices.map { $0 + first }
        }
        var faces = land.indices
        let squares = MeshParts(cutting: &faces, side: Float(world.terrain.step) * 16) { let v = land.vertices[$0]; return Float3(v.px, v.py, v.pz) }
        ground = (DrawMesh(vertices: try buffer(land.vertices), indices: try buffer(faces), count: faces.count, center: Float3(0, 0, 0), radius: .infinity), squares)
        if world.galilee == nil {
            let far = try JSONDecoder().decode(HeightsFile.self, from: Resource.data("far-heights.json"))
            distant = try mesh(WorldMeshes.distant(decodeHeights(far), n: far.n, size: 30000))
        } else { distant = nil }
        let surface = WorldMeshes.lake()
        lake = (DrawMesh(vertices: try buffer(surface.points), indices: try buffer(surface.indices), count: surface.indices.count,
                         center: Float3(0, 0, 0), radius: .infinity), surface.parts)

        let images = TextureLoader(device: device, queue: queue)
        (albedo, detail) = try images.surfaces(size: settings.textureSize)
        village = try Village(scenery, dressing: world.dressing, images: images, halfTextures: settings.tier == .essencial, buffer: copy)
        village.rewrite(scenery.cleared(under: world.physics.halls))
        guard village.cover.count == CoverKind.allCases.count else { throw LoadError("Falta a cobertura do solo no cenário.") }
        beached = world.dressing.hulls
        planted = world.dressing.planted(scenery)
        soft = try SoftAssets(scenery, awnings: world.dressing.awnings, buffer: copy)
        let mobile = settings.tier < .maximo
        let field = world.galilee.flatMap { RoadField($0.lanes, yards: $0.yards, mobile: mobile, half: $0.terrain.extent / 2)?.trimmed() }
        roads = field
        roadPages = try field.map { try images.bytes($0.lookup, .rg8Unorm, side: $0.count) } ?? images.plain([0, 0, 0, 0])
        roadMap = try field.map { try images.bytes($0.picture, .rg8Unorm, side: $0.size) } ?? images.plain([0, 0, 0, 0])
        let ground = world.trodden(scenery)
        // The meadow keeps this rule: naming `world` in it would keep all its lists.
        meadow = Meadow(world.terrain) { [half = world.terrain.size / 2, halls = world.physics.halls] p in
            let worn = max(abs(p.x), abs(p.z)) < half ? ground.worn(p) : 0
            return max(worn, halls.reduce(0) { max($0, $1.worn(p)) }, field?.mask(p.x, p.z) ?? 0, 1.25 * (field?.yard(p.x, p.z) ?? 0))
        }
        regionHeights = try ReliefTexels.all(world.terrain, meadow).map { try images.relief($0.texels, width: $0.side, height: $0.rows) } ?? images.plain([0, 0, 0, 0])
        region = try world.galilee.flatMap { galilee in
            try towns.map { try RegionAssets($0, galilee, floor: floor, device: device, images: images, halfTextures: settings.tier == .essencial, mobile: mobile, buffer: copy) }
        }
        home = world.home
        houses = try HouseAssets(world.dressing.dwellings(world.homes + (world.galilee?.homes ?? [])), monuments: world.dressing.monuments, halls: world.dressing.halls, device: device, images: images, size: settings.tier < .ultra ? 512 : 1024, mobile: mobile)
        people = try PeopleAssets(tier: settings.tier, catalog: catalog, images: images, buffer: copy)
        // From the top: morning, sunset and night.
        let wide = settings.tier >= .ultra
        sky = try images.texture(Resource.data(wide ? "sky/galilee-desktop.webp" : "sky/galilee-mobile.webp"), width: wide ? 4096 : 2048, height: wide ? 3072 : 1536, color: true)
        heights = try images.heights(world.terrain.h, inland: meadow.near, side: world.terrain.n)
        waves = try images.waves()
        let laid = settings.tier == .essencial ? 512 : 1024, shingle = PebbleTile.texels(laid)
        stones = try images.foam(shingle.color, width: laid, height: laid)
        stoneRelief = try images.plain(shingle.relief, side: laid)
        wake = try images.foam(BoatWake.texels(), width: 128, height: 128)
        swirl = try images.foam(Oars.texels(), width: 160, height: 160)
        strokes = try images.foam(SwimWake.texels(), width: 64, height: 128)
        lace = try images.foam(FootSplash.texels(), width: FootSplash.side, height: FootSplash.side)
        soil = scenery.soil
        soilMap = try images.soil(ground, world.physics.halls)
        // The full photographs only for the two highest levels.
        let full = settings.tier.rawValue >= QualityTier.ultra.rawValue, folder = full ? "ground/" : "ground/mobile/"
        gravel = try images.texture(Resource.data(folder + "rocky-gravel-albedo.webp"), width: full ? 2048 : 1024, height: full ? 2048 : 1024, color: true)
        gravelNormal = try images.texture(Resource.data(folder + "rocky-gravel-normal.webp"), width: full ? 2048 : 1024, height: full ? 2048 : 1024, color: false)
        gravelRoughness = try images.texture(Resource.data(folder + "rocky-gravel-roughness.webp"), width: full ? 1024 : 512, height: full ? 1024 : 512, color: false)

        func body(_ data: Data, walk: String = "walk", size: Int) throws -> HeroAssets {
            let model = try SkinnedModel(glb: data, walk: walk)
            guard let color = model.baseColor, let normal = model.normalMap, let rough = model.roughness
            else { throw LoadError("O arquivo de um personagem está sem texturas.") }
            let mesh = DrawMesh(vertices: try buffer(model.vertices), indices: try buffer(model.indices), count: model.indices.count,
                                center: Float3(0, 1, 0), radius: 1.5)
            return HeroAssets(model: model, mesh: mesh,
                              baseColor: try images.texture(color, width: size, height: size, color: true),
                              normalMap: try images.texture(normal, width: size, height: size, color: false),
                              roughness: try images.texture(rough, width: size / 2, height: size / 2, color: false))
        }
        hero = try data.map { try body($0, size: settings.tier == .essencial ? 1024 : settings.tier == .maximo ? 4096 : 2048) }
        var bodies: [Disciple.Name: HeroAssets] = [:]
        for (name, file) in called { bodies[name] = try body(file, walk: name.clip, size: Resource.friendSize(settings.tier)) }
        friends = bodies
        walks = try catalog.walks ?? WalkLibrary(Resource.data("andares.json"), motions: Resource.data("movimento.bin"))
        animals = try AnimalAssets(files, size: Resource.animalSize(settings.tier), images: images, buffer: copy)
        try images.finish()
    }
}

enum Resource {
    static func scenery() throws -> SceneryFile {
        try SceneryFile(data("cenario.bin")) { packed, _ in try (packed as NSData).decompressed(using: .zlib) as Data }
    }

    /// The region around the lake. An app without its files still has the whole village.
    static func region() -> (files: RegionFiles, towns: GalileeScenery)? {
        guard let field = try? data("galilee-r17.bin"), let roads = try? data("galilee-roads-r17.json"), let places = try? data("galileia.json"), let baked = try? data("galileia.bin"),
              let towns = try? GalileeScenery(baked, inflate: { packed, _ in try (packed as NSData).decompressed(using: .zlib) as Data }) else { return nil }
        // Without the wider land the region has its old edge.
        return (RegionFiles(field: field, roads: roads, places: places, relief: try? data("mundo.bin"), beyond: try? data("mundo.json")), towns)
    }

    static func data(_ path: String) throws -> Data {
        // Pages of a file that is only read do not count as memory of the game.
        do { return try Data(contentsOf: Bundle.main.bundleURL.appendingPathComponent(path), options: .mappedIfSafe) }
        catch { throw LoadError("Falta um arquivo do jogo: \(path)") }
    }

    /// The missions of the open world. One whose files break a rule is not in the list, and the rest of the game goes on.
    static func missions() -> [Episode] {
        Episode.all(in: Bundle.main.bundleURL.appendingPathComponent("missoes").resolvingSymlinksInPath()) { print("Missão fora do jogo: \($0)") }
    }

    /// The verses on which the healings of the streets rest. Without them the streets quote nothing, and everything else goes on.
    static func streetWords() -> Passage? { try? JSONDecoder().decode(Passage.self, from: data("missoes/textos/ruas.json")) }

    /// The private hero, checked against a public list. No file means no hero, never another body. Who builds the app brings it with
    /// ios/tools/importar-corpo.mjs.
    static func hero(_ tier: QualityTier) throws -> Data {
        let file = tier == .maximo ? "jesus-4096.glb" : tier == .essencial ? "jesus-medio.glb" : "jesus.glb"
        // The phone is not at fault, and opening again brings no file. Each kind of phone needs another one, so the name helps who built the app.
        guard let own = try reviewed("corpos.json")(file)
        else { throw LoadError("O personagem principal não veio inteiro nesta instalação (\(file)). Abrir de novo não resolve: instale o jogo outra vez, por cima deste, sem apagar. Assim o seu progresso fica.") }
        return own
    }

    static func animalSize(_ tier: QualityTier) -> Int { tier >= .alto ? 1024 : 512 }

    /// The private hen and donkey. One that is missing or is not the reviewed file does not live in the village, and the game goes on.
    static func animals(_ tier: QualityTier) throws -> [AnimalKind: Data] {
        let own = try reviewed("animais.json")
        return [AnimalKind.chicken: "galinha", .donkey: "jumento"].compactMapValues { own("\($0)-\(animalSize(tier)).glb") }
    }

    /// Simão, André, Tiago and João. As with the animals, who has no reviewed file is not there.
    static func friends(_ tier: QualityTier) throws -> [Disciple.Name: Data] {
        let own = try reviewed("discipulos.json")
        var found: [Disciple.Name: Data] = [:]
        for name in Disciple.Name.allCases { found[name] = own(name.rawValue + (tier >= .ultra ? ".glb" : "-medio.glb")) }
        return found
    }
    static func friendSize(_ tier: QualityTier) -> Int { tier < .alto ? 512 : tier >= .ultra ? 2048 : 1024 }

    /// The private people of the streets. One comes with all the reviewed files or not at all, and the ten of the web version are always there.
    static func laterPeople() -> [PersonSpec] {
        guard let list = try? JSONDecoder().decode([PersonSpec].self, from: data("pessoas.json")) else { return [] }
        return list.filter {
            let wrong = $0.files.first { f in (try? data(f.url)).map { $0.count != f.bytes || hash($0) != f.sha256 } ?? true }
            if let wrong { print("Modelo fora do jogo: \(wrong.url)") }
            return wrong == nil
        }
    }

    private static func hash(_ bytes: Data) -> String { SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined() }

    /// The private files that a public list describes: only the very same bytes count.
    private static func reviewed(_ list: String) throws -> (String) -> Data? {
        struct Asset: Decodable { let bytes: Int, sha256: String }
        let expected = try JSONDecoder().decode([String: Asset].self, from: data(list))
        return { file in
            guard let own = expected[file], let bytes = try? data("PrivateAssets/" + file), bytes.count == own.bytes, hash(bytes) == own.sha256 else { print("Modelo fora do jogo: \(file)"); return nil }
            return bytes
        }
    }
}

private struct Bitmap: Sendable {
    let width, height: Int
    var pixels: [UInt8]
}

final class TextureLoader {
    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private var pending: [MTLTexture] = []
    /// Every iPhone reads blocks of 4 × 4 pixels, a quarter of the memory. Where nothing does, the pictures stay as they are.
    private let packs: Bool

    init(device: MTLDevice, queue: MTLCommandQueue) { self.device = device; self.queue = queue; packs = device.supportsFamily(.apple2) }

    /// RGBA8 without premultiplied alpha: some maps keep roughness there, and a CGContext would lose it.
    private func decode(_ data: Data, width: Int, height: Int) throws -> Bitmap {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              var format = vImage_CGImageFormat(bitsPerComponent: 8, bitsPerPixel: 32, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue))
        else { throw LoadError("Uma textura não abriu.") }
        var full = vImage_Buffer()
        guard vImageBuffer_InitWithCGImage(&full, &format, nil, image, vImage_Flags(kvImageNoFlags)) == kvImageNoError
        else { throw LoadError("Uma textura não abriu.") }
        defer { free(full.data) }
        var out = Bitmap(width: width, height: height, pixels: [UInt8](repeating: 0, count: width * height * 4))
        let status = out.pixels.withUnsafeMutableBytes { bytes -> vImage_Error in
            var target = vImage_Buffer(data: bytes.baseAddress, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: width * 4)
            return vImageScale_ARGB8888(&full, &target, nil, vImage_Flags(kvImageHighQualityResampling))
        }
        guard status == kvImageNoError else { throw LoadError("Uma textura não coube na memória.") }
        return out
    }

    private func make(_ format: MTLPixelFormat, _ width: Int, _ height: Int, layers: Int = 1, mipmaps: Bool) throws -> MTLTexture {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: mipmaps)
        if layers > 1 { d.textureType = .type2DArray; d.arrayLength = layers }
        d.usage = .shaderRead
        d.storageMode = .shared
        guard let t = device.makeTexture(descriptor: d) else { throw LoadError("Memória insuficiente para as texturas.") }
        if mipmaps { pending.append(t) }
        return t
    }

    private func fill(_ t: MTLTexture, layer: Int = 0, _ b: Bitmap) {
        b.pixels.withUnsafeBytes {
            t.replace(region: MTLRegionMake2D(0, 0, b.width, b.height), mipmapLevel: 0, slice: layer, withBytes: $0.baseAddress!,
                      bytesPerRow: b.width * 4, bytesPerImage: 0)
        }
    }

    /// A picture in blocks, with all its smaller sizes. nil if it has to stay in RGBA8.
    private func packed(_ b: Bitmap, color: Bool) throws -> MTLTexture? { packs ? try blocks([pack(b, color)], color: color) : nil }

    private func pack(_ b: Bitmap, _ color: Bool) -> [BlockPacker.Level] {
        BlockPacker.pack(b.pixels, width: b.width, height: b.height, color: color, alpha: !BlockPacker.isOpaque(b.pixels))
    }

    /// One layer for each list of levels.
    private func blocks(_ layers: [[BlockPacker.Level]], color: Bool) throws -> MTLTexture {
        let first = layers[0][0]
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: color ? .astc_4x4_srgb : .astc_4x4_ldr, width: first.width, height: first.height, mipmapped: true)
        if layers.count > 1 { d.textureType = .type2DArray; d.arrayLength = layers.count }
        d.usage = .shaderRead
        d.storageMode = .shared
        guard let t = device.makeTexture(descriptor: d) else { throw LoadError("Memória insuficiente para as texturas.") }
        for (k, levels) in layers.enumerated() {
            for (i, l) in levels.enumerated() {
                l.blocks.withUnsafeBytes {
                    t.replace(region: MTLRegionMake2D(0, 0, l.width, l.height), mipmapLevel: i, slice: k, withBytes: $0.baseAddress!, bytesPerRow: l.bytesPerRow, bytesPerImage: 0)
                }
            }
        }
        return t
    }

    /// Pictures of one size as the layers of one texture. `apart`: the four channels have nothing to do with each other, and a block would mix them.
    private func layered(_ pictures: [Bitmap], color: Bool, apart: Bool = false) throws -> MTLTexture {
        if packs && !apart {
            let lock = NSLock()
            var levels = [[BlockPacker.Level]](repeating: [], count: pictures.count)
            DispatchQueue.concurrentPerform(iterations: pictures.count) { i in
                let made = pack(pictures[i], color)
                lock.withLock { levels[i] = made }
            }
            return try blocks(levels, color: color)
        }
        let t = try make(color ? .rgba8Unorm_srgb : .rgba8Unorm, pictures[0].width, pictures[0].height, layers: pictures.count, mipmaps: true)
        for (i, b) in pictures.enumerated() { fill(t, layer: i, b) }
        return t
    }

    /// `smooth` is for pictures whose slow changes of colour would show the blocks.
    func texture(_ data: Data, width: Int, height: Int, color: Bool, mipmaps: Bool = true, smooth: Bool = false) throws -> MTLTexture {
        let picture = try decode(data, width: width, height: height)
        if mipmaps, !smooth, let t = try packed(picture, color: color) { return t }
        let t = try make(color ? .rgba8Unorm_srgb : .rgba8Unorm, width, height, mipmaps: mipmaps)
        fill(t, picture)
        return t
    }

    /// The picture itself, RGBA as it is in the file.
    func pixels(_ data: Data, width: Int, height: Int) throws -> [UInt8] { try decode(data, width: width, height: height).pixels }

    /// Foam computed by the core, RGBA in sRGB.
    func foam(_ pixels: [UInt8], width: Int, height: Int) throws -> MTLTexture {
        let t = try make(.rgba8Unorm_srgb, width, height, mipmaps: true)
        fill(t, Bitmap(width: width, height: height, pixels: pixels))
        return t
    }

    /// Numbers of a square with mipmaps, or one pixel for materials without a picture.
    func plain(_ pixels: [UInt8], side n: Int = 1) throws -> MTLTexture {
        let t = try make(.rgba8Unorm, n, n, mipmaps: n > 1)
        fill(t, Bitmap(width: n, height: n, pixels: pixels))
        return t
    }

    private enum Loaded { case ready(MTLTexture), bitmap(Bitmap) }

    struct Picture: Hashable { let data: Data, width, height: Int, color: Bool }
    private var known: [Picture: MTLTexture] = [:]

    /// The village and the region share their pictures: each is loaded once.
    func many(_ pictures: [Picture]) throws -> [MTLTexture] {
        var new: [Picture] = [], asked: Set<Picture> = []
        for p in pictures where known[p] == nil && asked.insert(p).inserted { new.append(p) }
        for (p, t) in zip(new, try load(new)) { known[p] = t }
        return pictures.map { known[$0]! }
    }

    /// Decodes and packs on every core: the village has dozens of pictures. Each bitmap leaves the memory as soon as it is packed.
    private func load(_ items: [Picture]) throws -> [MTLTexture] {
        let lock = NSLock()
        var results = [Result<Loaded, Error>?](repeating: nil, count: items.count)
        DispatchQueue.concurrentPerform(iterations: items.count) { i in
            let r = Result { () throws -> Loaded in
                let picture = try decode(items[i].data, width: items[i].width, height: items[i].height)
                return try packed(picture, color: items[i].color).map { .ready($0) } ?? .bitmap(picture)
            }
            lock.withLock { results[i] = r }
        }
        return try zip(items, results).map { item, result in
            switch try result!.get() {
            case .ready(let t): return t
            case .bitmap(let picture):
                let t = try make(item.color ? .rgba8Unorm_srgb : .rgba8Unorm, item.width, item.height, mipmaps: true)
                fill(t, picture)
                return t
            }
        }
    }

    /// The materials of ios/Materiais, one layer each: colour with height in alpha; slope of the relief, roughness and hollows.
    func layers(_ names: [String], size: Int) throws -> (MTLTexture, MTLTexture) {
        let lock = NSLock()
        var results = [Result<(Bitmap, Bitmap), Error>?](repeating: nil, count: names.count)
        DispatchQueue.concurrentPerform(iterations: names.count) { i in
            let made = Result { () throws -> (Bitmap, Bitmap) in
                func read(_ part: String) throws -> Bitmap { try decode(Resource.data("Materiais/\(names[i])-\(part).webp"), width: size, height: size) }
                var color = try read("cor"), form = try read("relevo")
                let mass = try read("massa")
                for at in stride(from: 0, to: size * size * 4, by: 4) {
                    color.pixels[at + 3] = mass.pixels[at + 2]
                    form.pixels[at + 2] = mass.pixels[at + 1]
                    form.pixels[at + 3] = mass.pixels[at]
                }
                return (color, form)
            }
            lock.withLock { results[i] = made }
        }
        let made = try results.map { try $0!.get() }
        return (try layered(made.map(\.0), color: true), try layered(made.map(\.1), color: false, apart: true))
    }

    /// Colour, and normal with roughness in alpha, of the soil and the sand.
    func surfaces(size: Int) throws -> (MTLTexture, MTLTexture) {
        func read(_ part: String) throws -> [Bitmap] {
            try ["dirt", "sand"].map { try decode(Resource.data("ground/r13/\($0)-\(size)-\(part).webp"), width: size, height: size) }
        }
        return (try layered(read("albedo"), color: true), try layered(read("normal-roughness"), color: false))
    }

    /// Metres above the lake and, beside them, to its water, row by row from the north.
    func heights(_ h: [Float], inland: [Float], side n: Int) throws -> MTLTexture {
        let texture = try make(.rg16Float, n, n, mipmaps: false), high = try halves(h, side: n), far = try halves(inland, side: n)
        var both = [UInt16](repeating: 0, count: h.count * 2)
        for i in h.indices { both[2 * i] = high[i]; both[2 * i + 1] = far[i] }
        both.withUnsafeBytes { texture.replace(region: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: n * 4) }
        return texture
    }

    /// The region and the wider land, one number of 32 bits for each post. It is read without filtering.
    func relief(_ list: [Float], width: Int, height: Int) throws -> MTLTexture {
        let t = try make(.r32Float, width, height, mipmaps: false)
        list.withUnsafeBytes { t.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: width * 4) }
        return t
    }

    private func halves(_ list: [Float], side n: Int) throws -> [UInt16] {
        var source = list, half = [UInt16](repeating: 0, count: list.count)
        let status = source.withUnsafeMutableBytes { from in
            half.withUnsafeMutableBytes { to -> vImage_Error in
                var a = vImage_Buffer(data: from.baseAddress, height: vImagePixelCount(n), width: vImagePixelCount(n), rowBytes: n * 4)
                var b = vImage_Buffer(data: to.baseAddress, height: vImagePixelCount(n), width: vImagePixelCount(n), rowBytes: n * 2)
                return vImageConvert_PlanarFtoPlanar16F(&a, &b, vImage_Flags(kvImageNoFlags))
            }
        }
        guard status == kvImageNoError else { throw LoadError("O relevo não foi convertido.") }
        return half
    }

    /// A square of plain bytes, without smaller levels.
    func bytes(_ list: [UInt8], _ format: MTLPixelFormat, side n: Int) throws -> MTLTexture {
        let t = try make(format, n, n, mipmaps: false)
        list.withUnsafeBytes { t.replace(region: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: list.count / n) }
        return t
    }

    func waves() throws -> MTLTexture {
        let n = LakeWaves.size, t = try make(.rgba8Unorm, n, n, mipmaps: true)
        fill(t, Bitmap(width: n, height: n, pixels: LakeWaves.texels()))
        return t
    }

    func soil(_ ground: TroddenGround, _ halls: [Hall]) throws -> MTLTexture {
        let area = ground.area, (w, h) = (area.columns, area.rows), texture = try make(.rg8Unorm, w, h, mipmaps: true)
        var texels = ground.texels
        Hall.tread(halls, into: &texels, x: area.x, z: area.z, width: area.width, depth: area.depth, columns: w, rows: h)
        texels.withUnsafeBytes { texture.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: w * 2) }
        return texture
    }

    func finish() throws {
        // iOS refuses this work while the app is behind another one or the screen is locked. Then it is asked again, for as long as it takes.
        for attempt in 0... {
            guard let commands = queue.makeCommandBuffer(), let blit = commands.makeBlitCommandEncoder() else { throw LoadError("O Metal não preparou as texturas.") }
            for t in pending { blit.generateMipmaps(for: t) }
            blit.endEncoding()
            commands.commit()
            commands.waitUntilCompleted()
            guard let error = commands.error else { return }
            guard (error as? MTLCommandBufferError)?.code == .notPermitted, attempt < 1200 else { throw error }
            Thread.sleep(forTimeInterval: 0.5)
        }
    }
}

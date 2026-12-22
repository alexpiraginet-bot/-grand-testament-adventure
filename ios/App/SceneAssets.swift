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
    let center: Float3
    let radius: Float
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
    let ground: [DrawMesh]
    let distant: DrawMesh
    let houses: [DrawMesh]
    let door: DrawMesh
    let lake: DrawMesh
    let albedo, detail, heights, pathMask, clouds: MTLTexture
    let mask: PathMask
    let terrainSize: Double
    let hero: HeroAssets?

    init(device: MTLDevice, settings: QualitySettings, world: Cafarnaum, hero data: Data?) throws {
        guard let queue = device.makeCommandQueue() else { throw LoadError("O Metal não abriu a fila de comandos.") }
        self.device = device
        self.queue = queue
        self.settings = settings
        terrainSize = world.terrain.size
        func buffer<T>(_ items: [T]) throws -> MTLBuffer {
            guard let b = items.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) })
            else { throw LoadError("Memória insuficiente para o cenário.") }
            return b
        }
        func mesh(_ c: MeshChunk) throws -> DrawMesh {
            DrawMesh(vertices: try buffer(c.vertices), indices: try buffer(c.indices), count: c.indices.count, center: c.center, radius: c.radius)
        }
        ground = try WorldMeshes.ground(world.terrain).map(mesh)
        houses = try WorldMeshes.houses(world.homes).map(mesh)
        door = try mesh(WorldMeshes.doorLeaf())
        let far = try JSONDecoder().decode(HeightsFile.self, from: Resource.data("far-heights.json"))
        distant = try mesh(WorldMeshes.distant(decodeHeights(far), n: far.n, size: 30000))
        let surface = WorldMeshes.lake()
        lake = DrawMesh(vertices: try buffer(surface.points), indices: try buffer(surface.indices), count: surface.indices.count,
                        center: Float3(0, 0, 0), radius: .infinity)

        let images = TextureLoader(device: device, queue: queue)
        (albedo, detail) = try images.surfaces(size: settings.textureSize)
        clouds = try images.texture(Resource.data("sky/clouds-background.webp"), width: 2048, height: 1024, color: true, mipmaps: false)
        heights = try images.heights(world.terrain)
        mask = PathMask(world.routes)
        pathMask = try images.mask(mask)

        if let data {
            let model = try SkinnedModel(glb: data)
            guard let color = model.baseColor, let normal = model.normalMap, let rough = model.roughness
            else { throw LoadError("O arquivo do herói está sem texturas.") }
            let size = settings.tier == .essencial ? 1024 : 2048
            hero = HeroAssets(model: model,
                              mesh: DrawMesh(vertices: try buffer(model.vertices), indices: try buffer(model.indices), count: model.indices.count,
                                             center: Float3(0, 1, 0), radius: 1.5),
                              baseColor: try images.texture(color, width: size, height: size, color: true),
                              normalMap: try images.texture(normal, width: size, height: size, color: false),
                              roughness: try images.texture(rough, width: 1024, height: 1024, color: false))
        } else { hero = nil }
        try images.finish()
    }
}

enum Resource {
    static func data(_ path: String) throws -> Data {
        do { return try Data(contentsOf: Bundle.main.bundleURL.appendingPathComponent(path)) }
        catch { throw LoadError("Falta um arquivo do jogo: \(path)") }
    }

    /// The private hero, checked against the public manifest. No file means no hero, never another body.
    static func hero() throws -> Data {
        struct Manifest: Decodable { struct Asset: Decodable { let sha256: String; let bytes: Int }; let assets: [String: Asset] }
        guard let expected = try JSONDecoder().decode(Manifest.self, from: data("tripo-assets.json")).assets["heroi"]
        else { throw LoadError("O manifesto não descreve o herói.") }
        guard let file = try? Data(contentsOf: Bundle.main.bundleURL.appendingPathComponent("PrivateAssets/heroi.glb"))
        else { throw LoadError("O herói não está neste app. Rode ios/tools/importar-heroi.mjs e compile de novo.") }
        let hash = SHA256.hash(data: file).map { String(format: "%02x", $0) }.joined()
        guard file.count == expected.bytes, hash == expected.sha256 else { throw LoadError("O arquivo do herói não confere com o manifesto.") }
        return file
    }
}

private struct Bitmap {
    let width, height: Int
    var pixels: [UInt8]
}

private final class TextureLoader {
    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private var pending: [MTLTexture] = []

    init(device: MTLDevice, queue: MTLCommandQueue) { self.device = device; self.queue = queue }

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

    func texture(_ data: Data, width: Int, height: Int, color: Bool, mipmaps: Bool = true) throws -> MTLTexture {
        let t = try make(color ? .rgba8Unorm_srgb : .rgba8Unorm, width, height, mipmaps: mipmaps)
        fill(t, try decode(data, width: width, height: height))
        return t
    }

    /// Colour, and normal with roughness in alpha, in the order of `Surface`.
    func surfaces(size: Int) throws -> (MTLTexture, MTLTexture) {
        let albedo = try make(.rgba8Unorm_srgb, size, size, layers: 7, mipmaps: true)
        let detail = try make(.rgba8Unorm, size, size, layers: 7, mipmaps: true)
        for (layer, name) in ["dirt", "sand"].enumerated() {
            fill(albedo, layer: layer, try decode(Resource.data("r13/\(name)-\(size)-albedo.webp"), width: size, height: size))
            fill(detail, layer: layer, try decode(Resource.data("r13/\(name)-\(size)-normal-roughness.webp"), width: size, height: size))
        }
        for (i, name) in ["stone", "rough-wood", "earth", "reed", "paving"].enumerated() {
            let folder = name == "rough-wood" ? "facade-r13" : "dwellings"
            func map(_ kind: String, _ sizes: [Int]) throws -> Bitmap {
                let files = try FileManager.default.contentsOfDirectory(atPath: Bundle.main.bundleURL.appendingPathComponent(folder).path)
                for s in sizes {
                    if let file = files.first(where: { $0.hasPrefix("\(name)-\(kind)-\(s)-") }) {
                        return try decode(Resource.data("\(folder)/\(file)"), width: size, height: size)
                    }
                }
                throw LoadError("Falta a textura \(name) \(kind).")
            }
            fill(albedo, layer: i + 2, try map("map", [size]))
            var normal = try map("normalMap", [size])
            let rough = try map("roughnessMap", [512])
            normal.pixels.withUnsafeMutableBufferPointer { n in
                rough.pixels.withUnsafeBufferPointer { r in
                    for p in stride(from: 0, to: n.count, by: 4) { n[p + 3] = r[p + 1] }
                }
            }
            fill(detail, layer: i + 2, normal)
        }
        return (albedo, detail)
    }

    func heights(_ t: Terrain) throws -> MTLTexture {
        let texture = try make(.r16Float, t.n, t.n, mipmaps: false)
        var source = t.h, half = [UInt16](repeating: 0, count: t.h.count)
        let status = source.withUnsafeMutableBytes { from in
            half.withUnsafeMutableBytes { to -> vImage_Error in
                var a = vImage_Buffer(data: from.baseAddress, height: vImagePixelCount(t.n), width: vImagePixelCount(t.n), rowBytes: t.n * 4)
                var b = vImage_Buffer(data: to.baseAddress, height: vImagePixelCount(t.n), width: vImagePixelCount(t.n), rowBytes: t.n * 2)
                return vImageConvert_PlanarFtoPlanar16F(&a, &b, vImage_Flags(kvImageNoFlags))
            }
        }
        guard status == kvImageNoError else { throw LoadError("O relevo não foi convertido.") }
        half.withUnsafeBytes { texture.replace(region: MTLRegionMake2D(0, 0, t.n, t.n), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: t.n * 2) }
        return texture
    }

    func mask(_ m: PathMask) throws -> MTLTexture {
        let texture = try make(.r8Unorm, PathMask.pixels, PathMask.pixels, mipmaps: false)
        m.texels.withUnsafeBytes {
            texture.replace(region: MTLRegionMake2D(0, 0, PathMask.pixels, PathMask.pixels), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: PathMask.pixels)
        }
        return texture
    }

    func finish() throws {
        guard let commands = queue.makeCommandBuffer(), let blit = commands.makeBlitCommandEncoder() else { throw LoadError("O Metal não preparou as texturas.") }
        for t in pending { blit.generateMipmaps(for: t) }
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        if let error = commands.error { throw error }
    }
}

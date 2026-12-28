// The part of Metal, MetalKit, Accelerate, ImageIO and CryptoKit that the app uses, over the software card in raster.cpp. See LEIA-ME.md.
@_exported import Foundation
@_exported import Glibc
import GTACore
import SoftCard

public typealias CFTimeInterval = Double
/// The clock of the preview: it moves only when the preview says so.
public enum Preview {
    /// What the last frame asked of the card, by pass, by the function of the vertices and by what `note` of the app said of the draw.
    public struct Drawer: Hashable { public let pass, function, shown: String }
    nonisolated(unsafe) public static var tally: [Drawer: (calls: Int, triangles: Int)] = [:]
    /// The triangles of the drawings of which no point is left at the end of the pass.
    nonisolated(unsafe) public static var vain: [Drawer: (calls: Int, triangles: Int)] = [:]
    nonisolated(unsafe) public static var counts = false, shown = ""
    /// Told at every turn of a frame: the commands begin, a pass begins or ends, all is sent. For the times on the processor.
    nonisolated(unsafe) public static var lap: ((String) -> Void)?
    /// The buffers and pictures that exist, with the bytes that they would take on a phone.
    nonisolated(unsafe) public static var living: [ObjectIdentifier: Int] = [:]
    private static let door = NSLock()
    static func born(_ o: AnyObject, _ bytes: Int) { let id = ObjectIdentifier(o); door.withLock { living[id] = bytes } }
    static func gone(_ id: ObjectIdentifier) { _ = door.withLock { living.removeValue(forKey: id) } }
    nonisolated(unsafe) public static var clock = 0.0
    /// False while the game runs towards the wanted moment: nothing is drawn. With `counts` it is still counted.
    nonisolated(unsafe) public static var draws = true
    /// Pictures already decoded, by the hash of the file, and where to leave the ones that are missing.
    nonisolated(unsafe) public static var pictures = "", missing = 0
    nonisolated(unsafe) public static var pass = (name: "", path: "")
    /// How much of what the eye remembered is left after the frames that were not drawn. The app opens the eye a little in every frame, and only the last frame of
    /// a run is drawn: without this the photo of a dark place showed it with an eye that had just begun to open.
    nonisolated(unsafe) static var remembered = (dark: Float(1), bright: Float(1))
}
public func CACurrentMediaTime() -> Double { Preview.clock }
public enum MTLPixelFormat: Int32 { case invalid, rgba16Float, depth32Float, bgra8Unorm, rgba8Unorm, rgba8Unorm_srgb, r16Float, r8Unorm, rg8Unorm, rg16Float, r32Float, bgra8Unorm_srgb, rgba32Float, astc_4x4_srgb, astc_4x4_ldr }
public enum MTLTextureType { case type2D, type2DArray, type2DMultisample }
public struct MTLTextureUsage: OptionSet { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let renderTarget = Self(rawValue: 1), shaderRead = Self(rawValue: 2), shaderWrite = Self(rawValue: 4) }
public enum MTLStorageMode { case shared, `private`, memoryless }
public struct MTLResourceOptions: OptionSet { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let storageModeShared = Self(rawValue: 1), storageModePrivate = Self(rawValue: 2) }
public enum MTLCompareFunction: Int32 { case less, lessEqual, greater, greaterEqual, always, equal }
public enum MTLDataType { case bool, float, int, uint }
public enum MTLBlendFactor: Int32 { case one, zero, sourceAlpha, oneMinusSourceAlpha }
public enum MTLLoadAction { case load, clear, dontCare }
public enum MTLStoreAction { case store, dontCare, multisampleResolve, storeAndMultisampleResolve }
public enum MTLCullMode: Int32 { case none, front, back }
public enum MTLWinding { case clockwise, counterClockwise }
public enum MTLPrimitiveType { case triangle, triangleStrip, line, point }
public enum MTLIndexType { case uint16, uint32 }
public struct MTLOrigin { public var x, y, z: Int; public init(x: Int, y: Int, z: Int) { (self.x, self.y, self.z) = (x, y, z) } }
public struct MTLSize { public var width, height, depth: Int; public init(width: Int, height: Int, depth: Int) { (self.width, self.height, self.depth) = (width, height, depth) } }
public struct MTLRegion { public var origin: MTLOrigin, size: MTLSize }
public struct MTLViewport { public init(originX: Double, originY: Double, width: Double, height: Double, znear: Double, zfar: Double) {} }
public func MTLRegionMake2D(_ x: Int, _ y: Int, _ w: Int, _ h: Int) -> MTLRegion { .init(origin: .init(x: x, y: y, z: 0), size: .init(width: w, height: h, depth: 1)) }
public struct MTLClearColor { public var red, green, blue, alpha: Double; public init(red: Double, green: Double, blue: Double, alpha: Double) { (self.red, self.green, self.blue, self.alpha) = (red, green, blue, alpha) } }
public func MTLClearColorMake(_ r: Double, _ g: Double, _ b: Double, _ a: Double) -> MTLClearColor { .init(red: r, green: g, blue: b, alpha: a) }

public protocol MTLResource: AnyObject { var label: String? { get set } }
public protocol MTLBuffer: MTLResource { var length: Int { get }; func contents() -> UnsafeMutableRawPointer }
public protocol MTLTexture: MTLResource { var width: Int { get }; var height: Int { get }
    func replace(region: MTLRegion, mipmapLevel: Int, slice: Int, withBytes: UnsafeRawPointer, bytesPerRow: Int, bytesPerImage: Int)
    func replace(region: MTLRegion, mipmapLevel: Int, withBytes: UnsafeRawPointer, bytesPerRow: Int) }
public protocol MTLFunction: AnyObject {}
public protocol MTLLibrary: AnyObject { func makeFunction(name: String) -> MTLFunction?; func makeFunction(name: String, constantValues: MTLFunctionConstantValues) throws -> MTLFunction }
public final class MTLFunctionConstantValues { public init() {}; fileprivate var bits: Int32 = 0
    public func setConstantValue(_ v: UnsafeRawPointer, type: MTLDataType, index: Int) { if v.load(as: Bool.self) { bits |= 1 << Int32(index) } } }
public protocol MTLRenderPipelineState: AnyObject {}
public protocol MTLDepthStencilState: AnyObject {}
public final class MTLRenderPipelineColorAttachmentDescriptor { public var pixelFormat = MTLPixelFormat.invalid, isBlendingEnabled = false
    public var sourceRGBBlendFactor = MTLBlendFactor.one, destinationRGBBlendFactor = MTLBlendFactor.zero, sourceAlphaBlendFactor = MTLBlendFactor.one, destinationAlphaBlendFactor = MTLBlendFactor.zero }
public final class MTLRenderPipelineColorAttachmentDescriptorArray { private let first = MTLRenderPipelineColorAttachmentDescriptor()
    public subscript(i: Int) -> MTLRenderPipelineColorAttachmentDescriptor! { get { first } set {} } }
public final class MTLRenderPipelineDescriptor { public init() {}; public var label: String?, vertexFunction, fragmentFunction: MTLFunction?
    public var isAlphaToCoverageEnabled = false, depthAttachmentPixelFormat = MTLPixelFormat.invalid, rasterSampleCount = 1
    public let colorAttachments: MTLRenderPipelineColorAttachmentDescriptorArray! = .init() }
public final class MTLDepthStencilDescriptor { public init() {}; public var depthCompareFunction = MTLCompareFunction.always, isDepthWriteEnabled = false }
public final class MTLTextureDescriptor { public init() {}
    public static func texture2DDescriptor(pixelFormat: MTLPixelFormat, width: Int, height: Int, mipmapped: Bool) -> MTLTextureDescriptor {
        let d = MTLTextureDescriptor()
        (d.pixelFormat, d.width, d.height) = (pixelFormat, width, height)
        if mipmapped { d.mipmapLevelCount = Int.bitWidth - max(width, height).leadingZeroBitCount }
        return d
    }
    public var pixelFormat = MTLPixelFormat.rgba8Unorm, width = 1, height = 1
    public var textureType = MTLTextureType.type2D, arrayLength = 1, usage = MTLTextureUsage.shaderRead, storageMode = MTLStorageMode.shared, sampleCount = 1, mipmapLevelCount = 1 }
public class MTLRenderPassAttachmentDescriptor { public var texture, resolveTexture: MTLTexture?, slice = 0, level = 0, loadAction = MTLLoadAction.dontCare, storeAction = MTLStoreAction.dontCare }
public final class MTLRenderPassColorAttachmentDescriptor: MTLRenderPassAttachmentDescriptor { public var clearColor = MTLClearColorMake(0, 0, 0, 0) }
public final class MTLRenderPassDepthAttachmentDescriptor: MTLRenderPassAttachmentDescriptor { public var clearDepth = 1.0 }
public final class MTLRenderPassColorAttachmentDescriptorArray { private let first = MTLRenderPassColorAttachmentDescriptor()
    public subscript(i: Int) -> MTLRenderPassColorAttachmentDescriptor! { get { first } set {} } }
public final class MTLRenderPassDescriptor { public init() {}; public let colorAttachments: MTLRenderPassColorAttachmentDescriptorArray! = .init(); public var depthAttachment: MTLRenderPassDepthAttachmentDescriptor! = .init() }
public protocol MTLRenderCommandEncoder: AnyObject {
    var label: String? { get set }
    func setRenderPipelineState(_ s: MTLRenderPipelineState)
    func setDepthStencilState(_ s: MTLDepthStencilState?)
    func setDepthBias(_ b: Float, slopeScale: Float, clamp: Float)
    func setVertexBuffer(_ b: MTLBuffer?, offset: Int, index: Int)
    func setFragmentBuffer(_ b: MTLBuffer?, offset: Int, index: Int)
    func setVertexBytes(_ b: UnsafeRawPointer, length: Int, index: Int)
    func setFragmentBytes(_ b: UnsafeRawPointer, length: Int, index: Int)
    func setVertexTexture(_ t: MTLTexture?, index: Int)
    func setFragmentTexture(_ t: MTLTexture?, index: Int)
    func setCullMode(_ m: MTLCullMode)
    func setFrontFacing(_ w: MTLWinding)
    func setViewport(_ v: MTLViewport)
    func drawPrimitives(type: MTLPrimitiveType, vertexStart: Int, vertexCount: Int)
    func drawPrimitives(type: MTLPrimitiveType, vertexStart: Int, vertexCount: Int, instanceCount: Int)
    func drawIndexedPrimitives(type: MTLPrimitiveType, indexCount: Int, indexType: MTLIndexType, indexBuffer: MTLBuffer, indexBufferOffset: Int, instanceCount: Int)
    func drawIndexedPrimitives(type: MTLPrimitiveType, indexCount: Int, indexType: MTLIndexType, indexBuffer: MTLBuffer, indexBufferOffset: Int, instanceCount: Int, baseVertex: Int, baseInstance: Int)
    func endEncoding()
}
public protocol MTLBlitCommandEncoder: AnyObject { func generateMipmaps(for t: MTLTexture); func endEncoding() }
public protocol MTLDrawable: AnyObject {}
public protocol CAMetalDrawable: MTLDrawable { var texture: MTLTexture { get } }
public protocol MTLCommandBuffer: AnyObject {
    var error: Error? { get }; var gpuStartTime: Double { get }; var gpuEndTime: Double { get }
    func makeRenderCommandEncoder(descriptor: MTLRenderPassDescriptor) -> MTLRenderCommandEncoder?
    func makeBlitCommandEncoder() -> MTLBlitCommandEncoder?
    func addCompletedHandler(_ f: @escaping @Sendable (MTLCommandBuffer) -> Void)
    func present(_ d: MTLDrawable); func commit(); func waitUntilCompleted()
}
public protocol MTLCommandQueue: AnyObject { func makeCommandBuffer() -> MTLCommandBuffer? }
public protocol MTLDevice: AnyObject {
    func makeCommandQueue() -> MTLCommandQueue?; func makeDefaultLibrary() -> MTLLibrary?
    func makeBuffer(length: Int, options: MTLResourceOptions) -> MTLBuffer?
    func makeBuffer(bytes: UnsafeRawPointer, length: Int, options: MTLResourceOptions) -> MTLBuffer?
    func makeTexture(descriptor: MTLTextureDescriptor) -> MTLTexture?
    func makeRenderPipelineState(descriptor: MTLRenderPipelineDescriptor) throws -> MTLRenderPipelineState
    func makeDepthStencilState(descriptor: MTLDepthStencilDescriptor) -> MTLDepthStencilState?
}

// MARK: The software card

private struct Refused: LocalizedError { let errorDescription: String? }
private final class Memory: MTLBuffer {
    var label: String?; let length: Int, bytes: UnsafeMutableRawPointer
    init(_ n: Int) { length = n; bytes = .allocate(byteCount: max(n, 16), alignment: 256); memset(bytes, 0, max(n, 16)); Preview.born(self, n) }
    deinit { bytes.deallocate(); Preview.gone(ObjectIdentifier(self)) }
    func contents() -> UnsafeMutableRawPointer { bytes }
}
public final class SoftPicture: MTLTexture {
    public var label: String?; public let width, height: Int; let card: UnsafeMutablePointer<SoftTexture>, packed: Bool
    /// Format, size, layers and levels, for the list of the memory.
    public let kind: String
    init(_ d: MTLTextureDescriptor) {
        (width, height) = (d.width, d.height)
        packed = d.pixelFormat == .astc_4x4_srgb || d.pixelFormat == .astc_4x4_ldr
        let format = d.pixelFormat == .astc_4x4_srgb ? .rgba8Unorm_srgb : d.pixelFormat == .astc_4x4_ldr ? .rgba8Unorm : d.pixelFormat
        card = soft_texture(format.rawValue, Int32(d.width), Int32(d.height), Int32(d.arrayLength), Int32(d.mipmapLevelCount))
        kind = "\(d.pixelFormat) \(d.width)×\(d.height)" + (d.arrayLength > 1 ? " ×\(d.arrayLength)" : "") + (d.mipmapLevelCount > 1 ? " com níveis" : "") + (d.sampleCount > 1 ? ", \(d.sampleCount) amostras" : "") + (d.storageMode == .memoryless ? ", sem memória" : "")
        Preview.born(self, d.storageMode == .memoryless ? 0 : Self.bytes(d))
    }
    deinit { soft_texture_free(card); Preview.gone(ObjectIdentifier(self)) }
    /// As the chip keeps it, but for its own padding: 16 bytes for each block of 4 × 4 pixels, or the pixels as they are.
    private static func bytes(_ d: MTLTextureDescriptor) -> Int {
        let pixel: Int
        switch d.pixelFormat {
        case .rgba32Float: pixel = 16
        case .rgba16Float: pixel = 8
        case .r16Float, .rg8Unorm: pixel = 2
        case .r8Unorm: pixel = 1
        default: pixel = 4
        }
        let isPacked = d.pixelFormat == .astc_4x4_srgb || d.pixelFormat == .astc_4x4_ldr
        return (0..<d.mipmapLevelCount).reduce(0) { sum, l in
            let w = max(1, d.width >> l), h = max(1, d.height >> l)
            return sum + (isPacked ? (w + 3) / 4 * ((h + 3) / 4) * 16 : w * h * pixel)
        } * d.arrayLength * d.sampleCount
    }
    public func replace(region r: MTLRegion, mipmapLevel: Int, slice: Int, withBytes b: UnsafeRawPointer, bytesPerRow: Int, bytesPerImage: Int) {
        if packed {
            // The software card has no blocks: they are opened here, with the loss that the chip would show.
            let (w, h) = (r.size.width, r.size.height), blocks = UnsafeBufferPointer(start: b.assumingMemoryBound(to: SIMD2<UInt64>.self), count: bytesPerRow / 16 * ((h + 3) / 4))
            BlockPacker.unpack(blocks, width: w, height: h).withUnsafeBytes { soft_texture_fill(card, 0, 0, Int32(w), Int32(h), Int32(mipmapLevel), Int32(slice), $0.baseAddress!, Int32(w * 4)) }
            return
        }
        soft_texture_fill(card, Int32(r.origin.x), Int32(r.origin.y), Int32(r.size.width), Int32(r.size.height), Int32(mipmapLevel), Int32(slice), b, Int32(bytesPerRow))
    }
    public func replace(region r: MTLRegion, mipmapLevel: Int, withBytes b: UnsafeRawPointer, bytesPerRow: Int) { replace(region: r, mipmapLevel: mipmapLevel, slice: 0, withBytes: b, bytesPerRow: bytesPerRow, bytesPerImage: 0) }
    /// The bytes of the largest level.
    public var bytes: Data { Data(bytes: card.pointee.data, count: width * height * Int(card.pointee.bytes)) }
}
private final class Function: MTLFunction { let at, bits: Int32, name: String; init(_ at: Int32, _ bits: Int32, _ name: String) { (self.at, self.bits, self.name) = (at, bits, name) } }
private final class Library: MTLLibrary {
    func makeFunction(name: String) -> MTLFunction? { let i = soft_function(name); return i < 0 ? nil : Function(i, 0, name) }
    func makeFunction(name: String, constantValues c: MTLFunctionConstantValues) throws -> MTLFunction {
        let i = soft_function(name)
        guard i >= 0 else { throw Refused(errorDescription: "Falta a função " + name) }
        return Function(i, c.bits, name)
    }
}
private final class Pipeline: MTLRenderPipelineState {
    let vertex, fragment: Function?, blend: MTLRenderPipelineColorAttachmentDescriptor, cuts: Bool
    init(_ d: MTLRenderPipelineDescriptor) { (vertex, fragment, blend, cuts) = (d.vertexFunction as? Function, d.fragmentFunction as? Function, d.colorAttachments[0], d.isAlphaToCoverageEnabled) }
}
private final class DepthTest: MTLDepthStencilState { let compare: Int32, writes: Bool; init(_ d: MTLDepthStencilDescriptor) { (compare, writes) = (d.depthCompareFunction.rawValue, d.isDepthWriteEnabled) } }

private final class Encoder: MTLRenderCommandEncoder {
    var label: String?
    private var drawer = ""
    private var made: [(who: Preview.Drawer, triangles: Int, solid: Bool)] = []
    private var d = SoftDraw(), kept: [AnyObject] = [], seen: SoftPicture?, resolve: [(from: SoftPicture, to: SoftPicture)] = []
    init(_ pass: MTLRenderPassDescriptor) {
        d.vertexFunction = -1; d.fragmentFunction = -1; d.compare = MTLCompareFunction.always.rawValue; d.clockwise = 1
        if let color = pass.colorAttachments[0], let t = color.texture as? SoftPicture {
            d.color = t.card; kept.append(t); seen = t
            if color.loadAction == .clear, Preview.draws { let c = color.clearColor; soft_clear(t.card, Int32(color.slice), Float(c.red), Float(c.green), Float(c.blue), Float(c.alpha)) }
            if let to = color.resolveTexture as? SoftPicture { resolve.append((t, to)) }
        }
        if let depth = pass.depthAttachment, let t = depth.texture as? SoftPicture {
            d.depth = t.card; d.depthSlice = Int32(depth.slice); kept.append(t)
            if depth.loadAction == .clear, Preview.draws { soft_clear(t.card, Int32(depth.slice), Float(depth.clearDepth), 0, 0, 0) }
            if let to = depth.resolveTexture as? SoftPicture { resolve.append((t, to)) }
        }
    }
    // While nothing is drawn the encoder does nothing, so that the times are those of the app.
    func setRenderPipelineState(_ s: MTLRenderPipelineState) {
        guard Preview.draws || Preview.counts else { return }
        let p = s as! Pipeline
        drawer = p.vertex?.name ?? ""
        d.vertexFunction = p.vertex?.at ?? -1; d.fragmentFunction = p.fragment?.at ?? -1; d.constants = p.fragment?.bits ?? 0
        d.blends = p.blend.isBlendingEnabled ? 1 : 0; d.source = p.blend.sourceRGBBlendFactor.rawValue; d.target = p.blend.destinationRGBBlendFactor.rawValue
        d.sourceAlpha = p.blend.sourceAlphaBlendFactor.rawValue; d.targetAlpha = p.blend.destinationAlphaBlendFactor.rawValue; d.cutsByAlpha = p.cuts ? 1 : 0
    }
    func setDepthStencilState(_ s: MTLDepthStencilState?) { let t = s as? DepthTest; d.compare = t?.compare ?? MTLCompareFunction.always.rawValue; d.writesDepth = t?.writes == true ? 1 : 0 }
    func setDepthBias(_ b: Float, slopeScale: Float, clamp: Float) { (d.biasConstant, d.biasSlope, d.biasClamp) = (b, slopeScale, clamp) }
    private func put(_ p: UnsafeRawPointer?, _ i: Int, _ list: inout (UnsafeRawPointer?, UnsafeRawPointer?, UnsafeRawPointer?, UnsafeRawPointer?, UnsafeRawPointer?, UnsafeRawPointer?, UnsafeRawPointer?, UnsafeRawPointer?, UnsafeRawPointer?, UnsafeRawPointer?, UnsafeRawPointer?, UnsafeRawPointer?, UnsafeRawPointer?, UnsafeRawPointer?, UnsafeRawPointer?, UnsafeRawPointer?)) {
        withUnsafeMutableBytes(of: &list) { $0.bindMemory(to: UnsafeRawPointer?.self)[i] = p }
    }
    private func copy(_ b: UnsafeRawPointer, _ n: Int) -> UnsafeRawPointer { let m = Memory(n); memcpy(m.bytes, b, n); kept.append(m); return UnsafeRawPointer(m.bytes) }
    func setVertexBuffer(_ b: MTLBuffer?, offset: Int, index: Int) { if Preview.draws { put(b.map { UnsafeRawPointer($0.contents() + offset) }, index, &d.vertexBuffers) } }
    func setFragmentBuffer(_ b: MTLBuffer?, offset: Int, index: Int) { if Preview.draws { put(b.map { UnsafeRawPointer($0.contents() + offset) }, index, &d.fragmentBuffers) } }
    func setVertexBytes(_ b: UnsafeRawPointer, length: Int, index: Int) { if Preview.draws { put(copy(b, length), index, &d.vertexBuffers) } }
    func setFragmentBytes(_ b: UnsafeRawPointer, length: Int, index: Int) {
        if label == "Olho", length == 16 { return adapt(b.loadUnaligned(as: SIMD4<Float>.self), index) }
        if Preview.draws { put(copy(b, length), index, &d.fragmentBuffers) }
    }
    /// The frames that were not drawn count too, as if they had seen what this one sees.
    private func adapt(_ pace: SIMD4<Float>, _ index: Int) {
        let left = (dark: Preview.remembered.dark * (1 - pace.x), bright: Preview.remembered.bright * (1 - pace.y))
        Preview.remembered = Preview.draws ? (1, 1) : left
        guard Preview.draws else { return }
        var whole = SIMD4<Float>(1 - left.dark, 1 - left.bright, pace.z, pace.w)
        put(copy(&whole, 16), index, &d.fragmentBuffers)
    }
    func setVertexTexture(_ t: MTLTexture?, index: Int) { guard Preview.draws else { return }; let card = (t as? SoftPicture)?.card; withUnsafeMutableBytes(of: &d.vertexTextures) { $0.bindMemory(to: UnsafePointer<SoftTexture>?.self)[index] = card.map { UnsafePointer($0) } } }
    func setFragmentTexture(_ t: MTLTexture?, index: Int) {
        // The app swaps the two memories of the eye in every frame, drawn or not: the last one that was seen goes along.
        if label == "Olho", index == 1, !Preview.draws, Preview.lap == nil, let was = t as? SoftPicture, let to = d.color { soft_copy(was.card, to) }
        guard Preview.draws else { return }
        let card = (t as? SoftPicture)?.card
        withUnsafeMutableBytes(of: &d.fragmentTextures) { $0.bindMemory(to: UnsafePointer<SoftTexture>?.self)[index] = card.map { UnsafePointer($0) } }
    }
    func setCullMode(_ m: MTLCullMode) { d.cull = m.rawValue }
    func setFrontFacing(_ w: MTLWinding) { d.clockwise = w == .clockwise ? 1 : 0 }
    func setViewport(_ v: MTLViewport) {}
    private func draw(_ count: Int, _ start: Int, _ instances: Int, _ indices: UnsafeRawPointer? = nil, wide: Bool = false, _ baseVertex: Int = 0, _ baseInstance: Int = 0) {
        if Preview.counts {
            let who = Preview.Drawer(pass: label ?? "", function: drawer, shown: Preview.shown), was = Preview.tally[who] ?? (0, 0)
            Preview.tally[who] = (was.calls + 1, was.triangles + count / 3 * instances)
            if Preview.draws, d.depth != nil { if made.isEmpty { soft_watch(d.depth.pointee.width, d.depth.pointee.height) }; made.append((who, count / 3 * instances, d.writesDepth == 1)) }
            Preview.shown = ""
        }
        guard Preview.draws else { return }
        (d.count, d.start, d.instances, d.indices, d.wideIndices, d.baseVertex, d.baseInstance) = (Int32(count), Int32(start), Int32(instances), indices, wide ? 1 : 0, Int32(baseVertex), Int32(baseInstance))
        soft_draw(&d)
    }
    func drawPrimitives(type: MTLPrimitiveType, vertexStart: Int, vertexCount: Int) { precondition(type == .triangle); draw(vertexCount, vertexStart, 1) }
    func drawPrimitives(type: MTLPrimitiveType, vertexStart: Int, vertexCount: Int, instanceCount: Int) { precondition(type == .triangle); draw(vertexCount, vertexStart, instanceCount) }
    func drawIndexedPrimitives(type: MTLPrimitiveType, indexCount: Int, indexType: MTLIndexType, indexBuffer: MTLBuffer, indexBufferOffset: Int, instanceCount: Int) {
        drawIndexedPrimitives(type: type, indexCount: indexCount, indexType: indexType, indexBuffer: indexBuffer, indexBufferOffset: indexBufferOffset, instanceCount: instanceCount, baseVertex: 0, baseInstance: 0)
    }
    func drawIndexedPrimitives(type: MTLPrimitiveType, indexCount: Int, indexType: MTLIndexType, indexBuffer: MTLBuffer, indexBufferOffset: Int, instanceCount: Int, baseVertex: Int, baseInstance: Int) {
        precondition(type == .triangle)
        draw(indexCount, 0, instanceCount, UnsafeRawPointer(indexBuffer.contents() + indexBufferOffset), wide: indexType == .uint32, baseVertex, baseInstance)
    }
    func endEncoding() {
        if !made.isEmpty {
            var points = [Int32](repeating: 0, count: made.count)
            soft_shown(&points, Int32(made.count))
            for (i, m) in made.enumerated() where m.solid && points[i] == 0 { let was = Preview.vain[m.who] ?? (0, 0); Preview.vain[m.who] = (was.calls + 1, was.triangles + m.triangles) }
            made = []; soft_watch(0, 0)
        }
        if Preview.draws { for r in resolve { soft_copy(r.from.card, r.to.card) } }
        // -passe NAME keeps the picture of the pass with that label, as 16-bit floats, to see what a mirror saw.
        if Preview.draws, let seen, let label, label == Preview.pass.name { try? seen.bytes.write(to: URL(fileURLWithPath: Preview.pass.path + "-\(seen.width)x\(seen.height).passe")) }
        kept.removeAll()
        Preview.lap?(label ?? "")
    }
}
private final class Blit: MTLBlitCommandEncoder { func generateMipmaps(for t: MTLTexture) { soft_texture_mipmaps((t as! SoftPicture).card) }; func endEncoding() {} }
private final class Commands: MTLCommandBuffer {
    let error: Error? = nil, gpuStartTime = 0.0, gpuEndTime = 0.0
    private var after: [@Sendable (MTLCommandBuffer) -> Void] = []
    func makeRenderCommandEncoder(descriptor: MTLRenderPassDescriptor) -> MTLRenderCommandEncoder? { Preview.lap?("preparo"); return Encoder(descriptor) }
    func makeBlitCommandEncoder() -> MTLBlitCommandEncoder? { Blit() }
    func addCompletedHandler(_ f: @escaping @Sendable (MTLCommandBuffer) -> Void) { after.append(f) }
    func present(_ d: MTLDrawable) {}
    func commit() { after.forEach { $0(self) }; Preview.lap?("envio") }
    func waitUntilCompleted() {}
}
private final class Queue: MTLCommandQueue { func makeCommandBuffer() -> MTLCommandBuffer? { Preview.lap?("jogo"); return Commands() } }
private final class Card: MTLDevice {
    func makeCommandQueue() -> MTLCommandQueue? { Queue() }
    func makeDefaultLibrary() -> MTLLibrary? { Library() }
    func makeBuffer(length: Int, options: MTLResourceOptions) -> MTLBuffer? { Memory(length) }
    func makeBuffer(bytes: UnsafeRawPointer, length: Int, options: MTLResourceOptions) -> MTLBuffer? { let m = Memory(length); memcpy(m.bytes, bytes, length); return m }
    func makeTexture(descriptor: MTLTextureDescriptor) -> MTLTexture? { SoftPicture(descriptor) }
    func makeRenderPipelineState(descriptor: MTLRenderPipelineDescriptor) throws -> MTLRenderPipelineState {
        guard descriptor.vertexFunction != nil else { throw Refused(errorDescription: "Falta a função dos vértices de " + (descriptor.label ?? "")) }
        return Pipeline(descriptor)
    }
    func makeDepthStencilState(descriptor: MTLDepthStencilDescriptor) -> MTLDepthStencilState? { DepthTest(descriptor) }
}
public func MTLCreateSystemDefaultDevice() -> MTLDevice? { Card() }
public struct MTLGPUFamily: RawRepresentable { public let rawValue: Int; public init?(rawValue: Int) { self.rawValue = rawValue }; public static let apple2 = MTLGPUFamily(rawValue: 1002)!, apple3 = MTLGPUFamily(rawValue: 1003)! }
extension MTLDevice { public func supportsFamily(_ f: MTLGPUFamily) -> Bool { true } }

@MainActor public protocol MTKViewDelegate: AnyObject { func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize); func draw(in view: MTKView) }
private final class Sheet: CAMetalDrawable { let texture: MTLTexture; init(_ t: MTLTexture) { texture = t } }
@MainActor public class MTKView { public init() {}
    public var device: MTLDevice?, colorPixelFormat = MTLPixelFormat.bgra8Unorm, depthStencilPixelFormat = MTLPixelFormat.invalid, framebufferOnly = true
    public weak var delegate: MTKViewDelegate?; public var preferredFramesPerSecond = 60
    public var drawableSize = CGSize.zero { didSet { sheet = nil } }
    private var sheet: Sheet?
    public var currentDrawable: CAMetalDrawable? {
        if sheet == nil { sheet = Sheet(SoftPicture(.texture2DDescriptor(pixelFormat: colorPixelFormat, width: Int(drawableSize.width), height: Int(drawableSize.height), mipmapped: false))) }
        return sheet
    } }

// MARK: Accelerate, ImageIO, CryptoKit

public typealias CFData = NSData
/// Decoded before by `previa.sh`: this toolchain opens no WebP.
public final class CGImageSource { let data: Data; init(_ d: Data) { data = d } }
public final class CGImage { let width, height: Int, pixels: Data; init(_ w: Int, _ h: Int, _ p: Data) { (width, height, pixels) = (w, h, p) } }
public func CGImageSourceCreateWithData(_ d: CFData, _ o: [String: Any]?) -> CGImageSource? { CGImageSource(d as Data) }
public func CGImageSourceCreateImageAtIndex(_ s: CGImageSource, _ i: Int, _ o: [String: Any]?) -> CGImage? {
    let name = Preview.pictures + "/" + SHA256.hash(data: s.data).prefix(8).map { String(format: "%02x", $0) }.joined()
    // A disk that others keep busy may refuse a file that is there. Only one that is not there has to be decoded.
    var read = try? Data(contentsOf: URL(fileURLWithPath: name + ".rgba"))
    for _ in 0..<5 where read == nil && FileManager.default.fileExists(atPath: name + ".rgba") { usleep(400_000); read = try? Data(contentsOf: URL(fileURLWithPath: name + ".rgba")) }
    guard let file = read else {
        try? s.data.write(to: URL(fileURLWithPath: name + ".original"))
        Preview.missing += 1
        return CGImage(1, 1, Data([200, 0, 200, 255]))
    }
    let w = file.withUnsafeBytes { Int($0.loadUnaligned(as: UInt32.self)) }, h = file.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset: 4, as: UInt32.self)) }
    return CGImage(w, h, file.subdata(in: 8..<file.count))
}
public final class CGColorSpace { public static let sRGB = "s"; public init?(name: String) {} }
public struct CGBitmapInfo { public init(rawValue: UInt32) {} }
public enum CGImageAlphaInfo: UInt32 { case last }
public struct vImage_CGImageFormat { public init?(bitsPerComponent: Int, bitsPerPixel: Int, colorSpace: CGColorSpace, bitmapInfo: CGBitmapInfo) {} }
public typealias vImage_Flags = UInt32; public typealias vImage_Error = Int; public typealias vImagePixelCount = UInt
public struct vImage_Buffer { public var data: UnsafeMutableRawPointer!, height: UInt = 0, width: UInt = 0, rowBytes = 0; public init() {}
    public init(data: UnsafeMutableRawPointer!, height: UInt, width: UInt, rowBytes: Int) { (self.data, self.height, self.width, self.rowBytes) = (data, height, width, rowBytes) } }
public let kvImageNoFlags = 0, kvImageNoError = 0, kvImageHighQualityResampling = 32
public func vImageBuffer_InitWithCGImage(_ b: UnsafeMutablePointer<vImage_Buffer>, _ f: UnsafeMutablePointer<vImage_CGImageFormat>, _ c: UnsafePointer<CGFloat>?, _ i: CGImage, _ g: vImage_Flags) -> vImage_Error {
    let p = malloc(i.pixels.count)!
    i.pixels.copyBytes(to: p.assumingMemoryBound(to: UInt8.self), count: i.pixels.count)
    b.pointee = vImage_Buffer(data: p, height: UInt(i.height), width: UInt(i.width), rowBytes: i.width * 4)
    return 0
}
/// The mean of the pixels that each new one covers, or a mix of the nearest when it grows.
public func vImageScale_ARGB8888(_ a: UnsafePointer<vImage_Buffer>, _ b: UnsafePointer<vImage_Buffer>, _ t: UnsafeMutableRawPointer?, _ f: vImage_Flags) -> vImage_Error {
    let from = a.pointee, to = b.pointee, w = Int(from.width), h = Int(from.height), nw = Int(to.width), nh = Int(to.height)
    let s = from.data.assumingMemoryBound(to: UInt8.self), d = to.data.assumingMemoryBound(to: UInt8.self)
    if w == nw && h == nh { memcpy(d, s, w * h * 4); return 0 }
    for y in 0..<nh { for x in 0..<nw {
        var sum = (0.0, 0.0, 0.0, 0.0), n = 0.0
        let x0 = x * w / nw, x1 = max(x0 + 1, (x + 1) * w / nw), y0 = y * h / nh, y1 = max(y0 + 1, (y + 1) * h / nh)
        for j in y0..<min(y1, h) { for i in x0..<min(x1, w) { let p = s + (j * w + i) * 4; sum.0 += Double(p[0]); sum.1 += Double(p[1]); sum.2 += Double(p[2]); sum.3 += Double(p[3]); n += 1 } }
        let o = d + (y * nw + x) * 4
        o[0] = UInt8(sum.0 / n + 0.5); o[1] = UInt8(sum.1 / n + 0.5); o[2] = UInt8(sum.2 / n + 0.5); o[3] = UInt8(sum.3 / n + 0.5)
    } }
    return 0
}
public func vImageConvert_PlanarFtoPlanar16F(_ a: UnsafePointer<vImage_Buffer>, _ b: UnsafePointer<vImage_Buffer>, _ f: vImage_Flags) -> vImage_Error {
    let n = Int(a.pointee.width * a.pointee.height), s = a.pointee.data.assumingMemoryBound(to: Float.self), d = b.pointee.data.assumingMemoryBound(to: UInt16.self)
    for i in 0..<n { d[i] = Float16(s[i]).bitPattern }
    return 0
}
public func soft_bias(_ b: Float) { soft_level_bias(b) }
public enum SHA256 { public static func hash(data: Data) -> [UInt8] {
    var out = [UInt8](repeating: 0, count: 32)
    data.withUnsafeBytes { soft_sha256($0.baseAddress, $0.count, &out) }
    return out
} }
public extension NSData { enum CompressionAlgorithm { case zlib }
    func decompressed(using: CompressionAlgorithm) throws -> NSData {
        var room = length * 4 + 1024
        while true {
            var out = Data(count: room)
            let n = out.withUnsafeMutableBytes { soft_inflate(bytes, length, $0.baseAddress, room) }
            if n >= 0 { return out.prefix(n) as NSData }
            if n == -1 { throw Refused(errorDescription: "Um arquivo comprimido não abriu.") }
            room *= 2
        }
    } }
public extension ProcessInfo { enum ThermalState: Int { case nominal, fair, serious, critical }; var thermalState: ThermalState { .nominal }; var isLowPowerModeEnabled: Bool { false }; static let thermalStateDidChangeNotification = Notification.Name("t") }
public struct MTLCommandBufferError: Error { public enum Code { case notPermitted, outOfMemory }; public var code: Code }

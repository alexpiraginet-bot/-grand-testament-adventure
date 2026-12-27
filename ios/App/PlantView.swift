import Foundation
import GTACore
import Metal

/// The reeds of the lake, the wheat, the vegetables of the plots and the vines (GTACore/Fair/Plantings.swift). The processor keeps one
/// place for each plant and names the beds in view; `plantedVertex` grows the leaves there and the wind moves them.
struct PlantView {
    enum Stage { case scene, mirror, shadow }

    /// The same as `Planted` in Shaders.metal.
    private struct Form {
        /// Leaves of a plant, their least and further length, half of their width.
        var form: SIMD4<Float>
        /// How far from the middle they start, how high they may start, the least of that, and where the last plant is drawn.
        var body: SIMD4<Float>
        /// How far they lean out, how much they hang, how the wind takes them, and 1 for broad leaves that lie flat.
        var bend: SIMD4<Float>
        /// Colour at the root and the share of stalks with a head; colour at the tip and how much of it is dry; colour of the head and its width.
        var root, tip, head: SIMD4<Float>
        /// How round the plant is on top, how many of its pieces are blossoms, their size, and how many stems carry them; their colour, and how long the leaves without one are.
        var crown: SIMD4<Float> = .zero, bloom: SIMD4<Float> = .zero
    }

    private static let blade = 9
    private let scene, mirror, shadow, wild, wildShadow: MTLRenderPipelineState
    private let plants: MTLBuffer?, beds: [PlantBed], forms: [Form], detail: Double

    init(_ make: PipelineMaker, _ settings: QualitySettings, _ made: (plants: [SIMD4<Float>], beds: [PlantBed]), device: MTLDevice) throws {
        scene = try make.scene("plantedVertex", "meadowFragment")
        mirror = try make.mirror("plantedVertex", "meadowFragment")
        shadow = try make.shadow("plantedShadow")
        wild = try make.scene("wildVertex", "meadowFragment")
        wildShadow = try make.shadow("wildShadow")
        plants = made.plants.isEmpty ? nil : device.makeBuffer(bytes: made.plants, length: made.plants.count * MemoryLayout<SIMD4<Float>>.stride, options: .storageModeShared)
        (beds, detail) = (made.beds, settings.detail)
        let far = Float(settings.detail)
        forms = PlantBed.Kind.allCases.map { kind in
            switch kind {
            case .reed: return Form(form: [13, 1.0, 1.35, 0.0125], body: [0.2, 0, 0, 170 * far], bend: [0.2, 0.2, 0.34, 0], root: [0.060, 0.074, 0.022, 0.2], tip: [0.170, 0.186, 0.064, 0.24], head: [0.235, 0.165, 0.098, 2.3])
            case .wheat: return Form(form: [8, 0.5, 0.42, 0.0045], body: [0.17, 0, 0, 120 * far], bend: [0.16, 0.13, 0.5, 0], root: [0.150, 0.116, 0.036, 0.62], tip: [0.290, 0.212, 0.070, 0.35], head: [0.345, 0.232, 0.080, 1.7])
            case .leek: return Form(form: [10, 0.24, 0.27, 0.0105], body: [0.035, 0, 0, 62 * far], bend: [0.34, 0.34, 0.4, 0], root: [0.130, 0.165, 0.080, 0], tip: [0.075, 0.150, 0.062, 0.04], head: [0, 0, 0, 1])
            case .bean: return Form(form: [18, 0.095, 0.085, 0.043], body: [0.09, 0.3, 0.03, 62 * far], bend: [0.85, 0.42, 0.3, 1], root: [0.050, 0.098, 0.022, 0], tip: [0.098, 0.170, 0.040, 0.05], head: [0, 0, 0, 1])
            case .vine: return Form(form: [34, 0.09, 0.09, 0.062], body: [0.3, 0.92, 0.26, 105 * far], bend: [0.7, 0.75, 0.26, 1], root: [0.062, 0.108, 0.024, 0], tip: [0.135, 0.190, 0.046, 0.08], head: [0, 0, 0, 1])
            // Thorny burnet: a low cushion of fine twigs with small leaves and red fruit.
            case .thorn: return Form(form: [70, 0.10, 0.12, 0.0056], body: [0.46, 0.34, 0.01, 150 * far], bend: [0.75, 0.16, 0.10, 0], root: [0.074, 0.056, 0.030, 0], tip: [0.118, 0.138, 0.050, 0.3], head: [0, 0, 0, 1],
                                     crown: [0.94, 14, 0.008, 40], bloom: [0.230, 0.040, 0.022, 1])
            // Mustard, as tall as a man's waist or his chest, with yellow clusters at the ends of its stems in spring.
            case .mustard: return Form(form: [92, 0.44, 0.52, 0.0034], body: [0.13, 0.05, 0, 170 * far], bend: [0.44, 0.10, 0.36, 0], root: [0.092, 0.122, 0.040, 0], tip: [0.142, 0.184, 0.046, 0.05], head: [0, 0, 0, 1],
                                       crown: [0, 52, 0.0105, 13], bloom: [0.700, 0.520, 0.030, 0.42])
            }
        }
    }

    /// One call for each kind and each step of the distance: the places of the beds in view are written one after the other into `lists`.
    func draw(_ e: MTLRenderCommandEncoder, _ stage: Stage, eye: Float3, lists: Strainer, visible: (Bulk) -> Bool) {
        guard let plants else { return }
        var seen = [[Range<Int>]](repeating: [], count: forms.count * 3)
        for bed in beds {
            let d = bed.center - eye, away = Double(GTACore.dot(d, d).squareRoot() - bed.radius), end = Double(forms[bed.kind.rawValue].body.w)
            // Low leaves throw no shadow that a texel could show.
            let limit = stage == .scene ? end : stage == .mirror ? min(end, 90) : bed.kind.isTall ? 46 * detail : 0
            guard away < limit, visible(Bulk(bed.center, bed.radius)) else { continue }
            // Fewer and broader leaves with the distance, and then fewer plants.
            let step = stage == .shadow ? max(1, away < 14 * detail ? 0 : 1) : away < 13 * detail ? 0 : away < 38 * detail ? 1 : 2
            let k = bed.kind.rawValue * 3 + step, run = bed.first..<bed.first + (step == 2 ? (bed.count * 6 + 9) / 10 : bed.count)
            if let last = seen[k].last, last.upperBound == run.lowerBound { seen[k][seen[k].count - 1] = last.lowerBound..<run.upperBound } else { seen[k].append(run) }
        }
        if seen.allSatisfy(\.isEmpty) { return }
        e.setRenderPipelineState(stage == .scene ? scene : stage == .mirror ? mirror : shadow)
        e.setCullMode(.none)
        let stride = MemoryLayout<SIMD4<Float>>.stride
        for (k, runs) in seen.enumerated() where !runs.isEmpty {
            var own = thinned(forms[k / 3], k % 3)
            e.setVertexBytes(&own, length: MemoryLayout<Form>.stride, index: 0)
            func send(_ buffer: MTLBuffer, _ offset: Int, _ count: Int) {
                e.setVertexBuffer(buffer, offset: offset, index: 2)
                e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: Int(own.form.x) * Self.blade, instanceCount: count)
            }
            let count = runs.reduce(0) { $0 + $1.count }
            if runs.count > 1, let room = lists.take(count * stride, leaving: Strainer.room / 2) {
                var at = room.to
                for r in runs {
                    memcpy(at, plants.contents() + r.lowerBound * stride, r.count * stride)
                    at += r.count * stride
                }
                send(room.buffer, room.offset, count)
            } else { for r in runs { send(plants, r.lowerBound * stride, r.count) } }
        }
        e.setCullMode(.back)
    }

    /// Fewer and broader leaves with the distance.
    private func thinned(_ form: Form, _ step: Int) -> Form {
        let share: Float = [1, 0.62, 0.42][step]
        var own = form
        own.form.x = max(3, (form.form.x * share).rounded())
        own.form.w *= [1, 1.45, 2.3][step]
        own.crown.y = (own.crown.y * share).rounded()
        own.crown.z *= [1, 1.3, 1.75][step]
        return own
    }

    /// Places of the grove of the region, and which of them hold rushes and which shrubs.
    struct Wild { let buffer: MTLBuffer, runs: [(isRush: Bool, tier: Int, run: Range<Int>)] }

    /// Rushes of the wet ground by the lake: thin stiff stems, some with a brown head.
    private var rush: Form {
        Form(form: [30, 0.42, 0.46, 0.0040], body: [0.17, 0, 0, 130 * Float(detail)], bend: [0.30, 0.20, 0.30, 0], root: [0.080, 0.094, 0.032, 0.22], tip: [0.156, 0.170, 0.060, 0.3], head: [0.150, 0.100, 0.052, 1.7])
    }

    /// The wild plants of the region, which come and go with its grove.
    func drawWild(_ e: MTLRenderCommandEncoder, _ stage: Stage, _ shrubs: Wild?) {
        guard let shrubs, stage != .mirror else { return }
        e.setRenderPipelineState(stage == .scene ? wild : wildShadow)
        e.setCullMode(.none)
        for (isRush, tier, run) in shrubs.runs where !run.isEmpty && (stage == .scene || tier == 0) {
            let step = min(2, stage == .shadow ? 1 : tier), kinds = (isRush ? [rush, rush] : [forms[PlantBed.Kind.thorn.rawValue], forms[PlantBed.Kind.mustard.rawValue]]).map { thinned($0, step) }
            kinds.withUnsafeBytes { e.setVertexBytes($0.baseAddress!, length: $0.count, index: 0) }
            e.setVertexBuffer(shrubs.buffer, offset: run.lowerBound * MemoryLayout<CoverInstance>.stride, index: 2)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: Int(max(kinds[0].form.x, kinds[1].form.x)) * Self.blade, instanceCount: run.count)
        }
        e.setCullMode(.back)
    }
}

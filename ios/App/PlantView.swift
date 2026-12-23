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
    }

    private static let blade = 9
    private let scene, mirror, shadow: MTLRenderPipelineState
    private let plants: MTLBuffer?, beds: [PlantBed], forms: [Form], detail: Double

    init(_ make: PipelineMaker, _ settings: QualitySettings, _ made: (plants: [SIMD4<Float>], beds: [PlantBed]), device: MTLDevice) throws {
        scene = try make.scene("plantedVertex", "meadowFragment")
        mirror = try make.mirror("plantedVertex", "meadowFragment")
        shadow = try make.shadow("plantedShadow")
        plants = made.plants.isEmpty ? nil : device.makeBuffer(bytes: made.plants, length: made.plants.count * MemoryLayout<SIMD4<Float>>.stride, options: .storageModeShared)
        (beds, detail) = (made.beds, settings.detail)
        let far = Float(settings.detail)
        forms = PlantBed.Kind.allCases.map { kind in
            switch kind {
            case .reed: return Form(form: [13, 1.0, 1.35, 0.0125], body: [0.2, 0, 0, 170 * far], bend: [0.2, 0.2, 0.34, 0], root: [0.060, 0.074, 0.022, 0.2], tip: [0.170, 0.186, 0.064, 0.24], head: [0.235, 0.165, 0.098, 2.7])
            case .wheat: return Form(form: [8, 0.5, 0.42, 0.0045], body: [0.17, 0, 0, 120 * far], bend: [0.16, 0.13, 0.5, 0], root: [0.150, 0.116, 0.036, 0.62], tip: [0.290, 0.212, 0.070, 0.35], head: [0.345, 0.232, 0.080, 2.8])
            case .leek: return Form(form: [10, 0.24, 0.27, 0.0105], body: [0.035, 0, 0, 62 * far], bend: [0.34, 0.34, 0.4, 0], root: [0.130, 0.165, 0.080, 0], tip: [0.075, 0.150, 0.062, 0.04], head: [0, 0, 0, 1])
            case .bean: return Form(form: [18, 0.095, 0.085, 0.043], body: [0.09, 0.3, 0.03, 62 * far], bend: [0.85, 0.42, 0.3, 1], root: [0.050, 0.098, 0.022, 0], tip: [0.098, 0.170, 0.040, 0.05], head: [0, 0, 0, 1])
            case .vine: return Form(form: [34, 0.09, 0.09, 0.062], body: [0.3, 0.92, 0.26, 105 * far], bend: [0.7, 0.75, 0.26, 1], root: [0.062, 0.108, 0.024, 0], tip: [0.135, 0.190, 0.046, 0.08], head: [0, 0, 0, 1])
            }
        }
    }

    func draw(_ e: MTLRenderCommandEncoder, _ stage: Stage, eye: Float3, visible: (Float3, Float) -> Bool) {
        guard let plants else { return }
        var isBound = false
        for bed in beds {
            let d = bed.center - eye, away = Double(GTACore.dot(d, d).squareRoot() - bed.radius), full = forms[bed.kind.rawValue], end = Double(full.body.w)
            // Low leaves throw no shadow that a texel could show.
            let limit = stage == .scene ? end : stage == .mirror ? min(end, 90) : bed.kind == .reed || bed.kind == .vine ? 46 * detail : 0
            guard away < limit, visible(bed.center, bed.radius) else { continue }
            if !isBound {
                e.setRenderPipelineState(stage == .scene ? scene : stage == .mirror ? mirror : shadow)
                e.setCullMode(.none)
                isBound = true
            }
            // Fewer and broader leaves with the distance, and then fewer plants.
            let step = stage == .shadow ? max(1, away < 14 * detail ? 0 : 1) : away < 13 * detail ? 0 : away < 38 * detail ? 1 : 2
            let share: Float = [1, 0.62, 0.42][step], blades = max(3, (full.form.x * share).rounded())
            var own = full
            own.form.x = blades
            own.form.w *= [1, 1.45, 2.3][step]
            e.setVertexBytes(&own, length: MemoryLayout<Form>.stride, index: 0)
            e.setVertexBuffer(plants, offset: bed.first * MemoryLayout<SIMD4<Float>>.stride, index: 2)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: Int(blades) * Self.blade, instanceCount: step == 2 ? (bed.count * 6 + 9) / 10 : bed.count)
        }
        if isBound { e.setCullMode(.back) }
    }
}

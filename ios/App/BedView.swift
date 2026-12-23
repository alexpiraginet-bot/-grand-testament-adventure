import GTACore
import Metal

/// The blanket of his bed: folded by day, and shaped by his body while it covers him.
@MainActor final class BedView {
    private let cover: BedCover, device: MTLDevice
    private var shown: Double?

    init?(_ house: Dwelling?, hero: SkinnedModel?, device: MTLDevice) {
        guard let house else { return nil }
        (cover, self.device) = (BedCover(house, hero), device)
    }

    /// Nil while the blanket keeps its shape.
    func update(_ s: FrameState) -> HouseAssets.Mesh? {
        let now = s.bed?.cover ?? 0, isBreathing = now > 0 && s.bed?.isUnderTheSky != true
        if now == shown && !isBreathing { return nil }
        shown = now
        let at = Float3(Float(s.hero.position.x), Float(s.hero.position.y), Float(s.hero.position.z))
        let place = Mat4.translation(at) * Mat4.rotationY(-Float(s.hero.heading))
        return HouseAssets.Mesh(now > 0 ? cover.mesh(now, joints: s.hero.joints, place: place) : cover.mesh(0), device)
    }
}

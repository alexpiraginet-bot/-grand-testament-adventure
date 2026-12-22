// The grain on the ground and the bowl of water, placed for the renderer. The shapes come from ios/tools/cenario/animais.mjs.
import Foundation

public struct AnimalFoodShapes {
    private let grain, bowl, water: Int

    public init(_ s: SceneryFile) throws {
        func find(_ name: String) throws -> Int {
            guard let i = s.chunks.firstIndex(where: { $0.isPlaced && $0.name == "Bicho / " + name }) else { throw SceneryError.damaged("Bicho / " + name) }
            return i
        }
        (grain, bowl, water) = (try find("Trigo"), try find("Vasilha"), try find("Água"))
    }

    public func drawn(_ animals: [AnimalPicture], limit: Int) -> (instances: [SceneryInstance], runs: [LoosePieces.Run]) {
        var lists: [Int: [SceneryInstance]] = [:]
        for a in animals {
            guard let food = a.food else { continue }
            for g in food.grains { lists[grain, default: []].append(Self.instance(a.place * g.place, tone: g.tone)) }
            if let b = food.bowl {
                lists[bowl, default: []].append(Self.instance(a.place * Mat4.translation(b.at)))
                lists[water, default: []].append(Self.instance(a.place * Mat4.translation(b.at + Float3(0, b.water, 0))))
            }
        }
        return LoosePieces.runs(lists, limit: limit)
    }

    /// Only for turns with one size for the three axes.
    static func instance(_ m: Mat4, tone: Float = 1) -> SceneryInstance {
        func axis(_ c: Float4) -> Double3 { Double3(Double(c.x), Double(c.y), Double(c.z)) }
        let x = axis(m.c0), y = axis(m.c1), z = axis(m.c2), size = x.length
        var i = SceneryInstance(at: Point3(x: Double(m.c3.x), y: Double(m.c3.y), z: Double(m.c3.z)), Rotation3(right: x / size, up: y / size, back: z / size),
                                scale: Float3(1, 1, 1) * Float(size))
        let grey = UInt32((max(0, min(1, tone)).squareRoot() * 255).rounded())
        i.color = grey | grey << 8 | grey << 16
        return i
    }
}

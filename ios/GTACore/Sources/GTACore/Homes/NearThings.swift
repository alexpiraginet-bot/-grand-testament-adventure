/// Of things that stand still, those that he can reach soon: their full shape is worth its memory.
public struct NearThings: Sendable {
    private let places: [Vec2]
    /// A thing is held from the first distance on, and forgotten beyond the second.
    public let near, far: Double
    public private(set) var held = Set<Int>()

    public init(_ places: [Vec2], near: Double, far: Double) { (self.places, self.near, self.far) = (places, near, far) }

    /// What to make now, the nearest first, and what to forget.
    public mutating func update(_ p: Vec2) -> (new: [Int], old: [Int]) {
        var new: [(Double, Int)] = [], old: [Int] = []
        for (i, at) in places.enumerated() {
            let d = distance(at, p)
            if held.contains(i) { if d > far { held.remove(i); old.append(i) } } else if d < near { held.insert(i); new.append((d, i)) }
        }
        return (new.sorted { $0 < $1 }.map(\.1), old)
    }
}

// Port of src/dwelling-plan.ts. Local metres, +Z towards the street.
import Foundation

public let wallThickness = 0.34
public let gateWidth = 1.54
public let gateHeight = 2.18
public let leafDepth = 0.085
public let leafWidth = gateWidth - 0.045
public let maxSwing = Double.pi / 2
public let stepRun = 0.29
public let stepWidth = 1.85

public struct Block: Equatable, Sendable {
    public var x, z, w, d, bottom, top: Double
}

public struct Opening: Equatable, Sendable {
    public enum Kind: String, Sendable { case window, gate, passage }
    public var kind: Kind
    public var x, z, width, bottom, top: Double
}

public struct Fixture: Equatable, Sendable {
    public enum Kind: String, Sendable { case grain, water, oven, mill, lamp, mat }
    public var kind: Kind
    public var x, z, radius, h: Double
}

public struct Dwelling: Sendable {
    public enum Style: String, Sendable { case court, portico, twin }
    public let id: Int
    public let plan: Building
    public let style: Style
    public let walls: [Block]
    public let roofs: [Block]
    public let posts: [Block]
    public let openings: [Opening]
    public let fixtures: [Fixture]
    public let gate: Opening
    public let partition: Double
    public let steps: [Block]
    /// Stairs outside, up to the terrace: given by `Dressing.dwellings`.
    public var stair: [Block] = []
    /// The one where Jesus lives (Home/HomeHouse.swift).
    public var isHis = false
    public var name: String { isHis ? HomeHouse.name : "Casa \(id + 1)" }
    /// A hole in the roof of the rear rooms, or the place where one was mended.
    public var hatch: RoofHatch? = nil
}

public func solid(_ b: Building, _ p: Block) -> Obstacle {
    let c = buildingPoint(b, p.x, p.z)
    return Obstacle(x: c.x, z: c.z, hx: p.w / 2, hz: p.d / 2, rot: b.rot, bottom: b.y + p.bottom, top: b.y + p.top)
}

public func doorPose(_ h: Dwelling, _ fraction: Double) -> Obstacle {
    let b = h.plan
    let hinge = buildingPoint(b, h.gate.x - gateWidth / 2 + 0.041, h.gate.z - wallThickness / 2 + 0.02)
    let rot = b.rot + fraction * maxSwing
    let c = buildingPoint(Frame(x: hinge.x, z: hinge.z, rot: rot), leafWidth / 2, 0)
    return Obstacle(x: c.x, z: c.z, hx: leafWidth / 2, hz: leafDepth / 2, rot: rot,
                    bottom: b.y + 0.018, top: b.y + gateHeight - 0.016)
}

private func frontage(_ t: Terrain, _ lot: Building, floor: Double, segments: Int) -> (rot: Double, x: Double) {
    var best = (rot: lot.rot, x: 0.0)
    var bestScore = Double.infinity
    for reverse in [false, true] {
        let rot = lot.rot + (reverse ? Double.pi : 0)
        let frame = Frame(x: lot.x, z: lot.z, rot: rot)
        for x in [0, -0.32, 0.32] {
            if abs(x) > lot.w / 2 - 2.18 { continue }
            let p = buildingPoint(frame, x, lot.d / 2 + 0.22)
            let rise = floor - renderedGroundHeight(t, p.x, p.z, segments: segments)
            let score = max(0.025, rise) + abs(x) * 0.15 + (reverse ? 0.25 : 0)
            if score < bestScore { best = (rot, x); bestScore = score }
            if x == 0 && !reverse && rise < 0.72 { return best }
        }
    }
    return best
}

public func planDwelling(_ t: Terrain, _ lot: Building, id: Int, segments: Int? = nil) -> Dwelling {
    let cells = segments ?? t.n - 1
    let wall = wallThickness
    let range = footprintHeightRange(t, lot, segments: cells, renderedOnly: true)
    let y = range.max + 0.045
    let front = frontage(t, lot, floor: y, segments: cells)
    var b = lot
    b.rot = front.rot
    b.y = y
    b.foundation = y - range.min + 0.12
    b.h = max(2.68, lot.h)
    let w = b.w / 2, d = b.d / 2
    let edge = w - wall, back = -d + wall / 2, street = d - wall / 2
    let style: Dwelling.Style = b.w >= 7.22 && id % 3 == 0 ? .twin : b.w >= 6.6 && id % 3 != 1 ? .portico : .court
    let split = style == .twin
    var walls: [Block] = [], roofs: [Block] = [], posts: [Block] = []
    var openings: [Opening] = [], fixtures: [Fixture] = [], steps: [Block] = []
    let partition = -d + min(3.22, max(2.34, b.d * 0.47))
    let outerH = min(b.h - 0.07, 2.43 + Double(id % 4) * 0.102)
    let gate = Opening(kind: .gate, x: front.x, z: street, width: gateWidth, bottom: 0, top: gateHeight)
    func passage(_ x: Double) -> Opening {
        Opening(kind: .passage, x: x, z: partition, width: 1.44, bottom: 0, top: 2.16)
    }
    func vent(_ x: Double, _ z: Double) -> Opening {
        Opening(kind: .window, x: x, z: z, width: 0.66 + Double(id % 3) * 0.065, bottom: 1.34, top: 1.99)
    }
    func row(_ z: Double, _ height: Double, _ cuts: [Opening], _ span: Double) {
        var from = -span
        func add(_ a: Double, _ c: Double, _ bottom: Double, _ top: Double) {
            if c - a > 0.001 && top - bottom > 0.001 {
                walls.append(Block(x: (a + c) / 2, z: z, w: c - a, d: wall, bottom: bottom, top: top))
            }
        }
        for cut in cuts.sorted(by: { $0.x < $1.x }) {
            let left = cut.x - cut.width / 2, right = cut.x + cut.width / 2
            add(from, left, 0, height)
            add(left, right, 0, cut.bottom)
            add(left, right, cut.top, height)
            openings.append(cut)
            from = right
        }
        add(from, span, 0, height)
    }
    let sign = id % 2 != 0 ? 1.0 : -1.0
    var windows: [Opening] = []
    if id % 5 != 1 { windows.append(vent(-sign * (w - 0.99), street)) }
    if id % 4 == 0 { windows.append(vent(sign * (w - 1.16), street)) }
    row(street, outerH, [gate] + windows, w)
    row(back, b.h, [vent(sign * b.w * 0.245, back)] + (split ? [vent(-sign * b.w * 0.245, back)] : []), w)
    row(partition, b.h, split ? [passage(-w * 0.5), passage(w * 0.5)] : [passage(front.x)], edge)
    let rearDepth = partition + d
    let porchDepth = b.d - rearDepth
    for side in [-1.0, 1.0] {
        let x = side * (w - wall / 2)
        walls.append(Block(x: x, z: (back + partition) / 2 + wall / 2, w: wall, d: rearDepth - wall / 2, bottom: 0, top: b.h))
        walls.append(Block(x: x, z: (partition + street) / 2, w: wall, d: porchDepth - 1.5 * wall, bottom: 0, top: outerH))
    }
    if split {
        walls.append(Block(x: 0, z: (partition + back) / 2, w: 0.27, d: rearDepth - 1.5 * wall, bottom: 0, top: b.h))
    }
    roofs.append(Block(x: 0, z: (partition - d) / 2 + 0.07, w: b.w + 0.13, d: rearDepth + 0.32, bottom: b.h, top: b.h + 0.21))
    if style != .court {
        let side = split ? -sign : sign
        let span = min(2.05, b.w * 0.237)
        roofs.append(Block(x: side * (w - span / 2), z: (partition + d) / 2 + 0.14, w: span + 0.04, d: porchDepth - 0.16,
                           bottom: outerH, top: outerH + 0.16))
        posts.append(Block(x: side * (w - span + 0.12), z: street - 0.27, w: 0.135, d: 0.135, bottom: 0, top: outerH))
    }
    let jobs: [Fixture.Kind] = [.mill, .oven, .water, .grain]
    let seconds: [Fixture.Kind] = [.grain, .water, .mill, .oven]
    func addWork(_ kind: Fixture.Kind, _ x: Double) {
        let size = kind == .oven ? (0.46, 1.04) : kind == .mill ? (0.36, 0.47) : (0.296, 0.76)
        fixtures.append(Fixture(kind: kind, x: x, z: d - 0.89, radius: size.0, h: size.1))
    }
    addWork(jobs[id % 4], sign * (w - 0.88))
    addWork(seconds[id % 4], -sign * (w - 0.88))
    fixtures.append(Fixture(kind: .lamp, x: sign * (w - 0.78), z: -d + 0.77, radius: 0.225, h: 0.86))
    fixtures.append(Fixture(kind: .mat, x: -sign * (w - 1.33), z: -d + rearDepth * 0.52, radius: 0, h: 0.04))

    // The original loop leaves n at 9 when no flight is gentle enough.
    var n = 1
    var rise = 0.0
    while n < 9 {
        let p = buildingPoint(b, front.x, d + stepRun * Double(n))
        rise = max(0, y - renderedGroundHeight(t, p.x, p.z, segments: cells))
        if rise / Double(n) <= 0.182 { break }
        n += 1
    }
    for i in 0..<n {
        steps.append(Block(x: front.x, z: d + stepRun * (Double(i) + 0.5), w: stepWidth, d: stepRun,
                           bottom: -b.foundation - 0.6, top: -rise * Double(i) / Double(n)))
    }
    return Dwelling(id: id, plan: b, style: style, walls: walls, roofs: roofs, posts: posts, openings: openings,
                    fixtures: fixtures, gate: gate, partition: partition, steps: steps)
}

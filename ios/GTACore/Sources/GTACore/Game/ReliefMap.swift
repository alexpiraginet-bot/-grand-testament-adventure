// The small map of the play: relief drawn like old paper, and the few numbers that the panel around it shows.
import Foundation

/// The picture is made once, from the same heights as the ground that he walks on. North is up.
public struct ReliefMap: Sendable {
    /// Metres across of the piece that is in sight.
    public static let window = 18000.0
    /// How many metres he can be from the middle before the piece in sight goes with him.
    static let calm = 0.3

    public let side: Int
    /// Metres across of the whole picture, with the village in the middle.
    public let metres: Double
    public let rgba: [UInt8]

    public init(_ terrain: Terrain, lanes: [(width: Double, points: [Vec2])] = [], side: Int? = nil) {
        // As fine as the heights of the wider land.
        let side = side ?? (terrain.wider != nil ? 1280 : 768)
        self.side = side
        metres = terrain.extent
        let sheet = Sheet(terrain, side: side, step: terrain.extent / Double(side))
        rgba = sheet.painted(roads: sheet.inked(lanes))
    }

    /// Middle of the piece in sight: the village, until he is far from it. It moves in steps, so that it is not drawn again at each pace.
    public static func middle(_ p: Vec2, extent: Double) -> Vec2 {
        let width = min(window, extent), free = calm * width, limit = max(0, (extent - width) / 2)
        func slide(_ v: Double) -> Double {
            let over = v > free ? v - free : v < -free ? v + free : 0
            return clamp((over / 240).rounded() * 240, -limit, limit)
        }
        return Vec2(slide(p.x), slide(p.z))
    }
}

/// Heights at the middle of each pixel, with one more on every side.
private struct Sheet {
    let side: Int, wide: Int, step: Double
    let h: [Double]
    /// The same land without its small bumps: what the light falls on.
    let soft: [Double]
    /// How much each place stands above what is around it.
    let relief: [Double]

    init(_ terrain: Terrain, side: Int, step: Double) {
        let wide = side + 2, half = terrain.extent / 2
        var h = [Double](repeating: 0, count: wide * wide)
        for j in 0..<wide {
            let z = clamp((Double(j) - 0.5) * step - half, -half, half)
            for i in 0..<wide {
                let x = clamp((Double(i) - 0.5) * step - half, -half, half)
                h[j * wide + i] = terrain.heightAt(x, z)
            }
        }
        let reach = max(2, Int((420 / step).rounded()))
        let around = Self.blurred(Self.blurred(h, wide, reach), wide, reach)
        (self.side, self.wide, self.step, self.h) = (side, wide, step, h)
        soft = Self.blurred(h, wide, 1)
        relief = zip(h, around).map { $0 - $1 }
    }

    /// Mean of a square, by running sums along the rows and then along the columns.
    private static func blurred(_ v: [Double], _ n: Int, _ r: Int) -> [Double] {
        func rows(_ v: [Double]) -> [Double] {
            var out = v
            for j in 0..<n {
                let row = j * n
                func at(_ i: Int) -> Double { v[row + min(n - 1, max(0, i))] }
                var sum = 0.0
                for i in -r...r { sum += at(i) }
                for i in 0..<n {
                    out[row + i] = sum / Double(2 * r + 1)
                    sum += at(i + r + 1) - at(i - r)
                }
            }
            return out
        }
        func turned(_ v: [Double]) -> [Double] {
            var out = v
            for j in 0..<n { for i in 0..<n { out[i * n + j] = v[j * n + i] } }
            return out
        }
        return turned(rows(turned(rows(v))))
    }

    /// Cover of the great roads, from 0 to 1. The lanes of the towns are too small for this scale.
    func inked(_ lanes: [(width: Double, points: [Vec2])]) -> [Float] {
        var out = [Float](repeating: 0, count: side * side)
        let half = step * Double(side) / 2, radius = max(46 / step, 0.8)
        for lane in lanes where lane.width >= 3 {
            for (a, b) in zip(lane.points, lane.points.dropFirst()) {
                let ax = (a.x + half) / step - 0.5, ay = (a.z + half) / step - 0.5
                let dx = (b.x - a.x) / step, dy = (b.z - a.z) / step
                let long = max(dx * dx + dy * dy, 1e-9), pad = radius + 1
                let left = max(0, Int(min(ax, ax + dx) - pad)), right = min(side - 1, Int(max(ax, ax + dx) + pad))
                let top = max(0, Int(min(ay, ay + dy) - pad)), bottom = min(side - 1, Int(max(ay, ay + dy) + pad))
                guard left <= right, top <= bottom else { continue }
                for j in top...bottom {
                    for i in left...right {
                        let x = Double(i) - ax, y = Double(j) - ay, u = clamp((x * dx + y * dy) / long)
                        let away = hypot(x - dx * u, y - dy * u)
                        let k = j * side + i
                        out[k] = max(out[k], Float(clamp(radius + 0.5 - away)))
                    }
                }
            }
        }
        return out
    }

    func painted(roads: [Float]) -> [UInt8] {
        typealias Ink = SIMD3<Double>
        let low = Ink(206, 187, 147), high = Ink(182, 159, 116), road = Ink(116, 74, 46)
        let deep = Ink(108, 139, 153), shallow = Ink(124, 155, 166), shore = Ink(50, 66, 73)
        // The sun of the maps: from the north west, not high. The hills are made taller so that they are read at this size.
        let tall = 3.2, sine = 0.66, cosine = (1 - sine * sine).squareRoot() * 0.5.squareRoot()
        var out = [UInt8](repeating: 255, count: side * side * 4)
        for j in 0..<side {
            for i in 0..<side {
                let k = (j + 1) * wide + i + 1, at = j * side + i
                let y = h[k], fall = hypot(h[k + 1] - h[k - 1], h[k + wide] - h[k - wide]) / 2
                // Part of the pixel under the water, from the height and the slope at the shore. The bed begins at 25 cm.
                let around = min(h[k - 1], h[k + 1], h[k - wide], h[k + wide])
                let water = y > 0 && around >= 0 ? 0 : clamp(0.5 - (y + 0.12) / max(fall, 0.24))
                var ink = Ink(repeating: 0)
                if water < 1 {
                    let ex = (soft[k + 1] - soft[k - 1]) / (2 * step) * tall, sz = (soft[k + wide] - soft[k - wide]) / (2 * step) * tall
                    let light = (sine + (ex + sz) * cosine) / (1 + ex * ex + sz * sz).squareRoot()
                    let tone = clamp(light / sine - 1, -0.62, 0.3), rise = clamp(relief[k] / 150, -1, 1)
                    ink = (low + (high - low) * clamp(y / 620)) * (1 + 0.56 * tone + 0.1 * rise)
                    ink += (road - ink) * (0.72 * Double(roads[at]))
                }
                if water > 0 {
                    // The bed goes down one metre in fourteen, so the depth tells how far the shore is.
                    let away = max(0, -y - 0.25) * 14
                    var lake = shallow + (deep - shallow) * clamp(away / 115)
                    lake += (shore - lake) * (0.7 * exp(-away / 55))
                    ink += (lake - ink) * water
                }
                let line = 1 - abs(2 * water - 1)
                ink += (shore - ink) * (0.85 * line)
                for c in 0..<3 { out[at * 4 + c] = UInt8(clamp(ink[c], 0, 255).rounded()) }
            }
        }
        return out
    }
}

/// Names on the small map.
public struct MapName: Equatable, Sendable {
    public enum Kind: Sendable { case town, land, water }
    public let text: String
    public let at: Vec2
    public let kind: Kind

    /// The village has its name only when he is away from it: until then his arrow stands there.
    /// `land` are the names of the wider land; with them come its towns.
    public static func all(near p: Vec2, land: [MapName] = []) -> [MapName] {
        var names = land + (land.isEmpty ? GalileeSite.all : GalileeSite.everywhere).map { MapName(text: $0.name, at: $0.square, kind: $0.id == "gennesaret" ? .land : .town) }
        names.append(MapName(text: "Mar da Galileia", at: Vec2(1405.4, 8150), kind: .water))
        if hypot(p.x, p.z) > 1600 { names.append(MapName(text: "Cafarnaum", at: Vec2(0, 0), kind: .town)) }
        return names
    }
}

/// Latitude and longitude of a place, by the projection of `public/world/galilee-r17.json`: Mercator, in true metres at Capernaum.
public struct Geography: Equatable, Sendable {
    public let latitude, longitude: Double
    private static let origin = (latitude: 32.881111, longitude: 35.575), radius = 6_378_137.0

    public init(_ p: Vec2) {
        let start = Self.origin.latitude * .pi / 180, scale = Self.radius * cos(start)
        let north = log(tan(.pi / 4 + start / 2)) - p.z / scale
        latitude = (2 * atan(exp(north)) - .pi / 2) * 180 / .pi
        longitude = Self.origin.longitude + p.x / scale * 180 / .pi
    }

    /// As the panel shows it: "≈ 32,88° N · 35,58° L".
    public var text: String {
        func number(_ v: Double) -> String { String(format: "%.2f", v).replacingOccurrences(of: ".", with: ",") }
        return "≈ \(number(latitude))° N · \(number(longitude))° L"
    }
}

/// Where the small map and what is beside it stand, in points of the safe area. The view and the test read the same numbers.
public struct PanelLayout: Equatable, Sendable {
    public struct Box: Equatable, Sendable {
        public let x, y, width, height: Double
        public func meets(_ b: Box) -> Bool { x < b.x + b.width && b.x < x + width && y < b.y + b.height && b.y < y + height }
    }
    public static let margin = 16.0, button = 82.0, gap = 14.0, small = 44.0, lift = 40.0
    /// From the bottom left corner of the safe area to the middle of the resting stick.
    public static let stick = (x: 88.0, y: 96.0)
    /// Progress under the map: the space above it and its own height.
    public static let bar = (space: 6.0, height: 5.0)
    public static let haste = 52.0, near = 8.0
    static let wordsWidth = 134.0, wordsHeight = 52.0

    public let width, height: Double
    /// The phone lies on its side: the map goes to the top, beside the menu, and leaves the bottom to the stick.
    public let isWide: Bool
    public let side: Double

    public init(width: Double, height: Double, isWide: Bool) {
        (self.width, self.height, self.isWide) = (width, height, isWide)
        side = isWide ? 104 : clamp(width - Self.margin * 2 - Self.button - 10 - Self.wordsWidth - 3, 96, 132).rounded(.down)
    }

    /// Upright: from the bottom of the safe area to the end of the progress bar, just above the ring of the stick.
    public var below: Double { Self.stick.y + Joystick.radius + 8 }
    /// On its side: from the right edge of the safe area to the map, with the menu and the pace of the journey between them.
    public var beside: Double { Self.margin + Self.small + Self.near + Self.haste + Self.near }
    /// The words stand above the foot of the map, clear of the button that changes the action.
    public var wordsLift: Double { isWide ? 0 : 28 }
    /// What the captions leave free at the bottom.
    public var reserve: Double { isWide ? 0 : below + Self.bar.height + Self.bar.space + side + 10 - Self.margin }
    public func reserve(isChoosing: Bool) -> Double { isChoosing && !isWide ? max(reserve, height - Self.margin - fan[5].y + Self.near) : reserve }
    /// Where the captions are read, under the first line: the menu or, on its side, the open fan.
    public func captions(isChoosing: Bool) -> Box {
        let x = Self.margin + (isWide ? Self.speechStart : 0), y = Self.margin + firstLine(isChoosing: isChoosing) + Self.near
        return Box(x: x, y: y, width: width - Self.margin - (isWide ? speechEnd : 0) - x, height: height - Self.margin - reserve(isChoosing: isChoosing) - y)
    }
    public func firstLine(isChoosing: Bool) -> Double { isChoosing && isWide ? fan[0].height : Self.small }
    public func bannerWidth(hasHaste: Bool) -> Double {
        if isWide { return min(330, width - Self.margin - beside - side - 10 - Self.wordsWidth - 12) }
        return width - Self.margin * 2 - Self.small - Self.near - (hasHaste ? Self.haste + Self.near : 0)
    }

    public var map: Box {
        isWide ? Box(x: width - beside - side, y: Self.margin, width: side, height: side)
            : Box(x: Self.margin, y: height - below - Self.bar.height - Self.bar.space - side, width: side, height: side)
    }
    public var progress: Box { Box(x: map.x, y: map.y + side + Self.bar.space, width: side, height: Self.bar.height) }
    public var words: Box {
        let x = isWide ? map.x - 10 - Self.wordsWidth : map.x + side + 10
        return Box(x: x, y: map.y + side - wordsLift - Self.wordsHeight, width: Self.wordsWidth, height: Self.wordsHeight)
    }
    /// The ring of the stick, the two round buttons, the one between them, the menu, the pace and the gestures.
    public var controls: [Box] {
        let right = width - Self.margin, foot = height - Self.margin - Self.lift, r = Joystick.radius
        let jump = Box(x: right - Self.button, y: foot - Self.button, width: Self.button, height: Self.button)
        let other = Box(x: right - 118, y: jump.y - Self.gap - Self.small, width: 118, height: Self.small)
        let action = Box(x: jump.x, y: other.y - Self.gap - Self.button, width: Self.button, height: Self.button)
        let menu = Box(x: right - Self.small, y: Self.margin, width: Self.small, height: Self.small)
        return [Box(x: Self.stick.x - r, y: height - Self.stick.y - r, width: 2 * r, height: 2 * r), jump, other, action, menu,
                Box(x: menu.x - Self.near - Self.haste, y: Self.margin, width: Self.haste, height: Self.small), gesture]
    }

    /// The button of the gestures, beside the one that jumps.
    public var gesture: Box {
        let size = 60.0
        return Box(x: width - Self.margin - Self.button - Self.gap - size, y: height - Self.margin - Self.lift - size, width: size, height: size)
    }
    /// Its fan, one place for each gesture. Upright it takes the place of the map in two rows, the first three nearest to the thumb. On its side
    /// it is one row at the top, up to the pace of the journey, and leaves the whole height below to the words.
    public var fan: [Box] {
        if isWide {
            let end = width - beside, size = min(72, ((end - Self.margin - Self.near * 5) / 6).rounded(.down)), start = end - size * 6 - Self.near * 5
            return (0..<6).map { Box(x: start + Double($0) * (size + Self.near), y: Self.margin, width: size, height: size) }
        }
        let end = width - Self.margin - 118 - Self.near, size = min(76, ((end - Self.margin - Self.near * 2) / 3).rounded(.down)), foot = height - Self.stick.y - Joystick.radius - Self.near
        return (0..<6).map { i in
            Box(x: Self.margin + Double(i % 3) * (size + Self.near), y: foot - size - Double(i / 3) * (size + Self.near), width: size, height: size)
        }
    }
    /// On its side the words stand between the stick and the buttons.
    public static let speechStart = 134.0
    public var speechEnd: Double { width - gesture.x - Self.margin + Self.near }
}

/// Open or shut. The map comes back where the fan was, under the finger that has just chosen: for a moment it takes the touch and does nothing.
public struct GestureFan: Equatable, Sendable {
    public static let pause = 0.6
    public private(set) var isOpen = false
    private var shutAt = -Double.infinity

    public init() {}
    /// Seconds on any clock that goes on.
    public mutating func toggle(at now: Double) { if isOpen { close(at: now) } else { isOpen = true } }
    public mutating func close(at now: Double) { if isOpen { (isOpen, shutAt) = (false, now) } }
    public func mapListens(at now: Double) -> Bool { !isOpen && now - shutAt >= Self.pause }
}

extension GameSimulation {
    /// Which of the four go with him, in the order of the passage. Without their bodies the mission alone tells it.
    public var disciples: [Bool] {
        world.episode.personagens.prefix(world.episode.counterTotal).map { person in
            guard missions.followers.contains(person.id) else { return false }
            guard let friend = calling?.friends.first(where: { $0.name.rawValue == person.id }) else { return true }
            return friend.duty == .coming || friend.duty == .following
        }
    }
}

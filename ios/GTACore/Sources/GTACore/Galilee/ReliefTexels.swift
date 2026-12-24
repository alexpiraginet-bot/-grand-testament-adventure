// The heights of the region and of the wider land for the shaders of the grass, of the water and of the ground.
import Foundation

public enum ReliefTexels {
    /// Metres below the lake where the count begins, metres of one step of height and of one step of the way to the water.
    static let floor = 60.0, rise = 0.025, inland = 1.6

    /// Height and way to the water in one number of 24 bits, which a 32-bit texel keeps whole. The half numbers used before left steps of
    /// half a metre on the mountains, and the grass hung over the ground.
    static func pack(_ height: Double, _ inland: Double) -> Float {
        let high = clamp(((height + Self.floor) / rise).rounded(), 0, 65535), far = clamp((inland / Self.inland).rounded(), 0, 255)
        return Float(high * 256 + far)
    }
    /// What `postAt` of Shaders.metal reads.
    static func unpack(_ v: Float) -> (height: Double, inland: Double) {
        let high = (Double(v) / 256).rounded(.down)
        return (high * rise - Self.floor, (Double(v) - high * 256) * inland)
    }

    /// `side` texels in a row. The first `side` rows are the region; as many of the wider land follow when it is there.
    public static func all(_ t: Terrain, _ meadow: Meadow) -> (side: Int, rows: Int, texels: [Float])? {
        guard let region = t.region, meadow.far.count == region.h.count else { return nil }
        var out: [Float] = []
        out.reserveCapacity(region.h.count * (t.wider == nil ? 1 : 2))
        for (h, d) in zip(region.h, meadow.far) { out.append(pack(Double(h), Double(d))) }
        if let wider = t.wider { for (h, d) in zip(wider.metres, meadow.farthest) { out.append(pack(Double(h), Double(d))) } }
        return (GalileeField.n, out.count / GalileeField.n, out)
    }
}

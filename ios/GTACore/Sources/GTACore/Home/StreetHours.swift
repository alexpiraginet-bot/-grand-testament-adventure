// Who is in the streets at which hour. By night Capernaum is at home, and only a few still go by. Nobody appears or vanishes before the
// eyes of the player: whoever he sees walks to a door, or comes out of one (WayHome.swift).
import Foundation

enum StreetHours {
    /// How many of the people are out, by the hour.
    private static let course: [(hour: Double, share: Double)] = [
        (0, 0.05), (4.4, 0.05), (5.5, 0.3), (6.5, 0.78), (7.2, 1), (17.6, 1), (19, 0.6), (20.5, 0.25), (22, 0.1), (24, 0.05),
    ]
    static func share(_ hour: Double) -> Double {
        guard let i = course.firstIndex(where: { hour <= $0.hour }) else { return 0.05 }
        guard i > 0 else { return course[0].share }
        let a = course[i - 1], b = course[i]
        return mix(a.share, b.share, (hour - a.hour) / (b.hour - a.hour))
    }

    /// The stalls open after the first light and close at sunset, not all at once.
    static func sells(_ id: Int, _ hour: Double) -> Bool {
        let late = 0.4 * part(id)
        return hour > 6.1 + late && hour < 18.3 + late
    }

    /// The same part of the people rises first and goes home last on every day.
    private static func part(_ id: Int) -> Double { (Double(id) * 0.618_033_988_75).truncatingRemainder(dividingBy: 1) }

    static func isOut(_ r: Resident, _ hour: Double) -> Bool {
        // Two who talk go home together.
        if let kind = r.station?.kind, kind != .well, kind != .seat { return sells(r.id, hour) }
        return part(min(r.id, r.partner ?? r.id)) < share(hour)
    }
    /// Those who have stayed in the streets after a mission or a healing: all of them by day, and none in the dark.
    static func isOut(_ number: Int, _ hour: Double) -> Bool { 0.28 + 0.6 * part(number) < share(hour) }
}

extension StreetCrowd {
    /// The merchant of this stall has gone home.
    public func isClosed(_ station: Station) -> Bool {
        guard station.merchant != nil else { return false }
        guard let keeper = keepers[station.id] else { return hour.map { !StreetHours.sells(station.id, $0) } ?? false }
        return isHome(keeper) || onTheWay.contains(keeper)
    }
}

extension Townspeople {
    /// Looks at some of the people in every frame. Whoever nobody sees is at once where the hour wants him, and the others set out on
    /// foot. The first time, and after a night in his bed, everybody is there without a walk.
    func keepHours(_ hour: Double, _ dt: Double, player: Vec2, eye: Point3) {
        crowd.hour = hour
        let all = crowd.villagers
        guard all > 0 else { return }
        let isFirst = !isSettled, share = isFirst ? all : min(all, 48)
        isSettled = true
        if isFirst { wayHome.settle(crowd); circle.settle() }
        for _ in 0..<share {
            turn = (turn + 1) % all
            let r = crowd.people[turn], out = StreetHours.isOut(r, hour)
            if out != crowd.isHome(r.id) || r === crowd.guide.actor || wayHome.isWalking(r.id) || crowd.guests.contains(r.id) { continue }
            if !isFirst && isSeen(r, player: player, eye: eye) { _ = wayHome.begin(r, goesHome: !out); continue }
            crowd.send(r, home: !out)
        }
        wayHome.update(dt, crowd, player: player) { [unowned self] r in self.isSeen(r, player: player, eye: eye) }
    }

    private func isSeen(_ r: Resident, player: Vec2, eye: Point3) -> Bool {
        let d = squared(r.pos, player)
        // Beyond the range of the crowd nobody is drawn.
        if d > crowd.activity.range * crowd.activity.range { return false }
        return d < 9 * 9 || sees(eye, r, r.height) || sees(eye, r, 0.79)
    }
}

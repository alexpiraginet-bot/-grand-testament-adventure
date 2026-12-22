// Port of the text and route parts of src/journey.ts. Editorial narration, never Scripture:
// the interface labels it "Narrativa do jogo".
import Foundation

public enum Journey {
    public static let developmentNotice = "Cena em desenvolvimento · personagens em preparação."

    private static func isNear(_ d: Double?) -> Bool {
        guard let d, d.isFinite else { return false }
        return d >= 0 && d < 35
    }

    public static func sceneNotice(_ s: MissionState, distance: Double?, castComplete: Bool = false) -> String {
        if castComplete || s.mission < 1 || s.mission > 2 || s.phase == .intro || s.phase == .done { return "" }
        return s.phase == .line || s.promptVisible || isNear(distance) ? developmentNotice : ""
    }

    public static func narrative(_ mission: Int) -> String {
        let texts = [
            "A trilha desce até o lago. Na praia, um encontro está por começar.",
            "Entre as redes, Simão e André trabalham. Aproxime-se para chamá-los.",
            "Mais adiante, Tiago e João estão junto ao barco. O chamado continua.",
        ]
        return texts.indices.contains(mission) ? texts[mission] : ""
    }

    /// Touch wording only: this is the iPhone build.
    public static func hint(_ s: MissionState, distance: Double?) -> String {
        guard s.phase == .play else { return "" }
        let near = isNear(distance)
        switch s.mission {
        case 0: return near ? "Continue até a areia junto à água." : "Siga a trilha até a margem do lago."
        case 1:
            if s.promptVisible { return "Toque em Chamar para convidá-los." }
            return near ? "Aproxime-se do ponto marcado junto às redes." : "Siga até o encontro de Simão e André junto às redes."
        case 2:
            if s.promptVisible { return "Toque em Chamar; pode ficar na margem." }
            return near ? "Aproxime-se do barco pela margem." : "Siga pela margem até o barco de Tiago e João."
        default: return ""
        }
    }

    /// Ordered walking route from the nearest projection to the active goal. Unknown goals return nothing.
    public static func route(_ routes: [Segment], player: Vec2, goal: Vec2) -> [Vec2] {
        guard let end = routes.firstIndex(where: { hypot($0.bx - goal.x, $0.bz - goal.z) < 1e-5 }) else { return [] }
        var nearest = 0
        var best = Double.infinity
        var projection: Vec2?
        for i in 0...end {
            let s = routes[i]
            let dx = s.bx - s.ax, dz = s.bz - s.az
            let len2 = dx * dx + dz * dz
            let along = (player.x - s.ax) * dx + (player.z - s.az) * dz
            let u = len2 != 0 ? clamp(along / len2) : 0
            let point = Vec2(x: s.ax + u * dx, z: s.az + u * dz)
            let d = distance(point, player)
            if d < best { nearest = i; best = d; projection = point }
        }
        guard let first = projection else { return [] }
        var points = [first]
        for i in nearest...end {
            let p = Vec2(x: routes[i].bx, z: routes[i].bz)
            if distance(points[points.count - 1], p) > 1e-5 { points.append(p) }
        }
        return points
    }
}

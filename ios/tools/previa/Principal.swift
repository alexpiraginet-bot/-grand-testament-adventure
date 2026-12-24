// Opens the game of the app without a phone, runs it for some seconds and saves what the renderer draws.
import GTACore
import Metal
import SwiftUI

@main struct Principal {
    /// One picture: where he stands, for how long the game runs before it, what he presses and how he walks meanwhile.
    struct Shot: Decodable {
        var nome: String
        var em: [Double]?
        var segundos: Double?
        var qualidade: Int?
        var templo, visita: Bool?
        var hora: String?
        var usar: [String]?
        /// Stick to the right and forward, and how far the camera turns in all, in points.
        var andar: [Double]?
        var olhar: [Double]?
        /// More pictures with this many seconds between them.
        var quadros: Int?
        var intervalo: Double?
        var largura, altura: Int?
        var missao: Int?
        /// A mission and one of its steps, everything before it done: "mc-sogra:4".
        var episodio: String?
        /// The camera of a film: time after the start, eye and target as x, height over the ground, z, and the field of view in degrees.
        var camera: [[Double]]?
        /// The marks of the camera are measured from him, in the axes of the world.
        var presa: Bool?
        /// With `presa`: in his own axes when the pictures begin, to his right and before him.
        var dele: Bool?
        /// What the player does: time from the first picture on, less than zero before it, stick to the right and forward, and 1 to run.
        var passos: [[Double]]?
        /// False shows the steps of the web version, without mass.
        var peso: Bool?
        /// Seconds between two steps of the game, for slow motion.
        var passo: Double?
    }

    /// Where the camera of the film is, on a smooth way through its marks.
    static func pose(_ marks: [[Double]], at t: Double) -> [Double] {
        guard let i = marks.lastIndex(where: { $0[0] <= t }), i + 1 < marks.count else { return Array((t < marks[0][0] ? marks[0] : marks[marks.count - 1]).dropFirst()) }
        let a = marks[i], b = marks[i + 1], before = marks[max(0, i - 1)], after = marks[min(marks.count - 1, i + 2)]
        let long = b[0] - a[0], u = (t - a[0]) / long, u2 = u * u, u3 = u2 * u
        let h0 = 2 * u3 - 3 * u2 + 1, h1 = u3 - 2 * u2 + u, h2 = 3 * u2 - 2 * u3, h3 = u3 - u2
        return (1..<a.count).map { k in
            let ma = i == 0 ? 0 : (b[k] - before[k]) / (b[0] - before[0]) * long
            let mb = i + 2 >= marks.count ? 0 : (after[k] - a[k]) / (after[0] - a[0]) * long
            let start = h0 * a[k] + h1 * ma, end = h2 * b[k] + h3 * mb
            return start + end
        }
    }

    @MainActor static func main() async throws {
        let arguments = ProcessInfo.processInfo.arguments
        let folder = Bundle.main.bundleURL.path
        Preview.pictures = arguments[arguments.firstIndex(of: "-imagens")! + 1]
        let shot = try JSONDecoder().decode(Shot.self, from: Data(contentsOf: URL(fileURLWithPath: arguments[arguments.firstIndex(of: "-foto")! + 1])))
        let out = arguments[arguments.firstIndex(of: "-saida")! + 1]
        if let i = arguments.firstIndex(of: "-passe") { Preview.pass = (arguments[i + 1].replacingOccurrences(of: "_", with: " "), out + "/" + shot.nome) }
        let start = Date()
        func say(_ s: String) { print(String(format: "%5.1f s  ", Date().timeIntervalSince(start)) + s); fflush(stdout) }
        let model = GameModel()
        await model.load()
        await model.temple?.load()
        if case .failed(let why) = model.stage { say("não abriu: " + why); exit(1) }
        if Preview.missing > 0 { say("faltam \(Preview.missing) imagens"); exit(3) }
        say("aberto em \(folder)")
        let view = MTKView(), supersample = 2
        view.drawableSize = CGSize(width: (shot.largura ?? 402) * supersample, height: (shot.altura ?? 874) * supersample)
        soft_bias(Float(supersample).logarithm)
        let renderer: AnyObject = try model.temple != nil ? model.temple!.renderer(in: view) : model.renderer(in: view)
        if model.stage == .start { model.begin() }
        if shot.peso == false { model.game?.hasWeight = false }
        var filmed = 0.0
        if let marks = shot.camera, let world = model.game?.world {
            // The heights are over the ground of the marks, so that the way between them stays smooth.
            let isHeld = shot.presa == true
            let high = marks.map { m -> [Double] in
                var m = m
                if isHeld { return m }
                m[2] += max(0, world.terrain.heightAt(m[1], m[3])); m[5] += max(0, world.terrain.heightAt(m[4], m[6]))
                return m
            }
            var ahead: Double?
            model.film = { game in
                var p = Self.pose(high, at: filmed)
                if isHeld, shot.dele == true {
                    let h = ahead ?? game.hero.heading
                    ahead = h
                    for k in [0, 3] { (p[k], p[k + 2]) = (cos(h) * p[k] + sin(h) * p[k + 2], sin(h) * p[k] - cos(h) * p[k + 2]) }
                }
                if isHeld { for (k, v) in [game.hero.pos.x, game.motion.y, game.hero.pos.z].enumerated() { p[k] += v; p[k + 3] += v } }
                return CameraPose(eye: Point3(x: p[0], y: p[1], z: p[2]), target: Point3(x: p[3], y: p[4], z: p[5]), fov: p[6])
            }
        }
        let step = shot.passo ?? 1.0 / 30, frames = shot.quadros ?? 1
        func run(_ k: Int, _ seconds: Double) {
            let n = max(1, Int((seconds / step).rounded()))
            for i in 0..<n {
                Preview.clock += step
                Preview.draws = i == n - 1
                if i == n - 1 && k > 0 { filmed = Double(k) * (shot.intervalo ?? 0.5) }
                if let walk = shot.andar { model.input.moveX = walk[0]; model.input.moveY = walk[1] }
                let clock = k == 0 ? Double(i - n) * step : Double(k - 1) * (shot.intervalo ?? 0.5) + Double(i) * step
                if let now = shot.passos?.last(where: { $0[0] <= clock }) {
                    model.input.moveX = now[1]; model.input.moveY = now[2]; model.input.run = now[3] > 0
                }
                if let turn = shot.olhar, i < 10 { model.input.lookX = turn[0] / 10; model.input.lookY = turn[1] / 10 }
                view.delegate?.draw(in: view)
            }
        }
        for k in 0..<frames {
            filmed = k == 0 ? 0 : Double(k - 1) * (shot.intervalo ?? 0.5)
            run(k, k == 0 ? shot.segundos ?? 1 : shot.intervalo ?? 0.5)
            let picture = view.currentDrawable!.texture as! SoftPicture
            try picture.bytes.write(to: URL(fileURLWithPath: out + "/" + shot.nome + (frames > 1 ? "-\(k)" : "") + ".bgra"))
            if let game = model.game {
                let hero = game.hero, aspect = Double(picture.width) / Double(picture.height), own = game.camera(portrait: aspect < 1, aspect: aspect)
                say(String(format: "em %.2f, %.2f, rumo %.2f, olho %.2f, %.2f, %.2f para %.2f, %.2f, %.2f", hero.pos.x, hero.pos.z, hero.heading, own.eye.x, own.eye.y, own.eye.z, own.target.x, own.target.y, own.target.z))
            }
            say("\(shot.nome) \(k): \(picture.width)×\(picture.height) · \(model.hud.objective) · \(model.hud.action ?? "sem ação") · \(model.hud.line?.texto ?? model.hud.narrative)")
        }
        _ = renderer
    }
}

private extension Float { var logarithm: Float { log2(self) } }

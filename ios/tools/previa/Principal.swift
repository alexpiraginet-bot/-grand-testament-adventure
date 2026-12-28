// Opens the game of the app without a phone, runs it for some seconds and saves what the renderer draws.
@testable import GTACore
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
        var zero: Bool?
        /// The way down from the clouds at the beginning. Without it the pictures begin at his shoulder.
        var abertura: Bool?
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
        /// Films somebody who walks near by: how far to his right and before him the camera goes along, and which of them, the nearest being 0. `figura` takes only
        /// people of that figure.
        var gente: [Double]?
        /// The number of the one that `gente` looks for.
        var quem: Int?
        var figura: String?
        /// Films somebody of a mission who walks, with the places of `gente`: a part of his name, or "" for the nearest.
        var cena: String?
        /// Takes only people who walk in this manner.
        var jeito: String?
        /// Only who carries a basket.
        var cesto: Bool?
        /// The camera of `gente` stands before him and comes nearer, from so many metres to so many within so many seconds, and he stays as large in the picture.
        var chega: [Double]?
        /// Leaves the others in the picture.
        var multidao: Bool?
        /// With `presa`: in his own axes when the pictures begin, to his right and before him.
        var dele: Bool?
        /// What the player does: time from the first picture on, less than zero before it, stick to the right and forward, 1 to run, and 1 to press the other button once or 2 for the action.
        var passos: [[Double]]?
        /// Where he turns to on his place, as he does for somebody who speaks to him: time from the first picture on, degrees, and how fast.
        var vira: [[Double]]?
        /// Gestures out of the fan, each with its time from the first picture on, less than zero before it: "sentar:-3 orar:0.5".
        var gesto: String?
        /// So many loaves in his bag.
        var pao: Int?
        /// False shows the steps of the web version, without mass.
        var peso: Bool?
        /// The switch of the blur in the settings, and Reduce Motion of the phone.
        var desfoque, calma: Bool?
        /// Seconds between two steps of the game, for slow motion.
        var passo: Double?
        /// Says how many triangles and draw calls the last picture took, by pass and by what they show, and keeps the whole list in NAME.conta.json.
        var contar: Bool?
        /// Counts a whole turn of the camera where he stands after `segundos`, in so many directions and without drawing them. `limites` then holds for the dearest of each.
        var volta: Int?
        /// Seconds of the game between a wall or a stone being asked for and its being there: the phone builds them beside its frames, and so does the preview.
        /// 0.1 when nothing is said: one house took 6.5 ms on this computer, and a block has five at most. No phone was measured. 0 has them in the next frame.
        var atraso: Double?
        /// iOS says that memory is short, so many seconds after the first picture.
        var aviso: Double?
        /// The player chooses another quality: time from the first picture on, and the level from 0 to 3.
        var troca: [[Double]]?
        /// Looks at every frame, also those that are not drawn, for houses and monuments that stand there with less than their distance asks for, and names them.
        var vigiar: Bool?
        /// With `contar`, `volta` or `vigiar`: what the last picture may cost at most, by "cena", "sombras", "reflexo", "soma" (scene and reflection), "chamadas" and "placa"
        /// (memory of the card, MB), in how many frames something may be missing, "faltas", and how often a house may fall back, "voltas". The program fails when it is more.
        var limites: [String: Int]?
        /// Says what is in the memory of the card and of the processor once the place is open. The size of the picture counts: take that of a phone.
        var memoria: Bool?
        /// Times so many frames on the processor, after `segundos` and with nothing drawn, before the pictures.
        var medir: Int?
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
        UIAccessibility.isReduceMotionEnabled = shot.calma == true
        if let on = shot.desfoque { model.drawsOut = on }
        if model.stage == .start, !Diagnostics.waits { model.begin() }
        // "zero" begins again, as the second button of the first page does.
        if shot.zero == true { model.startOver() }
        // There is no film on this PC.
        if shot.abertura == true { model.prologue?.finish() }
        if shot.peso == false { model.game?.hasWeight = false }
        var filmed = 0.0, pressed = -1, seeks = false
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
        if let name = shot.cena, let side = shot.gente {
            var chosen: StagedPerson?, heading = 0.0
            model.film = { game in
                if chosen == nil || !Preview.draws && chosen?.isGoing != true, let stage = game.stage {
                    let here = game.hero.pos
                    let walking = stage.people.filter { $0.speed > 0.45 && $0.isGoing && (name.isEmpty || $0.name.contains(name)) }
                        .sorted { hypot($0.pos.x - here.x, $0.pos.z - here.z) < hypot($1.pos.x - here.x, $1.pos.z - here.z) }
                    let index = side.count > 2 ? Int(side[2]) : 0
                    if index < walking.count { chosen = walking[index]; heading = walking[index].heading }
                    if Preview.draws { say(chosen.map { "cena: \($0.name), jeito \($0.manner), \(String(format: "%.2f m/s, em %.1f %.1f", $0.speed, $0.pos.x, $0.pos.z))" } ?? "ninguém da cena anda aqui") }
                }
                guard let r = chosen else { return nil }
                heading += remainder(r.heading - heading, 2 * .pi) * 0.02
                let s = sin(heading), c = cos(heading), x = r.pos.x + c * side[0] + s * side[1], z = r.pos.z + s * side[0] - c * side[1]
                return CameraPose(eye: Point3(x: x, y: r.y + 1.25, z: z), target: Point3(x: r.pos.x, y: r.y + 0.9, z: r.pos.z), fov: 34)
            }
        } else if let side = shot.gente, let game = model.game {
            var chosen: Resident?, heading = 0.0, aside = side[0], refused = [0, 0]
            let from = Preview.clock + (shot.segundos ?? 1) - 1
            seeks = true
            model.film = { game in
                // A second before the film begins, so that he goes on as whoever is seen from there.
                if chosen == nil, Preview.clock > from, let people = game.people {
                    func range(_ a: Vec2, _ b: Vec2) -> Double { hypot(a.x - b.x, a.z - b.z) }
                    let drawn = Set(people.drawn.filter { shot.figura == nil || $0.figure == shot.figura }.map(\.id)), here = Vec2(game.hero.pos.x, game.hero.pos.z)
                    var walking = [(range: Double, who: Resident)]()
                    for r in people.crowd.near where drawn.contains(r.id) && r.speed > (shot.jeito == "old" ? 0.3 : 0.7) && r.walks {
                        if let id = shot.quem, id != r.id { continue }
                        if let kind = shot.jeito, kind != Manner.fitting(r).rawValue { continue }
                        if shot.cesto == true, cargo(for: r) == nil { continue }
                        if shot.chega != nil, range(r.pos, here) < 11.5 { continue }
                        // Nobody and no wall between the camera and him, now and for the next steps.
                        let s = sin(r.heading), c = cos(r.heading)
                        func isClear(_ later: Double, _ hand: Double) -> Bool {
                            let at = Vec2(r.pos.x + s * later, r.pos.z - c * later), eye = Vec2(at.x + c * hand + s * side[1], at.z + s * hand - c * side[1])
                            let a = Point3(eye, y: r.y + 1.25), b = Point3(at, y: r.y + 0.9)
                            if min(game.world.physics.ray(a, b, radius: 0.12), game.world.physics.ray(b, a, radius: 0.12)) < 1 { return false }
                            for o in people.crowd.near where o.id != r.id && shot.multidao == true {
                                let dx = at.x - eye.x, dz = at.z - eye.z, t = max(0, min(1.3, ((o.pos.x - eye.x) * dx + (o.pos.z - eye.z) * dz) / (dx * dx + dz * dz)))
                                if hypot(o.pos.x - eye.x - dx * t, o.pos.z - eye.z - dz * t) < 1.1 { return false }
                            }
                            return true
                        }
                        // His way goes straight on for as long as the film lasts.
                        let long = r.speed * (Double((shot.quadros ?? 1) - 1) * (shot.intervalo ?? 0.5) + 1) + 1.2
                        guard r.route.contains(where: { q in let d = range(q, r.pos); return d > long && ((q.x - r.pos.x) * s - (q.z - r.pos.z) * c) / d > 0.985 }) else { refused[0] += 1; continue }
                        if let way = shot.chega {
                            let sees = stride(from: 0.0, through: way[2], by: way[2] / 5).allSatisfy { t in
                                let far = way[0] + (way[1] - way[0]) * t / way[2], g = r.speed * (t + 1), x = r.pos.x + s * (g + far) + c * 0.25 * far, z = r.pos.z - c * (g + far) + s * 0.25 * far
                                let a = Point3(x: x, y: r.y + 1.3 + 0.12 * far, z: z), b = Point3(x: r.pos.x + s * g, y: r.y + 0.6, z: r.pos.z - c * g)
                                return min(game.world.physics.ray(a, b, radius: 0.15), game.world.physics.ray(b, a, radius: 0.15)) >= 1
                            }
                            if !sees { refused[1] += 1; continue }
                        }
                        // From his other side, where a wall is on this one.
                        guard let hand = [side[0], -side[0]].first(where: { hand in stride(from: 0, through: long, by: 0.35).allSatisfy { isClear($0, hand) } }) else { refused[1] += 1; continue }
                        walking.append((range(r.pos, here) + (hand == side[0] ? 0 : 0.001), r))
                        if walking.count == 1 || range(r.pos, here) < walking.dropLast().map(\.range).min()! { aside = hand }
                    }
                    walking.sort { $0.range < $1.range }
                    let index = side.count > 2 ? Int(side[2]) : 0
                    chosen = index < walking.count ? walking[index].who : nil
                    heading = chosen?.heading ?? 0
                    if shot.multidao != true { people.alone = chosen?.id }
                    if chosen != nil { seeks = false }
                    if Preview.draws || chosen != nil { say(chosen.map { "gente: \($0.id), jeito \(Manner.fitting($0)), \(String(format: "%.2f m/s, em %.1f %.1f", $0.speed, $0.pos.x, $0.pos.z))" } ?? "ninguém anda aqui: \(refused[0]) sem caminho reto, \(refused[1]) atrás de um muro") }
                }
                guard let r = chosen else { return nil }
                let s = sin(heading), c = cos(heading)
                if let way = shot.chega {
                    let far = way[0] + (way[1] - way[0]) * max(0, min(1, filmed / way[2])), x = r.pos.x + c * 0.25 * far + s * far, z = r.pos.z + s * 0.25 * far - c * far
                    let pose = CameraPose(eye: Point3(x: x, y: r.y + 1.3 + 0.12 * far, z: z), target: Point3(x: r.pos.x, y: r.y + 0.9, z: r.pos.z), fov: 2 * atan(1.15 / (1.03 * far)) * 180 / .pi)
                    game.filmed(from: pose)
                    return pose
                }
                let x = r.pos.x + c * aside + s * side[1], z = r.pos.z + s * aside - c * side[1]
                let pose = CameraPose(eye: Point3(x: x, y: r.y + (side.count > 3 ? side[3] + 0.1 : 1.25), z: z), target: Point3(x: r.pos.x, y: r.y + (side.count > 3 ? side[3] : 0.9), z: r.pos.z), fov: 34)
                game.filmed(from: pose)
                return pose
            }
            _ = game
        }
        let step = shot.passo ?? 1.0 / 30, frames = shot.quadros ?? 1
        // What the app sends to the main queue waits until this loop makes way. It does so at fixed moments of the game, and only when the builder of the app is done,
        // so that the same film comes out the same twice, however busy the computer is.
        var owed = 0.0, warned = false, changes = shot.troca ?? []
        var asked = (shot.gesto ?? "").split(separator: " ").compactMap { word -> (at: Double, what: FreeGesture)? in
            let part = word.split(separator: ":").map(String.init)
            return part.count == 2 ? Double(part[1]).flatMap { at in FreeGesture(rawValue: part[0]).map { (at, $0) } } : nil
        }
        func makeWay(_ dt: Double) async {
            owed += dt
            if owed + 1e-9 < shot.atraso ?? 0.1 { return }
            owed = 0
            (renderer as? Renderer)?.finishWalls()
            await Task.yield()
        }
        var watch = Count.Watch()
        func run(_ k: Int, _ seconds: Double) async {
            let n = max(1, Int((seconds / step).rounded()))
            for i in 0..<n {
                Preview.clock += step
                Preview.draws = i == n - 1
                if i == n - 1 || shot.vigiar == true { (Preview.tally, Preview.vain) = ([:], [:]); Preview.counts = shot.vigiar == true || shot.contar == true }
                if i == n - 1 && k > 0 { filmed = Double(k) * (shot.intervalo ?? 0.5) }
                if let walk = shot.andar { model.input.moveX = walk[0]; model.input.moveY = walk[1] }
                let clock = k == 0 ? Double(i - n) * step : Double(k - 1) * (shot.intervalo ?? 0.5) + Double(i) * step
                if let i = shot.passos?.lastIndex(where: { $0[0] <= clock }), let now = shot.passos?[i] {
                    model.input.moveX = now[1]; model.input.moveY = now[2]; model.input.run = now[3] > 0
                    if now.count > 4, now[4] > 0, pressed != i { if now[4] > 1 { model.input.action = true } else { model.input.jump = true }; pressed = i }
                }
                if let n = shot.pao, k == 0, i == 0 { model.game?.life.bag.bread = n }
                if let g = asked.first, clock >= g.at { asked.removeFirst(); model.input.gesture = g.what }
                if let turn = shot.olhar, i < 10 { model.input.lookX = turn[0] / 10; model.input.lookY = turn[1] / 10 }
                // The court of the Temple has a stick of its own.
                if let temple = model.temple { (temple.input.moveX, temple.input.moveY, temple.input.run) = (model.input.moveX, model.input.moveY, model.input.run) }
                if let turn = shot.vira?.last(where: { $0[0] <= clock }), let hero = model.game?.hero {
                    let left = turn[1] * .pi / 180 - hero.heading
                    hero.heading += atan2(sin(left), cos(left)) * (1 - exp(-(turn.count > 2 ? turn[2] : 7) * step))
                }
                if let at = shot.aviso, clock >= at, !warned { warned = true; (renderer as? Renderer)?.memoryIsShort() }
                if let next = changes.first, clock >= next[0], let tier = QualityTier(rawValue: Int(next[1])) { changes.removeFirst(); (renderer as? Renderer)?.screen.choose(tier) }
                view.delegate?.draw(in: view)
                if shot.vigiar == true { for line in watch.look(Preview.tally, at: clock) { say(line) } }
                await makeWay(step)
            }
        }
        // Nobody may go by just then: the street lives on, undrawn, until somebody does.
        let sought = seeks
        for _ in 0..<5400 where seeks {
            Preview.clock += 1.0 / 30
            Preview.draws = false
            view.delegate?.draw(in: view)
            await makeWay(1.0 / 30)
        }
        if let many = shot.medir {
            Preview.draws = false
            let meter = Meter()
            for i in 0..<many + max(1, Int((shot.segundos ?? 1) * 60)) {
                Preview.clock += 1.0 / 60
                if let walk = shot.andar { model.input.moveX = walk[0]; model.input.moveY = walk[1] }
                if let turn = shot.olhar { model.input.lookX = turn[0] / 60; model.input.lookY = turn[1] / 60 }
                if i == max(1, Int((shot.segundos ?? 1) * 60)) { meter.begin() }
                meter.frame { view.delegate?.draw(in: view) }
                await makeWay(1.0 / 60)
            }
            for line in meter.end(to: out + "/" + shot.nome + ".tempos.json") { say(line) }
            say("gente na rua \(model.game?.people?.drawn.count ?? 0), na cena \(model.game?.stage?.people.count ?? 0)")
        }
        if let many = shot.volta {
            Preview.draws = false
            var most: [Count.Sum] = []
            for i in 0..<Int((shot.segundos ?? 1) / step) + many * 12 {
                let turn = i - Int((shot.segundos ?? 1) / step), isLast = turn >= 0 && turn % 12 == 11
                Preview.clock += step
                // By hand, as a player turns: the camera has the time to find its place between the walls.
                if turn >= 0 { model.game?.yaw += 2 * .pi / Double(many * 12) }
                (Preview.tally, Preview.vain, Preview.counts) = ([:], [:], isLast)
                view.delegate?.draw(in: view)
                await makeWay(step)
                if isLast { most = Count.dearest(most, Count.sums(Preview.tally, at: 360 * (turn + 1) / (many * 12))) }
            }
            for s in most { say("volta: \(s.name) \(s.count) a \(s.at)°") }
            if let limits = shot.limites {
                let verdict = Count.verdict(most, limits)
                say(verdict.text)
                exit(verdict.isOver ? 4 : 0)
            }
            exit(0)
        }
        for k in 0..<frames {
            filmed = k == 0 ? 0 : Double(k - 1) * (shot.intervalo ?? 0.5)
            await run(k, k == 0 ? sought ? 1 : shot.segundos ?? 1 : shot.intervalo ?? 0.5)
            let picture = view.currentDrawable!.texture as! SoftPicture
            try picture.bytes.write(to: URL(fileURLWithPath: out + "/" + shot.nome + (frames > 1 ? "-\(k)" : "") + ".bgra"))
            if shot.contar == true, frames > 1 { say("conta \(k): " + Count.short(Preview.tally)) }
            if let game = model.game {
                let hero = game.hero, aspect = Double(picture.width) / Double(picture.height), own = game.camera(portrait: aspect < 1, aspect: aspect)
                say(String(format: "em %.2f, %.2f, rumo %.2f, olho %.2f, %.2f, %.2f para %.2f, %.2f, %.2f", hero.pos.x, hero.pos.z, hero.heading, own.eye.x, own.eye.y, own.eye.z, own.target.x, own.target.y, own.target.z))
            }
            if shot.gesto != nil, let game = model.game, let circle = game.people?.circle, !circle.guests.isEmpty {
                say("com ele: " + circle.guests.map { "\($0.r.id) \($0.phase) \(String(format: "%.1f", distance($0.r.pos, game.hero.pos)))" }.joined(separator: ", "))
            }
            let at = model.game?.hero.pos
            say("\(shot.nome) \(k): \(picture.width)×\(picture.height) · em \(at.map { String(format: "%.1f, %.1f", $0.x, $0.z) } ?? "?") · \(model.hud.objective) · \(model.hud.action ?? "sem ação") · \(model.hud.line?.texto ?? model.hud.narrative)")
        }
        if shot.vigiar == true { say("vigia: em \(watch.late) quadros faltou alguma coisa, \(watch.fallen) vezes uma casa voltou atrás") }
        if shot.contar == true { for line in Count.lines(Preview.tally, to: out + "/" + shot.nome + ".conta.json") { say(line) } }
        if let limits = shot.limites {
            let verdict = Count.verdict(Count.sums(Preview.tally) + [.init(name: "faltas", count: watch.late), .init(name: "voltas", count: watch.fallen)], limits)
            say(verdict.text)
            if verdict.isOver { exit(4) }
        }
        if shot.memoria == true { for line in Ledger.lines(["modelo": model, "desenho": renderer], to: out + "/" + shot.nome + ".memoria.json") { say(line) } }
        _ = renderer
    }
}

private extension Float { var logarithm: Float { log2(self) } }

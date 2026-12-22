import GTACore
import SwiftUI

/// What does not change on the map, prepared once.
@MainActor
struct MapSheet {
    let picture: Image?
    let size: Double
    /// Corners and centre of each house and stall.
    let houses: [(at: Vec2, path: [Vec2])]
    let stalls: [(at: Vec2, path: [Vec2])]
    let routes: [Segment]

    init(_ game: GameSimulation) {
        let world = game.world
        size = world.terrain.meta.size
        picture = (try? Resource.data("radar.png")).flatMap(UIImage.init(data:)).map(Image.init(uiImage:))
        houses = world.homes.map { h in
            let b = h.plan
            return (Vec2(b.x, b.z), Self.corners(b, b.w / 2, b.d / 2))
        }
        stalls = (game.market?.stations ?? []).filter { $0.kind != .seat }.map { s in (Vec2(s.x, s.z), Self.corners(s, 1.1, 0.8)) }
        routes = world.routes
    }

    private static func corners(_ b: some Placed, _ w: Double, _ d: Double) -> [Vec2] {
        [(-w, -d), (w, -d), (w, d), (-w, d)].map { buildingPoint(b, $0.0, $0.1) }
    }

    /// Land, ways, houses and stalls.
    func draw(_ c: GraphicsContext, _ f: MapFrame) {
        let ppm = f.pointsPerMetre, corner = f.screen(Vec2(-size / 2, -size / 2)), side = size * ppm
        if let picture { c.draw(picture, in: CGRect(x: corner.x, y: corner.y, width: side, height: side)) }
        var ways = Path()
        for s in routes {
            ways.move(to: point(f, Vec2(s.ax, s.az)))
            ways.addLine(to: point(f, Vec2(s.bx, s.bz)))
        }
        c.stroke(ways, with: .color(Theme.onAction.opacity(0.75)), style: StrokeStyle(lineWidth: max(1.5, 2.4 * ppm), lineCap: .round, lineJoin: .round))
        // From afar the village is a texture of small blocks; nearby each house has its outline.
        let middle = f.world(f.width / 2, f.height / 2), reach = hypot(f.width, f.height) / 2 / ppm + 12
        c.fill(shape(houses, f, middle, reach), with: .color(Theme.accent.opacity(ppm > 1 ? 0.92 : 0.8)))
        if ppm > 1 {
            c.stroke(shape(houses, f, middle, reach), with: .color(Theme.ink.opacity(0.7)), lineWidth: 1)
            c.fill(shape(stalls, f, middle, reach), with: .color(Theme.gold))
        }
    }

    private func shape(_ list: [(at: Vec2, path: [Vec2])], _ f: MapFrame, _ middle: Vec2, _ reach: Double) -> Path {
        var p = Path()
        for b in list where abs(b.at.x - middle.x) < reach && abs(b.at.z - middle.z) < reach {
            p.addLines(b.path.map { point(f, $0) })
            p.closeSubpath()
        }
        return p
    }
}

func point(_ f: MapFrame, _ p: Vec2) -> CGPoint {
    let s = f.screen(p)
    return CGPoint(x: s.x, y: s.y)
}

/// Where he is and where he goes, replaced only when it moved enough to be seen.
struct RadarState: Equatable {
    var at = Vec2(0, 0)
    /// Degrees from north, clockwise.
    var heading = 0.0
    var goal: Vec2?
    var pin: Vec2?
    var route: [Vec2] = []
}

private func marks(_ c: GraphicsContext, _ f: MapFrame, _ r: RadarState, scale: Double) {
    if r.route.count > 1 {
        var way = Path()
        way.addLines(r.route.map { point(f, $0) })
        c.stroke(way, with: .color(Theme.action), style: StrokeStyle(lineWidth: 3 * scale, lineCap: .round, lineJoin: .round, dash: [1, 7 * scale]))
    }
    for (place, color) in [(r.goal, Theme.gold), (r.pin, Theme.onAction)] {
        guard let place else { continue }
        // Outside of the picture the mark stays on its edge.
        var p = point(f, place)
        let cx = f.width / 2, cy = f.height / 2, limit = min(cx, cy) - 9 * scale, away = hypot(p.x - cx, p.y - cy)
        if scale < 1, away > limit { p = CGPoint(x: cx + (p.x - cx) * limit / away, y: cy + (p.y - cy) * limit / away) }
        let ring = Path(ellipseIn: CGRect(x: p.x - 7 * scale, y: p.y - 7 * scale, width: 14 * scale, height: 14 * scale))
        c.fill(ring, with: .color(color))
        c.stroke(ring, with: .color(Theme.ink), lineWidth: 2 * scale)
    }
    var arrow = Path()
    arrow.addLines([CGPoint(x: 0, y: -10), CGPoint(x: 7, y: 8), CGPoint(x: 0, y: 4), CGPoint(x: -7, y: 8)])
    arrow.closeSubpath()
    let here = point(f, r.at)
    let turned = arrow.applying(CGAffineTransform(scaleX: scale, y: scale).concatenating(CGAffineTransform(rotationAngle: r.heading * .pi / 180))
        .concatenating(CGAffineTransform(translationX: here.x, y: here.y)))
    c.fill(turned, with: .color(.white))
    c.stroke(turned, with: .color(Theme.ink), lineWidth: 1.5)
}

/// The round map of the corner: north up, 65 m around him.
struct RadarView: View {
    let sheet: MapSheet
    let state: RadarState

    var body: some View {
        Canvas { c, size in
            var f = MapFrame(width: size.width, height: size.height, size: sheet.size)
            f.zoom = size.width / 130 / f.pointsPerMetre
            f.center = state.at
            sheet.draw(c, f)
            marks(c, f, state, scale: 0.8)
        }
        .clipShape(Circle())
        .overlay(Circle().stroke(Theme.gold, lineWidth: 2))
        .overlay(alignment: .top) {
            Text("N").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.onAction)
                .frame(width: 16, height: 16).background(Theme.action, in: Circle()).offset(y: -6)
        }
    }
}

/// The whole region. One finger moves it, two change the scale and a tap marks a place.
struct MapPage: View {
    let model: GameModel
    let sheet: MapSheet
    @State private var frame: MapFrame?
    @State private var dragged = CGSize.zero
    @State private var pinched = 1.0
    @State private var refusal = ""

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { box in
                let f = frame ?? start(box.size)
                Canvas { c, _ in
                    sheet.draw(c, f)
                    places(c, f)
                    boats(c, f)
                    marks(c, f, model.radar, scale: 1.2)
                }
                .background(Theme.raised)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.gold.opacity(0.7)))
                .contentShape(Rectangle())
                .gesture(SimultaneousGesture(pan(f), pinch(f)))
                .simultaneousGesture(SpatialTapGesture().onEnded { mark($0.location, f) })
                .accessibilityLabel("Mapa da região. Toque para marcar um destino.")
                .accessibilityIdentifier("mapa")
                .onAppear { if frame == nil { frame = f } }
                .onChange(of: box.size) { _, size in
                    var turned = start(size)
                    if let frame { (turned.zoom, turned.center) = (frame.zoom, frame.center) }
                    turned.constrain()
                    frame = turned
                }
            }
            Text(caption).font(.footnote).foregroundStyle(Theme.secondary).frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 10) {
                Button("Onde estou") { frame?.street(model.radar.at) }.buttonStyle(SecondaryButton())
                Button("Região") { frame?.zoom = 1; frame?.center = Vec2(0, 0) }.buttonStyle(SecondaryButton())
                if model.pin != nil { Button("Remover marca") { model.setPin(nil) }.buttonStyle(SecondaryButton()) }
            }
            if let favour = model.favour, model.pin?.label != favour.label {
                Button("\(favour.objective) · marcar rumo") { model.setPin(favour.pin) }.buttonStyle(SecondaryButton())
                    .accessibilityHint(favour.guidance)
            }
        }
        .onChange(of: model.pin) { _, pin in if let pin { frame?.street(pin.at) } }
    }

    private var caption: String {
        if !refusal.isEmpty { return refusal }
        if let pin = model.pin {
            let note = model.lakeMarks.first { $0.pin.label == pin.label }?.note ?? "A seta do jogo aponta para lá."
            return "\(pin.label) · \(Int(distance(pin.at, model.radar.at).rounded())) m. \(note)"
        }
        return "Toque numa casa, numa banca ou em terra firme para marcar um destino."
    }

    private func start(_ size: CGSize) -> MapFrame {
        var f = MapFrame(width: size.width, height: size.height, size: sheet.size)
        f.street(model.pin?.at ?? model.radar.at)
        return f
    }

    private func pan(_ now: MapFrame) -> some SwiftUI.Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { v in
                var f = now
                f.pan(v.translation.width - dragged.width, v.translation.height - dragged.height)
                dragged = v.translation
                frame = f
            }
            .onEnded { _ in dragged = .zero }
    }

    private func pinch(_ now: MapFrame) -> some SwiftUI.Gesture {
        MagnifyGesture()
            .onChanged { v in
                var f = now
                f.zoom(to: f.zoom * v.magnification / pinched, x: v.startLocation.x, y: v.startLocation.y)
                pinched = v.magnification
                frame = f
            }
            .onEnded { _ in pinched = 1 }
    }

    private func mark(_ p: CGPoint, _ f: MapFrame) {
        refusal = model.mark(at: f.world(p.x, p.y), pointsPerMetre: f.pointsPerMetre) ? "" : "Sem acesso aqui. Toque em terra firme ou em uma entrada."
    }

    /// A hull for each boat that he can steer, a square where one is boarded or tied, and a dot for a fisherman.
    private func boats(_ c: GraphicsContext, _ f: MapFrame) {
        for m in model.lakeMarks {
            let p = point(f, m.pin.at)
            guard p.x > -12, p.y > -12, p.x < f.width + 12, p.y < f.height + 12 else { continue }
            var shape = Path()
            switch m.kind {
            case .vessel:
                shape.move(to: CGPoint(x: p.x - 9, y: p.y - 1))
                shape.addLine(to: CGPoint(x: p.x + 9, y: p.y - 1))
                shape.addQuadCurve(to: CGPoint(x: p.x - 9, y: p.y - 1), control: CGPoint(x: p.x, y: p.y + 13))
                shape.addLines([CGPoint(x: p.x - 1, y: p.y - 3), CGPoint(x: p.x - 1, y: p.y - 11), CGPoint(x: p.x + 7, y: p.y - 3)])
                shape.closeSubpath()
            case .board, .dock, .port: shape.addRoundedRect(in: CGRect(x: p.x - 6, y: p.y - 6, width: 12, height: 12), cornerSize: CGSize(width: 3, height: 3))
            case .fisher, .mount, .town: shape.addEllipse(in: CGRect(x: p.x - 6, y: p.y - 6, width: 12, height: 12))
            }
            c.fill(shape, with: .color(m.kind == .fisher ? Theme.gold : Theme.onAction))
            c.stroke(shape, with: .color(Theme.action), lineWidth: 1.5)
        }
    }

    private func places(_ c: GraphicsContext, _ f: MapFrame) {
        for p in model.foundPlaces {
            let at = point(f, p.at), text = c.resolve(Text(p.name).font(.caption.weight(.semibold)).foregroundStyle(Theme.onAction))
            let size = text.measure(in: CGSize(width: 190, height: 40))
            let plate = CGRect(x: at.x - size.width / 2 - 8, y: at.y + 9, width: size.width + 16, height: size.height + 6)
            c.fill(Path(ellipseIn: CGRect(x: at.x - 4, y: at.y - 4, width: 8, height: 8)), with: .color(Theme.action))
            c.fill(Path(roundedRect: plate, cornerRadius: 9), with: .color(Theme.action.opacity(0.92)))
            c.draw(text, at: CGPoint(x: plate.midX, y: plate.midY))
        }
    }
}

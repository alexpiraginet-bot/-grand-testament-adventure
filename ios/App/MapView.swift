import GTACore
import SwiftUI

/// The painted papers of the map. They take the processor a while, so they are made while the game loads.
struct MapPapers: Sendable {
    let relief, wider: (side: Int, rgba: [UInt8])?
    let paper: ReliefMap

    init(_ world: Cafarnaum) {
        relief = world.terrain.region?.picture()
        wider = world.terrain.wider?.picture()
        paper = ReliefMap(world.terrain, lanes: world.galilee?.lanes ?? [])
    }
}

/// What does not change on the map, prepared once.
@MainActor
struct MapSheet {
    let picture: Image?
    /// The village, and the whole square that can be walked.
    let size, extent: Double
    /// Relief of the region, that of the wider land around it, and the roads in runs of 24 points.
    let relief, wider: Image?
    /// The whole region as old paper, for the small map of the play.
    let paper: Image?
    let roads: [(low: Vec2, high: Vec2, width: Double, path: [Vec2])]
    /// Corners and centre of each house and stall.
    let houses: [(at: Vec2, path: [Vec2])]
    let stalls: [(at: Vec2, path: [Vec2])]
    let routes: [Segment]
    /// Mountains, valleys and rivers around the region.
    let landNames: [MapName]

    init(_ game: GameSimulation, _ papers: MapPapers) {
        let world = game.world
        size = world.terrain.meta.size
        extent = world.terrain.extent
        let lanes = world.galilee?.lanes ?? []
        relief = papers.relief.flatMap { Self.image($0.rgba, $0.side) }
        wider = papers.wider.flatMap { Self.image($0.rgba, $0.side) }
        paper = Self.image(papers.paper.rgba, papers.paper.side)
        landNames = world.galilee?.landNames ?? []
        roads = lanes.flatMap { lane in
            stride(from: 0, to: lane.points.count - 1, by: 24).map { i in
                let run = Array(lane.points[i...min(i + 24, lane.points.count - 1)])
                let xs = run.map(\.x), zs = run.map(\.z)
                return (Vec2(xs.min()!, zs.min()!), Vec2(xs.max()!, zs.max()!), lane.width, run)
            }
        }
        picture = (try? Resource.data("radar.png")).flatMap(UIImage.init(data:)).map(Image.init(uiImage:))
        houses = world.physics.homes.map { h in
            let b = h.plan
            return (Vec2(b.x, b.z), Self.corners(b, b.w / 2, b.d / 2))
        } + world.physics.halls.map { (Vec2($0.plan.x, $0.plan.z), Self.corners($0.plan, $0.plan.w / 2, $0.plan.d / 2)) }
        stalls = (game.market?.stations ?? []).filter { $0.kind != .seat }.map { s in (Vec2(s.x, s.z), Self.corners(s, 1.1, 0.8)) }
        routes = world.routes
    }

    private static func image(_ rgba: [UInt8], _ side: Int) -> Image? {
        guard let data = CGDataProvider(data: NSData(data: Data(rgba)) as CFData),
              let made = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                 bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        return Image(uiImage: UIImage(cgImage: made))
    }

    private static func corners(_ b: some Placed, _ w: Double, _ d: Double) -> [Vec2] {
        [(-w, -d), (w, -d), (w, d), (-w, d)].map { buildingPoint(b, $0.0, $0.1) }
    }

    /// Land, ways, houses and stalls.
    func draw(_ c: GraphicsContext, _ f: MapFrame) {
        let ppm = f.pointsPerMetre
        let near = f.world(0, 0), far = f.world(f.width, f.height)
        // The finer picture of the village only where nothing else is in sight, so that no seam shows.
        let isInside = max(abs(near.x), abs(near.z), abs(far.x), abs(far.z)) < size / 2
        if let relief, !isInside {
            if let wider { lay(wider, extent, c, f) }
            lay(relief, min(extent, GalileeField.size), c, f)
        } else if let picture { lay(picture, size, c, f) }
        let gap = 6 + 2 / ppm
        for border in [true, false] {
            let color = border ? Theme.ink.opacity(0.45) : Theme.onAction.opacity(ppm < 0.4 ? 1 : 0.8)
            for r in roads where r.low.x < far.x + gap && r.high.x > near.x - gap && r.low.z < far.z + gap && r.high.z > near.z - gap && (ppm >= 0.14 || r.width >= 3) {
                var way = Path()
                way.addLines(r.path.map { point(f, $0) })
                let width = max(r.width * ppm, ppm < 0.14 ? 0.94 : 1.66) + (border ? 1.45 : 0)
                c.stroke(way, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            }
        }
        var ways = Path()
        for s in routes {
            ways.move(to: point(f, Vec2(s.ax, s.az)))
            ways.addLine(to: point(f, Vec2(s.bx, s.bz)))
        }
        if ppm > 0.3 { c.stroke(ways, with: .color(Theme.onAction.opacity(0.75)), style: StrokeStyle(lineWidth: max(1.5, 2.4 * ppm), lineCap: .round, lineJoin: .round)) }
        // From afar the village is a texture of small blocks; nearby each house has its outline.
        let middle = f.world(f.width / 2, f.height / 2), reach = hypot(f.width, f.height) / 2 / ppm + 12
        c.fill(shape(houses, f, middle, reach), with: .color(Theme.accent.opacity(ppm > 1 ? 0.92 : 0.8)))
        if ppm > 1 {
            c.stroke(shape(houses, f, middle, reach), with: .color(Theme.ink.opacity(0.7)), lineWidth: 1)
            c.fill(shape(stalls, f, middle, reach), with: .color(Theme.gold))
        }
    }

    private func lay(_ image: Image, _ metres: Double, _ c: GraphicsContext, _ f: MapFrame) {
        let corner = f.screen(Vec2(-metres / 2, -metres / 2)), side = metres * f.pointsPerMetre
        c.draw(image, in: CGRect(x: corner.x, y: corner.y, width: side, height: side))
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
    /// Where somebody has to be found, and who needs him in the streets.
    var zone: Vec2?, zoneRadius = 0.0
    var needs: [Vec2] = []
}

private func marks(_ c: GraphicsContext, _ f: MapFrame, _ r: RadarState, scale: Double) {
    if r.route.count > 1 {
        var way = Path()
        way.addLines(r.route.map { point(f, $0) })
        c.stroke(way, with: .color(Theme.action), style: StrokeStyle(lineWidth: 3 * scale, lineCap: .round, lineJoin: .round, dash: [1, 7 * scale]))
    }
    if let zone = r.zone {
        let p = point(f, zone), size = max(9, r.zoneRadius * f.pointsPerMetre)
        let ring = Path(ellipseIn: CGRect(x: p.x - size, y: p.y - size, width: 2 * size, height: 2 * size))
        c.fill(ring, with: .color(Theme.gold.opacity(0.28)))
        c.stroke(ring, with: .color(Theme.gold), lineWidth: 2)
    }
    for (place, color) in [(r.goal, Theme.gold), (r.pin, Theme.onAction)] {
        guard let place else { continue }
        let p = point(f, place)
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

/// The whole region. One finger moves it, two change the scale and a tap marks a place.
struct MapPage: View {
    let model: GameModel
    let sheet: MapSheet
    @State private var frame: MapFrame?
    @State private var dragged = CGSize.zero
    @State private var pinched = 1.0
    @State private var refusal = ""
    @Environment(\.verticalSizeClass) private var height

    var body: some View {
        // On its side the phone has no height to give away: the words and buttons stand beside the map.
        Group {
            if height == .compact {
                HStack(spacing: 14) { chart; controls.frame(width: 270) }
            } else {
                VStack(spacing: 10) { chart; controls }
            }
        }
        .onChange(of: model.pin) { _, pin in if let pin { frame?.fit(model.radar.at, pin.at) } }
        .onChange(of: model.way.points) { _, line in if let pin = model.pin, line.count > 1 { frame?.fit(model.radar.at, pin.at, line) } }
    }

    private var chart: some View {
        GeometryReader { box in
            let f = frame ?? start(box.size)
            Canvas { c, _ in
                sheet.draw(c, f)
                places(c, f)
                boats(c, f)
                names(c, f)
                way(c, f)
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
    }

    /// They scroll only where they need more than half of the page.
    private var controls: some View {
        ViewThatFits(in: .vertical) {
            commands
            ScrollView { commands }
        }
    }

    private var commands: some View {
        VStack(spacing: 10) {
            Text(caption).font(.footnote).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 10) {
                Button("Onde estou") { frame?.street(model.radar.at) }.buttonStyle(SecondaryButton())
                Button("Região") { frame?.zoom = 1; frame?.center = Vec2(0, 0) }.buttonStyle(SecondaryButton())
                if model.pin != nil { Button("Remover marca") { model.setPin(nil) }.buttonStyle(SecondaryButton()) }
            }
            if model.pin != nil, model.way.canFollow {
                Button("Seguir", action: model.follow).buttonStyle(PrimaryButton())
                    .accessibilityHint("Ele anda sozinho até a marca. Mova o analógico para parar.").accessibilityIdentifier("seguir")
            }
            Button("Viajar a Jerusalém", action: model.enterTemple).buttonStyle(SecondaryButton())
                .accessibilityHint("Outra região: Casa de oração, Mateus 21:12–13").accessibilityIdentifier("viajar-templo")
            if let favour = model.favour, model.pin?.label != favour.label {
                Button("\(favour.objective) · marcar rumo") { model.setPin(favour.pin) }.buttonStyle(SecondaryButton())
                    .accessibilityHint(favour.guidance)
            }
        }
    }

    private var caption: String {
        if !refusal.isEmpty { return refusal }
        if let pin = model.pin {
            let note = model.lakeMarks.first { $0.pin.label == pin.label }?.note ?? "A seta do jogo aponta para lá."
            let straight = distance(pin.at, model.radar.at)
            if model.way.isPending { return "\(pin.label) · \(length(straight)) em linha reta. Procurando o caminho a pé…" }
            if let metres = model.way.metres { return "\(pin.label) · \(length(metres)) a pé. " + (model.way.block.map { $0 + "." } ?? note) }
            return "\(pin.label) · \(length(straight)). \(note)"
        }
        return "Toque numa casa, numa banca ou em terra firme para marcar um destino."
    }

    private func length(_ m: Double) -> String { m < 1000 ? "\(Int(m.rounded())) m" : String(format: "%.1f km", m / 1000).replacingOccurrences(of: ".", with: ",") }

    /// The whole way on foot, which the radar shows only near him.
    private func way(_ c: GraphicsContext, _ f: MapFrame) {
        guard model.way.points.count > 1 else { return }
        var line = Path()
        line.addLines(model.way.points.map { point(f, $0) })
        c.stroke(line, with: .color(Theme.onAction.opacity(0.9)), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
        c.stroke(line, with: .color(Theme.action), style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round))
    }

    private func start(_ size: CGSize) -> MapFrame {
        var f = MapFrame(width: size.width, height: size.height, size: sheet.extent)
        if Diagnostics.visits { return f }
        if let pin = model.pin { f.fit(model.radar.at, pin.at, model.way.points) } else { f.street(model.radar.at) }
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
            case .mission, .need:
                let r = m.kind == .mission ? 8.0 : 6.5
                shape.addLines([CGPoint(x: p.x, y: p.y - r), CGPoint(x: p.x + r, y: p.y), CGPoint(x: p.x, y: p.y + r), CGPoint(x: p.x - r, y: p.y)])
                shape.closeSubpath()
            case .fisher, .mount, .town: shape.addEllipse(in: CGRect(x: p.x - 6, y: p.y - 6, width: 12, height: 12))
            case .home:
                // A house with its door.
                shape.addLines([CGPoint(x: p.x - 9, y: p.y - 1), CGPoint(x: p.x, y: p.y - 10), CGPoint(x: p.x + 9, y: p.y - 1), CGPoint(x: p.x + 6, y: p.y - 1), CGPoint(x: p.x + 6, y: p.y + 8),
                                CGPoint(x: p.x - 6, y: p.y + 8), CGPoint(x: p.x - 6, y: p.y - 1)])
                shape.closeSubpath()
            }
            c.fill(shape, with: .color(m.kind == .fisher || m.kind == .home || m.kind == .mission ? Theme.gold : Theme.onAction))
            c.stroke(shape, with: .color(Theme.action), lineWidth: 1.5)
        }
    }

    private func places(_ c: GraphicsContext, _ f: MapFrame) {
        guard f.pointsPerMetre > 0.3 else { return }
        for p in model.foundPlaces {
            let at = point(f, p.at)
            c.fill(Path(ellipseIn: CGRect(x: at.x - 4, y: at.y - 4, width: 8, height: 8)), with: .color(Theme.action))
        }
    }

    /// The names of what is seen, each on its plate.
    private func names(_ c: GraphicsContext, _ f: MapFrame) {
        var labels: [(String, CGPoint)] = [], marks: [CGPoint] = []
        func isSeen(_ p: CGPoint) -> Bool { p.x > -12 && p.y > -12 && p.x < f.width + 12 && p.y < f.height + 12 }
        for m in model.lakeMarks {
            let p = point(f, m.pin.at)
            guard isSeen(p) else { continue }
            marks.append(p)
            // The names of the towns help from afar, where the streets are too small to be read.
            if m.kind == .home || m.kind == .mission, f.pointsPerMetre > 0.3 { labels.append((m.pin.label, p)) }
            if m.kind == .town, f.pointsPerMetre < 0.55 { labels.append((m.pin.label.replacingOccurrences(of: "Praça de ", with: ""), p)) }
        }
        if f.pointsPerMetre < 0.2 {
            for name in sheet.landNames {
                let p = point(f, name.at)
                if isSeen(p) { labels.append((name.text, p)) }
            }
        }
        if f.pointsPerMetre > 0.3 {
            for p in model.foundPlaces {
                let at = point(f, p.at)
                guard isSeen(at) else { continue }
                marks.append(at)
                labels.append((p.name, at))
            }
        }
        let texts = labels.map { c.resolve(Text($0.0).font(.caption.weight(.semibold)).foregroundStyle(Theme.onAction)) }
        let tags = zip(labels, texts).map { label, text -> MapTag in
            let size = text.measure(in: CGSize(width: 190, height: 40))
            return MapTag(label.0, at: (Double(label.1.x), Double(label.1.y)), size: (Double(size.width) + 16, Double(size.height) + 6))
        }
        let plates = MapTag.lay(tags, marks: marks.map { (Double($0.x), Double($0.y)) }, width: Double(f.width), height: Double(f.height))
        for (text, p) in zip(texts, plates) {
            let plate = CGRect(x: p.x, y: p.y, width: p.w, height: p.h)
            c.fill(Path(roundedRect: plate, cornerRadius: 9), with: .color(Theme.action.opacity(0.92)))
            c.draw(text, at: CGPoint(x: plate.midX, y: plate.midY))
        }
    }
}

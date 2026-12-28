import GTACore
import SwiftUI

/// The small map of the play with the progress of the mission under it, and beside it where he is. A tap opens the great map.
struct MiniMap: View {
    let sheet: MapSheet
    let state: RadarState
    let hud: HUDState
    let layout: PanelLayout
    let open: @MainActor () -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            if layout.isWide { words(.trailing) }
            // The bar is too thin for a finger and says nothing by itself: it belongs to the button.
            Button(action: open) {
                VStack(spacing: PanelLayout.bar.space) {
                    map
                    MissionProgress(done: hud.progress, steps: hud.steps, width: layout.side)
                }
            }
            .accessibilityLabel("Abrir o mapa").accessibilityValue("\(hud.place), \(hud.coordinates)").accessibilityIdentifier("radar")
            if !layout.isWide { words(.leading) }
        }
        // The names are part of a picture of a fixed size; VoiceOver reads them from the button.
        .dynamicTypeSize(.large)
    }

    private var map: some View {
        let middle = ReliefMap.middle(state.at, extent: sheet.extent)
        return ZStack {
            ReliefPiece(sheet: sheet, middle: middle, names: MapName.all(near: state.at, land: sheet.landNames)).equatable()
            Canvas { c, size in bearings(c, MapPiece(side: size.width, middle: middle, extent: sheet.extent)) }
        }
        .frame(width: layout.side, height: layout.side)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(.black.opacity(0.8), lineWidth: 2))
        .overlay(alignment: .topTrailing) {
            Text("N").font(.system(size: 8, weight: .heavy, design: .monospaced)).foregroundStyle(.white)
                .frame(width: 13, height: 13).background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 2)).padding(5)
        }
        .contentShape(Rectangle())
    }

    /// The way when it is long enough to be seen, where he goes and what he marked, and his arrow.
    private func bearings(_ c: GraphicsContext, _ f: MapPiece) {
        // Where the picture ends the arrow stays on its edge: the land goes on.
        let here = f.held(state.at)
        if let first = state.route.first, let last = state.route.last, hypot(first.x - last.x, first.z - last.z) > 1200 {
            var way = Path()
            way.addLines(state.route.map(f.point))
            c.stroke(way, with: .color(Theme.action), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round, dash: [1, 3]))
        }
        if let zone = state.zone {
            let p = f.held(zone), r = max(6, state.zoneRadius * f.scale), ring = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
            c.fill(ring, with: .color(Theme.playGold.opacity(0.35)))
            c.stroke(ring, with: .color(Theme.playGold), lineWidth: 1.4)
        }
        for place in state.needs {
            let p = f.point(place)
            guard p.x > 4, p.y > 4, p.x < f.side - 4, p.y < f.side - 4 else { continue }
            var mark = Path()
            mark.addLines([CGPoint(x: p.x, y: p.y - 4), CGPoint(x: p.x + 4, y: p.y), CGPoint(x: p.x, y: p.y + 4), CGPoint(x: p.x - 4, y: p.y)])
            mark.closeSubpath()
            c.fill(mark, with: .color(Theme.onAction))
            c.stroke(mark, with: .color(.black.opacity(0.75)), lineWidth: 1.2)
        }
        for (place, color) in [(state.pin, Color.white), (state.goal, Theme.playGold)] {
            guard let place else { continue }
            // Outside of the picture the mark stays on its edge. When he is almost there the ring goes around him.
            let p = f.held(place), isHere = hypot(p.x - here.x, p.y - here.y) < 9, r = isHere ? 9.5 : 3.6
            let ring = Path(ellipseIn: CGRect(x: (isHere ? here.x : p.x) - r, y: (isHere ? here.y : p.y) - r, width: 2 * r, height: 2 * r))
            c.stroke(ring, with: .color(.black.opacity(0.7)), lineWidth: 3.4)
            c.stroke(ring, with: .color(color), lineWidth: 1.8)
        }
        var arrow = Path()
        arrow.addLines([CGPoint(x: 0, y: -8.5), CGPoint(x: 5.6, y: 6.5), CGPoint(x: 0, y: 3.2), CGPoint(x: -5.6, y: 6.5)])
        arrow.closeSubpath()
        let turned = arrow.applying(CGAffineTransform(rotationAngle: state.heading * .pi / 180).concatenating(CGAffineTransform(translationX: here.x, y: here.y)))
        c.stroke(turned, with: .color(.black), style: StrokeStyle(lineWidth: 2.6, lineJoin: .round))
        c.fill(turned, with: .color(.white))
    }

    private func words(_ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 3) {
            Text(hud.place.uppercased()).font(.system(size: 14, weight: .bold)).kerning(0.3)
            Text(hud.coordinates).font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(Theme.playGold)
            if !hud.reference.isEmpty { Text(hud.reference.uppercased()).font(.system(size: 11, weight: .bold, design: .monospaced)) }
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .outlined()
        .veiled(0.55, reach: 20)
        .frame(width: layout.words.width, alignment: layout.isWide ? .trailing : .leading)
        .padding(.bottom, layout.wordsLift + PanelLayout.bar.space + PanelLayout.bar.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// From metres to points of the small map.
private struct MapPiece {
    let side: Double, middle: Vec2, scale: Double
    init(side: Double, middle: Vec2, extent: Double) { (self.side, self.middle, scale) = (side, middle, side / min(ReliefMap.window, extent)) }

    func point(_ p: Vec2) -> CGPoint { CGPoint(x: side / 2 + (p.x - middle.x) * scale, y: side / 2 + (p.z - middle.z) * scale) }
    func held(_ p: Vec2) -> CGPoint {
        let q = point(p)
        return CGPoint(x: clamp(q.x, 6, side - 6), y: clamp(q.y, 6, side - 6))
    }
}

/// Land, lake, roads and names. It is drawn again only when another piece of the region is in sight.
private struct ReliefPiece: View, Equatable {
    let sheet: MapSheet
    let middle: Vec2
    let names: [MapName]

    nonisolated static func == (a: Self, b: Self) -> Bool { a.middle == b.middle && a.names == b.names }

    var body: some View {
        Canvas { c, size in
            let f = MapPiece(side: size.width, middle: middle, extent: sheet.extent)
            if let paper = sheet.paper {
                let corner = f.point(Vec2(-sheet.extent / 2, -sheet.extent / 2)), side = sheet.extent * f.scale
                c.draw(paper, in: CGRect(x: corner.x, y: corner.y, width: side, height: side))
            }
            for name in names { write(name, c, f, size) }
        }
        .background(Theme.raised)
    }

    private func write(_ name: MapName, _ c: GraphicsContext, _ f: MapPiece, _ size: CGSize) {
        let p = f.point(name.at)
        guard p.x > 0, p.y > 0, p.x < f.side, p.y < f.side else { return }
        let isTown = name.kind == .town, ink = Theme.ink.opacity(isTown ? 0.95 : 0.6), small = max(0.86, min(1, f.side / 132))
        let text = isTown ? Text(name.text).font(.system(size: 8 * small, weight: .medium, design: .serif).italic())
            : Text(name.text.uppercased()).font(.system(size: 6.5 * small, weight: .medium, design: .serif).italic()).kerning(0.7)
        let drawn = c.resolve(text.foregroundStyle(ink)), box = drawn.measure(in: size)
        // To the right of its mark, or under it where the picture ends. Lands and waters have no mark.
        var at = CGPoint(x: p.x + (isTown ? 4 + box.width / 2 : 0), y: p.y)
        if isTown {
            c.fill(Path(CGRect(x: p.x - 1.5, y: p.y - 1.5, width: 3, height: 3)), with: .color(Theme.ink))
            if at.x + box.width / 2 > f.side - 2 { at = CGPoint(x: p.x, y: p.y + 8) }
        }
        at.x = clamp(at.x, box.width / 2 + 3, max(box.width / 2 + 3, f.side - box.width / 2 - 3))
        c.draw(drawn, at: at)
    }
}

/// One piece of the bar for each mission; the one that he lives now fills as he comes near.
struct MissionProgress: View {
    let done: Double
    let steps: Int
    let width: Double

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(0..<steps), id: \.self) { i in
                let long = (width - 3 * Double(steps - 1)) / Double(steps)
                ZStack(alignment: .leading) {
                    Rectangle().fill(.black.opacity(0.6))
                    Rectangle().fill(Theme.playGold).frame(width: long * clamp(done - Double(i)))
                }
                .frame(width: long, height: PanelLayout.bar.height)
            }
        }
        .frame(width: width, height: PanelLayout.bar.height)
    }
}

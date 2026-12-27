import Foundation
import simd
import SkyCore

/// What a pilot wants to know at every moment, written on the picture of both cockpits, whose own dials lie far down: the
/// heading at the top, height, speed and load in the upper right corner, guns and fuel at the left edge, power and climb at
/// the right one. Over the simple cockpit the tape of the compass takes the place of the heading, and the figures of the
/// corner stand beside the radar scope.
struct Figures {
    static let color = SIMD4<Float>(1.0, 0.87, 0.36, 0.96)
    /// The load, when the wing gives all it has: pulling harder is of no use.
    static let limit = SIMD4<Float>(1.0, 0.60, 0.22, 0.96)

    let canvas: SIMD2<Float>
    /// The mirrors, which nothing may cover, where they hang while the pilot looks ahead: `CombatHUD.mirrorsAtRest`. The
    /// figures keep their places when he looks down or elsewhere and a mirror passes under them.
    let glasses: [Area]
    /// The map while it is open. It hides whatever is written under it.
    var paper: Area?
    /// The tape of the compass runs along the upper edge.
    var hasTape = false
    /// The radar scope fills the corner.
    var hasScope = false

    /// The lines of the upper right corner stand beside the scope, or below it where the large map lies beside it, and in a
    /// window so narrow that they would reach into the advice.
    private var isUnderScope: Bool {
        guard hasScope else { return false }
        if paper?.meets(Area(canvas.x - 340, 14, 170, 170)) == true { return true }
        return canvas.x < 1_230 && !glasses.contains(where: Area(canvas.x - 194, 164, 180, 170).meets)
    }
    private var drop: Float { isUnderScope ? 152 : 0 }
    /// What the three figures in that corner take. Whatever else stands there begins so much lower.
    var corner: Float { 82 + drop }
    /// Where the lines of that corner end.
    var cornerEdge: Float { canvas.x - 20 - (hasScope && !isUnderScope ? 150 : 0) }

    /// The mirror that hangs over the middle of the picture, if there is one.
    private var above: Area? {
        let middle = canvas.x / 2
        return glasses.first {
            $0.origin.x < middle + 40 && $0.origin.x + $0.extent.x > middle - 40 && $0.origin.y < canvas.y * 0.3 && $0.origin.y + $0.extent.y > 0
        }
    }

    /// How far load, which presses the head down, lifts the mirrors in the picture: about three g of it.
    private var travel: Float { canvas.y * 0.045 }

    /// Foot of the heading: in the middle of the upper edge, or under a mirror that leaves no room there. A periscope,
    /// which hangs so near the edge that load lifts it up to the figure, has it right under itself as well; under a
    /// mirror that reaches farther down the figure stays at the edge and the mirror comes up to it in a hard turn. Where
    /// the large map lies under the mirror it stays at the edge too, on the casing.
    var heading: SIMD2<Float> {
        guard !hasTape else { return SIMD2(canvas.x / 2, 71) }
        let edge = SIMD2(canvas.x / 2, 38)
        guard let above else { return edge }
        let under = SIMD2(canvas.x / 2, above.origin.y + above.extent.y + 30)
        guard above.origin.y < 50 || above.origin.y < 50 + travel && under.y < canvas.y * 0.28 else { return edge }
        if let paper, paper.meets(Area(under.x - 40, under.y - 24, 80, 30)) { return edge }
        return under
    }

    /// The room the heading takes.
    var headingArea: Area { hasTape ? Area(heading.x - 206, 14, 412, 63) : Area(heading.x - 34, heading.y - 22, 68, 28) }

    /// Foot of the advice for take-off and landing: under the heading, or under a mirror that hangs right there, or below
    /// the sight where mirrors at the sides reach in under that one as well.
    var advice: Float {
        let under = heading.y + 34
        let lines = [under] + (above.map { [max(under, $0.origin.y + $0.extent.y + 30)] } ?? []) + [canvas.y / 2 + 130]
        // The figures beside the scope reach in under the tape in a narrow window.
        let closed = glasses + (hasScope ? [Area(cornerEdge - 134, 14 + drop, 134, 78)] : [])
        return lines.first { line in !closed.contains(where: Self.strip(of: line, in: canvas).meets) } ?? lines[0]
    }

    /// Middle of the advice: that of the picture, or beside the map on the wall where the strip would reach into it and
    /// the mirrors leave it room there.
    var adviceMiddle: Float {
        let middle = canvas.x / 2
        guard let paper, paper.origin.x > middle, Self.strip(of: advice, in: canvas).meets(paper) else { return middle }
        let beside = max(320, paper.origin.x - 318)
        return glasses.contains(where: Self.strip(of: advice, in: canvas, middle: beside).meets) ? middle : beside
    }

    /// The middle of the foot of the advice where the lines at the left edge take the room `left`: below them if the
    /// strip, moved beside the map on the wall, would reach them. If that is not free of `others`, the rest of the figures,
    /// it goes to the nearest place that is, a little to the side first.
    func advicePlace(beside left: Area?, clear others: [Area] = []) -> SIMD2<Float> {
        var home = SIMD2(adviceMiddle, advice)
        if let left, Self.strip(of: advice, in: canvas, middle: adviceMiddle).meets(left) { home.y = min(left.origin.y + left.extent.y + 28, canvas.y - 62) }
        let closed = glasses + [left, paper].compactMap { $0 } + others
        func isFree(_ place: SIMD2<Float>) -> Bool { !closed.contains(where: Self.strip(of: place.y, in: canvas, middle: place.x).meets) }
        guard !isFree(home) else { return home }
        let reach = Int((canvas.x / 2 - 314) / 12)
        for foot in [home.y, heading.y + 34, canvas.y / 2 + 130, canvas.y / 2 + 160, canvas.y - 62] {
            for step in 0...max(reach, 0) {
                for side: Float in [-1, 1] where isFree(SIMD2(canvas.x / 2 + side * Float(step) * 12, foot)) { return SIMD2(canvas.x / 2 + side * Float(step) * 12, foot) }
            }
        }
        return home
    }

    /// Feet of the two warnings in the middle of the picture, the alarm of a missile and the word for a stall: below a
    /// mirror that hangs there, and below the advice where that stands in their way. `advice` is its foot while it
    /// shows. The word takes the line of the alarm while no missile is on its way, which keeps it off the sight under a
    /// mirror that hangs low.
    func warnings(under advice: Float? = nil, isHunted: Bool) -> (alarm: Float, stall: Float) {
        var alarm = max(canvas.y * 0.30 + 17, above.map { $0.origin.y + $0.extent.y + 26 } ?? 0, heading.y > 38 ? heading.y + 28 : 0)
        if let advice, advice + 14 > alarm - 24, advice - 24 < alarm + 29 { alarm = advice + 40 }
        return (alarm, max(canvas.y * 0.35, isHunted ? alarm + 23 : alarm))
    }

    /// Foot of the large word in the middle that ends a flight, below a mirror that hangs there.
    var title: Float { max(canvas.y / 2 - 120, above.map { $0.origin.y + $0.extent.y + 38 } ?? 0, heading.y > 38 ? heading.y + 40 : 0) }

    /// The room the longest advice takes when its foot is at that height: the one on the approach, with the side of the
    /// runway, the way to it, the height and both speeds.
    static func strip(of line: Float, in canvas: SIMD2<Float>, middle: Float? = nil) -> Area {
        Area((middle ?? canvas.x / 2) - 312, line - 24, 624, 38)
    }

    /// `verdict` is the line that ends the mission, once it is decided. Returns the room of the lines at the left edge,
    /// for what stands below them, and that of all the others.
    @discardableResult
    func paint(_ r: PanelReadings, verdict: (String, SIMD4<Float>)? = nil, on hud: inout HUDCanvas) -> (left: Area, others: [Area]) {
        let ink = Self.color, alarm = CombatHUD.warning
        let degrees = (r.heading.degrees + 360).rounded().truncatingRemainder(dividingBy: 360)
        if !hasTape { hud.text(String(format: "%03.0f°", degrees), at: heading, size: 24, color: ink, align: .center) }

        // Over the sea, as the altimeter has it, in steps that do not flicker.
        let height = abs(r.altitude) < 1_000 ? r.altitude.rounded() : (r.altitude / 10).rounded() * 10
        let edge = cornerEdge
        hud.text("\(Self.grouped(Int(height))) m", at: SIMD2(edge, 36 + drop), size: 19, color: ink, align: .right)
        hud.text("\(Self.grouped(Int((r.airspeed * 3.6).rounded()))) km/h", at: SIMD2(edge, 60 + drop), size: 19, color: r.isStalling ? alarm : ink, align: .right)
        hud.text(String(format: "%.1f G", abs(r.loadFactor) < 0.05 ? 0 : r.loadFactor), at: SIMD2(edge, 84 + drop), size: 19,
                 color: r.loadFactor > r.maxLoadFactor || r.loadFactor < -3 ? alarm : r.isAtLimit ? Self.limit : ink, align: .right)

        var left: [(String, SIMD4<Float>)] = []
        if r.isEndless {
            left += [r.rounds == nil ? nil : tr("기총", "Guns"), tr("연료", "Fuel")].compactMap { $0 }.map { ("\($0) \(CombatHUD.endless)", ink) }
        } else {
            if let rounds = r.rounds { left.append((tr("기총 \(Self.grouped(rounds))발", "Guns \(Self.grouped(rounds))"), rounds == 0 ? alarm : ink)) }
            left.append((tr("연료", "Fuel") + " \(Int((r.fuel * 100).rounded()))%", r.fuel < 0.15 ? alarm : ink))
        }
        var state: [String] = []
        if r.gear > 0.01 { state.append(r.gear > 0.99 ? tr("착륙장치 내림", "Gear down") : tr("착륙장치 작동 중", "Gear moving")) }
        if r.flaps > 0.01 { state.append(tr("플랩", "Flaps") + " \(Int((r.flaps * 100).rounded()))%") }
        if r.isOnWheels {
            if r.brakes > 0.01 { state.append(tr("바퀴 브레이크", "Wheel brakes")) }
        } else if r.airbrake > 0.01 {
            state.append(tr("에어브레이크", "Airbrake"))
        }
        if !state.isEmpty { left.append((state.joined(separator: " · "), ink)) }

        // Power, more of it, climb and the end of the mission.
        let climb = abs(r.verticalSpeed) < 0.05 ? 0 : r.verticalSpeed
        let power = (tr("출력", "Power") + " \(Int((r.throttle * 100).rounded()))%", ink), more = (r.boostWord, Self.limit)
        let rest = [(String(format: tr("상승 %+.1f m/s", "Climb %+.1f m/s"), climb), ink)], end = [verdict].compactMap { $0 }
        let now = [power] + (r.boost > 0.01 ? [more] : []) + rest
        var others = [headingArea, Area(edge - 130, 16 + drop, 130, 74)] + (hasScope ? [Area(canvas.x - 166, 14, 152, 164)] : [])
        // Where a mirror and the map leave no room at the right edge, these lines stand under the ones at the left: the
        // end of the mission first, then all of them. The line for more power counts even while it is not there, so that
        // the others do not change sides whenever it comes and goes.
        let full = [power, more] + rest, stays = [full + end, full].map { room(for: $0, align: .right) != nil }
        let right = stays[0] ? now + end : stays[1] ? now : []
        left += stays[0] ? [] : stays[1] ? end : now + end
        if !right.isEmpty, let top = room(for: right, align: .right) { others.append(write(right, top: top, align: .right, on: &hud)) }
        return (write(left, top: room(for: left, align: .left) ?? Self.rest(in: canvas), align: .left, on: &hud), others)
    }

    private static let size: Float = 15, pitch: Float = 21

    /// Where lines at an edge of the picture begin if nothing is in their way: a little above half way down.
    private static func rest(in canvas: SIMD2<Float>) -> Float { canvas.y / 2 - 44 }

    /// Foot of the lowest of the lines FlightSession writes in the upper right corner under the three figures: missiles,
    /// autopilot and mouse.
    var cornerFoot: Float { corner + 96 }

    /// The room those lines take.
    var cornerLines: Area { Area(cornerEdge - 170, corner + 14, 170, cornerFoot - corner - 8) }

    /// Where lines at an edge of the picture can begin: at their usual height, else under the mirror or the map that is
    /// in the way there, else above it. Nil if that edge has no room for them below the upper quarter of the picture,
    /// which belongs to other lines, and at the right below the lines of the corner.
    private func room(for lines: [(String, SIMD4<Float>)], align: HUDAlignment) -> Float? {
        // Lines above a mirror keep clear of the way load lifts it as well.
        let closed = glasses.map { Area($0.origin.x, $0.origin.y - travel, $0.extent.x, $0.extent.y + travel) } + [paper].compactMap { $0 }
        let height = Float(lines.count) * Self.pitch, rest = Self.rest(in: canvas)
        // The frame round them is as wide as figures of the usual length, and grows in steps, so that a digit more or less
        // does not send the lines to another place.
        let widest = lines.map { Typesetter.width($0.0, size: Self.size) }.max() ?? 0, width = max(120, (widest / 40).rounded(.up) * 40)
        let ceiling = align == .right ? max(canvas.y * 0.25, cornerFoot + 8) : canvas.y * 0.25
        let tops = [max(rest, ceiling)] + closed.flatMap { [$0.origin.y + $0.extent.y + 8, $0.origin.y - height - 8] }
        let free = tops.filter { top in
            let frame = Area(align == .left ? 14 : canvas.x - 26 - width, top - 4, width + 12, height + 8)
            return top >= ceiling && top + height <= canvas.y - 56 && !closed.contains(where: frame.meets)
        }
        return free.filter { $0 >= rest }.min() ?? free.max()
    }

    /// Returns the room the lines take.
    private func write(_ lines: [(String, SIMD4<Float>)], top: Float, align: HUDAlignment, on hud: inout HUDCanvas) -> Area {
        let x = align == .left ? 20 : canvas.x - 20
        for (i, line) in lines.enumerated() {
            hud.text(line.0, at: SIMD2(x, top + 17 + Float(i) * Self.pitch), size: Self.size, color: line.1, align: align)
        }
        let widest = lines.map { Typesetter.width($0.0, size: Self.size) }.max() ?? 0
        return Area(align == .left ? x : x - widest, top, widest, Float(lines.count) * Self.pitch)
    }

    /// 12,345
    static func grouped(_ number: Int) -> String {
        var digits = String(abs(number)), result = ""
        while digits.count > 3 {
            result = "," + digits.suffix(3) + result
            digits.removeLast(3)
        }
        return (number < 0 ? "-" : "") + digits + result
    }
}

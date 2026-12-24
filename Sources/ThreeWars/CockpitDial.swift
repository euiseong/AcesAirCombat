import Foundation
import simd

/// One round instrument: what is printed on its face, and what moves over it or behind it.
///
/// Units are the radius of the glass, the middle is the origin, y runs up, angles are degrees clockwise from the top.
/// Readings come from `PanelReadings`, which is in SI units and radians; turn them into the instrument's own units
/// where they are read: `{ $0.airspeed.mph }`.
///
///     var dial = Dial(inches: 2.75, .american)
///     dial.scale([(0, 0), (100, 45), (300, 180), (700, 340)])      // value and angle; straight lines in between
///     dial.ticks(every: 50, length: 0.13)
///     dial.numbers(every: 100)
///     dial.word("MPH", 0, -0.35, size: 0.12)
///     dial.redline(505)
///     dial.hand(.lance) { $0.airspeed.mph }
///
/// `scale` starts a new scale; marks, bands and hands belong to the latest one. A second scale with another `at` and
/// `radius` makes a sub-dial. Things that move are drawn over each other in the order they are added.
struct Dial {
    typealias Reading = (PanelReadings) -> Double

    /// The shape of a pointer. Lengths and widths in radii.
    enum Pointer {
        case lance          // slim at the hub, widest past the middle, sharp tip
        case needle         // a plain taper
        case arrow          // a shaft with a broad head
        case leaf           // the short broad hand of altimeters and clocks
        case bar            // the same width all along, as in a turn indicator
        case outline([Float2])   // your own, pointing up, before it is turned

        func outline(length: Float, width: Float, tail: Float) -> [Float2] {
            let w = width / 2
            let half: [Float2]
            switch self {
            case .lance: half = [Float2(w * 0.8, -tail), Float2(w * 0.45, 0), Float2(w, length * 0.62), Float2(w * 0.75, length * 0.80), Float2(w * 0.08, length)]
            case .needle: half = [Float2(w * 0.9, -tail), Float2(w, 0), Float2(w * 0.25, length)]
            case .arrow: half = [Float2(w * 0.35, -tail), Float2(w * 0.35, length * 0.72), Float2(w, length * 0.72), Float2(w * 0.06, length)]
            case .leaf: half = [Float2(w * 0.35, -tail), Float2(w * 0.35, length * 0.25), Float2(w, length * 0.62), Float2(w * 0.06, length)]
            case .bar: half = [Float2(w, -tail), Float2(w, length)]
            case .outline(let own): return own
            }
            return half + half.reversed().map { Float2(-$0.x, $0.y) }
        }
    }

    /// The opening through which a moving picture is seen.
    enum Opening {
        case disc(Float)            // radius
        case box(Float, Float)      // width and height
    }

    /// Where a moving picture stands: the point of it that shows in the middle of the opening, and how far it is turned.
    struct Shift {
        var x = 0.0, y = 0.0, turned = 0.0
    }

    struct Picture {
        var size: Float2            // in radii of the dial
        var paint: (Painter) -> Void
    }

    enum Work {
        case hand(at: Float2, outline: [Float2], ink: UInt32, hub: Float, degrees: Reading)
        case bead(at: Float2, radius: Float, size: Float, ink: UInt32, degrees: Reading)
        case window(at: Float2, Opening, Picture, roller: Bool, shift: (PanelReadings) -> Shift)
        case ball(at: Float2, radius: Float, Picture, facesPilot: Bool, turn: (PanelReadings) -> (pitch: Double, roll: Double, heading: Double))
        case cover(at: Float2, outline: [Float2], ink: UInt32)     // fixed, but in front of what moves
        case lamp(at: Float2, size: Float, ink: UInt32, isOn: (PanelReadings) -> Bool)
    }

    var radius: Float               // m, of the glass
    var lettering: Lettering
    var face: UInt32
    var ink: UInt32
    var isGlazed = true
    private(set) var prints: [(Painter) -> Void] = []
    private(set) var works: [Work] = []
    private var sweep: [(value: Double, angle: Double)] = [(0, 0), (1, 360)]
    private var center = Float2.zero
    private var reach: Float = 0.94

    init(radius: Float, _ lettering: Lettering, face: UInt32 = Ink.dial, ink: UInt32 = Ink.white) {
        self.radius = radius
        self.lettering = lettering
        self.face = face
        self.ink = ink
    }

    init(inches: Float, _ lettering: Lettering, face: UInt32 = Ink.dial, ink: UInt32 = Ink.white) {
        self.init(radius: inches * 0.0127, lettering, face: face, ink: ink)
    }

    // MARK: Scales

    /// Values with their angles, in rising order. Values beyond the ends stop there, unless the scale goes round and
    /// round: then give a full turn, such as [(0, 0), (1_000, 360)], and `turns: true` to the hand.
    mutating func scale(_ points: [(Double, Double)], at center: Float2 = .zero, radius: Float = 0.94) {
        sweep = points.map { (value: $0.0, angle: $0.1) }
        self.center = center
        reach = radius
    }

    /// The latest scale, to go back to it after a sub-dial.
    var currentScale: [(Double, Double)] { sweep.map { ($0.value, $0.angle) } }

    static func angle(_ value: Double, _ sweep: [(value: Double, angle: Double)], turns: Bool = false) -> Double {
        if turns {
            let first = sweep[0], last = sweep[sweep.count - 1]
            return first.angle + (value - first.value) / (last.value - first.value) * (last.angle - first.angle)
        }
        guard value.isFinite, value > sweep[0].value else { return sweep[0].angle }
        for (a, b) in zip(sweep, sweep.dropFirst()) where value <= b.value {
            return a.angle + (b.angle - a.angle) * (value - a.value) / (b.value - a.value)
        }
        return sweep[sweep.count - 1].angle
    }

    private func steps(_ step: Double, _ range: ClosedRange<Double>?) -> [Double] {
        let low = range?.lowerBound ?? sweep[0].value, high = range?.upperBound ?? sweep[sweep.count - 1].value
        let first = (low / step - 1e-6).rounded(.up), last = (high / step + 1e-6).rounded(.down)
        guard last >= first else { return [] }
        var values = (Int(first)...Int(last)).map { Double($0) * step }
        // On a full circle the end lies on the start.
        let span = Self.angle(high, sweep) - Self.angle(low, sweep)
        if abs(span) > 359.5, values.count > 1, abs(values[values.count - 1] - high) < step * 1e-3 { values.removeLast() }
        return values
    }

    /// Marks that point outward from `radius - length` to the radius of the scale.
    mutating func ticks(every step: Double, _ range: ClosedRange<Double>? = nil, length: Float = 0.09, width: Float = 0.016, ink: UInt32? = nil) {
        ticks(steps(step, range), length: length, width: width, ink: ink)
    }

    mutating func ticks(_ values: [Double], length: Float = 0.09, width: Float = 0.016, ink: UInt32? = nil) {
        let angles = values.map { Float(Self.angle($0, sweep)) }, center = center, reach = reach, ink = ink ?? self.ink
        prints.append { p in
            for a in angles { p.line(center + Painter.onDial(reach - length, a), center + Painter.onDial(reach, a), width: width, ink) }
        }
    }

    /// Figures `inset` inside the radius of the scale. `factor` turns the value into what is printed: 0.01 for hundreds.
    mutating func numbers(
        every step: Double, _ range: ClosedRange<Double>? = nil, factor: Double = 1, inset: Float = 0.26, size: Float = 0.15,
        digits: Int = 0, ink: UInt32? = nil, followsScale: Bool = false
    ) {
        numbers(steps(step, range), factor: factor, inset: inset, size: size, digits: digits, ink: ink, followsScale: followsScale)
    }

    mutating func numbers(
        _ values: [Double], factor: Double = 1, inset: Float = 0.26, size: Float = 0.15, digits: Int = 0, ink: UInt32? = nil,
        followsScale: Bool = false
    ) {
        let texts = values.map { (String(format: "%.\(digits)f", $0 * factor + 1e-9), Float(Self.angle($0, sweep))) }
        let center = center, reach = reach, ink = ink ?? self.ink
        prints.append { p in
            for (text, a) in texts { p.text(text, center + Painter.onDial(reach - inset, a), size: size, ink, turned: followsScale ? a : 0) }
        }
    }

    /// Words at the places of values, for scales such as E - 1/2 - F.
    mutating func names(_ names: [(Double, String)], inset: Float = 0.26, size: Float = 0.15, ink: UInt32? = nil) {
        let texts = names.map { ($0.1, Float(Self.angle($0.0, sweep))) }, center = center, reach = reach, ink = ink ?? self.ink
        prints.append { p in for (text, a) in texts { p.text(text, center + Painter.onDial(reach - inset, a), size: size, ink) } }
    }

    /// A coloured arc along the scale.
    mutating func band(_ from: Double, _ to: Double, _ ink: UInt32, width: Float = 0.055) {
        let a = Float(Self.angle(from, sweep)), b = Float(Self.angle(to, sweep)), center = center, reach = reach
        prints.append { $0.arc(center, reach - width / 2, from: a, to: b, width: width, ink) }
    }

    mutating func redline(_ value: Double, length: Float = 0.17) { ticks([value], length: length, width: 0.032, ink: Ink.red) }

    // MARK: Print

    mutating func word(_ text: String, _ x: Float, _ y: Float, size: Float = 0.1, ink: UInt32? = nil, narrow: Float = 1) {
        let ink = ink ?? self.ink
        prints.append { $0.text(text, Float2(x, y), size: size, ink, narrow: narrow) }
    }

    /// Anything else that is printed on the face.
    mutating func paint(_ draw: @escaping (Painter) -> Void) { prints.append(draw) }

    // MARK: Things that move

    /// A pointer on the latest scale.
    mutating func hand(
        _ kind: Pointer = .lance, length: Float = 0.86, width: Float = 0.085, tail: Float = 0.22, ink: UInt32? = nil,
        hub: Float = 0.065, turns: Bool = false, _ read: @escaping Reading
    ) {
        let sweep = sweep
        works.append(.hand(at: center, outline: kind.outline(length: length * reach / 0.94, width: width, tail: tail), ink: ink ?? self.ink, hub: hub) {
            Self.angle(read($0), sweep, turns: turns)
        })
    }

    /// The ball of a slip indicator, rolling in a tube that bends round a point `radius` above `at`.
    mutating func bead(_ x: Float, _ y: Float, radius: Float = 1.6, size: Float = 0.085, ink: UInt32 = 0x0A0A0A, _ degrees: @escaping Reading) {
        works.append(.bead(at: Float2(x, y), radius: radius, size: size, ink: ink, degrees: degrees))
    }

    /// A picture that moves behind an opening: compass cards, tapes, flags, the bar of a gyro horizon.
    mutating func window(_ x: Float, _ y: Float, _ opening: Opening, _ picture: Picture, roller: Bool = false, _ shift: @escaping (PanelReadings) -> Shift) {
        works.append(.window(at: Float2(x, y), opening, picture, roller: roller, shift: shift))
    }

    /// Figures on rollers. The last one turns steadily and the others follow as it passes nine.
    /// - Parameter fixed: zeros printed after the rollers, which never move
    mutating func counter(
        _ x: Float, _ y: Float, digits: Int, fixed: Int = 0, cell: Float2, face: UInt32 = 0x0A0A0A, ink: UInt32? = nil, _ read: @escaping Reading
    ) {
        let ink = ink ?? self.ink
        let strip = Picture(size: Float2(cell.x, cell.y * 12)) { p in
            p.fill(face)
            for i in -1...10 { p.text(String((i + 10) % 10), Float2(0, (Float(i) - 4.5) * cell.y), size: cell.y * 0.66, ink) }
        }
        let left = x - cell.x * Float(digits + fixed - 1) / 2
        for place in 0..<digits {
            works.append(.window(at: Float2(left + cell.x * Float(digits - 1 - place), y), .box(cell.x * 0.94, cell.y * 1.25), strip, roller: true) {
                Shift(y: (Self.roller(max(read($0), 0), place: place) - 4.5) * Double(cell.y))
            })
        }
        for i in 0..<fixed {
            let at = Float2(left + cell.x * Float(digits + i), y)
            prints.append { p in
                p.rect(at.x, at.y, cell.x * 0.94, cell.y * 1.25, face)
                p.text("0", at, size: cell.y * 0.66, ink)
            }
        }
    }

    /// 0..<10: what the roller for 10^place shows of `value`, halfway to the next figure while the one below passes nine.
    static func roller(_ value: Double, place: Int) -> Double {
        var share = value.truncatingRemainder(dividingBy: 10)
        var rest = (value / 10).rounded(.down)
        for _ in 0..<place {
            let carry = max(share - 9, 0)
            share = rest.truncatingRemainder(dividingBy: 10) + carry
            rest = (rest / 10).rounded(.down)
        }
        return share
    }

    /// A small flag or shutter that shows one of several faces, the first when `read` gives 0.
    mutating func flag(_ x: Float, _ y: Float, _ size: Float2, _ faces: [(text: String, face: UInt32, ink: UInt32)], _ read: @escaping (PanelReadings) -> Int) {
        let count = faces.count
        let picture = Picture(size: Float2(size.x, size.y * Float(count))) { p in
            for (i, one) in faces.enumerated() {
                let y = (Float(i) - Float(count - 1) / 2) * size.y
                p.rect(0, y, size.x * 1.2, size.y * 1.02, one.face)
                p.text(one.text, Float2(0, y), size: size.y * 0.5, one.ink, narrow: min(1, 1.5 * size.x / max(size.y * Painter.width(one.text, p.lettering), 0.01)))
            }
        }
        works.append(.window(at: Float2(x, y), .box(size.x, size.y), picture, roller: false) {
            Shift(y: (Double(min(max(read($0), 0), count - 1)) - Double(count - 1) / 2) * Double(size.y))
        })
    }

    /// A globe that keeps still in space while the aircraft turns round it. Its picture runs over 360 degrees of heading
    /// and 180 of pitch, in degrees, with north and the horizon in the middle. `facesPilot` turns that middle toward the eye
    /// of the pilot who sits back to read his dials, or a globe low on the panel seems to read too high.
    mutating func ball(
        _ x: Float = 0, _ y: Float = 0, radius: Float, facesPilot: Bool = false, paint: @escaping (Painter) -> Void,
        turn: @escaping (PanelReadings) -> (pitch: Double, roll: Double, heading: Double)
    ) {
        works.append(.ball(at: Float2(x, y), radius: radius, Picture(size: Float2(360, 180), paint: paint), facesPilot: facesPilot, turn: turn))
    }

    /// Something fixed in front of what moves, such as the little aircraft of an artificial horizon.
    mutating func cover(_ outline: [Float2], _ ink: UInt32, at: Float2 = .zero) { works.append(.cover(at: at, outline: outline, ink: ink)) }

    mutating func lamp(_ x: Float, _ y: Float, size: Float = 0.1, _ ink: UInt32, _ isOn: @escaping (PanelReadings) -> Bool) {
        works.append(.lamp(at: Float2(x, y), size: size, ink: ink, isOn: isOn))
    }
}

/// From SI into the units printed on instruments.
extension Double {
    var mph: Double { self / 0.44704 }
    var knots: Double { self * 3600 / 1852 }
    var kmh: Double { self * 3.6 }
    var feet: Double { self / 0.3048 }
    var feetPerMinute: Double { self / 0.3048 * 60 }
    var inHg: Double { self / 3386.39 }
    var ata: Double { self / 98_066.5 }
    var psi: Double { self / 6894.76 }
    var mmHg: Double { self / 133.322 }
    var pounds: Double { self / 0.45359 }
}

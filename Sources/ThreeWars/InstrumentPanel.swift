import Foundation
import simd
import SkyCore

/// What the pilot can read at this moment. Angles in radians, speeds in m/s.
struct PanelReadings {
    var era: Era
    var airspeed = 0.0          // indicated
    var fullScaleSpeed = 250.0  // right end of the airspeed dial
    var altitude = 0.0
    var heading = 0.0           // clockwise from north
    var pitch = 0.0
    var bank = 0.0              // right wing down
    var throttle = 0.0
    var boost = 0.0
    var isJet = false           // whose boost is an afterburner
    var fuel = 1.0              // fraction
    var loadFactor = 1.0
    var maxLoadFactor = 8.0
    var gear = 0.0
    var flaps = 0.0
    var airbrake = 0.0
    var verticalSpeed = 0.0     // m/s
    var isOnWheels = false
    var brakes = 0.0            // of the wheels
    var isStalling = false
    var isAtLimit = false       // the wing gives all it has
    var rounds: Int?            // nil for an aircraft without guns
    var isEndless = false       // neither rounds nor fuel run out

    // For the instruments of the real cockpit, which `CockpitGauges` keeps up to date.
    var trueAirspeed = 0.0
    var mach = 0.0
    var alpha = 0.0
    var height = 0.0            // over the ground, m
    var climb = 0.0             // as a vertical speed indicator shows it, late
    var turnRate = 0.0          // rad/s, to the right
    var slip = 0.0              // rad, how far the ball hangs to the right
    var highestLoad = 1.0       // of this flight, g
    var lowestLoad = 1.0
    var rpm = 0.0
    var rpmShare = 0.0          // 1 is what the maker calls 100 %
    var manifold = 101_325.0    // Pa, absolute
    var exhaust = 15.0          // all temperatures in degrees Celsius
    var coolant = 15.0
    var oilHeat = 15.0
    var oilPressure = 0.0       // Pa
    var outsideAir = 15.0
    var fuelMass = 0.0          // kg
    var clock = 43_200.0        // s since midnight
    var flightTime = 0.0
    var stick = SIMD2<Double>.zero      // right, back; -1...1
    var pedals = 0.0            // right foot forward
    var throttleLever = 0.0
    var gearLever = 0.0         // 1 down
    var flapLever = 0.0
    var fires = false
    var missiles: [Int] = []    // left, by kind
    var missile = 0             // the kind chosen
    var missileIsReady = false
    var onFire = false
    var isDamaged = false
    var isHunted = false        // a missile is on its way
    var threatBearing: Double?  // of the nearest one, rad to the right of the nose
    var threatIsGround = false  // a radar on the ground guides it
    var targetRange: Double?    // of the chosen enemy, m, when he is ahead
    var contacts: [RadarContact] = []
}

/// Something in front of the aircraft that a radar could show.
struct RadarContact {
    var bearing: Double         // rad to the right of the nose
    var elevation: Double
    var range: Double           // m
    var isTarget = false
    var isFriend = false
}

extension PanelReadings {
    /// What the pilot has switched on beyond full power.
    var boostWord: String { isJet ? tr("후기 연소", "Afterburner") : tr("비상 출력", "Emergency power") }

    /// Whether the chosen enemy shows on a scope that reaches so far, m, and so many degrees to each side.
    func tracks(within range: Double, _ halfAngle: Double) -> Bool {
        contacts.contains { $0.isTarget && $0.range <= range && max(abs($0.bearing), abs($0.elevation)) <= halfAngle.radians }
    }

    init(_ model: FlightModel) {
        self.init(era: model.spec.theater.era)
        let state = model.state
        let nose = state.attitude.act(BodyAxis.forward)
        airspeed = model.readout.indicatedAirspeed
        fullScaleSpeed = era == .ww2 ? 250 : 400
        altitude = state.position.y
        heading = atan2(nose.x, -nose.z)
        pitch = asin(nose.y.clamped(-1, 1))
        bank = atan2(-state.attitude.act(BodyAxis.right).y, state.attitude.act(BodyAxis.up).y)
        throttle = state.power
        boost = state.boost
        if case .jet = model.spec.engine { isJet = true }
        fuel = state.fuel / model.spec.mass.fuelCapacity
        loadFactor = model.readout.loadFactor
        maxLoadFactor = model.spec.aero.maxG
        gear = state.gear
        flaps = state.flaps
        airbrake = state.airbrake
        verticalSpeed = state.velocity.y
        isOnWheels = model.undercarriage?.isOnWheels == true
        brakes = model.undercarriage?.brakes ?? 0
        isStalling = model.readout.separation > 0.01
        isAtLimit = model.readout.wingUse > 0.94 && !isOnWheels
    }
}

/// The panel and gunsight. Each era has its own colors and its own sight.
struct InstrumentPanel {
    private struct Style {
        var ink: SIMD4<Float>       // markings
        var needle: SIMD4<Float>
        var face: SIMD4<Float>
        var sight: SIMD4<Float>
    }

    private static let warning = SIMD4<Float>(1.0, 0.16, 0.08, 1)
    private static let sweep: Float = 2.35   // half the travel of a gauge needle, radians

    private let style: Style

    init(era: Era) {
        switch era {
        case .ww2:     // cream paint on black, amber reflector sight
            style = Style(ink: SIMD4(0.90, 0.82, 0.60, 0.95), needle: SIMD4(0.98, 0.94, 0.80, 1),
                          face: SIMD4(0.012, 0.011, 0.010, 0.82), sight: SIMD4(1.0, 0.50, 0.08, 0.95))
        case .korea:   // cool white on slate, pale gold sight
            style = Style(ink: SIMD4(0.78, 0.86, 0.90, 0.95), needle: SIMD4(1.0, 0.72, 0.22, 1),
                          face: SIMD4(0.012, 0.018, 0.026, 0.82), sight: SIMD4(1.0, 0.76, 0.24, 0.95))
        case .vietnam: // white on gray-green, red sight
            style = Style(ink: SIMD4(0.88, 0.92, 0.86, 0.95), needle: SIMD4(1.0, 1.0, 1.0, 1),
                          face: SIMD4(0.016, 0.028, 0.022, 0.82), sight: SIMD4(1.0, 0.20, 0.09, 0.95))
        }
    }

    /// The word for a stall stands below the sight, `stall` points below the middle of the picture.
    static let stallFoot: Float = 150

    func paint(_ readings: PanelReadings, showsSight: Bool = true, stall: Float = InstrumentPanel.stallFoot, on hud: inout HUDCanvas) {
        let radius = min(64, hud.size.x / 20)
        let step = radius * 2 + 14
        let row = hud.size.y - radius - 18
        airspeedDial(readings, at: SIMD2(18 + radius, row), radius: radius, on: &hud)
        altimeter(readings, at: SIMD2(18 + radius + step, row), radius: radius, on: &hud)
        horizon(readings, at: SIMD2(hud.center.x, row), radius: radius, on: &hud)
        engineDial(readings, at: SIMD2(hud.size.x - 18 - radius - step, row), radius: radius, on: &hud)
        loadDial(readings, at: SIMD2(hud.size.x - 18 - radius, row), radius: radius, on: &hud)
        compass(readings, on: &hud)
        if showsSight { sight(readings.era, on: &hud) }
        statusLines(readings, bottom: row - radius - 16, on: &hud)
        if readings.isStalling {
            hud.text(tr("실속", "Stall"), at: SIMD2(hud.center.x, hud.center.y + stall), size: 26, color: Self.warning, align: .center)
        }
    }

    // MARK: Gauges

    private func face(_ title: String, at center: SIMD2<Float>, radius: Float, on hud: inout HUDCanvas) {
        hud.disc(center, radius: radius, color: style.face)
        hud.circle(center, radius: radius, width: 2, color: style.ink * SIMD4(0.5, 0.5, 0.5, 0.9))
        hud.text(title, at: center + SIMD2(0, radius * 0.86), size: 10, color: style.ink, align: .center)
    }

    private func angle(_ fraction: Double) -> Float {
        -Self.sweep + 2 * Self.sweep * Float(fraction.clamped(0, 1))
    }

    private func tick(_ fraction: Double, at center: SIMD2<Float>, radius: Float, on hud: inout HUDCanvas) {
        let a = angle(fraction)
        hud.line(HUDCanvas.onDial(center, radius: radius * 0.80, angle: a),
                 HUDCanvas.onDial(center, radius: radius * 0.92, angle: a), color: style.ink)
    }

    private func needle(_ angle: Float, at center: SIMD2<Float>, reach: Float, width: Float, on hud: inout HUDCanvas) {
        let side = HUDCanvas.onDial(.zero, radius: width, angle: angle + .pi / 2)
        hud.fill([center + side, HUDCanvas.onDial(center, radius: reach, angle: angle), center - side], color: style.needle)
        hud.disc(center, radius: width + 1, color: style.needle)
    }

    private func airspeedDial(_ readings: PanelReadings, at center: SIMD2<Float>, radius: Float, on hud: inout HUDCanvas) {
        face("km/h", at: center, radius: radius, on: &hud)
        let top = (readings.fullScaleSpeed * 3.6 / 100).rounded() * 100
        let labelEvery = top > 1_000 ? 400.0 : 200.0
        for speed in stride(from: 0, through: top, by: 100) {
            tick(speed / top, at: center, radius: radius, on: &hud)
            if speed > 0, speed.truncatingRemainder(dividingBy: labelEvery) == 0 {
                let place = HUDCanvas.onDial(center, radius: radius * 0.60, angle: angle(speed / top))
                hud.text(String(Int(speed)), at: place + SIMD2(0, 3.5), size: 9, color: style.ink, align: .center)
            }
        }
        needle(angle(readings.airspeed * 3.6 / top), at: center, reach: radius * 0.84, width: 2.5, on: &hud)
        number(readings.airspeed * 3.6, at: center, radius: radius, on: &hud)
    }

    /// Long hand: hundreds of metres. Short hand: thousands.
    private func altimeter(_ readings: PanelReadings, at center: SIMD2<Float>, radius: Float, on hud: inout HUDCanvas) {
        face(tr("고도 m", "Alt m"), at: center, radius: radius, on: &hud)
        for digit in 0..<10 {
            let a = Float(digit) / 10 * 2 * .pi
            hud.line(HUDCanvas.onDial(center, radius: radius * 0.82, angle: a),
                     HUDCanvas.onDial(center, radius: radius * 0.92, angle: a), color: style.ink)
            if digit != 5 {
                hud.text(String(digit), at: HUDCanvas.onDial(center, radius: radius * 0.66, angle: a) + SIMD2(0, 4),
                         size: 10, color: style.ink, align: .center)
            }
        }
        let height = max(readings.altitude, 0)
        needle(Float(height / 10_000) * 2 * .pi, at: center, reach: radius * 0.50, width: 4, on: &hud)
        needle(Float((height / 1_000).truncatingRemainder(dividingBy: 1)) * 2 * .pi, at: center, reach: radius * 0.86, width: 2.5, on: &hud)
        number(height, at: center, radius: radius, on: &hud)
    }

    private func engineDial(_ readings: PanelReadings, at center: SIMD2<Float>, radius: Float, on hud: inout HUDCanvas) {
        face(tr("출력 %", "Power %"), at: center, radius: radius, on: &hud)
        for i in 0...10 { tick(Double(i) / 10, at: center, radius: radius, on: &hud) }
        if readings.boost > 0.01 {
            hud.arc(center, radius: radius * 0.96, from: -Self.sweep, to: angle(readings.boost), width: 4, color: style.sight)
        }
        needle(angle(readings.throttle), at: center, reach: radius * 0.84, width: 2.5, on: &hud)
        number(readings.throttle * 100, at: center, radius: radius, on: &hud)
    }

    private func loadDial(_ readings: PanelReadings, at center: SIMD2<Float>, radius: Float, on hud: inout HUDCanvas) {
        let low = -4.0, high = 12.0
        func fraction(_ g: Double) -> Double { (g - low) / (high - low) }
        face("G", at: center, radius: radius, on: &hud)
        for g in stride(from: low, through: high, by: 2) {
            tick(fraction(g), at: center, radius: radius, on: &hud)
            hud.text(String(Int(g)), at: HUDCanvas.onDial(center, radius: radius * 0.62, angle: angle(fraction(g))) + SIMD2(0, 3.5),
                     size: 9, color: style.ink, align: .center)
        }
        hud.arc(center, radius: radius * 0.92, from: angle(fraction(readings.maxLoadFactor)), to: Self.sweep, width: 4, color: Self.warning)
        needle(angle(fraction(readings.loadFactor)), at: center, reach: radius * 0.84, width: 2.5, on: &hud)
    }

    private func number(_ value: Double, at center: SIMD2<Float>, radius: Float, on hud: inout HUDCanvas) {
        // A dark window, so that a needle passing behind never hides the digits.
        var window = style.face
        window.w = 0.95
        hud.box(center + SIMD2(-24, radius * 0.56 - 13), SIMD2(48, 17), color: window)
        hud.text(String(Int(value.rounded())), at: center + SIMD2(0, radius * 0.56), size: 13, color: style.needle, align: .center)
    }

    private func horizon(_ readings: PanelReadings, at center: SIMD2<Float>, radius: Float, on hud: inout HUDCanvas) {
        hud.disc(center, radius: radius, color: SIMD4(0.10, 0.24, 0.42, 0.92))
        // The ground is the part of the disc below a line that tilts with bank and slides with pitch.
        let slide = Float((-readings.pitch / 60.0.radians).clamped(-0.96, 0.96))
        let edge = acos(slide)
        let skyward = -Float(readings.bank)
        let steps = 40
        hud.fill((0...steps).map { i in
            HUDCanvas.onDial(center, radius: radius, angle: skyward + edge + (2 * .pi - 2 * edge) * Float(i) / Float(steps))
        }, color: SIMD4(0.17, 0.10, 0.045, 0.95))
        hud.circle(center, radius: radius, width: 2, color: style.ink * SIMD4(0.5, 0.5, 0.5, 0.9))
        hud.line(center - SIMD2(radius * 0.55, 0), center - SIMD2(radius * 0.18, 0), width: 3, color: style.sight)
        hud.line(center + SIMD2(radius * 0.18, 0), center + SIMD2(radius * 0.55, 0), width: 3, color: style.sight)
        hud.disc(center, radius: 2.5, color: style.sight)
    }

    // MARK: Top and center

    private func compass(_ readings: PanelReadings, on hud: inout HUDCanvas) {
        let names = [0: tr("북", "N"), 90: tr("동", "E"), 180: tr("남", "S"), 270: tr("서", "W")]
        let degrees = (readings.heading.degrees + 360).truncatingRemainder(dividingBy: 360)
        let perDegree: Float = 4
        let reach = 45.0
        let y: Float = 34
        for mark in stride(from: ((degrees - reach) / 5).rounded(.up) * 5, through: degrees + reach, by: 5) {
            let offset = mark - degrees
            let x = hud.center.x + Float(offset) * perDegree
            var color = style.ink
            color.w *= Float(1 - abs(offset) / (reach + 5))
            let value = (Int(mark) % 360 + 360) % 360
            let isMajor = value % 30 == 0
            hud.line(SIMD2(x, y), SIMD2(x, y + (isMajor ? 10 : 5)), color: color)
            if isMajor {
                hud.text(names[value] ?? String(format: "%03d", value), at: SIMD2(x, y - 5), size: names[value] == nil ? 11 : 14,
                         color: color, align: .center)
            }
        }
        let tip = SIMD2(hud.center.x, y + 13)
        hud.fill([tip, tip + SIMD2(5, 9), tip + SIMD2(-5, 9)], color: style.sight)
        hud.text(String(format: "%03.0f°", degrees.rounded().truncatingRemainder(dividingBy: 360)),
                 at: tip + SIMD2(0, 24), size: 13, color: style.needle, align: .center)
    }

    private func sight(_ era: Era, on hud: inout HUDCanvas) {
        let center = hud.center
        let color = style.sight
        hud.disc(center, radius: 2, color: color)
        switch era {
        case .ww2:
            // Broken ring with side bars for judging wingspan.
            for quarter in 0..<4 {
                let middle = Float(quarter) * .pi / 2 + .pi / 4
                hud.arc(center, radius: 58, from: middle - 0.62, to: middle + 0.62, width: 2, color: color)
            }
            for side: Float in [-1, 1] {
                hud.line(center + SIMD2(side * 14, 0), center + SIMD2(side * 46, 0), width: 2, color: color)
            }
        case .korea:
            // Eight darts that point at the aiming dot.
            for i in 0..<8 {
                let a = Float(i) * .pi / 4
                let across = HUDCanvas.onDial(.zero, radius: 3.5, angle: a + .pi / 2)
                let outer = HUDCanvas.onDial(center, radius: 52, angle: a)
                hud.fill([outer + across, HUDCanvas.onDial(center, radius: 40, angle: a), outer - across], color: color)
            }
        case .vietnam:
            // Open ring with corner notches.
            hud.circle(center, radius: 44, width: 1.5, color: color)
            for i in 0..<4 {
                let a = Float(i) * .pi / 2 + .pi / 4
                hud.line(HUDCanvas.onDial(center, radius: 44, angle: a), HUDCanvas.onDial(center, radius: 60, angle: a), width: 2, color: color)
            }
        }
    }

    // MARK: Status

    /// Upper edge of the lines that stand at the left above the dials.
    static func statusTop(_ readings: PanelReadings, in canvas: SIMD2<Float>) -> Float {
        let more = [readings.gear > 0.01, readings.flaps > 0.01, (readings.isOnWheels ? readings.brakes : readings.airbrake) > 0.01].filter { $0 }.count
        return canvas.y - 2 * min(64, canvas.x / 20) - 34 - Float(more) * 20 - 14
    }

    private func statusLines(_ readings: PanelReadings, bottom: Float, on hud: inout HUDCanvas) {
        var left: [(String, SIMD4<Float>)] = [
            (tr("연료", "Fuel") + " " + (readings.isEndless ? CombatHUD.endless : "\(Int((readings.fuel * 100).rounded()))%"),
             readings.fuel < 0.15 && !readings.isEndless ? Self.warning : style.ink),
        ]
        if readings.gear > 0.01 { left.append((readings.gear > 0.99 ? tr("착륙장치 내림", "Gear down") : tr("착륙장치 작동 중", "Gear moving"), style.ink)) }
        if readings.flaps > 0.01 { left.append((tr("플랩", "Flaps") + " \(Int((readings.flaps * 100).rounded()))%", style.ink)) }
        if readings.isOnWheels {
            if readings.brakes > 0.01 { left.append((tr("바퀴 브레이크", "Wheel brakes"), style.ink)) }
        } else if readings.airbrake > 0.01 {
            left.append((tr("에어브레이크", "Airbrake"), style.ink))
        }
        for (i, line) in left.enumerated() {
            hud.text(line.0, at: SIMD2(20, bottom - Float(i) * 20), size: 14, color: line.1)
        }
        var right: [(String, SIMD4<Float>)] = []
        if let rounds = readings.rounds {
            right.append(readings.isEndless ? (tr("기총", "Guns") + " " + CombatHUD.endless, style.ink)
                : (tr("기총 \(rounds)발", "Guns \(rounds)"), rounds == 0 ? Self.warning : style.ink))
        }
        if readings.boost > 0.01 { right.append((readings.boostWord, style.sight)) }
        for (i, line) in right.enumerated() {
            hud.text(line.0, at: SIMD2(hud.size.x - 20, bottom - Float(i) * 20), size: 14, color: line.1, align: .right)
        }
    }
}

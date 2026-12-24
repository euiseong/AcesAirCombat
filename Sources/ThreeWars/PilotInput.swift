import simd
import SkyCore

/// Turns held keys and the mouse into smooth stick, rudder and throttle movement, and collects single commands.
struct PilotInput {
    enum Action {
        case launch, nextMissile, nextTarget, nearestTarget, attackMyTarget, coverMe
        case cockpit                    // in, and between its two kinds
        case view(CameraRig.Mode)
        case map, autopilot, nextWaypoint
        case changeSpeed, dragChute, goHome, eject
    }

    var controls = ControlInput()
    private(set) var actions: [Action] = []
    var pullIsUpArrow = false
    private(set) var usesMouse = false

    private var held: Set<UInt16> = []
    private(set) var mouse = SIMD2<Double>.zero   // -1...1 each way, y down the screen
    /// Where the pilot looks while the right button is held, from straight ahead; 1 is a third of the view's height.
    private(set) var glance = SIMD2<Double>.zero
    private var pointer = SIMD2<Double>.zero
    private var glanceStart: SIMD2<Double>?
    /// Where the pointer lies while somebody else has the stick, or nil until it is next seen.
    private var rest: SIMD2<Double>?
    private var mouseTrigger = false
    private var sinceEject = 10.0            // s since E was last pressed
    private var isSetForTakeOff = false      // the flaps, before the player has touched them

    init(throttle: Double = 0.9, gearDown: Bool = false, flaps: Double = 0) {
        controls.throttle = throttle
        controls.gearDown = gearDown
        controls.flaps = flaps
    }

    init(start: SortieStart) {
        switch start {
        case .air: self.init()
        case .runway:
            self.init(throttle: 0, gearDown: true, flaps: 0.5)
            isSetForTakeOff = true
        case .approach: self.init(throttle: 0.35)
        }
    }

    var firesGuns: Bool { isHeld(.space) || (usesMouse && mouseTrigger) }
    /// Where F puts the flaps: half, full, up. Those set for take-off have done their work and go straight up.
    var nextFlaps: Double { isSetForTakeOff ? 0 : controls.flaps == 0 ? 0.5 : controls.flaps < 1 ? 1 : 0 }
    var looksBack: Bool { isHeld(.q) }
    var looksDown: Bool { isHeld(.u) }
    var zooms: Bool { isHeld(.c) }

    mutating func takeActions() -> [Action] {
        defer { actions.removeAll() }
        return actions
    }

    mutating func press(_ code: UInt16) {
        guard held.insert(code).inserted, let key = Key(rawValue: code) else { return }
        switch key {
        case .f:
            controls.flaps = nextFlaps
            isSetForTakeOff = false
        case .g: controls.gearDown.toggle()
        case .tab:
            // It needs full throttle, so one key does both.
            controls.emergencyPower.toggle()
            if controls.emergencyPower { controls.throttle = 1 }
        case .n: usesMouse.toggle(); mouse = .zero; rest = nil
        case .m: actions.append(.map)
        case .p: actions.append(.autopilot)
        case .k: actions.append(.nextWaypoint)
        case .l: actions.append(.dragChute)
        case .enter, .keypadEnter: actions.append(.launch)
        case .r: actions.append(.nextMissile)
        case .t: actions.append(.nextTarget)
        case .y: actions.append(.nearestTarget)
        case .z: actions.append(.attackMyTarget)
        case .x: actions.append(.coverMe)
        case .one: actions.append(.cockpit)
        case .two: actions.append(.view(.chase))
        case .three: actions.append(.view(.target))
        case .four: actions.append(.view(.flyby))
        case .v: actions.append(.changeSpeed)
        case .h: actions.append(.goHome)
        case .e:
            if sinceEject < 1 { actions.append(.eject) }
            sinceEject = 0
        default: break
        }
    }

    mutating func release(_ code: UInt16) { held.remove(code) }

    /// Called when the window loses focus, so that no key stays stuck down.
    mutating func releaseAll() {
        held.removeAll()
        mouseTrigger = false
        mouse = .zero
        look(false)
    }

    /// `offset` runs from the center of the view, 1 at a third of its height.
    mutating func steer(_ offset: SIMD2<Double>) {
        pointer = offset
        if glanceStart == nil, rest == nil { rest = offset }
        if let glanceStart { glance = offset - glanceStart } else { mouse = simd_clamp(offset, Vec2(-1, -1), Vec2(1, 1)) }
    }

    /// Holding the right button turns the head instead of the aircraft.
    mutating func look(_ isDown: Bool) {
        glanceStart = isDown ? pointer : nil
        glance = .zero
        rest = nil
    }
    mutating func trigger(_ isDown: Bool) { mouseTrigger = isDown }

    /// The player wants to fly, with the keys or with a mouse that has left the place where it lay. A look round, a pause
    /// or switching to the mouse moves the pointer as well, but not the stick.
    var pushesStick: Bool {
        [Key.up, .down, .left, .right, .a, .d].contains(where: isHeld)
            || (usesMouse && glanceStart == nil && rest.map { simd_distance(pointer, $0) > 0.12 } == true)
    }

    /// Somebody else has the stick from now on.
    mutating func handOver() { rest = nil }

    /// Goes on from where somebody else has flown the aircraft to.
    mutating func takeOver(throttle: Double) {
        (controls.pitch, controls.roll, controls.yaw) = (0, 0, 0)
        controls.throttle = throttle.clamped(0, 1)
    }

    /// Once for each picture, however fast the time in the game runs: the fingers do not get faster with it.
    mutating func pass(realTime: Double) { sinceEject += realTime }

    mutating func advance(dt: Double) {
        let pull = axis(plus: .down, minus: .up) * (pullIsUpArrow ? -1 : 1)
        let roll = axis(plus: .right, minus: .left)
        // The mouse gives way to the arrow keys.
        controls.pitch = eased(controls.pitch, toward: pull == 0 && usesMouse ? Self.curve(-mouse.y) : pull, dt: dt)
        controls.roll = eased(controls.roll, toward: roll == 0 && usesMouse ? Self.curve(mouse.x) : roll, dt: dt)
        controls.yaw = eased(controls.yaw, toward: axis(plus: .d, minus: .a), dt: dt)
        controls.throttle = (controls.throttle + axis(plus: .w, minus: .s) * 0.5 * dt).clamped(0, 1)
        if controls.throttle < 0.95 { controls.emergencyPower = false }
        controls.airbrake = isHeld(.b)
    }

    /// Gentle near the middle, so that aiming is possible.
    private static func curve(_ x: Double) -> Double { 0.35 * x + 0.65 * x * x * x }

    private func isHeld(_ key: Key) -> Bool { held.contains(key.rawValue) }

    private func axis(plus: Key, minus: Key) -> Double { (isHeld(plus) ? 1 : 0) - (isHeld(minus) ? 1 : 0) }

    private func eased(_ value: Double, toward target: Double, dt: Double) -> Double {
        approach(value, target, step: dt * (target == 0 ? 6 : 3.5))
    }
}

private typealias Vec2 = SIMD2<Double>

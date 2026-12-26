import Foundation
import SkyCore
import simd

/// Banks every fighter and pulls the stick all the way, as from the keyboard. The nose must follow without a long wait, the
/// wing must not stall while the help is on, and the load must come near what the wing or the airframe allows.
func turnChecks() {
    var late: [String] = [], stalls: [String] = [], weak: [String] = [], slowest = 0.0
    for era in Era.allCases {
        for craft in Side.allCases.flatMap({ Roster.fighters(era: era, side: $0) }) {
            let spec = craft.spec, altitude = era == .korea ? 6_000.0 : 3_000
            let top = min(Performance(spec: spec, altitude: altitude, boost: true).maxLevelSpeed, 300)
            for share in [0.6, 0.75, 0.9] {
                let pull = hardPull(spec, altitude: altitude, speed: share * top)
                let name = "\(spec.id) at \(Int(share * top * 3.6)) km/h"
                slowest = max(slowest, pull.delay)
                if pull.delay > 1.75 { late.append("\(name): \(String(format: "%.2f", pull.delay)) s") }
                if pull.wingUse > 1 { stalls.append("\(name): \(String(format: "%.2f", pull.wingUse)) of the stall") }
                if pull.load < 0.88 * pull.possible { weak.append("\(name): \(String(format: "%.1f of %.1f g", pull.load, pull.possible))") }
            }
        }
    }
    check("turn: nine tenths of the load are there within 1.75 s", late.isEmpty, late.isEmpty ? String(format: "%.2f s at most", slowest) : late.joined(separator: ", "))
    check("turn: the help keeps the wing from stalling", stalls.isEmpty, stalls.joined(separator: ", "))
    check("turn: the stick reaches what wing and airframe allow", weak.isEmpty, weak.joined(separator: ", "))
}

private func hardPull(_ spec: AircraftSpec, altitude: Double, speed: Double) -> (delay: Double, load: Double, possible: Double, wingUse: Double) {
    let air = Atmosphere.at(altitude: altitude), dt = 1.0 / 120
    var craft = FlightModel(spec: spec, position: Vec3(0, altitude, 0), heading: 0, speed: speed, fuelFraction: 0.6)
    craft.leadsStick = true
    craft.state.power = 1
    craft.state.attitude = craft.state.attitude * Quat(angle: 75.0.radians, axis: BodyAxis.forward)
    var input = ControlInput(), loads: [Double] = [], wingUse = 0.0
    input.throttle = 1
    while loads.count < 480 {
        input.pitch = min(1, input.pitch + 3.5 * dt)
        craft.step(input, dt: dt)
        loads.append(craft.readout.loadFactor)
        wingUse = max(wingUse, craft.readout.wingUse)
    }
    let peak = loads.max()!, delay = Double(loads.firstIndex { $0 >= 0.9 * peak }!) * dt
    // At the speed it began with. Where the elevator is heavy the pilot gets less, and is meant to.
    let aero = spec.aero, ias = speed * air.sigma.squareRoot()
    let wing = 0.5 * air.density * speed * speed * aero.wingArea * aero.maxLift * aero.maxLiftByMach(speed / air.speedOfSound) / (craft.mass * standardGravity)
    let most = min(wing, aero.maxG)
    return (delay, peak, 1 + (most - 1) * aero.pitchAuthorityByIAS(ias), wingUse)
}

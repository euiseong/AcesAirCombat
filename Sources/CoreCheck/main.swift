import Foundation
import simd
import SkyCore

// Headless checks of the simulation. Exits non-zero when anything fails.

if CommandLine.arguments.dropFirst().first == "sam" {
    SortieLab.missileSite()
    exit(0)
}
if CommandLine.arguments.dropFirst().first == "sorties" {
    let seed = CommandLine.arguments.count > 2 ? UInt64(CommandLine.arguments[2]) ?? 1 : 1
    exit(SortieLab.run(seed: seed, only: CommandLine.arguments.count > 3 ? CommandLine.arguments[3] : "") { MappedTerrain.of($0) } ? 0 : 1)
}

if CommandLine.arguments.dropFirst().first == "matchups" {
    SortieLab.matchups(only: CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "")
    exit(0)
}
if CommandLine.arguments.dropFirst().first == "balance" {
    Balance.run(seeds: CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2]) ?? 3 : 3, only: CommandLine.arguments.count > 3 ? CommandLine.arguments[3] : "")
    exit(0)
}
if CommandLine.arguments.dropFirst().first == "runway" {
    RunwayLab.run(only: CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "", stopsAtOpening: CommandLine.arguments.count > 3)
    exit(0)
}

var failures = 0

func check(_ name: String, _ passed: Bool, _ detail: String = "") {
    if !passed { failures += 1 }
    print("\(passed ? "ok  " : "FAIL")  \(name)\(detail.isEmpty ? "" : "  [\(detail)]")")
}

func close(_ a: Double, _ b: Double, within fraction: Double) -> Bool {
    abs(a - b) <= abs(b) * fraction
}

func text(_ value: Double) -> String { String(format: "%.2f", value) }

let dt = 1.0 / 120
let articles: [AircraftSpec] = [.testProp, .testJet]

func airborne(_ spec: AircraftSpec, altitude: Double, speed: Double) -> FlightModel {
    FlightModel(spec: spec, position: Vec3(0, altitude, 0), heading: 0, speed: speed, fuelFraction: 0.5)
}

func fly(_ model: inout FlightModel, seconds: Double, _ control: (FlightModel) -> ControlInput) {
    for _ in 0..<Int(seconds / dt) { model.step(control(model), dt: dt) }
}

// `CoreCheck part pilots` runs one part only; scripts/check.sh runs them all side by side.
let parts: [(name: String, run: () -> Void)] = [
    ("basics", basicChecks), ("weapons", runWeaponChecks), ("terrain", checkTerrain),
    ("pilots", pilotChecks), ("situations", pilotSituationChecks), ("fights", fightChecks), ("roster", rosterChecks), ("turns", turnChecks), ("arcade", arcadeChecks), ("missions", missionChecks),
    ("ground", groundChecks), ("keyboard", keyboardChecks), ("route", routeChecks), ("balance", balanceChecks),
]
if CommandLine.arguments.dropFirst().first == "parts" {
    parts.forEach { print($0.name) }
    exit(0)
}
let wanted = CommandLine.arguments.count > 2 && CommandLine.arguments[1] == "part" ? CommandLine.arguments[2] : nil
let chosen = parts.filter { wanted == nil || $0.name == wanted }
if chosen.isEmpty { check("there is a part called \(wanted ?? "")", false) }
for part in chosen { part.run() }

print(failures == 0 ? "ALL CHECKS PASSED" : "\(failures) CHECK(S) FAILED")
exit(failures == 0 ? 0 : 1)

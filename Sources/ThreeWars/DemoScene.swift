import SkyCore
import simd

/// Staged content for test pictures (`--demo effects`, `--demo hud`, `--demo behind`, and `--demo air`, `ground`, `water`,
/// `warhead` or `flak` for one blast at four ages). Never used in play.
enum DemoScene {
    static func apply(_ name: String?, to frame: inout SceneFrame, in battle: Battle) {
        switch name {
        case "effects": addEffects(to: &frame, in: battle)
        case "hud": addShapesAndText(to: &frame.hud)
        case "behind": addPursuers(to: &frame)
        case "air", "ground", "water", "warhead", "flak": addBlasts(name ?? "", to: &frame, in: battle)
        default: break
        }
    }

    /// The same blast from left to right at different ages.
    private static func addBlasts(_ kind: String, to frame: inout SceneFrame, in battle: Battle) {
        let ground = battle.terrain, ages = kind == "ground" ? [0.06, 0.5, 2, 14] : kind == "water" ? [0.06, 0.6, 1.8, 5] : [0.05, 0.3, 1, 3]
        let isLow = kind == "ground" || kind == "water", isSmall = kind == "warhead" || kind == "flak"
        var middle = frame.camera.position
        // The nearest place of the right kind, on a growing spiral.
        for step in 0..<20_000 where isLow {
            let angle = Double(step) * 0.7, reach = 1_000 + Double(step) * 3
            middle = Vec3(frame.camera.position.x + reach * cos(angle), 0, frame.camera.position.z + reach * sin(angle))
            let row = [-150.0, 0, 150].map { ground.surface(x: middle.x + $0, z: middle.z) == .water }
            if row.allSatisfy({ $0 == (kind == "water") }) { break }
        }
        if isLow { middle.y = ground.height(x: middle.x, z: middle.z) }
        let gap = isSmall ? 42.0 : 100.0
        for (index, age) in ages.enumerated() {
            var place = middle + Vec3((Double(index) - 1.5) * gap, 0, 0)
            if isLow { place.y = ground.height(x: place.x, z: place.z) }
            var effects = Effects()
            switch kind {
            case "air": effects.explosion(at: place, velocity: Vec3(0, 0, -20), size: 1)
            case "warhead": effects.warhead(at: place, size: 0.55)
            case "flak": effects.flak(at: place)
            default: effects.impact(at: place, velocity: Vec3(0, -90, -60), size: 1, onWater: kind == "water")
            }
            for _ in 0..<Int(age * 60) { effects.advance(battle, watcher: middle, dt: 1.0 / 60) }
            frame.puffs += effects.puffs(darkness: 0)
        }
        frame.camera.position = middle + Vec3(0, isLow ? 34 : 0, 2.3 * gap)
        frame.camera.attitude = CameraRig.look(along: simd_normalize(middle + Vec3(0, isLow ? 24 : 0, 0) - frame.camera.position), up: Vec3(0, 1, 0))
        frame.camera.verticalFieldOfView = 50.0.radians
        for index in frame.aircraft.indices { frame.aircraft[index].isCockpitView = false }
    }

    /// An enemy 300 m behind to the left and a little above, and a second one half as far to the right, firing.
    private static func addPursuers(to frame: inout SceneFrame) {
        guard let own = frame.aircraft.first else { return }
        let rivals = Roster.all.map(\.spec), side = rivals.first { $0.id == own.specID }
        let rival = rivals.first { $0.theater == side?.theater && $0.side != side?.side }?.id ?? own.specID
        for place in [Vec3(-24, 6, 300), Vec3(14, 3, 150)] {
            let position = own.position + own.attitude.act(place)
            frame.aircraft.append(AircraftInstance(specID: rival, position: position, attitude: own.attitude, power: 1, boost: 1))
        }
        for i in 0..<5 {
            func along(_ distance: Double) -> Vec3 { own.position + own.attitude.act(Vec3(14 - 2 * (145 - distance) / 145, 3, distance)) }
            let start = 140 - Double(i) * 30
            frame.tracers.append(Tracer(tail: along(start), head: along(start - 14), color: SIMD3(0.55, 1.0, 0.35)))
        }
    }

    /// One of every drawing tool, to check shapes, alignment and Korean text.
    private static func addShapesAndText(to hud: inout HUDCanvas) {
        let amber = SIMD4<Float>(1.0, 0.62, 0.16, 0.95)
        let white = SIMD4<Float>(1, 1, 1, 0.95)
        hud.circle(hud.center, radius: 90, width: 2, color: amber)
        hud.disc(hud.center, radius: 2.5, color: amber)
        for quarter in 0..<4 {
            let angle = Float(quarter) * .pi / 2
            hud.line(HUDCanvas.onDial(hud.center, radius: 78, angle: angle),
                     HUDCanvas.onDial(hud.center, radius: 102, angle: angle), width: 2, color: amber)
        }
        let dial = SIMD2<Float>(110, hud.size.y - 110)
        hud.disc(dial, radius: 72, color: SIMD4(0.02, 0.02, 0.025, 0.8))
        hud.arc(dial, radius: 64, from: -2.3, to: 2.3, width: 2, color: white)
        for i in 0...8 {
            let angle = -2.3 + 4.6 * Float(i) / 8
            hud.line(HUDCanvas.onDial(dial, radius: 56, angle: angle), HUDCanvas.onDial(dial, radius: 64, angle: angle), color: white)
        }
        hud.line(dial, HUDCanvas.onDial(dial, radius: 52, angle: 0.8), width: 3, color: white)
        hud.text("km/h", at: dial + SIMD2(0, 34), size: 12, color: white, align: .center)
        hud.text("왼쪽 정렬 1234", at: SIMD2(24, 40), size: 16, color: white)
        hud.text("가운데 정렬: 적기 접근", at: SIMD2(hud.center.x, 40), size: 20, color: amber, align: .center)
        hud.text("고도 1,500 m", at: SIMD2(hud.size.x - 24, 40), size: 16, color: white, align: .right)
    }

    private static func addEffects(to frame: inout SceneFrame, in battle: Battle) {
        var random = SeededRandom(seed: 7)
        let camera = frame.camera
        /// A point given as metres right of, above and ahead of the camera.
        func ahead(_ right: Double, _ up: Double, _ forward: Double) -> Vec3 {
            camera.position + camera.attitude.act(Vec3(right, up, -forward))
        }
        func jitter(_ size: Double) -> Vec3 {
            Vec3(.random(in: -size...size, using: &random), .random(in: -size...size, using: &random), .random(in: -size...size, using: &random))
        }
        func puff(_ position: Vec3, _ radius: Double, _ color: SIMD4<Float>, glow: Float = 0) {
            frame.puffs.append(Puff(position: position, radius: radius, color: color, glow: glow, seed: .random(in: 0...1, using: &random)))
        }

        // A burning aircraft trailing smoke, falling away to the left.
        for i in 0..<90 {
            let t = Double(i) / 90
            let place = ahead(-10 - 170 * t, -5 + 95 * t - 40 * t * t, 220 + 260 * t) + jitter(1 + 5 * t)
            puff(place, 2.5 + 13 * t, SIMD4(0.03, 0.03, 0.035, Float(0.75 * (1 - t))))
            if i < 14 { puff(place, 2.2, SIMD4(1.0, 0.36, 0.06, 0.9), glow: 1) }
        }
        // A fresh explosion on the right.
        var effects = Effects()
        effects.explosion(at: ahead(75, 12, 260), velocity: .zero, size: 1)
        for _ in 0..<30 { effects.advance(battle, watcher: camera.position, dt: 1.0 / 60) }
        // Flak bursts higher up, one of them just now.
        for step in 0..<12 {
            effects.flak(at: ahead(.random(in: -260...260, using: &random), .random(in: 60...160, using: &random), .random(in: 400...800, using: &random)))
            if step < 11 { for _ in 0..<4 { effects.advance(battle, watcher: camera.position, dt: 1.0 / 60) } }
        }
        frame.puffs += effects.puffs(darkness: 0)
        // Two converging lines of tracers.
        for side in [-2.0, 2.0] {
            for i in 0..<9 {
                let start = 30 + Double(i) * 45
                func along(_ d: Double) -> Vec3 { ahead(side * (1 - d / 420), -1.5 - 0.00004 * d * d, d) }
                frame.tracers.append(Tracer(tail: along(start), head: along(start + 14), color: SIMD3(1.0, 0.45, 0.10)))
            }
        }
    }
}

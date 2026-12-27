import Foundation
import simd
import SkyCore

/// Everything drawn over the picture that is not an instrument: targets, aiming help, radio and goals.
struct CombatHUD {
    let camera: CameraPose
    let era: Era
    let difficulty: Difficulty
    var isArcade = false

    static let friend = SIMD4<Float>(0.45, 0.80, 1.0, 0.95)
    static let foe = SIMD4<Float>(1.0, 0.36, 0.22, 0.95)
    static let good = SIMD4<Float>(0.50, 0.95, 0.50, 0.95)
    static let plain = SIMD4<Float>(0.94, 0.95, 0.92, 0.95)
    static let warning = SIMD4<Float>(1.0, 0.22, 0.10, 1)

    /// Where a place in the world appears, or nil when it is behind the camera.
    func screen(_ place: Vec3, on hud: HUDCanvas) -> SIMD2<Float>? {
        let seen = camera.attitude.inverse.act(place - camera.position)
        guard seen.z < -0.1 else { return nil }
        return hud.center + SIMD2(Float(seen.x / -seen.z), Float(-seen.y / -seen.z)) * scale(on: hud)
    }

    /// Where the mirrors in the cockpit of that type hang in the picture right now, casings included but not the neck of a
    /// periscope. `position` and `attitude` are the aircraft's.
    func mirrors(of id: String, _ style: CockpitStyle, position: Vec3, attitude: Quat, on hud: HUDCanvas) -> [Outline] {
        let eye = position + attitude.act(PilotSeat.eye(in: id) + Posture.of(id, style).shift)
        return CockpitMirror.of(id, style).compactMap { mirror in
            // The casing reaches farther than the glass: `CockpitBuilder.mirror` builds it so.
            var casing = mirror
            casing.size += 2 * (mirror.isPeriscope ? 0.011 : 0.006)
            let edge = casing.outline().compactMap { screen(eye + attitude.act(Vec3(casing.point($0))), on: hud) }
            return edge.count > 2 ? Outline(edge) : nil
        }
    }

    /// The same for the pilot who looks ahead and sits still, in a picture of that size. What is written on the picture
    /// keeps clear of these places: it does not follow the head, which load and buffet move all the time.
    static func mirrorsAtRest(of id: String, _ style: CockpitStyle, in canvas: SIMD2<Float>) -> [Outline] {
        let posture = Posture.of(id, style)
        let camera = CameraPose(position: PilotSeat.eye(in: id) + posture.shift, attitude: Quat(angle: posture.rest, axis: BodyAxis.right),
                                verticalFieldOfView: CameraRig.field(of: style).radians)
        var hud = HUDCanvas()
        hud.size = canvas
        return CombatHUD(camera: camera, era: .ww2, difficulty: .easy).mirrors(of: id, style, position: .zero, attitude: Quat(angle: 0, axis: BodyAxis.up), on: hud)
    }

    /// Points for a radian near the middle of the picture.
    func scale(on hud: HUDCanvas) -> Float { hud.size.y / 2 / Float(tan(camera.verticalFieldOfView / 2)) }

    // MARK: Aircraft

    /// Where the arrow to a target out of the picture stands: how far from the middle, as a share of the picture, which
    /// of the places for its words it uses, and how far it stands to the side of the way it points, degrees. `isBeside`:
    /// the arrow points to a side rather than up or down, and its places for the words are those for that.
    struct Arrow: Equatable {
        var share: Float
        var foot: Int
        var aside: Float = 0
        var isBeside = false
    }

    private static let outward = (0..<3).flatMap { foot in [0.30, 0.26, 0.22, 0.18, 0.14, 0.34, 0.38].map { Arrow(share: $0, foot: foot) } }
    private static let aside = [15, -15, 30, -30, 45, -45, 60, -60, 75, -75, 90, -90].flatMap { angle in
        [0.30, 0.26, 0.34, 0.22, 0.18].flatMap { share in (0..<3).map { Arrow(share: share, foot: $0, aside: angle) } }
    }

    /// Finds the place of an arrow that points `way` from the middle of the picture, with words `width` wide: off
    /// `glasses`, on as few of `texts` as it can, which is none as a rule, and where it stood `last` while that place is
    /// free. Returns the middle of the arrow and the left end of the foot of its words too.
    static func place(
        arrow way: SIMD2<Float>, words width: Float, in canvas: SIMD2<Float>, clear glasses: [Outline], texts: [Area], last: Arrow?
    ) -> (pick: Arrow, spot: SIMD2<Float>, words: SIMD2<Float>) {
        // The words stand outside it, off the lines in the middle; where a mirror or other words are in the way there,
        // above or below the arrow, or beside one that points up or down.
        let isBeside = abs(way.x) > (last.map { $0.isBeside ? 0.33 : 0.37 } ?? 0.35), isRight = way.x > 0
        let feet: [SIMD2<Float>] = isBeside
            ? [SIMD2(isRight ? 20 : -20, 4), SIMD2(0, -22), SIMD2(0, 30)]
            : [SIMD2(0, way.y < 0 ? -22 : -12), SIMD2(20, 4), SIMD2(-20, 4)]
        let reach = min(canvas.x, canvas.y), middle = canvas / 2
        /// The arrow and the foot of its words, which stay in the picture.
        func place(_ pick: Arrow) -> (spot: SIMD2<Float>, words: SIMD2<Float>) {
            let angle = pick.aside / 180 * .pi, from = SIMD2(way.x * cos(angle) - way.y * sin(angle), way.x * sin(angle) + way.y * cos(angle))
            let spot = middle + from * reach * pick.share, foot = feet[pick.foot]
            let left = spot.x + foot.x - (foot.x > 0 ? 0 : foot.x < 0 ? width : width / 2)
            return (spot, SIMD2(max(8, min(left, canvas.x - 8 - width)), spot.y + foot.y))
        }
        /// What the two take, with so much more round them.
        func room(_ pick: Arrow, grown margin: Float, wordsToo: Bool = true) -> [Area] {
            let (spot, words) = place(pick)
            let mark = Area(spot.x - 18 - margin, spot.y - 18 - margin, 36 + 2 * margin, 36 + 2 * margin)
            return wordsToo ? [mark, Area(words.x - margin, words.y - 14 - margin, width + 2 * margin, 20 + 2 * margin)] : [mark]
        }
        // Where a mirror hangs on its circle the arrow stands nearer to the middle, or farther out. Another place than the
        // last one has to be free by more than buffet, gunfire or a few hits move a mirror.
        let slack = 0.025 * reach
        func isClear(_ pick: Arrow, wordsToo: Bool = true) -> Bool {
            let taken = room(pick, grown: pick == last ? 0 : slack, wordsToo: wordsToo)
            return !glasses.contains { glass in taken.contains(where: glass.meets) }
        }
        /// To lie on words counts more than to lie close to them. Words keep still, but the way to the target trembles with
        /// the head, so another place than the last one has to be free by a little more here too.
        func hits(_ pick: Arrow) -> Int {
            let taken = room(pick, grown: 0), near = pick == last ? taken : room(pick, grown: 0.006 * canvas.y)
            return 2 * texts.filter { text in taken.contains(where: text.meets) }.count
                + (texts.contains { text in near.contains(where: text.meets) } ? 1 : 0)
        }
        // Where nothing is free on the way it points the arrow stands beside that way. The innermost place lies on the
        // sight and is the last to be tried.
        let tries = (Self.outward + Self.aside + feet.indices.map { Arrow(share: 0.10, foot: $0) }).map { pick in
            var pick = pick
            pick.isBeside = isBeside
            return pick
        }
        /// The first of the places that are on the fewest words.
        func best(wordsToo: Bool) -> Arrow? {
            var best: (pick: Arrow, hits: Int)?
            for pick in tries where isClear(pick, wordsToo: wordsToo) {
                let hits = hits(pick)
                if hits < best?.hits ?? .max { best = (pick, hits) }
                if hits == 0 { break }
            }
            return best?.pick
        }
        // With no room for the words anywhere, at least the arrow keeps off the glass.
        let pick = best(wordsToo: true) ?? best(wordsToo: false) ?? tries[0]
        let (spot, words) = place(pick)
        return (pick, spot, words)
    }

    /// Returns the place of the brackets round the target. The arrow to a target out of the picture keeps off `glasses`,
    /// the mirrors, and off `texts`, what else is written on the picture, as far as there is room for that. `last` is
    /// where it stood in the picture before: it stays there while it can, so that a mirror that shakes does not make it
    /// hop.
    func paintAircraft(
        _ battle: Battle, positions: [Vec3], me: CombatantID, target: CombatantID?, clear glasses: [Outline] = [], texts: [Area] = [],
        arrow last: inout Arrow?, on hud: inout HUDCanvas
    ) -> Area? {
        let side = battle.combatants[me].side
        let reach = difficulty == .easy ? 9_000.0 : difficulty == .normal ? 5_000 : 0
        for craft in battle.combatants where craft.id != me && craft.id != target && craft.status == .flying {
            let distance = simd_distance(positions[craft.id], camera.position)
            guard distance < reach, distance > 60, let spot = screen(positions[craft.id], on: hud) else { continue }
            var color = craft.side == side ? Self.friend : Self.foe
            color.w = 0.75 * Float(1 - distance / reach * 0.6)
            let y = spot.y - max(10, Float(craft.spec.length / distance * 700))
            hud.rimmed { $0.fill([SIMD2(spot.x - 4, y - 6), SIMD2(spot.x + 4, y - 6), SIMD2(spot.x, y)], color: color) }
        }
        guard let target else { return nil }
        let craft = battle.combatants[target]
        let place = positions[target]
        let distance = simd_distance(place, positions[me])
        let color = craft.side == side ? Self.friend : Self.foe
        let margin: Float = 60
        let inner = SIMD2(margin, margin), outer = hud.size - SIMD2(margin, margin + 130)
        if let spot = screen(place, on: hud), all(spot .> inner), all(spot .< outer) {
            let half = max(14, min(90, Float(craft.spec.aero.span / max(distance, 1)) * hud.size.y * 0.55))
            hud.rimmed { hud in
                for x: Float in [-1, 1] {
                    for y: Float in [-1, 1] {
                        let corner = spot + SIMD2(x, y) * half
                        hud.line(corner, corner - SIMD2(x * half * 0.4, 0), width: 1.5, color: color)
                        hud.line(corner, corner - SIMD2(0, y * half * 0.4), width: 1.5, color: color)
                    }
                }
            }
            hud.text(craft.spec.name, at: spot + SIMD2(0, half + 16), size: 12.5, color: color, align: .center)
            hud.text(Self.range(distance), at: spot + SIMD2(0, half + 32), size: 12.5, color: Self.plain, align: .center)
            return Area(spot.x - half, spot.y - half, 2 * half, 2 * half)
        } else {
            // An arrow at the edge shows which way to turn.
            let seen = camera.attitude.inverse.act(place - camera.position)
            let flat = SIMD2(Float(seen.x), Float(-seen.y))
            let way = simd_length(flat) > 1e-4 ? simd_normalize(flat) : SIMD2(0, 1)
            let words = "\(craft.spec.name)  \(Self.range(distance))"
            let found = Self.place(arrow: way, words: Typesetter.width(words, size: 12.5), in: hud.size, clear: glasses, texts: texts, last: last)
            last = found.pick
            let spot = found.spot, side = SIMD2(-way.y, way.x)
            // Long and with a notch, so that it can be read where it stands beside the way it points as well.
            let tip = spot + way * 17, notch = spot - way * 3
            hud.rimmed { hud in
                for wing in [spot - way * 9 + side * 9, spot - way * 9 - side * 9] { hud.fill([tip, wing, notch], color: color) }
            }
            hud.text(words, at: found.words, size: 12.5, color: color)
            return nil
        }
    }

    static func range(_ meters: Double) -> String {
        meters < 1_000 ? "\(Int((meters / 10).rounded()) * 10) m" : String(format: "%.1f km", meters / 1_000)
    }

    /// Where the nose has to point for shells to meet the target.
    func paintLead(_ sight: LeadSight, me: Combatant, position: Vec3, target: Combatant, targetPosition: Vec3, on hud: inout HUDCanvas) {
        guard difficulty != .hard, target.side != me.side else { return }
        let distance = simd_distance(position, targetPosition)
        guard distance < (era == .ww2 ? 800 : 1_100),
              let aim = sight.aim(from: position, velocity: me.velocity, up: me.attitude.act(BodyAxis.up),
                                  at: targetPosition, velocity: target.velocity),
              let spot = screen(camera.position + aim.direction * 1_000, on: hud) else { return }
        let isClose = distance < 450
        let from = screen(targetPosition, on: hud)
        hud.rimmed { hud in
            hud.circle(spot, radius: isArcade ? 14 : 9, width: 2, color: isClose ? Self.good : Self.plain)
            hud.disc(spot, radius: 2, color: isClose ? Self.good : Self.plain)
            if let from { hud.line(from, spot, width: 1, color: Self.plain * SIMD4(1, 1, 1, 0.35)) }
        }
    }

    // MARK: Missiles

    /// `nose` is where the seeker's cone has its middle, nil when that is out of the picture. Its ring passes behind
    /// `glasses`, the mirrors. The two lines of `text` end at the right in that place.
    func paintMissile(
        _ shot: MissileShot, load: MissileLoad, left: Int, nose: SIMD2<Float>?, text place: SIMD2<Float>, clear glasses: [Outline] = [], on hud: inout HUDCanvas
    ) {
        let missile = load.missile
        let isReady = shot.isValid
        let ring = min(Float(tan(min(shot.seekerHalfAngle, 40).radians)) * scale(on: hud), hud.size.y * 0.36)
        if let nose {
            let color = (isReady ? Self.good : Self.plain) * SIMD4(1, 1, 1, isReady ? 0.9 : 0.25), width: Float = isReady ? 2.5 : 1
            // In pieces, from one mirror to the next.
            let steps = 180, turn = 2 * Float.pi / Float(steps)
            let isOpen = (0..<steps).map { step in
                let point = HUDCanvas.onDial(nose, radius: ring, angle: (Float(step) + 0.5) * turn)
                return !glasses.contains { $0.contains(point, margin: 3) }
            }
            if !isOpen.contains(false) {
                hud.rimmed { $0.circle(nose, radius: ring, width: width, color: color) }
            } else {
                var from: Int?
                for step in 0...steps {
                    if step < steps, isOpen[step] {
                        from = from ?? step
                    } else if let start = from {
                        hud.rimmed { $0.arc(nose, radius: ring, from: Float(start) * turn, to: Float(step) * turn, width: width, color: color) }
                        from = nil
                    }
                }
            }
        }
        hud.text(Self.stock(missile, isArcade ? nil : left), at: place, size: 14, color: left == 0 ? Self.warning : Self.plain, align: .right)
        hud.text(isReady ? tr("발사 가능", "Ready to fire") : Self.reason(shot.refusal), at: place + SIMD2(0, 20), size: 14,
                 color: isReady ? Self.good : Self.plain * SIMD4(1, 1, 1, 0.7), align: .right)
    }

    /// `count` is nil where they never run out.
    static func stock(_ missile: MissileSpec, _ count: Int?) -> String {
        guard let count else { return "\(missile.name) ×∞" }
        return tr("\(missile.name) \(count)발", "\(missile.name) ×\(count)")
    }

    static var endless: String { tr("무제한", "unlimited") }

    /// All that can stand below the missile.
    static var reasons: [String] { MissileRefusal.allCases.map(reason) }

    private static func reason(_ refusal: MissileRefusal?) -> String {
        switch refusal {
        case nil: return ""
        case .noMissile: return tr("남은 미사일 없음", "No missiles left")
        case .noTarget: return tr("표적 없음", "No target")
        case .tooMuchG: return tr("선회를 풀 것", "Ease the turn")
        case .outsideSeeker: return tr("표적을 원 안으로", "Target into the ring")
        case .wrongAspect: return tr("표적의 뒤로 돌아갈 것", "Get behind the target")
        case .sunInSeeker: return tr("태양에 가림", "Blinded by the sun")
        case .groundClutter: return tr("지면에 가림", "Lost in ground clutter")
        case .tooClose: return tr("너무 가까움", "Too close")
        case .tooFar: return tr("너무 멂", "Too far")
        }
    }

    // MARK: Awareness

    /// The view from above, own aircraft in the middle and its nose up: what the controller tells the pilot.
    func paintScope(_ battle: Battle, positions: [Vec3], me: CombatantID, target: CombatantID?, heading: Double, on hud: inout HUDCanvas) {
        guard difficulty != .hard else { return }
        let radius: Float = 66
        let center = SIMD2(hud.size.x - radius - 20, radius + 20)
        let own = battle.combatants[me]
        // Zooms out until the nearest enemy fits.
        let nearest = battle.combatants.filter { $0.side != own.side && $0.status == .flying }
            .map { simd_distance(positions[$0.id], positions[me]) }.min() ?? 5_000
        let reach = [3_000.0, 6_000, 12_000, 24_000, 48_000].first { $0 > nearest * 1.1 } ?? 48_000
        hud.disc(center, radius: radius, color: SIMD4(0.01, 0.015, 0.02, 0.55))
        hud.circle(center, radius: radius, width: 1.5, color: Self.plain * SIMD4(1, 1, 1, 0.45))
        hud.circle(center, radius: radius / 2, width: 1, color: Self.plain * SIMD4(1, 1, 1, 0.18))
        hud.fill([center + SIMD2(0, -6), center + SIMD2(4, 5), center + SIMD2(-4, 5)], color: Self.plain)
        for craft in battle.combatants where craft.id != me && craft.status == .flying {
            let away = positions[craft.id] - positions[me]
            let distance = hypot(away.x, away.z)
            let angle = Float(atan2(away.x, -away.z) - heading)
            let isOutside = distance > reach
            let spot = HUDCanvas.onDial(center, radius: radius * Float(min(distance / reach, 1)) * 0.95, angle: angle)
            var color = craft.side == own.side ? Self.friend : Self.foe
            if isOutside { color.w = 0.4 }
            hud.disc(spot, radius: craft.id == target ? 4 : 2.5, color: color)
            if craft.id == target { hud.circle(spot, radius: 6.5, width: 1, color: color) }
        }
        for missile in battle.missiles where missile.target == me {
            let away = missile.position - positions[me]
            let angle = Float(atan2(away.x, -away.z) - heading)
            let spot = HUDCanvas.onDial(center, radius: radius * Float(min(hypot(away.x, away.z) / reach, 1)) * 0.95, angle: angle)
            hud.line(spot - SIMD2(4, 4), spot + SIMD2(4, 4), width: 2, color: Self.warning)
            hud.line(spot - SIMD2(4, -4), spot + SIMD2(4, -4), width: 2, color: Self.warning)
        }
        hud.text(Self.range(reach), at: center + SIMD2(0, radius + 15), size: 11, color: Self.plain * SIMD4(1, 1, 1, 0.7), align: .center)
    }

    static func alarm(hour: Int, distance: Double) -> String {
        tr("미사일! \(hour)시 방향  \(range(distance))", "Missile! \(hour) o'clock \(range(distance))")
    }

    /// `place` is the middle of the foot of the alarm.
    func paintThreats(_ battle: Battle, me: Combatant, position: Vec3, clock: Double, at place: SIMD2<Float>, on hud: inout HUDCanvas) {
        let coming = battle.missiles.filter { $0.target == me.id }.min { simd_distance($0.position, position) < simd_distance($1.position, position) }
        guard let coming, sin(clock * 14) > -0.4 else { return }
        let seen = me.attitude.inverse.act(coming.position - position)
        let hour = (Int((atan2(seen.x, -seen.z) / (.pi / 6)).rounded()) + 11) % 12 + 1
        hud.text(Self.alarm(hour: hour, distance: simd_distance(coming.position, position)), at: place, size: 22, color: Self.warning, align: .center)
    }

    /// The list ends above `bottom`.
    func paintDamage(_ craft: Combatant, top: Float, bottom: Float, on hud: inout HUDCanvas) {
        let damage = craft.damage
        var lines: [(String, SIMD4<Float>)] = []
        if damage.onFire { lines.append((tr("화재", "Fire"), Self.warning)) }
        if damage.fuelLeak > 0.1 { lines.append((tr("연료 누출", "Fuel leak"), Self.warning)) }
        for (name, health) in [(tr("기체", "Airframe"), damage.structure), (tr("엔진", "Engine"), damage.engine), (tr("조종", "Controls"), damage.controls),
                               (tr("왼쪽 날개", "Left wing"), damage.leftWing), (tr("오른쪽 날개", "Right wing"), damage.rightWing), (tr("조종사", "Pilot"), damage.pilot)] where health < 0.95 {
            let color = health < 0.35 ? Self.warning : health < 0.7 ? SIMD4(1, 0.70, 0.25, 0.95) : Self.plain
            lines.append(("\(name) \(Int((health * 100).rounded()))%", color))
        }
        // A list that would leave the picture below goes on beside itself.
        let rows = max(1, Int((bottom - top) / 19) + 1)
        for (index, line) in lines.enumerated() {
            hud.text(line.0, at: SIMD2(20 + Float(index / rows) * 130, top + Float(index % rows) * 19), size: 13.5, color: line.1)
        }
    }

    // MARK: Words

    func paintGoals(_ report: SortieReport, mission: Mission, on hud: inout HUDCanvas) {
        for (index, state) in report.goals.enumerated() {
            let mark = state.status == .done ? tr("완료 · ", "Done · ") : state.status == .lost ? tr("실패 · ", "Failed · ") : ""
            let color = state.status == .done ? Self.good : state.status == .lost ? Self.warning : Self.plain
            var text = mark + state.goal.text(in: mission)
            if state.status == .open, state.count > 0 { text += "  (\(state.count))" }
            hud.text(text, at: SIMD2(20, 30 + Float(index) * 20), size: 14, color: color)
        }
    }

    func paintCalls(_ calls: [(call: RadioCall, time: Double)], now: Double, below top: Float, on hud: inout HUDCanvas) {
        for (index, entry) in calls.suffix(5).enumerated() {
            let age = now - entry.time
            guard age < Self.callTime else { continue }
            var color = entry.call.tone == .good ? Self.good : entry.call.tone == .bad ? SIMD4(1, 0.60, 0.45, 1) : Self.plain
            color.w = Float((7 - age).clamped(0, 1))
            hud.text(entry.call.text, at: SIMD2(20, top + Float(index) * 21), size: 14.5, color: color)
        }
    }

    /// How long a radio call can be read, seconds.
    private static let callTime = 7.0

    /// The room of the radio calls that can be read now.
    static func callAreas(_ calls: [(call: RadioCall, time: Double)], now: Double, below top: Float) -> [Area] {
        calls.suffix(5).enumerated().filter { now - $0.element.time < callTime }.map { row, entry in
            callArea(row, words: Typesetter.width(entry.call.text, size: 14.5), below: top)
        }
    }

    static func callArea(_ row: Int, words: Float, below top: Float) -> Area { Area(20, top + Float(row) * 21 - 14, words, 18) }

    /// Foot of the first radio call, below the goals. `advice` is the strip at the top of the real cockpit: where the
    /// window is so narrow that it reaches the rows of the first calls, they begin below it.
    static func callsTop(goals: Int, under advice: Area?) -> Float {
        let top = 44 + 20 * Float(max(goals, 1))
        guard let advice, advice.origin.x < 360, advice.origin.y < top + 4 * 21, advice.origin.y + advice.extent.y > top - 14 else { return top }
        return advice.origin.y + advice.extent.y + 14
    }
}

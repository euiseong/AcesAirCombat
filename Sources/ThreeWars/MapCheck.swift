import Foundation
import SkyCore
import simd

/// `ThreeWars --map-check`: what the checks of the simulation cannot reach. That is the paper itself in windows of every
/// shape, the names on it, and who has the stick.
enum MapCheck {
    private static let windows: [SIMD2<Float>] = [
        SIMD2(1_080, 680), SIMD2(1_280, 800), SIMD2(1_512, 982), SIMD2(2_560, 1_664), SIMD2(1_000, 1_500), SIMD2(3_440, 900),
    ]

    static func run() -> Bool {
        var isGood = true
        func check(_ name: String, _ faults: [String]) {
            print("\(faults.isEmpty ? "ok   " : "FAIL ")\(name)\(faults.isEmpty ? "" : ": \(faults.count) times, such as \(faults[0])")")
            if ProcessInfo.processInfo.environment["CHECK_ALL"] != nil { faults.forEach { print("     \($0)") } }
            if !faults.isEmpty { isGood = false }
        }
        let before = Language.current
        defer { Language.current = before }
        let quick = Theater.allCases.flatMap { theater in
            Side.allCases.compactMap { side in Roster.fighters(era: theater.era, side: side).first { $0.spec.theater == theater }?.spec }
                .flatMap { [Mission.skirmish(for: $0), Mission.freeFlight(for: $0)] }
        }
        for language in Language.checked {
            Language.current = language
            for theater in Theater.allCases {
                let missions = (Mission.all + quick).filter { $0.theater == theater }
                check("\(language), map \(theater.rawValue): in flight all names can be read", missions.flatMap(flightFaults))
                check("\(language), map \(theater.rawValue): in the briefing all names can be read", missions.filter { !$0.orders.isEmpty }.flatMap(briefingFaults))
            }
            check("\(language), map: covers no gauge, and small not the gunsight either", windows.flatMap(coveredFaults))
            check("\(language), mirrors: neither the map nor a figure lies on one, in both cockpits", mirrorFaults())
            check("\(language), flight: every line fits the room kept for it", lineFaults())
            check("\(language), menus: every page can be read", MenuCheck.faults())
        }
        check("autopilot: only a hand on the stick takes it back", stickFaults())
        check("picture: the quality falls only when pictures come late, and comes back", qualityFaults())
        check("weather: every kind of sky comes up, and each sortie has its own", weatherFaults())
        print(isGood ? "\nALL CHECKS PASSED" : "\nPROBLEMS FOUND")
        return isGood
    }

    // MARK: The paper

    private static func flightFaults(_ mission: Mission) -> [String] {
        let terrain = Countries.terrain(mission.region), route = mission.route(from: .air, terrain: terrain), symbols = mission.mapSymbols(on: terrain)
        var faults: [String] = []
        for window in windows {
            for (next, point) in route.enumerated() {
                let before = route[max(next - 1, 0)].position
                for share in [0.0, 0.5, 0.9] {
                    let place = before + (point.position - before) * share
                    for size in [MapSize.small, .large] {
                        let map = FlightMap(size: size, symbols: symbols, route: route, next: next, side: mission.side, position: place,
                                            velocity: Vec3(150, 0, 0), heading: 1, trail: [before, place], darkness: 0, status: tr("자동 조종   시간 12배", "Autopilot   Time ×12"))
                        var hud = HUDCanvas()
                        hud.size = window
                        map.paint(on: &hud)
                        faults += self.faults(on: hud, in: map.area(in: window)).map { "\(mission.id) \(size) in \(window.x) x \(window.y): \($0)" }
                        faults += hiddenNumbers(on: hud).map { "\(mission.id) \(size) in \(window.x) x \(window.y): \($0)" }
                        // A mark for an aircraft lies under it now and then.
                        if hud.shapes.prefix(6).contains(where: { $0.color.w < 1 }) { faults.append("\(size) can be seen through") }
                    }
                }
            }
        }
        return faults
    }

    private static func briefingFaults(_ mission: Mission) -> [String] {
        let map = MissionMap(mission, terrain: Countries.terrain(mission.region))
        return windows.flatMap { window -> [String] in
            var painter = MenuPainter(size: window, era: nil)
            let side = min(window.x * 0.34, window.y * 0.65), area = Area(window.x - side - 64, 150, side, side)
            map.paint(in: area, on: &painter)
            return faults(on: painter.canvas, in: area).map { "\(mission.id) in \(window.x) x \(window.y): \($0)" }
        }
    }

    /// Text over text, and anything beyond the edges.
    private static func faults(on hud: HUDCanvas, in area: Area) -> [String] {
        let boxes = hud.texts.map { text -> (low: SIMD2<Float>, high: SIMD2<Float>) in
            let width = Typesetter.width(text.string, size: text.size)
            let left = text.position.x - (text.alignment == .left ? 0 : text.alignment == .center ? width / 2 : width)
            return (SIMD2(left, text.position.y - 0.78 * text.size), SIMD2(left + width, text.position.y + 0.12 * text.size))
        }
        let low = area.origin - 4, high = area.origin + area.extent + 4
        var faults: [String] = []
        for (index, box) in boxes.enumerated() {
            if any(box.low .< low) || any(box.high .> high) { faults.append("\"\(hud.texts[index].string)\" is off the paper") }
            for other in boxes.indices.dropFirst(index + 1) where all(simd_min(box.high, boxes[other].high) - simd_max(box.low, boxes[other].low) .> 1.5) {
                faults.append("\"\(hud.texts[index].string)\" over \"\(hud.texts[other].string)\"")
            }
        }
        if hud.shapes.contains(where: { any($0.position .< low) || any($0.position .> high) }) { faults.append("something is drawn off the paper") }
        return faults
    }

    /// Points of the way under an enemy gun or airfield.
    private static func hiddenNumbers(on hud: HUDCanvas) -> [String] {
        let foe = ChartInk(darkness: 0).foe, marks = hud.shapes.filter { $0.color == foe }
        return hud.texts.filter { text in
            let middle = text.position - SIMD2(0, 4 * text.size / 11)
            return Int(text.string) != nil && marks.contains { simd_distance($0.position, middle) < 0.7 * text.size }
        }.map { "\($0.string) lies under an enemy symbol" }
    }

    private static func coveredFaults(_ window: SIMD2<Float>) -> [String] {
        let mission = Mission.all[0], terrain = Countries.terrain(mission.region), route = mission.route(from: .air, terrain: terrain)
        let gauges = window.y - 2 * min(64, window.x / 20) - 18
        let loads = Era.allCases.flatMap { era in Side.allCases.flatMap { Roster.fighters(era: era, side: $0).flatMap(\.spec.missiles) } }
        let missiles = window.x - 20 - (loads.flatMap { [CombatHUD.stock($0.missile, $0.count), CombatHUD.stock($0.missile, nil)] }.map { Typesetter.width($0, size: 14) }.max() ?? 0)
        return [MapSize.small, .large].flatMap { size -> [String] in
            let area = FlightMap(size: size, symbols: [], route: route, next: 0, side: mission.side, position: route[0].position, velocity: .zero,
                                 heading: 0, trail: [], darkness: 0, status: nil).area(in: window)
            let low = area.origin, high = area.origin + area.extent
            var faults: [String] = []
            if low.y < 76 { faults.append("the compass") }
            if low.x < 18 || high.x > window.x - 18 || min(area.extent.x, area.extent.y) < 140 { faults.append("the edge") }
            if high.y > gauges - 24 { faults.append("the gauges") }
            if high.x > window.x - 162, low.y < 176 { faults.append("the radar scope") }
            if high.y > window.y - 240, high.x > missiles - 2 { faults.append("the missiles") }
            if size == .small, low.x < window.x / 2 + 80 { faults.append("the gunsight") }
            return faults.map { "\($0) (\(size) in \(window.x) x \(window.y))" }
        }
    }

    // MARK: Mirrors

    /// The pilot looks ahead. In both cockpits the figures are written with every line they can have and with the fewest,
    /// once with the small map on the wall and once under the large one, and held against the mirrors, the map and the
    /// lines of the upper right corner. From outside, where there are none, the lines in the middle are held against each
    /// other. The arrow to a target out of the picture is tried all the way round everywhere. The list of damage is not
    /// looked at here.
    private static func mirrorFaults() -> [String] {
        let mission = Mission.all[0], terrain = Countries.terrain(mission.region)
        let route = mission.route(from: .air, terrain: terrain), symbols = mission.mapSymbols(on: terrain)
        let specs = Roster.all.map(\.spec).filter { Cockpits.has($0.id) }, bare = specs.first { CockpitMirror.fitted(to: $0.id).isEmpty }?.id
        return sideBySide(windows + [SIMD2(1_024, 768), SIMD2(1_280, 1_024)]) { window -> [String] in
            let shape = "\(window.x) x \(window.y)"
            return specs.filter { $0.id == bare || !CockpitMirror.fitted(to: $0.id).isEmpty }.flatMap { spec in
                CockpitStyle.allCases.flatMap { style in
                    cockpitFaults(spec, style, in: window, route: route, symbols: symbols, side: mission.side).map { "\($0) (\(style) cockpit, \(spec.id) in \(shape))" }
                }
            } + outsideFaults(in: window).map { "\($0) (from outside in \(shape))" }
        }
    }

    /// The faults of each window, looked for on all the processors at once.
    private static func sideBySide(_ windows: [SIMD2<Float>], _ faults: (SIMD2<Float>) -> [String]) -> [String] {
        var found = [[String]](repeating: [], count: windows.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: windows.count) { index in
            let faults = faults(windows[index])
            lock.withLock { found[index] = faults }
        }
        return found.flatMap { $0 }
    }

    /// The room a text takes, `place` the middle of its foot.
    private static func room(_ words: String, size: Float, at place: SIMD2<Float>) -> Area {
        let width = Typesetter.width(words, size: size)
        return Area(place.x - width / 2, place.y - size * 0.8, width, size)
    }

    // The longest of their kind.
    private static var alarm: String { CombatHUD.alarm(hour: 12, distance: 12_345) }
    private static var landing: String {
        let landings = [tr("적 비행장에 착륙", "Enemy airfield"), tr("동체 착륙", "Belly landing"), tr("매끄러운 착륙", "Smooth landing"), tr("위험한 착륙", "Bad landing")]
        return widest(landings + [SortieReport.Fate.bailedOut, .crashed, .shotDown].map(FlightSession.farewell))
    }
    private static var ending: String { widest([true, false].map(FlightSession.ending)) }
    private static func widest(_ lines: [String]) -> String { lines.max { Typesetter.width($0, size: 20) < Typesetter.width($1, size: 20) }! }
    private static var stallWord: String { tr("실속", "Stall") }

    /// FlightSession and the checks above keep a fixed room for some lines, whatever the language.
    private static func lineFaults() -> [String] {
        let crafts = Roster.all.map(\.spec), advice = tr("활주로가 오른쪽에 있습니다 · 활주로 12.6 km · 고도 알맞음 · 265 km/h (권장 250)",
                                                         "Runway is to the right · Runway 12.6 km · Height good · 265 km/h (best 250)")
        let lines: [(String, Float, Float)] = [
            (alarm, 22, 270), (FlightSession.ending(succeeded: true), 20, 250), (FlightSession.ending(succeeded: false), 20, 250), (tr("마우스 조종", "Mouse control"), 12, 90),
            (stallWord, 26, 72), (stallWord, 22, 60), (advice, Notice.adviceSize, 596), (FlightSession.keys(fromAir: true, hasMissiles: true), Notice.keySize, 552),
            (FlightSession.keys(fromAir: false, hasMissiles: true), Notice.keySize, 552), (tr("자동 조종   시간 12배", "Autopilot   Time ×12"), 13, 170),
        ] + crafts.flatMap(\.missiles).flatMap { [CombatHUD.stock($0.missile, $0.count), CombatHUD.stock($0.missile, nil)] }.map { ($0, 14, 170) } + CombatHUD.reasons.map { ($0, 14, 170) }
        return lines.compactMap { words, size, room in
            let width = Typesetter.width(words, size: size)
            return width > room ? "\"\(words)\" is \(Int(width)) wide in a room of \(Int(room))" : nil
        }
    }

    /// Five radio calls of a usual length, below the goal of a mission. `advice` as in `CombatHUD.callsTop`.
    private static func radio(under advice: Area? = nil) -> [Area] {
        (0..<5).map { CombatHUD.callArea($0, words: Language.current == .korean ? 225 : 290, below: CombatHUD.callsTop(goals: 1, under: advice)) }
    }

    /// Names and ranges of all that a pilot of that aircraft may have for a target.
    private static func labels(for spec: AircraftSpec) -> [(name: String, width: Float)] {
        Roster.all.map(\.spec).filter { $0.side != spec.side && $0.theater == spec.theater }.map { ($0.name, Typesetter.width("\($0.name)  12.3 km", size: 12.5)) }
    }

    /// The arrow to a target in every direction. Neither it nor its words lie on a mirror, or on other words, and it does
    /// not hop to and fro where the direction trembles as it does under gunfire.
    private static func arrowFaults(in window: SIMD2<Float>, labels: [(name: String, width: Float)], clear glasses: [Outline], texts: [Area]) -> [String] {
        var faults: [String] = []
        for step in 0..<48 {
            let angle = Float(step) / 48 * 2 * .pi, way = SIMD2(sin(angle), -cos(angle))
            for (name, width) in labels {
                let arrow = CombatHUD.place(arrow: way, words: width, in: window, clear: glasses, texts: texts, last: nil)
                let mark = Area(arrow.spot.x - 16, arrow.spot.y - 16, 32, 32), words = Area(arrow.words.x, arrow.words.y - 12, width, 15)
                let place = "\(Float(step) * 7.5) degrees, \(name)"
                if glasses.contains(where: { $0.meets(mark) }) { faults.append("the arrow to the target lies on a mirror at \(place)") }
                if glasses.contains(where: { $0.meets(words) }) { faults.append("the words at the arrow lie on a mirror at \(place)") }
                if let text = texts.first(where: { $0.meets(mark) || $0.meets(words) }) {
                    faults.append("the arrow to the target lies on what is written at \(text.origin) at \(place)")
                }
            }
        }
        guard let (name, width) = labels.max(by: { $0.width < $1.width }) else { return faults }
        func pick(_ degrees: Float, _ last: CombatHUD.Arrow?) -> CombatHUD.Arrow {
            let angle = degrees / 180 * .pi
            return CombatHUD.place(arrow: SIMD2(sin(angle), -cos(angle)), words: width, in: window, clear: glasses, texts: texts, last: last).pick
        }
        var last = pick(0, nil)
        for step in 1...120 {
            var low = Float(step - 1) * 3, high = Float(step) * 3
            let next = pick(high, last)
            if next != last {
                for _ in 0..<8 {
                    let half = (low + high) / 2
                    if pick(half, last) == last { low = half } else { high = half }
                }
                let moved = pick(high + 0.15, last)
                if moved != last, pick(high - 0.15, moved) == last { faults.append("the arrow to the target hops to and fro at \(high) degrees, \(name)") }
            }
            last = next
        }
        return faults
    }

    private static func cockpitFaults(_ spec: AircraftSpec, _ style: CockpitStyle, in window: SIMD2<Float>, route: [RoutePoint], symbols: [MapSymbol], side: Side) -> [String] {
        var faults: [String] = []
        var readings = PanelReadings(era: spec.theater.era)
        (readings.rounds, readings.gear, readings.flaps, readings.isOnWheels, readings.brakes) = (1_880, 1, 1, true, 1)
        (readings.altitude, readings.airspeed, readings.verticalSpeed) = (12_340, 480, -123.4)
        let labels = labels(for: spec)
        var few = readings
        (few.gear, few.flaps, few.brakes) = (0, 0, 0)
        var endless = readings
        endless.isEndless = true

        let shapes = CombatHUD.mirrorsAtRest(of: spec.id, style, in: window), glasses = shapes.map(\.box)
        let isWide = window.x > window.y * 1.5, isSimple = style == .simple
        if glasses.count != CockpitMirror.of(spec.id, style).count { faults.append("a mirror is behind the pilot") }
        if isWide, glasses.contains(where: { any($0.origin .< 0) || any($0.origin + $0.extent .> window) }) {
            faults.append("a mirror is not wholly in the picture")
        }
        let wall = FlightMap.corner(in: window, onWall: true, clear: glasses)
        if glasses.contains(where: wall.meets) || min(wall.extent.x, wall.extent.y) < 140 { faults.append("the map on the wall covers a mirror") }
        let large = FlightMap(size: .large, symbols: [], route: route, next: 0, side: side, position: route[0].position, velocity: .zero,
                              heading: 0, trail: [], darkness: 0, status: nil).area(in: window)

        // The large map lies over the mirrors as well, and there the heading may stand on the casing of one.
        for (paper, map) in [(nil, "no map"), (wall, "the map on the wall"), (large, "the large map")] as [(Area?, String)] {
            let figures = Figures(canvas: window, glasses: glasses, paper: paper, hasTape: isSimple, hasScope: isSimple)
            for shown in [readings, few, endless] {
                for verdict in [nil, ("임무 완수   H  비행 마치기", CombatHUD.good)] as [(String, SIMD4<Float>)?] {
                    var sides: [[String]] = []
                    for boost in [0, 1.0] {
                        var shown = shown
                        shown.boost = boost
                        var hud = HUDCanvas()
                        hud.size = window
                        let (left, others) = figures.paint(shown, verdict: verdict, on: &hud), frames = others + [left]
                        sides.append(hud.texts.filter { $0.alignment == .right && $0.string != shown.boostWord }.map(\.string))
                        if map != "the large map", glasses.contains(where: hud.hasText) { faults.append("a figure is written on a mirror, with \(map)") }
                        if let paper, hud.hasText(in: paper) { faults.append("a figure is written under \(map)") }
                        if frames.contains(where: { any($0.origin .< 13.5) || any($0.origin + $0.extent .> window - 13.5) }) { faults.append("a figure is off the picture, with \(map)") }
                        if hud.hasText(in: figures.cornerLines) { faults.append("a figure is written on the lines of the corner, with \(map)") }
                        guard map != "the large map" else { continue }
                        // The advice for the landing, beside the map on the wall and off the lines at the left.
                        let place = figures.advicePlace(beside: left, clear: others), strip = Figures.strip(of: place.y, in: window, middle: place.x)
                        if glasses.contains(where: strip.meets) || (frames + [paper].compactMap { $0 }).contains(where: strip.meets)
                            || strip.origin.x < 0 || strip.origin.x + strip.extent.x > window.x || strip.origin.y + strip.extent.y > window.y - 44 {
                            let below = (frames + [paper].compactMap { $0 } + glasses).filter(strip.meets).map { "\($0.origin) \($0.extent)" }
                            faults.append("the advice at \(place) lies on a mirror, on a figure, on the map or on the keys, with \(map): \(below)")
                        }
                        // The arrow, with the advice and without it, in a stall or with a missile on its way.
                        for (isShown, isHunted) in [(false, false), (false, true), (true, false), (true, true)] where boost == 1 {
                            let feet = figures.warnings(under: isShown ? place.y : nil, isHunted: isHunted), middle = window.x / 2
                            let texts = frames + [paper, isShown ? strip : nil].compactMap { $0 } + [figures.cornerLines]
                                + [Area(middle - 30, feet.stall - 22, 60, 30)] + (isHunted ? [Area(middle - 170, feet.alarm - 22, 340, 30)] : [])
                                + radio(under: Figures.strip(of: figures.advice, in: window))
                            faults += arrowFaults(in: window, labels: labels, clear: shapes, texts: texts).map { "with \(map), \(isShown ? "advice" : "no advice"), \(isHunted ? "hunted" : "stalling"): \($0)" }
                        }
                    }
                    // A pilot who has landed among enemies: the word for that stands there, and no advice.
                    if map != "the large map" {
                        var hud = HUDCanvas()
                        hud.size = window
                        let (left, others) = figures.paint(shown, verdict: verdict, on: &hud), half = Typesetter.width(landing, size: 32) / 2 + 4
                        let texts = others + [left, figures.cornerLines, Area(window.x / 2 - half, figures.title - 32, 2 * half, 38)]
                            + [paper].compactMap { $0 } + radio(under: Figures.strip(of: figures.advice, in: window))
                        faults += arrowFaults(in: window, labels: labels, clear: shapes, texts: texts).map { "with \(map), landed: \($0)" }
                    }
                    if sides[0] != sides[1] { faults.append("the line for more power sends the others to the other side, with \(map)") }
                }
            }
        }
        // The paper on the wall, as the game paints it there, on every leg of the way.
        for (next, point) in route.enumerated() {
            let before = route[max(next - 1, 0)].position, place = before + (point.position - before) * 0.5
            var sheet = HUDCanvas()
            sheet.size = window
            FlightMap(size: .small, symbols: symbols, route: route, next: next, side: side, position: place, velocity: Vec3(150, 0, 0),
                      heading: 1, trail: [before, place], darkness: 0, status: nil, place: wall).paint(on: &sheet)
            faults += self.faults(on: sheet, in: wall).map { "the map on the wall: \($0)" }
        }
        if glasses.contains(where: Figures.strip(of: Figures(canvas: window, glasses: glasses, paper: large, hasTape: isSimple, hasScope: isSimple).advice, in: window).meets) {
            faults.append("the advice lies on a mirror beside the large map")
        }
        // The warnings in the middle, with the advice and without it, and the word that ends a flight.
        let figures = Figures(canvas: window, glasses: glasses, hasTape: isSimple, hasScope: isSimple), advice = figures.advice, strip = Figures.strip(of: advice, in: window)
        for (shown, isHunted) in [(nil, true), (nil, false), (advice, true), (advice, false)] {
            let feet = figures.warnings(under: shown, isHunted: isHunted), middle = window.x / 2
            let words = [room(alarm, size: 22, at: SIMD2(middle, feet.alarm)), room(stallWord, size: 22, at: SIMD2(middle, feet.stall)),
                         room(landing, size: 32, at: SIMD2(middle, figures.title))]
            if words.contains(where: { word in glasses.contains(where: word.meets) }) { faults.append("a warning is written on a mirror") }
            if shown != nil, words.prefix(2).contains(where: strip.meets) { faults.append("a warning is written on the advice") }
            if isHunted, words[0].meets(words[1]) { faults.append("the warnings are written on each other") }
            if words.contains(where: figures.headingArea.meets) || strip.meets(figures.headingArea) { faults.append("a warning or the advice is written on the heading") }
        }
        return faults
    }

    /// Under each of the lines that can stand above, with the strips and without them: the alarm of a missile and the word
    /// that ends a flight, where FlightSession writes them.
    private static func outsideFaults(in window: SIMD2<Float>) -> [String] {
        // A window that is higher than wide is not looked at.
        guard window.x > window.y else { return [] }
        var faults: [String] = []
        let middle = window / 2, fixtures = OutsideLines.fixtures(in: window, goals: 1)     // no mission has more
        let labels = Era.allCases.flatMap { era in Side.allCases.compactMap { Roster.fighters(era: era, side: $0).first?.spec } }.flatMap(labels)
        let strips = OutsideLines.strips(in: window)
        let keys = Area(middle.x - 290, strips.foot - 20, 580, 30), advice = Area(middle.x - 312, strips.foot + 15, 624, 32)
        for paper in [nil, FlightMap.corner(in: window, onWall: false)] {
            for over in OutsideLines.Over.allCases {
                for (shown, stall) in [([], InstrumentPanel.stallFoot), ([keys, advice], strips.isLow ? 100 : InstrumentPanel.stallFoot)] as [([Area], Float)] {
                    let stalling = Area(middle.x - 36, middle.y + stall - 24, 72, 32), below: Float = over == .compass ? 98 : over == .autopilot ? 122 : 142
                    let foot = OutsideLines.middle(base: max(middle.y - 150, below), half: 135, size: 22, over: over, in: window, texts: shown)
                    let half = Typesetter.width(landing, size: 32) / 2 + 4
                    let title = OutsideLines.middle(base: middle.y - 120, half: half, size: 32, over: over, in: window, texts: Array(shown.prefix(1)))
                    let state = "over \(over), \(paper == nil ? "no map" : "map"), \(shown.isEmpty ? "nothing shown" : "keys and advice")"
                    if shown.contains(where: room(alarm, size: 22, at: foot).meets) { faults.append("the alarm is written on the keys or the advice: \(state)") }
                    if shown.contains(where: room(stallWord, size: 26, at: SIMD2(middle.x, middle.y + stall)).meets) { faults.append("the word for a stall is written on the keys or the advice: \(state)") }
                    // In a stall the alarm keeps off that word too. Both strips show only in the first seconds of a start
                    // from the ground, where nobody shoots.
                    for few in shown.isEmpty ? [[]] : shown.map({ [$0] }) {
                        let taken = few + [stalling]
                        let place = OutsideLines.middle(base: max(middle.y - 150, below), half: 135, size: 22, over: over, in: window, texts: taken)
                        if taken.contains(where: room(alarm, size: 22, at: place).meets) { faults.append("the alarm in a stall lies on a strip or on the word for the stall: \(state)") }
                    }
                    // The arrow, with everything the game keeps it off.
                    let status = [Area(middle.x - 150, 78, 300, 20), Area(middle.x - 45, 99, 90, 18), Area(middle.x - 125, 118, 250, 28)]
                    let texts = fixtures + shown + [paper].compactMap { $0 } + status.prefix(OutsideLines.Over.allCases.firstIndex(of: over)!) + radio() + [stalling]
                    for (what, text) in [("stalling", nil), ("hunted", Area(foot.x - 170, foot.y - 22, 340, 30)), ("landed", Area(title.x - half, title.y - 32, 2 * half, 38))] as [(String, Area?)] {
                        faults += arrowFaults(in: window, labels: labels, clear: [], texts: texts + [text].compactMap { $0 }).map { "\(what), \(state): \($0)" }
                    }
                }
            }
        }
        return faults
    }

    // MARK: The quality of the picture

    /// Pictures that take so long each, so far apart, and what becomes of the quality.
    private static func qualityFaults() -> [String] {
        var clock = 100.0
        func run(_ governor: QualityGovernor, seconds: Double, time: Double, apart: Double) -> Quality {
            for _ in 0..<Int(seconds / apart) {
                clock += apart
                governor.note(time, at: clock)
            }
            return governor.quality
        }
        var faults: [String] = []
        let governor = QualityGovernor()
        if run(governor, seconds: 30, time: 0.0155, apart: 1.0 / 60) != .full { faults.append("it falls because the GPU takes its time") }
        if run(governor, seconds: 30, time: 0.004, apart: 1.0 / 40) != .full { faults.append("it falls although the GPU is idle") }
        if run(governor, seconds: 20, time: 0.021, apart: 0.021) != .least { faults.append("it does not fall when the GPU cannot keep up") }
        clock += 60      // the game is paused
        if run(governor, seconds: 200, time: 0.010, apart: 1.0 / 60) != .full { faults.append("it does not come back when there is room again") }
        return faults
    }

    // MARK: The weather

    private static func weatherFaults() -> [String] {
        var faults: [String] = []
        for mission in Mission.all {
            let skies = (0..<800).map { Weather(for: mission, seed: UInt64($0) &* 104_729) }, most = skies.map(\.cover).max() ?? 0
            func share(_ range: ClosedRange<Float>) -> Double { Double(skies.filter { range.contains($0.cover / most) }.count) / 800 }
            if !(0.08...0.18).contains(share(0...0)) { faults.append("\(mission.id): \(share(0...0)) of its days are without a cloud") }
            for part in [0.05...0.35, 0.35...0.65, 0.65...1] as [ClosedRange<Float>] where share(part) < 0.18 {
                faults.append("\(mission.id): cover \(part) comes up only in \(share(part))")
            }
            let height = Float(mission.flights[0].start.altitude)
            if skies.contains(where: { $0.cover > 0.6 && ($0.base...($0.base + 0.88 * $0.depth)).contains(height) }) {
                faults.append("\(mission.id): on a dull day it begins in the clouds")
            }
            if skies.contains(where: { $0.cover > 1 || $0.base < 690 }) { faults.append("\(mission.id): clouds too thick or too low") }
            if Set(skies.map(\.seed)).count < 600 { faults.append("\(mission.id): the clouds stand in the same places again and again") }
            if Weather(for: mission, seed: 5) != Weather(for: mission, seed: 5) { faults.append("\(mission.id): one seed gives two skies") }
        }
        // And in the game itself, started afresh each time as a player does. The autopilot keeps it out of the logbook.
        var options = LaunchOptions([])
        (options.mission, options.fighter, options.autopilot, options.language) = ("europe-us-2", "p51d", true, Language.current)
        let skies = (0..<6).map { _ -> Weather? in
            var game = Game(options: options, logbook: Logbook())
            return game.flightFrame(canvas: SIMD2(1_280, 800))?.weather
        }
        if skies.contains(nil) || Set(skies.compactMap { $0?.seed }).count < 5 { faults.append("the game shows the same sky at every start") }
        return faults
    }

    // MARK: Hands

    private static func stickFaults() -> [String] {
        let fighter = Roster.fighters(era: .ww2, side: .unitedStates)[0].spec, mission = Mission.freeFlight(for: fighter)
        let sortie = Sortie(mission, fighter: fighter, terrain: Countries.terrain(mission.region), seed: 1)
        var navigator = Navigator(sortie, mission: mission), pilot = PilotInput(), faults: [String] = []
        func expect(_ status: String?, after deed: String) {
            _ = navigator.keepWatch(sortie, pilot: &pilot)
            if navigator.status != status { faults.append("after \(deed) it says \(navigator.status ?? "nothing")") }
        }
        let isOn = tr("자동 조종   시간 4배", "Autopilot   Time ×4")
        pilot.steer(SIMD2(0.1, 0.9))
        _ = navigator.toggleAutopilot(sortie, pilot: &pilot)
        navigator.changePace(sortie)
        pilot.press(Key.n.rawValue)
        pilot.steer(SIMD2(0.4, 0.1))
        expect(isOn, after: "switching to the mouse")
        pilot.look(true)
        pilot.steer(SIMD2(-0.6, 0.3))
        expect(isOn, after: "looking round")
        pilot.look(false)
        pilot.steer(SIMD2(-0.7, 0.3))
        expect(isOn, after: "having looked round")
        pilot.releaseAll()
        pilot.steer(SIMD2(0.9, -0.9))
        expect(isOn, after: "a pause")
        pilot.press(Key.w.rawValue)
        pilot.press(Key.m.rawValue)
        expect(isOn, after: "other keys")
        pilot.steer(SIMD2(0.5, -0.9))
        expect(nil, after: "a move of the mouse")

        _ = navigator.toggleAutopilot(sortie, pilot: &pilot)
        navigator.changePace(sortie)
        pilot.press(Key.left.rawValue)
        expect(nil, after: "an arrow key")
        return faults
    }
}

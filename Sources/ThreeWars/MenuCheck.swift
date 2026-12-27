import SkyCore
import simd

extension Language {
    /// Those a check goes through: the one after `--language`, or all of them. Two processes with one each are done sooner.
    static var checked: [Language] { options.language.map { [$0] } ?? allCases }
}

/// Part of `ThreeWars --map-check`: can every page of the menus be read, in the language of the moment?
enum MenuCheck {
    /// The smallest window, the usual one, and one of another shape.
    private static let windows: [SIMD2<Float>] = [SIMD2(1_088, 680), SIMD2(1_280, 800), SIMD2(1_512, 982), SIMD2(1_920, 1_080)]

    static func faults() -> [String] {
        var faults: [String] = []
        for window in windows {
            for (name, page) in pages() {
                var flow = page
                faults += self.faults(on: flow.paint(size: window)).map { "\(name) in \(window.x) x \(window.y): \($0)" }
            }
        }
        return faults
    }

    /// Every page with everything that can be chosen on it.
    private static func pages() -> [(String, GameFlow)] {
        func flow(_ page: GameFlow.Page, _ mission: String? = nil, _ fighter: String? = nil, book: Logbook = Logbook()) -> GameFlow {
            var flow = GameFlow(logbook: book, keepsRecords: false)
            flow.jump(to: page, mission: mission, fighter: fighter)
            return flow
        }
        var pages: [(String, GameFlow)] = [("title", flow(.title)), ("controls", flow(.controls)), ("empty logbook", flow(.logbook))]
        var full = Logbook(), arcade = Logbook()
        (arcade.settings.isArcade, arcade.settings.difficulty) = (true, .hard)
        for mission in Mission.all {
            let craft = Roster.fighters(era: mission.theater.era, side: mission.side).map(\.spec).filter { $0.theater == mission.theater }
            pages += [("mission \(mission.id)", flow(.mission, mission.id)), ("result \(mission.id)", flow(.result, mission.id))]
            // With the longest line there is about the flight.
            pages += craft.map { ("briefing \(mission.id) \($0.id)", flow(.briefing, mission.id, $0.id, book: arcade)) }
            pages.append(("arcade result \(mission.id)", flow(.result, mission.id, book: arcade)))
            pages += craft.map { ("fighter \($0.id)", flow(.fighter, mission.id, $0.id)) }
            pages += [("era", flow(.era, mission.id)), ("side \(mission.id)", flow(.side, mission.id))]
            full.entries += craft.map { .init(date: .distantPast, missionID: mission.id, aircraftID: $0.id, succeeded: mission.hour > 12, survived: true, victories: 12, isArcade: mission.hour > 9) }
        }
        pages += [("departure", flow(.departure, "free", "f4e")), ("full logbook", flow(.logbook, book: full)), ("done missions", flow(.mission, book: full))]
        for choice in 0..<Difficulty.allCases.count {
            var book = Logbook()
            book.settings.radarSound = RadarSound.allCases[choice]
            book.settings.difficulty = Difficulty.allCases[choice]
            book.settings.isArcade = choice == 1
            (book.settings.pullIsUpArrow, book.settings.realCockpit) = (choice == 0, choice == 1)
            book.settings.language = choice == 0 ? nil : Language.current
            pages += [("settings \(choice)", flow(.settings, book: book)), ("controls \(choice)", flow(.controls, book: book))]
        }
        var paused = flow(.paused, "vietnam-us-1")
        pages.append(("paused", paused))
        for key in [Key.down, .down, .down, .enter] { paused.press(key) }
        pages.append(("settings in flight", paused))
        return pages
    }

    /// Text over text, text beyond the edges, and letters of the wrong language.
    private static func faults(on hud: HUDCanvas) -> [String] {
        let boxes = hud.texts.map { text -> (low: SIMD2<Float>, high: SIMD2<Float>) in
            let width = Typesetter.width(text.string, size: text.size)
            let left = text.position.x - (text.alignment == .left ? 0 : text.alignment == .center ? width / 2 : width)
            return (SIMD2(left, text.position.y - 0.78 * text.size), SIMD2(left + width, text.position.y + 0.12 * text.size))
        }
        var faults: [String] = []
        for (index, box) in boxes.enumerated() {
            let words = hud.texts[index].string
            if any(box.low .< 0) || any(box.high .> hud.size) { faults.append("\"\(words)\" leaves the window") }
            if Language.current == .english, !words.hasPrefix("언어 · Language"), words.unicodeScalars.contains(where: { (0xAC00...0xD7A3).contains($0.value) }) {
                faults.append("\"\(words)\" is Korean")
            }
            for other in boxes.indices.dropFirst(index + 1) where all(simd_min(box.high, boxes[other].high) - simd_max(box.low, boxes[other].low) .> 1.5) {
                faults.append("\"\(words)\" over \"\(hud.texts[other].string)\"")
            }
        }
        return faults
    }
}

import Foundation
import simd
import SkyCore

/// Everything between launching the game and flying: which page is open, what is chosen, what comes next.
struct GameFlow {
    enum Page: String {
        case title, era, side, fighter, departure, mission, briefing, flight, paused, result, logbook, controls, settings
    }

    enum Mode { case mission, skirmish, freeFlight }

    /// Something only the host can do.
    enum Request {
        case fly(Mission, fighter: String, start: SortieStart)
        case resume
        case endFlight
        case quit
    }

    enum Cue { case move, choose, back }

    private(set) var page = Page.title
    private(set) var focus = 0
    private var trail: [(page: Page, focus: Int)] = []
    private var targets: [Area] = []

    private var mode = Mode.mission
    private(set) var era: Era?
    private var side = Side.unitedStates
    private(set) var fighter: AircraftSpec?
    private(set) var mission: Mission?
    private var start = SortieStart.air
    private var map: MissionMap?
    private(set) var report: SortieReport?

    var logbook: Logbook
    private var requests: [Request] = []
    private var cues: [Cue] = []

    /// Off for pictures and for sorties flown by the computer, which are not the player's.
    private let keepsRecords: Bool

    init(logbook: Logbook, keepsRecords: Bool = true) {
        self.logbook = logbook
        self.keepsRecords = keepsRecords
    }

    /// The aircraft under the cursor on the page where one is chosen.
    var shownFighter: AircraftSpec? { page == .fighter && fighters.indices.contains(focus) ? fighters[focus].spec : nil }

    /// The ground to show behind the menus.
    var region: Region {
        if page == .result || page == .briefing, let mission { return mission.region }
        if let fighter, trail.contains(where: { $0.page == .fighter }) || page == .fighter { return fighter.theater.home }
        switch era {
        case .korea: return Theater.korea.home
        case .vietnam: return Theater.vietnam.home
        default: return Theater.europe.home
        }
    }

    mutating func takeRequests() -> [Request] {
        defer { requests.removeAll() }
        return requests
    }

    mutating func takeCues() -> [Cue] {
        defer { cues.removeAll() }
        return cues
    }

    /// Opens a page directly, for test pictures and for `--mission` on the command line.
    mutating func jump(to page: Page, mission id: String?, fighter fighterID: String?, start: SortieStart = .air) {
        let isFree = id == "free" || page == .departure
        let chosen = (isFree ? fighterID.flatMap { Roster.aircraft($0) }.map { Mission.freeFlight(for: $0.spec) } : nil)
            ?? Mission.all.first { $0.id == id } ?? Mission.all[0]
        self.start = start
        if isFree { mode = .freeFlight }
        let fits = Roster.fighters(era: chosen.theater.era, side: chosen.side).filter { $0.spec.theater == chosen.theater }
        let craft = fits.first { $0.spec.id == fighterID } ?? fits[0]
        era = chosen.theater.era
        side = chosen.side
        fighter = craft.spec
        mission = chosen
        map = MissionMap(chosen, terrain: Countries.terrain(chosen.region))
        let order: [Page] = [.title, .era, .side, .fighter, .mission, .briefing]
        let depth = page == .departure ? 4 : order.firstIndex(of: page) ?? 0
        trail = order.prefix(depth).map { ($0, 0) }
        if page == .title { era = nil }
        self.page = page
        focus = 0
        switch page {
        case .fighter: focus = fighters.firstIndex { $0.spec.id == craft.spec.id } ?? 0
        case .mission: focus = missions.firstIndex { $0.id == chosen.id } ?? 0
        case .flight: fly()
        case .result:
            var sample = SortieReport(goals: chosen.goals)
            for index in sample.goals.indices { sample.goals[index].status = .done }
            report = sample
        default: break
        }
    }

    // MARK: Input

    mutating func press(_ key: Key) {
        switch key {
        case .up, .w: move(-1, sideways: false)
        case .down, .s: move(1, sideways: false)
        case .left, .a: move(-1, sideways: true)
        case .right, .d: move(1, sideways: true)
        case .enter, .keypadEnter, .space: choose()
        case .escape: goBack()
        default: break
        }
    }

    mutating func point(at place: SIMD2<Float>) {
        guard let index = targets.firstIndex(where: { $0.contains(place) }), index != focus else { return }
        focus = index
        cues.append(.move)
    }

    mutating func click(at place: SIMD2<Float>) {
        guard let index = targets.firstIndex(where: { $0.contains(place) }) else { return }
        focus = index
        choose()
    }

    private mutating func move(_ step: Int, sideways: Bool) {
        if page == .settings, sideways { return adjustSetting(step) }
        let count = entryCount
        guard count > 1 else { return }
        focus = (focus + step + count) % count
        cues.append(.move)
    }

    // MARK: Moving between pages

    private mutating func open(_ next: Page, focus: Int = 0) {
        trail.append((page, self.focus))
        page = next
        self.focus = focus
        targets = []
        cues.append(.choose)
    }

    private mutating func goBack() {
        if page == .paused { return resume() }
        if page == .result { return goHome() }
        guard let last = trail.popLast() else { return }
        (page, focus) = last
        targets = []
        cues.append(.back)
    }

    private mutating func goHome() {
        page = .title
        focus = 0
        trail = []
        targets = []
        era = nil
        cues.append(.back)
    }

    private mutating func resume() {
        page = .flight
        requests.append(.resume)
    }

    mutating func pause() {
        page = .paused
        focus = 0
        targets = []
    }

    mutating func finish(_ report: SortieReport) {
        self.report = report
        page = .result
        focus = 0
        targets = []
        guard let mission, let fighter, !report.goals.isEmpty else { return }
        logbook.entries.append(Logbook.Entry(
            date: Date(), missionID: mission.id, aircraftID: fighter.id, succeeded: report.succeeded,
            survived: !report.fate.isLoss || report.fate == .bailedOut, victories: report.victories,
            isArcade: logbook.settings.isArcade
        ))
        if keepsRecords { logbook.save() }
    }

    private mutating func fly() {
        guard let mission, let fighter else { return }
        page = .flight
        targets = []
        cues.append(.choose)
        requests.append(.fly(mission, fighter: fighter.id, start: start))
    }

    // MARK: Choices

    // Made anew each time: the player may change the language.
    private static var titleEntries: [(title: String, note: String)] { [
        (tr("임무 비행", "Missions"), tr("역사 속 전역을 무대로 한 24개의 출격", "24 sorties set in the campaigns of history")),
        (tr("바로 교전", "Quick Fight"), tr("비슷한 상대와 2 대 2로 즉시 싸우기", "Two against two, evenly matched, at once")),
        (tr("자유 비행", "Free Flight"), tr("적 없이 기체 익히기. 이륙과 착륙 연습", "No enemies. Learn to fly, take off and land")),
        (tr("비행 기록", "Logbook"), ""), (tr("조작법", "Controls"), ""), (tr("설정", "Settings"), ""), (tr("끝내기", "Quit"), ""),
    ] }
    private static var departureEntries: [(title: String, note: String, start: SortieStart)] { [
        (tr("공중에서 시작", "Start in the air"), tr("고도 2,000 m에서 바로 비행", "Flying at 2,000 m right away"), .air),
        (tr("활주로에서 이륙", "Take off from the runway"), tr("시동이 걸린 채 활주로 끝에서 시작", "At the end of the runway, engine running"), .runway),
        (tr("착륙 연습", "Practice landing"), tr("활주로 7 km 앞, 접근 경로 위에서 시작", "On the approach, 7 km from the runway"), .approach),
    ] }
    private static var briefingEntries: [(title: String, note: String, start: SortieStart)] { [
        (tr("공중에서 시작", "Start in the air"), tr("편대와 함께 임무 구역에서", "With your flight in the mission area"), .air),
        (tr("활주로에서 이륙", "Take off from the runway"), tr("집결점까지 날아가면 편대가 합류", "Your flight joins you at the assembly point"), .runway),
    ] }
    private static var pauseEntries: [(title: String, note: String)] { [
        (tr("계속 비행", "Resume"), ""), (tr("처음부터 다시", "Start over"), ""), (tr("조작법", "Controls"), ""), (tr("설정", "Settings"), ""), (tr("비행 끝내기", "End the flight"), ""),
    ] }
    private static var resultEntries: [(title: String, note: String)] { [
        (tr("다시 출격", "Fly again"), ""), (tr("다른 임무 고르기", "Choose another mission"), ""), (tr("처음 화면", "Title page"), ""),
    ] }

    private var fighters: [HistoricalAircraft] { era.map { Roster.fighters(era: $0, side: side) } ?? [] }
    private var missions: [Mission] {
        fighter.map { Mission.available(theater: $0.theater, side: $0.side) } ?? []
    }

    private var entryCount: Int {
        switch page {
        case .title: return Self.titleEntries.count
        case .era: return Era.allCases.count
        case .side: return Side.allCases.count
        case .fighter: return fighters.count
        case .mission: return missions.count
        case .departure: return Self.departureEntries.count
        case .briefing: return Self.briefingEntries.count
        case .paused: return Self.pauseEntries.count
        case .result: return Self.resultEntries.count
        case .settings: return 8
        case .flight, .logbook, .controls: return 0
        }
    }

    private mutating func choose() {
        switch page {
        case .title:
            switch focus {
            case 0: mode = .mission; open(.era)
            case 1: mode = .skirmish; open(.era)
            case 2: mode = .freeFlight; open(.era)
            case 3: open(.logbook)
            case 4: open(.controls)
            case 5: open(.settings)
            default: requests.append(.quit)
            }
        case .era:
            era = Era.allCases[focus]
            open(.side)
        case .side:
            side = Side.allCases[focus]
            open(.fighter)
        case .fighter:
            let spec = fighters[focus].spec
            fighter = spec
            Countries.prepare(spec.theater.home)
            switch mode {
            case .mission: open(.mission)
            case .skirmish: mission = .skirmish(for: spec); start = .air; trail.append((page, focus)); fly()
            case .freeFlight: mission = .freeFlight(for: spec); open(.departure)
            }
        case .mission:
            let chosen = missions[focus]
            mission = chosen
            map = MissionMap(chosen, terrain: Countries.terrain(chosen.region))
            open(.briefing)
        case .departure:
            start = Self.departureEntries[focus].start
            fly()
        case .briefing:
            start = Self.briefingEntries[focus].start
            fly()
        case .paused:
            switch focus {
            case 0: resume()
            case 1: fly()
            case 2: open(.controls)
            case 3: open(.settings)
            default: requests.append(.endFlight)
            }
        case .result:
            switch focus {
            case 0: fly()
            case 1:
                // Back to the list the player came from.
                while let last = trail.popLast() {
                    if last.page == .mission || last.page == .fighter { (page, focus) = last; break }
                }
                if page == .result { goHome() }
                targets = []
                cues.append(.back)
            default: goHome()
            }
        case .settings: adjustSetting(1)
        case .flight, .logbook, .controls: break
        }
    }

    private mutating func adjustSetting(_ step: Int) {
        var settings = logbook.settings
        switch focus {
        case 0:
            let all = Difficulty.allCases
            let index = all.firstIndex(of: settings.difficulty) ?? 0
            settings.difficulty = all[(index + step + all.count) % all.count]
        case 1: settings.isArcade.toggle()
        case 2: settings.effectsVolume = Self.stepped(settings.effectsVolume, step)
        case 3:
            let all = RadarSound.allCases
            let index = all.firstIndex(of: settings.radarSound) ?? 0
            settings.radarSound = all[(index + step + all.count) % all.count]
        case 4: settings.musicVolume = Self.stepped(settings.musicVolume, step)
        case 5: settings.pullIsUpArrow.toggle()
        case 6: settings.realCockpit.toggle()
        default:
            let all: [Language?] = [nil] + Language.allCases
            let index = all.firstIndex(of: settings.language) ?? 0
            settings.language = all[(index + step + all.count) % all.count]
            Language.current = settings.language ?? .ofSystem
        }
        logbook.settings = settings
        if keepsRecords { logbook.save() }
        cues.append(.move)
    }

    /// Tenths, wrapping round so that a click alone can reach every value.
    private static func stepped(_ value: Double, _ step: Int) -> Double {
        let tenths = Int((value * 10).rounded()) + step
        return Double((tenths + 11) % 11) / 10
    }

    // MARK: Pictures

    mutating func paint(size: SIMD2<Float>) -> HUDCanvas {
        var painter = MenuPainter(size: size, era: era)
        let unit = painter.unit
        let margin = painter.margin
        let top = 176 * unit
        let path = [era?.title, trail.contains { $0.page == .side } ? era?.name(of: side) : nil,
                    trail.contains { $0.page == .fighter } ? fighter?.name : nil].compactMap { $0 }

        switch page {
        case .title:
            painter.canvas.gradient(Area(0, 0, size.x * 0.7, size.y), from: MenuPainter.shade, to: SIMD4(0, 0, 0, 0))
            painter.canvas.box(SIMD2(margin, 96 * unit), SIMD2(54 * unit, 4), color: painter.accent)
            painter.canvas.text(gameTitle, at: SIMD2(margin, 168 * unit), size: 58 * unit, color: MenuPainter.ink)
            painter.canvas.text("1944   ·   1950   ·   1965", at: SIMD2(margin + 3, 204 * unit), size: 16 * unit, color: painter.accent)
            painter.list(Self.titleEntries, focus: focus, at: SIMD2(margin, 252 * unit), width: 400 * unit)
            painter.footer(tr("방향키 또는 마우스로 고르고, 엔터로 결정", "Choose with the arrow keys or the mouse, select with Enter"))
        case .era:
            painter.header(tr("어느 하늘로 갈까요", "Which sky will it be?"), path: [modeTitle])
            painter.cards(Era.allCases.map { ($0.years, $0.title, $0.summary, MenuPainter.accent($0)) }, focus: focus, top: top)
            painter.footer(tr("←  →  고르기      엔터  결정      esc  뒤로", "←  →  choose      Enter  select      esc  back"))
        case .side:
            guard let era else { break }
            painter.header(tr("어느 편에서 날까요", "Which side will you fly for?"), path: path)
            painter.cards(Side.allCases.map { (era.name(of: $0), Roster.fighters(era: era, side: $0).map(\.spec.name).joined(separator: ", "),
                                               era.summary(of: $0), painter.accent) }, focus: focus, top: top)
            painter.footer(tr("←  →  고르기      엔터  결정      esc  뒤로", "←  →  choose      Enter  select      esc  back"))
        case .fighter:
            guard let era else { break }
            painter.header(tr("기체를 고르십시오", "Choose your aircraft"), path: path)
            painter.list(fighters.map { ($0.spec.name, $0.spec.theater.title) }, focus: focus, at: SIMD2(margin, top), width: 330 * unit)
            let rivals = Side.allCases.flatMap { Roster.fighters(era: era, side: $0) }
            let shown = fighters[focus].spec
            let hard = mode == .mission ? Mission.available(theater: shown.theater, side: side).filter { $0.drawback(of: shown) != nil }.map(\.title) : []
            let width = 440 * unit, height = 336 * unit
            painter.fighterCard(shown, rivals: rivals, hard: hard, in: Area(size.x - margin - width, size.y - height - 56 * unit, width, height))
            painter.footer(tr("↑  ↓  고르기      엔터  결정      esc  뒤로", "↑  ↓  choose      Enter  select      esc  back"))
        case .departure:
            painter.header(tr("어디서 시작할까요", "Where do you begin?"), path: path)
            painter.list(Self.departureEntries.map { ($0.title, $0.note) }, focus: focus, at: SIMD2(margin, top), width: 400 * unit)
            painter.footer(tr("↑  ↓  고르기      엔터  출격      esc  뒤로", "↑  ↓  choose      Enter  fly      esc  back"))
        case .mission:
            painter.header(tr("임무를 고르십시오", "Choose a mission"), path: path)
            let marks = Set(missions.indices.filter { logbook.completed.contains(missions[$0].id) })
            let warnings = Set(missions.indices.filter { index in fighter.map { missions[index].drawback(of: $0) != nil } ?? false })
            painter.list(missions.map { ($0.title, "\($0.date) · \($0.place)") }, focus: focus, at: SIMD2(margin, top), width: 400 * unit, marks: marks, warnings: warnings)
            let chosen = missions[focus]
            let area = Area(margin + 440 * unit, top, size.x - 2 * margin - 440 * unit, 250 * unit)
            painter.panel(area)
            let x = area.origin.x + 26 * unit, width = area.extent.x - 52 * unit
            let next = painter.canvas.paragraph(chosen.background, at: SIMD2(x, top + 44 * unit), width: width, size: 16 * unit, color: MenuPainter.ink)
            painter.canvas.text(tr("목표", "Objective"), at: SIMD2(x, next + 18 * unit), size: 13 * unit, color: painter.accent)
            for (index, goal) in chosen.goals.enumerated() {
                painter.canvas.text(goal.text(in: chosen), at: SIMD2(x, next + (44 + 24 * Float(index)) * unit), size: 15 * unit, color: MenuPainter.ink)
            }
            if let fighter, let drawback = chosen.drawback(of: fighter) {
                paintDrawback(drawback, of: fighter, in: chosen, on: &painter, at: SIMD2(area.origin.x, top + 266 * unit), width: area.extent.x)
            }
            painter.footer(tr("↑  ↓  고르기      엔터  브리핑      esc  뒤로", "↑  ↓  choose      Enter  briefing      esc  back"))
        case .briefing:
            paintBriefing(&painter, top: top, path: path)
        case .paused:
            painter.canvas.box(.zero, size, color: SIMD4(0, 0, 0, 0.45))
            painter.header(tr("일시 정지", "Paused"), path: [mission?.title ?? ""])
            painter.list(Self.pauseEntries, focus: focus, at: SIMD2(margin, top), width: 360 * unit)
            painter.footer(tr("esc  계속 비행", "esc  resume"))
        case .result:
            paintResult(&painter, top: top)
        case .logbook:
            paintLogbook(&painter, top: top)
        case .controls:
            paintControls(&painter, top: top)
        case .settings:
            let settings = logbook.settings
            painter.header(tr("설정", "Settings"), path: [gameTitle])
            painter.list([
                (tr("난이도", "Difficulty") + "   \(settings.difficulty.title)", settings.difficulty.note),
                (tr("게임 방식", "Mode") + "   " + (settings.isArcade ? arcadeWord : tr("사실적", "Realistic")),
                 settings.isArcade ? tr("무기와 연료가 무제한이고, 과녁이 넓어 맞히기 쉽습니다.", "Weapons and fuel never run out, and targets are easier to hit.")
                     : tr("탄약과 연료가 떨어지고, 과녁은 실제 크기입니다.", "Ammunition and fuel run out, and targets are their real size.")),
                (tr("효과음", "Effects") + "   \(Int((settings.effectsVolume * 100).rounded()))%", tr("엔진, 무기, 경고음", "Engine, weapons, warnings")),
                (tr("레이더 소리", "Radar sound") + "   \(settings.radarSound.title)", settings.radarSound.note),
                (tr("음악", "Music") + "   \(Int((settings.musicVolume * 100).rounded()))%", tr("메뉴와 브리핑", "Menus and briefings")),
                (tr("위쪽 화살표", "Up arrow") + "   " + (settings.pullIsUpArrow ? tr("기수 들기", "Nose up") : tr("기수 내리기", "Nose down")),
                 settings.pullIsUpArrow ? tr("화면 방향대로 움직입니다.", "The nose goes the way the arrow points.")
                     : tr("실제 조종간처럼 밀면 내려갑니다.", "Like a real stick: push to go down.")),
                (tr("조종석", "Cockpit") + "   " + (settings.realCockpit ? tr("실제", "Real") : tr("간이", "Simple")),
                 settings.realCockpit ? tr("계기가 계기판 안에 있습니다. 비행 중 1로 바꿉니다.", "The gauges are in the panel. 1 switches in flight.")
                     : tr("시야가 넓고 계기가 화면에 겹칩니다. 비행 중 1로 바꿉니다.", "A wider view, gauges over the picture. 1 switches in flight.")),
                // In both languages, for somebody who cannot read the present one.
                ("언어 · Language   \(settings.language?.name ?? tr("시스템 설정", "System"))",
                 settings.language == nil ? tr("macOS의 언어를 따릅니다: \(Language.current.name)", "The language of macOS: \(Language.current.name)")
                     : tr("macOS의 언어와 상관없이 씁니다.", "Whatever the language of macOS is.")),
            ], focus: focus, at: SIMD2(margin, top), width: 460 * unit)
            paintMapCredits(&painter, top: top)
            // From the pause menu: sound changes at once, but the flight goes on as it began.
            let inFlight = trail.contains { $0.page == .paused }
            painter.footer(tr("←  →  바꾸기      esc  뒤로", "←  →  change      esc  back")
                + (inFlight ? tr("      소리와 언어는 바로, 나머지는 다음 출격부터 바뀝니다", "      Sound and language change at once, the rest with the next flight") : ""))
        case .flight:
            break
        }
        targets = painter.targets
        return painter.canvas
    }

    private var modeTitle: String {
        switch mode {
        case .mission: return tr("임무 비행", "Missions")
        case .skirmish: return tr("바로 교전", "Quick Fight")
        case .freeFlight: return tr("자유 비행", "Free Flight")
        }
    }

    /// Under the mission: what the chosen fighter lacks for it, and which one has it.
    private func paintDrawback(
        _ drawback: String, of fighter: AircraftSpec, in mission: Mission, on painter: inout MenuPainter, at corner: SIMD2<Float>, width: Float
    ) {
        let unit = painter.unit, inset = 26 * unit, size = 14.5 * unit
        let better = mission.suitedFighters.map(\.name).joined(separator: ", ")
        let lines = Typesetter.wrap(drawback, size: size, width: width - 2 * inset).count
        let height = 78 * unit + Float(lines) * size * 1.55
        painter.canvas.box(corner, SIMD2(width, height), color: MenuPainter.shade)
        painter.canvas.box(corner, SIMD2(4 * unit, height), color: MenuPainter.caution)
        painter.canvas.text(tr("\(fighter.name): 이 임무에 불리한 기체", "\(fighter.name): a poor match for this mission"), at: corner + SIMD2(inset, 32 * unit),
                            size: 15 * unit, color: MenuPainter.caution)
        let next = painter.canvas.paragraph(drawback, at: corner + SIMD2(inset, 58 * unit), width: width - 2 * inset, size: size, color: MenuPainter.ink)
        painter.canvas.text(tr("더 알맞은 기체: \(better)", "Better suited: \(better)"), at: SIMD2(corner.x + inset, next), size: size, color: MenuPainter.ink)
    }

    private func paintBriefing(_ painter: inout MenuPainter, top: Float, path: [String]) {
        guard let mission, let fighter else { return }
        let unit = painter.unit, size = painter.canvas.size, margin = painter.margin
        painter.canvas.box(.zero, size, color: SIMD4(0, 0, 0, 0.35))
        painter.header(mission.title, path: path + ["\(mission.date) · \(mission.place)"])
        let side = min(size.y - top - 70 * unit, size.x * 0.46)
        let width = size.x - 2 * margin - side - 40 * unit
        var y = painter.canvas.paragraph(mission.background, at: SIMD2(margin, top + 14 * unit), width: width, size: 15 * unit, color: MenuPainter.dim)
        y = painter.canvas.paragraph(mission.orders, at: SIMD2(margin, y + 14 * unit), width: width, size: 17 * unit, color: MenuPainter.ink)
        painter.canvas.text(tr("목표", "Objective"), at: SIMD2(margin, y + 18 * unit), size: 13 * unit, color: painter.accent)
        y += 44 * unit
        for goal in mission.goals {
            painter.canvas.text(goal.text(in: mission), at: SIMD2(margin, y), size: 16 * unit, color: MenuPainter.ink)
            y += 26 * unit
        }
        painter.canvas.text(tr("출격 기체", "Your flight"), at: SIMD2(margin, y + 14 * unit), size: 13 * unit, color: painter.accent)
        let count = mission.flights.first?.count ?? 1
        painter.canvas.text(tr("\(fighter.name) \(count)대", "\(count) \(fighter.name)") + " · " + tr("난이도", "Difficulty") + " " + logbook.settings.difficulty.title + (logbook.settings.isArcade ? " · " + arcadeWord : ""), at: SIMD2(margin, y + 40 * unit), size: 16 * unit, color: MenuPainter.ink)
        let notes = mission.historyNotes(flying: fighter)
        if !notes.isEmpty {
            painter.canvas.paragraph(tr("역사 메모: ", "Historical note: ") + notes.joined(separator: " "), at: SIMD2(margin, y + 72 * unit), width: width,
                                     size: 12.5 * unit, color: MenuPainter.dim)
        }
        painter.list(Self.briefingEntries.map { ($0.title, $0.note) }, focus: focus, at: SIMD2(margin, size.y - 200 * unit), width: 330 * unit)
        map?.paint(in: Area(size.x - margin - side, top, side, side), on: &painter)
        painter.footer(tr("↑  ↓  고르기      엔터  출격      esc  뒤로", "↑  ↓  choose      Enter  fly      esc  back"))
    }

    private func paintResult(_ painter: inout MenuPainter, top: Float) {
        guard let report, let mission else { return }
        let unit = painter.unit, size = painter.canvas.size, margin = painter.margin
        painter.canvas.box(.zero, size, color: SIMD4(0, 0, 0, 0.35))
        let isFree = report.goals.isEmpty
        painter.header(isFree ? report.landingTitle ?? (report.fate.isLoss ? report.fate.title : tr("비행 종료", "Flight Over"))
            : report.succeeded ? tr("임무 성공", "Mission Accomplished") : tr("임무 실패", "Mission Failed"),
            path: [mission.title, fighter?.name ?? ""] + (logbook.settings.isArcade ? [arcadeWord] : []))
        painter.list(Self.resultEntries, focus: focus, at: SIMD2(margin, top), width: 330 * unit)

        let rows = resultRows(report)
        let height = max(400, 72 + 29 * Float(rows.count) + (isFree ? 0 : 22 + 30 * Float(report.goals.count)))
        let area = Area(margin + 390 * unit, top, size.x - 2 * margin - 390 * unit, height * unit)
        painter.panel(area)
        let x = area.origin.x + 28 * unit, right = area.origin.x + area.extent.x - 28 * unit
        var y = top + 42 * unit
        for state in report.goals {
            let isDone = state.status == .done
            painter.canvas.text(state.goal.text(in: mission), at: SIMD2(x, y), size: 16 * unit, color: MenuPainter.ink)
            painter.canvas.text(isDone ? tr("달성", "Done") : tr("실패", "Failed"), at: SIMD2(right, y), size: 16 * unit,
                                color: isDone ? MenuPainter.success : MenuPainter.failure, align: .right)
            y += 30 * unit
        }
        if !isFree { painter.canvas.box(SIMD2(x, y - 8 * unit), SIMD2(right - x, 1), color: SIMD4(1, 1, 1, 0.15)); y += 22 * unit }
        for (label, value) in rows {
            painter.canvas.text(label, at: SIMD2(x, y), size: 14.5 * unit, color: MenuPainter.dim)
            painter.canvas.text(value, at: SIMD2(right, y), size: 14.5 * unit, color: MenuPainter.ink, align: .right)
            y += 29 * unit
        }
    }

    private func resultRows(_ report: SortieReport) -> [(String, String)] {
        func aircraft(_ count: Int) -> String { tr("\(count)대", "\(count)") }
        func rounds(_ count: Int) -> String { tr("\(count)발", "\(count)") }
        let accuracy = report.roundsFired > 0 ? String(format: "%.1f%%", 100 * Double(report.hits) / Double(report.roundsFired)) : "–"
        let duration = (tr("비행 시간", "Flight time"), String(format: tr("%d분 %02d초", "%d min %02d s"), Int(report.duration) / 60, Int(report.duration) % 60))
        if report.goals.isEmpty, let landing = report.landing { return [(tr("조종사", "Pilot"), report.fate.title)] + landing.details + [duration] }
        let rows = [
            (tr("조종사", "Pilot"), report.fate.title), (tr("내가 격추한 적기", "Shot down by you"), aircraft(report.victories)),
            (tr("편대원이 격추한 적기", "Shot down by wingmen"), aircraft(report.flightVictories)), (tr("잃은 편대원", "Wingmen lost"), aircraft(report.wingmenLost)),
            (tr("쏜 기총탄", "Rounds fired"), rounds(report.roundsFired)), (tr("명중률", "Accuracy"), accuracy),
            (tr("발사한 미사일", "Missiles fired"), rounds(report.missilesFired)), duration,
        ]
        return rows + (report.landing.map { Array($0.details.prefix(3)) } ?? [])
    }

    private func paintLogbook(_ painter: inout MenuPainter, top: Float) {
        let unit = painter.unit, size = painter.canvas.size, margin = painter.margin
        painter.header(tr("비행 기록", "Logbook"), path: [gameTitle])
        let sorties = logbook.entries.count
        painter.canvas.text(tr("출격 \(sorties)회     격추 \(logbook.victories)대     완수한 임무 \(logbook.completed.count) / \(Mission.all.count)",
                               "Sorties \(sorties)     Shot down \(logbook.victories)     Missions completed \(logbook.completed.count) / \(Mission.all.count)"),
                            at: SIMD2(margin, top + 10 * unit), size: 18 * unit, color: MenuPainter.ink)
        var y = top + 56 * unit
        if sorties == 0 {
            painter.canvas.text(tr("아직 기록이 없습니다. 첫 임무를 마치면 여기에 남습니다.", "Nothing here yet. Your first mission will be the first entry."), at: SIMD2(margin, y), size: 15 * unit, color: MenuPainter.dim)
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: tr("ko_KR", "en_US"))
        formatter.dateFormat = tr("M월 d일 HH:mm", "MMM d  HH:mm")
        let room = max(1, Int((size.y - y - 60 * unit) / (28 * unit)))
        for entry in logbook.entries.suffix(room).reversed() {
            let title = Mission.all.first { $0.id == entry.missionID }?.title ?? tr("바로 교전", "Quick Fight")
            var columns: [(String, Float, SIMD4<Float>)] = [
                (formatter.string(from: entry.date), 0, MenuPainter.dim), (title, 170, MenuPainter.ink),
                (Roster.aircraft(entry.aircraftID)?.spec.name ?? entry.aircraftID, 400, MenuPainter.ink),
                (tr("격추 \(entry.victories)", "Down \(entry.victories)"), 620, MenuPainter.ink),
                (entry.succeeded ? tr("성공", "Success") : tr("실패", "Failed"), 720, entry.succeeded ? MenuPainter.success : MenuPainter.failure),
            ]
            if entry.isArcade == true { columns.append((arcadeWord, 810, MenuPainter.dim)) }
            for (text, offset, color) in columns {
                painter.canvas.text(text, at: SIMD2(margin + offset * unit, y), size: 14.5 * unit, color: color)
            }
            y += 28 * unit
        }
        painter.footer(tr("esc  뒤로", "esc  back"))
    }

    /// Whose measurements the country is made of. Their terms ask for these words.
    private func paintMapCredits(_ painter: inout MenuPainter, top: Float) {
        let unit = painter.unit, left = painter.margin + 500 * unit, width = painter.canvas.size.x - painter.margin - left
        painter.panel(Area(left, top, width, painter.canvas.size.y - top - 70 * unit))
        painter.canvas.text(MapCredits.title, at: SIMD2(left + 24 * unit, top + 38 * unit), size: 17 * unit, color: painter.accent)
        var y = top + 66 * unit
        for (index, paragraph) in ([MapCredits.summary] + MapCredits.notices).enumerated() {
            y = painter.canvas.paragraph(paragraph, at: SIMD2(left + 24 * unit, y), width: width - 48 * unit, size: (index == 0 ? 14 : 12) * unit,
                                         color: index == 0 ? MenuPainter.ink : MenuPainter.dim) + 10 * unit
        }
    }

    private func paintControls(_ painter: inout MenuPainter, top: Float) {
        let unit = painter.unit, size = painter.canvas.size, margin = painter.margin
        painter.canvas.box(.zero, size, color: SIMD4(0, 0, 0, 0.6))
        painter.header(tr("조작법", "Controls"), path: [gameTitle])
        let width = (size.x - 2 * margin - 40 * unit) / 2
        for (column, groups) in ControlGuide.columns(pullIsUpArrow: logbook.settings.pullIsUpArrow).enumerated() {
            let x = margin + Float(column) * (width + 40 * unit)
            var y = top + 6 * unit
            for group in groups {
                painter.canvas.text(group.title, at: SIMD2(x, y), size: 13 * unit, color: painter.accent)
                y += 26 * unit
                for (keys, action) in group.rows {
                    painter.canvas.text(keys, at: SIMD2(x, y), size: 15 * unit, color: MenuPainter.ink)
                    painter.canvas.text(action, at: SIMD2(x + 150 * unit, y), size: 15 * unit, color: MenuPainter.ink * SIMD4(0.85, 0.85, 0.85, 1))
                    y += 25 * unit
                }
                y += 16 * unit
            }
        }
        painter.footer(tr("esc  뒤로", "esc  back"))
    }
}

extension SortieReport.Fate {
    var title: String {
        switch self {
        case .flying: return tr("무사 귀환", "Home safe")
        case .bailedOut: return tr("탈출", "Bailed out")
        case .shotDown: return tr("격추됨", "Shot down")
        case .crashed: return tr("추락", "Crashed")
        case .landed: return tr("착륙", "Landed")
        case .forcedDown: return tr("불시착", "Forced landing")
        }
    }
}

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
    var theater: Theater {
        if page == .result, let mission { return mission.theater }
        if let fighter, trail.contains(where: { $0.page == .fighter }) || page == .fighter { return fighter.theater }
        switch era {
        case .korea: return .korea
        case .vietnam: return .vietnam
        default: return .europe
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
        map = MissionMap(chosen, terrain: Theaters.terrain(chosen.theater))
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
            survived: !report.fate.isLoss || report.fate == .bailedOut, victories: report.victories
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

    private static let titleEntries: [(title: String, note: String)] = [
        ("임무 비행", "역사 속 전역을 무대로 한 24개의 출격"),
        ("바로 교전", "비슷한 상대와 2 대 2로 즉시 싸우기"),
        ("자유 비행", "적 없이 기체 익히기. 이륙과 착륙 연습"),
        ("비행 기록", ""), ("조작법", ""), ("설정", ""), ("끝내기", ""),
    ]
    private static let departureEntries: [(title: String, note: String, start: SortieStart)] = [
        ("공중에서 시작", "고도 2,000 m에서 바로 비행", .air),
        ("활주로에서 이륙", "시동이 걸린 채 활주로 끝에서 시작", .runway),
        ("착륙 연습", "활주로 7 km 앞, 접근 경로 위에서 시작", .approach),
    ]
    private static let briefingEntries: [(title: String, note: String, start: SortieStart)] = [
        ("공중에서 시작", "편대와 함께 임무 구역에서", .air),
        ("활주로에서 이륙", "집결점까지 날아가면 편대가 합류", .runway),
    ]
    private static let pauseEntries: [(title: String, note: String)] = [
        ("계속 비행", ""), ("처음부터 다시", ""), ("조작법", ""), ("비행 끝내기", ""),
    ]
    private static let resultEntries: [(title: String, note: String)] = [
        ("다시 출격", ""), ("다른 임무 고르기", ""), ("처음 화면", ""),
    ]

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
        case .settings: return 5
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
            Charts.prepare(spec.theater)
            switch mode {
            case .mission: open(.mission)
            case .skirmish: mission = .skirmish(for: spec); start = .air; trail.append((page, focus)); fly()
            case .freeFlight: mission = .freeFlight(for: spec); open(.departure)
            }
        case .mission:
            let chosen = missions[focus]
            mission = chosen
            map = MissionMap(chosen, terrain: Theaters.terrain(chosen.theater))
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
        case 1: settings.effectsVolume = Self.stepped(settings.effectsVolume, step)
        case 2: settings.musicVolume = Self.stepped(settings.musicVolume, step)
        case 3: settings.pullIsUpArrow.toggle()
        default: settings.realCockpit.toggle()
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
            painter.canvas.text("세 전쟁의 하늘", at: SIMD2(margin, 168 * unit), size: 58 * unit, color: MenuPainter.ink)
            painter.canvas.text("1944   ·   1950   ·   1965", at: SIMD2(margin + 3, 204 * unit), size: 16 * unit, color: painter.accent)
            painter.list(Self.titleEntries, focus: focus, at: SIMD2(margin, 252 * unit), width: 400 * unit)
            painter.footer("방향키 또는 마우스로 고르고, 엔터로 결정")
        case .era:
            painter.header("어느 하늘로 갈까요", path: [modeTitle])
            painter.cards(Era.allCases.map { ($0.years, $0.title, $0.summary, MenuPainter.accent($0)) }, focus: focus, top: top)
            painter.footer("←  →  고르기      엔터  결정      esc  뒤로")
        case .side:
            guard let era else { break }
            painter.header("어느 편에서 날까요", path: path)
            painter.cards(Side.allCases.map { (era.name(of: $0), Roster.fighters(era: era, side: $0).map(\.spec.name).joined(separator: ", "),
                                               era.summary(of: $0), painter.accent) }, focus: focus, top: top)
            painter.footer("←  →  고르기      엔터  결정      esc  뒤로")
        case .fighter:
            guard let era else { break }
            painter.header("기체를 고르십시오", path: path)
            painter.list(fighters.map { ($0.spec.name, $0.spec.theater.title) }, focus: focus, at: SIMD2(margin, top), width: 330 * unit)
            let rivals = Side.allCases.flatMap { Roster.fighters(era: era, side: $0) }
            let width = 440 * unit, height = 336 * unit
            painter.fighterCard(fighters[focus].spec, rivals: rivals, in: Area(size.x - margin - width, size.y - height - 56 * unit, width, height))
            painter.footer("↑  ↓  고르기      엔터  결정      esc  뒤로")
        case .departure:
            painter.header("어디서 시작할까요", path: path)
            painter.list(Self.departureEntries.map { ($0.title, $0.note) }, focus: focus, at: SIMD2(margin, top), width: 400 * unit)
            painter.footer("↑  ↓  고르기      엔터  출격      esc  뒤로")
        case .mission:
            painter.header("임무를 고르십시오", path: path)
            let marks = Set(missions.indices.filter { logbook.completed.contains(missions[$0].id) })
            painter.list(missions.map { ($0.title, "\($0.date) · \($0.place)") }, focus: focus, at: SIMD2(margin, top), width: 400 * unit, marks: marks)
            let chosen = missions[focus]
            let area = Area(margin + 440 * unit, top, size.x - 2 * margin - 440 * unit, 250 * unit)
            painter.panel(area)
            let x = area.origin.x + 26 * unit, width = area.extent.x - 52 * unit
            let next = painter.canvas.paragraph(chosen.background, at: SIMD2(x, top + 44 * unit), width: width, size: 16 * unit, color: MenuPainter.ink)
            painter.canvas.text("목표", at: SIMD2(x, next + 18 * unit), size: 13 * unit, color: painter.accent)
            for (index, goal) in chosen.goals.enumerated() {
                painter.canvas.text(goal.text(in: chosen), at: SIMD2(x, next + (44 + 24 * Float(index)) * unit), size: 15 * unit, color: MenuPainter.ink)
            }
            painter.footer("↑  ↓  고르기      엔터  브리핑      esc  뒤로")
        case .briefing:
            paintBriefing(&painter, top: top, path: path)
        case .paused:
            painter.canvas.box(.zero, size, color: SIMD4(0, 0, 0, 0.45))
            painter.header("일시 정지", path: [mission?.title ?? ""])
            painter.list(Self.pauseEntries, focus: focus, at: SIMD2(margin, top), width: 360 * unit)
            painter.footer("esc  계속 비행")
        case .result:
            paintResult(&painter, top: top)
        case .logbook:
            paintLogbook(&painter, top: top)
        case .controls:
            paintControls(&painter, top: top)
        case .settings:
            let settings = logbook.settings
            painter.header("설정", path: ["세 전쟁의 하늘"])
            painter.list([
                ("난이도   \(settings.difficulty.title)", settings.difficulty.note),
                ("효과음   \(Int((settings.effectsVolume * 100).rounded()))%", "엔진, 무기, 경고음"),
                ("음악   \(Int((settings.musicVolume * 100).rounded()))%", "메뉴와 브리핑"),
                ("위쪽 화살표   \(settings.pullIsUpArrow ? "기수 들기" : "기수 내리기")", settings.pullIsUpArrow ? "화면 방향대로 움직입니다." : "실제 조종간처럼 밀면 내려갑니다."),
                ("조종석   \(settings.realCockpit ? "실제" : "간이")", settings.realCockpit ? "계기가 계기판 안에 있습니다. 비행 중 1로 바꿉니다." : "시야가 넓고 계기가 화면에 겹칩니다. 비행 중 1로 바꿉니다."),
            ], focus: focus, at: SIMD2(margin, top), width: 460 * unit)
            painter.footer("←  →  바꾸기      esc  뒤로")
        case .flight:
            break
        }
        targets = painter.targets
        return painter.canvas
    }

    private var modeTitle: String {
        switch mode {
        case .mission: return "임무 비행"
        case .skirmish: return "바로 교전"
        case .freeFlight: return "자유 비행"
        }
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
        painter.canvas.text("목표", at: SIMD2(margin, y + 18 * unit), size: 13 * unit, color: painter.accent)
        y += 44 * unit
        for goal in mission.goals {
            painter.canvas.text(goal.text(in: mission), at: SIMD2(margin, y), size: 16 * unit, color: MenuPainter.ink)
            y += 26 * unit
        }
        painter.canvas.text("출격 기체", at: SIMD2(margin, y + 14 * unit), size: 13 * unit, color: painter.accent)
        let count = mission.flights.first?.count ?? 1
        painter.canvas.text("\(fighter.name) \(count)대 · 난이도 \(logbook.settings.difficulty.title)", at: SIMD2(margin, y + 40 * unit), size: 16 * unit, color: MenuPainter.ink)
        let notes = mission.historyNotes(flying: fighter)
        if !notes.isEmpty {
            painter.canvas.paragraph("역사 메모: " + notes.joined(separator: " "), at: SIMD2(margin, y + 72 * unit), width: width,
                                     size: 12.5 * unit, color: MenuPainter.dim)
        }
        painter.list(Self.briefingEntries.map { ($0.title, $0.note) }, focus: focus, at: SIMD2(margin, size.y - 200 * unit), width: 330 * unit)
        map?.paint(in: Area(size.x - margin - side, top, side, side), on: &painter)
        painter.footer("↑  ↓  고르기      엔터  출격      esc  뒤로")
    }

    private func paintResult(_ painter: inout MenuPainter, top: Float) {
        guard let report, let mission else { return }
        let unit = painter.unit, size = painter.canvas.size, margin = painter.margin
        painter.canvas.box(.zero, size, color: SIMD4(0, 0, 0, 0.35))
        let isFree = report.goals.isEmpty
        painter.header(isFree ? report.landingTitle ?? (report.fate.isLoss ? report.fate.title : "비행 종료") : report.succeeded ? "임무 성공" : "임무 실패", path: [mission.title, fighter?.name ?? ""])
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
            painter.canvas.text(isDone ? "달성" : "실패", at: SIMD2(right, y), size: 16 * unit,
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
        let accuracy = report.roundsFired > 0 ? String(format: "%.1f%%", 100 * Double(report.hits) / Double(report.roundsFired)) : "–"
        let duration = ("비행 시간", String(format: "%d분 %02d초", Int(report.duration) / 60, Int(report.duration) % 60))
        if report.goals.isEmpty, let landing = report.landing { return [("조종사", report.fate.title)] + landing.details + [duration] }
        let rows = [
            ("조종사", report.fate.title), ("내가 격추한 적기", "\(report.victories)대"),
            ("편대원이 격추한 적기", "\(report.flightVictories)대"), ("잃은 편대원", "\(report.wingmenLost)대"),
            ("쏜 기총탄", "\(report.roundsFired)발"), ("명중률", accuracy), ("발사한 미사일", "\(report.missilesFired)발"), duration,
        ]
        return rows + (report.landing.map { Array($0.details.prefix(3)) } ?? [])
    }

    private func paintLogbook(_ painter: inout MenuPainter, top: Float) {
        let unit = painter.unit, size = painter.canvas.size, margin = painter.margin
        painter.header("비행 기록", path: ["세 전쟁의 하늘"])
        let sorties = logbook.entries.count
        painter.canvas.text("출격 \(sorties)회     격추 \(logbook.victories)대     완수한 임무 \(logbook.completed.count) / \(Mission.all.count)",
                            at: SIMD2(margin, top + 10 * unit), size: 18 * unit, color: MenuPainter.ink)
        var y = top + 56 * unit
        if sorties == 0 {
            painter.canvas.text("아직 기록이 없습니다. 첫 임무를 마치면 여기에 남습니다.", at: SIMD2(margin, y), size: 15 * unit, color: MenuPainter.dim)
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "M월 d일 HH:mm"
        let room = max(1, Int((size.y - y - 60 * unit) / (28 * unit)))
        for entry in logbook.entries.suffix(room).reversed() {
            let title = Mission.all.first { $0.id == entry.missionID }?.title ?? "바로 교전"
            let columns: [(String, Float, SIMD4<Float>)] = [
                (formatter.string(from: entry.date), 0, MenuPainter.dim), (title, 170, MenuPainter.ink),
                (Roster.aircraft(entry.aircraftID)?.spec.name ?? entry.aircraftID, 400, MenuPainter.ink),
                ("격추 \(entry.victories)", 620, MenuPainter.ink),
                (entry.succeeded ? "성공" : "실패", 720, entry.succeeded ? MenuPainter.success : MenuPainter.failure),
            ]
            for (text, offset, color) in columns {
                painter.canvas.text(text, at: SIMD2(margin + offset * unit, y), size: 14.5 * unit, color: color)
            }
            y += 28 * unit
        }
        painter.footer("esc  뒤로")
    }

    private func paintControls(_ painter: inout MenuPainter, top: Float) {
        let unit = painter.unit, size = painter.canvas.size, margin = painter.margin
        painter.canvas.box(.zero, size, color: SIMD4(0, 0, 0, 0.6))
        painter.header("조작법", path: ["세 전쟁의 하늘"])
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
        painter.footer("esc  뒤로")
    }
}

extension SortieReport.Fate {
    var title: String {
        switch self {
        case .flying: return "무사 귀환"
        case .bailedOut: return "탈출"
        case .shotDown: return "격추됨"
        case .crashed: return "추락"
        case .landed: return "착륙"
        case .forcedDown: return "불시착"
        }
    }
}

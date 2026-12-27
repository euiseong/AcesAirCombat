import Foundation
import SkyCore

enum Difficulty: String, CaseIterable, Codable {
    case easy, normal, hard

    var title: String {
        switch self {
        case .easy: return tr("쉬움", "Easy")
        case .normal: return tr("보통", "Normal")
        case .hard: return tr("어려움", "Hard")
        }
    }

    var note: String {
        switch self {
        case .easy: return tr("적이 한 단계 서툴고, 맞아도 덜 부서집니다.", "Enemies are a step less skilled, and hits do less damage.")
        case .normal: return tr("임무에 적힌 그대로입니다.", "Just as the mission has it.")
        case .hard: return tr("적이 한 단계 능숙하고, 실속 방지 보조가 꺼집니다.", "Enemies are a step more skilled, and nothing keeps you from stalling.")
        }
    }

    /// How much an enemy pilot's skill shifts.
    var skillShift: Int {
        switch self {
        case .easy: return -1
        case .normal: return 0
        case .hard: return 1
        }
    }
}

/// Which tones of the missile seeker and the radar warning receiver sound in the cockpit.
enum RadarSound: String, Codable, CaseIterable {
    case all, alarmOnly, off

    var title: String {
        switch self {
        case .all: return tr("켬", "On")
        case .alarmOnly: return tr("미사일 경보만", "Missile alarm only")
        case .off: return tr("끔", "Off")
        }
    }

    var note: String {
        switch self {
        case .all: return tr("탐지기의 신호음과, 미사일이 올 때의 경보음이 들립니다.", "You hear the seeker's tone, and the alarm for a missile.")
        case .alarmOnly: return tr("미사일이 날아올 때만 경보음이 울립니다.", "Only a missile on its way to you sounds the alarm.")
        case .off: return tr("소리는 없고, 미사일은 화면의 글자로만 알립니다.", "Silent. The words on the screen still warn of missiles.")
        }
    }
}

struct Settings: Codable, Equatable {
    var difficulty = Difficulty.normal
    var isArcade = false            // endless weapons and fuel, wider targets
    var effectsVolume = 0.8
    var radarSound = RadarSound.all
    var musicVolume = 0.5
    var pullIsUpArrow = false       // up arrow raises the nose instead of lowering it
    var realCockpit = true          // which of the two cockpits a flight starts in
    var language: Language?         // nil: that of the system

    init() {}

    /// Settings saved by an older version lack the newer ones. That must not cost the player the logbook.
    init(from decoder: any Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? saved.decodeIfPresent(T.self, forKey: key)) ?? fallback }
        difficulty = value(.difficulty, .normal)
        isArcade = value(.isArcade, false)
        effectsVolume = value(.effectsVolume, 0.8)
        radarSound = value(.radarSound, .all)
        musicVolume = value(.musicVolume, 0.5)
        pullIsUpArrow = value(.pullIsUpArrow, false)
        realCockpit = value(.realCockpit, true)
        language = value(.language, nil)
    }
}

/// What the player has done so far, kept in one small file between launches.
struct Logbook: Codable {
    struct Entry: Codable {
        var date: Date
        var missionID: String
        var aircraftID: String
        var succeeded: Bool
        var survived: Bool
        var victories: Int
        var isArcade: Bool?     // older entries do not say, and were not
    }

    var settings = Settings()
    var entries: [Entry] = []

    var completed: Set<String> { Set(entries.filter(\.succeeded).map(\.missionID)) }
    var victories: Int { entries.reduce(0) { $0 + $1.victories } }

    static let fileURL = file(in: gameTitle)
    /// Where it was while the game had another name. Read once, and left as it is.
    private static let formerURL = file(in: "Skies of Three Wars")

    private static func file(in folder: String) -> URL {
        URL.applicationSupportDirectory.appending(path: folder, directoryHint: .isDirectory).appending(path: "logbook.json")
    }

    /// The player's own, from before the game was renamed if there is no newer one.
    static func ofPlayer(at url: URL = fileURL, before former: URL = formerURL) -> Logbook {
        if !FileManager.default.fileExists(atPath: url.path), let data = try? Data(contentsOf: former),
           let book = try? JSONDecoder().decode(Logbook.self, from: data) { return book }
        return load(from: url)
    }

    /// A missing file is a new player. An unreadable one is set aside, not overwritten.
    static func load(from url: URL = fileURL) -> Logbook {
        guard let data = try? Data(contentsOf: url) else { return Logbook() }
        if let book = try? JSONDecoder().decode(Logbook.self, from: data) { return book }
        let aside = url.appendingPathExtension("damaged")
        try? FileManager.default.removeItem(at: aside)
        try? FileManager.default.moveItem(at: url, to: aside)
        return Logbook()
    }

    func save(to url: URL = fileURL) {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(self).write(to: url, options: .atomic)
        } catch {
            // Play goes on; only the record is lost.
            FileHandle.standardError.write(Data("logbook not saved: \(error)\n".utf8))
        }
    }
}

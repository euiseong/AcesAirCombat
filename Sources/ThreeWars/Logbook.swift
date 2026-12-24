import Foundation
import SkyCore

enum Difficulty: String, CaseIterable, Codable {
    case easy, normal, hard

    var title: String {
        switch self {
        case .easy: return "쉬움"
        case .normal: return "보통"
        case .hard: return "어려움"
        }
    }

    var note: String {
        switch self {
        case .easy: return "적이 한 단계 서툴고, 맞아도 덜 부서집니다."
        case .normal: return "임무에 적힌 그대로입니다."
        case .hard: return "적이 한 단계 능숙하고, 실속 방지 보조가 꺼집니다."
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

struct Settings: Codable, Equatable {
    var difficulty = Difficulty.normal
    var effectsVolume = 0.8
    var musicVolume = 0.5
    var pullIsUpArrow = false       // up arrow raises the nose instead of lowering it
    var realCockpit = true          // which of the two cockpits a flight starts in

    init() {}

    /// Settings saved by an older version lack the newer ones. That must not cost the player the logbook.
    init(from decoder: any Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? saved.decodeIfPresent(T.self, forKey: key)) ?? fallback }
        difficulty = value(.difficulty, .normal)
        effectsVolume = value(.effectsVolume, 0.8)
        musicVolume = value(.musicVolume, 0.5)
        pullIsUpArrow = value(.pullIsUpArrow, false)
        realCockpit = value(.realCockpit, true)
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
    }

    var settings = Settings()
    var entries: [Entry] = []

    var completed: Set<String> { Set(entries.filter(\.succeeded).map(\.missionID)) }
    var victories: Int { entries.reduce(0) { $0 + $1.victories } }

    static let fileURL = URL.applicationSupportDirectory
        .appending(path: "Skies of Three Wars", directoryHint: .isDirectory)
        .appending(path: "logbook.json")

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

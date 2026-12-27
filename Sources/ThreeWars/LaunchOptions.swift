import Foundation
import SkyCore

/// Command-line switches for checking the picture without opening a window:
/// `ThreeWars --snapshot out.png --seconds 5 --altitude 1500 --bank 30 --pitch 5`
struct LaunchOptions {
    var snapshotPath: String?
    var demo: String?   // staged content for a test picture, see DemoScene
    var page: String?       // menu page to open, see GameFlow.jump
    var mission: String?    // mission to open or fly at once
    var fighter: String?
    var language: Language?     // ko or en, whatever the settings and the system say
    var isArcade = false        // for a picture
    var theater: Theater?
    var region: Region?     // with `at`: where a flight without a mission begins
    var place = SIMD2<Double>.zero   // km east and south of the middle of the region
    var start = SortieStart.air   // air, runway or approach
    var autopilot = false
    var landsOnBelly = false      // the computer forgets the wheels
    var isMuted = false
    var showsHUD = true
    /// Keys to hold down, by key code and seconds: "125@1-2.5,49@3-4".
    var keys: [(code: UInt16, from: Double, to: Double)] = []
    var watch: String?      // "fire" or "loss": run until an aircraft burns or is lost, and look at that one;
                            // "liftoff", "final", "touchdown" or "stop": until the player's aircraft gets there
    var after = 1.2         // s to run on after that
    var portrait: [Double] = []   // look at the player's aircraft from this bearing and height (degrees) and distance (m)
    var view: String?       // cockpit, simple, chase, target or flyby
    var look: [Double] = [] // turns the pilot's head: degrees to the right and up
    var seed: UInt64 = 1
    var clouds: Double?     // 0 none ... 1 a grey sheet; otherwise chance decides
    var era: Era?       // panel style for a test picture: ww2, korea or vietnam
    var measures = false    // print what the mirrors cost
    var width = 1280
    var height = 800
    var seconds = 0.0
    var altitude = 1_500.0
    var bank = 0.0      // degrees, right wing down
    var pitch = 0.0     // degrees, nose up
    var heading = 0.0   // degrees clockwise from north

    init(_ arguments: [String]) {
        var values: [String: String] = [:]
        var index = 1
        while index + 1 < arguments.count {
            if arguments[index].hasPrefix("--") {
                values[String(arguments[index].dropFirst(2))] = arguments[index + 1]
                index += 2
            } else {
                index += 1
            }
        }
        func number(_ name: String, _ fallback: Double) -> Double {
            values[name].flatMap(Double.init) ?? fallback
        }
        snapshotPath = values["snapshot"]
        demo = values["demo"]
        page = values["page"]
        mission = values["mission"]
        fighter = values["fighter"]
        language = values["language"].map { Language.first(of: [$0]) }
        isArcade = values["arcade"] == "1"
        theater = values["theater"].flatMap(Theater.init(rawValue:))
        region = values["region"].flatMap(Region.init(rawValue:))
        let place = (values["at"] ?? "").split(separator: ",").compactMap { Double($0) }
        if place.count == 2 { self.place = SIMD2(place[0], place[1]) }
        start = values["start"] == "runway" ? .runway : values["start"] == "approach" ? .approach : .air
        autopilot = values["autopilot"] == "1"
        landsOnBelly = values["belly"] == "1"
        view = values["view"]
        look = (values["look"] ?? "").split(separator: ",").compactMap { Double($0) }
        isMuted = values["mute"] == "1"
        showsHUD = values["hud"] != "0"
        measures = values["measure"] == "1"
        watch = values["watch"]
        for entry in (values["keys"] ?? "").split(separator: ",") {
            let parts = entry.split(whereSeparator: { "@-".contains($0) }).compactMap { Double($0) }
            if parts.count == 3 { keys.append((UInt16(parts[0]), parts[1], parts[2])) }
        }
        after = number("after", 1.2)
        portrait = (values["portrait"] ?? "").split(separator: ",").compactMap { Double($0) }
        seed = UInt64(number("seed", 1))
        clouds = values["clouds"].flatMap(Double.init).map { min(max($0, 0), 1) }
        era = values["era"].flatMap(Era.init(rawValue:))
        width = max(16, Int(number("width", 1280)))
        height = max(16, Int(number("height", 800)))
        seconds = number("seconds", 0)
        altitude = number("altitude", 1_500)
        bank = number("bank", 0)
        pitch = number("pitch", 0)
        heading = number("heading", 0)
    }
}

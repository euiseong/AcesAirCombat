import Foundation

// Checks all synthesized sound without playing any of it. Exits non-zero when anything fails.
//   SoundCheck                  run all checks
//   SoundCheck guns music ...   run only these groups, see the list below
//   SoundCheck --wav <folder> [effects]   write every sound to a WAV file, for listening; or all but the music
//   SoundCheck --wav <folder> engines     write the engine of every fighter as heard in its cockpit, and ten seconds of flight
//   SoundCheck --live-muted     run the real audio device for two seconds with the volume at zero

var failures = 0

func check(_ name: String, _ passed: Bool, _ detail: String = "") {
    if !passed { failures += 1 }
    print("\(passed ? "ok  " : "FAIL")  \(name)\(detail.isEmpty ? "" : "  [\(detail)]")")
}

let groups: [(name: String, run: () -> Void)] = [
    ("continuous", checkContinuousSounds),
    ("cues", checkSingleSounds),
    ("engines", checkEngines),
    ("guns", checkGuns),
    ("nearby", checkNearbyAircraft),
    ("warnings", checkWarnings),
    ("music", checkMusic),
    ("mix", checkFullMix),
    ("volume", checkVolumeAndPause),
    ("repeat", checkRepeatability),
    ("handover", checkHandover),
    ("realtime", checkRealTimeSafety),
    ("system", checkAudioEngine),
    ("director", checkDirector),
    ("battles", checkRealBattles),
    ("flow", checkGameFlow),
    ("cost", checkCost),
]

setvbuf(stdout, nil, _IOLBF, 0)
let arguments = Array(CommandLine.arguments.dropFirst())

switch arguments.first {
case "--live-muted":
    checkLiveMuted()
case "--wav" where arguments.dropFirst(2) == ["engines"]:
    exportEngines(to: URL(fileURLWithPath: arguments[1], isDirectory: true))
    exit(0)
case "--wav" where arguments.count == 2 || arguments.dropFirst(2) == ["effects"]:
    exportSounds(to: URL(fileURLWithPath: arguments[1], isDirectory: true), withoutMusic: arguments.count > 2)
    exit(0)
default:
    let unknown = arguments.filter { name in !groups.contains { $0.name == name } }
    guard unknown.isEmpty else {
        print("unknown: \(unknown.joined(separator: " ")). Groups: \(groups.map(\.name).joined(separator: " "))")
        exit(2)
    }
    for group in groups where arguments.isEmpty || arguments.contains(group.name) { group.run() }
}

print(failures == 0 ? "\nALL SOUND CHECKS PASSED" : "\n\(failures) SOUND CHECK(S) FAILED")
exit(failures == 0 ? 0 : 1)

import Foundation
import SkyCore
@_spi(Checks) import SkySound

func checkMusic() {
    print("\nMusic")
    check("pitch names", Score.midi("a4") == 69 && Score.midi("c4") == 60 && Score.midi("bb3") == 58 && Score.midi("f#2") == 42 && Score.midi("h2") == nil)
    let broken = Score.read(Part(.horn, "c4:1 d4:1 x9:1 | e4:2 f4:1"), beatsPerBar: 4)
    check("the score reader notices mistakes", broken.problems.count == 3, "\(broken.problems.count) problems")

    // Lengths follow from tempo and bars alone: beats x 60 / tempo.
    let lengths: [(Era, MusicPiece, Double)] = [
        (.ww2, .menu, 54.86), (.ww2, .briefing, 41.74), (.korea, .menu, 51.43), (.korea, .briefing, 32.14),
        (.vietnam, .menu, 43.64), (.vietnam, .briefing, 38.40),
    ]
    for (era, piece, expected) in lengths {
        check("\(Score.score(piece, era: era).name) lasts \(expected) s", abs(Score.score(piece, era: era).seconds - expected) < 0.01)
    }

    var melodies: [MusicPiece: Set<[Int]>] = [:]
    var colors: [Era: Double] = [:]
    for era in Era.allCases {
        for piece in MusicPiece.allCases {
            let score = Score.score(piece, era: era)
            let readings = score.parts.map { Score.read($0, beatsPerBar: score.beatsPerBar) }
            let problems = readings.flatMap(\.problems)
            check("\(score.name): every bar adds up and all parts end together",
                  problems.isEmpty && Set(readings.map { ($0.beats * 1_000).rounded() }).count == 1, problems.joined(separator: "; "))
            let pitches = readings.flatMap(\.notes).map(\.midi)
            check("\(score.name): notes are playable", pitches.allSatisfy { (24...96).contains($0) } && pitches.count > 8, "\(pitches.count) notes")
            let isLoop = piece == .menu || piece == .briefing
            check("\(score.name): \(isLoop ? "repeats" : "is a short sting")", score.loops == isLoop && (isLoop ? score.seconds > 30 : (3...8).contains(score.seconds)),
                  String(format: "%.1f s", score.seconds))
            melodies[piece, default: []].insert(pitches)

            let studio = Studio()
            studio.core.playMusic(piece, era: era)
            let body = studio.roll(isLoop ? score.seconds + 3 : score.seconds)
            let meters = studio.core.meters
            check("\(score.name): finite, audible, below full scale before the limiter",
                  studio.tape.isFinite && meters.faults == 0 && body.rms > 0.02 && meters.peakBeforeLimiter <= 1,
                  String(format: "peak %.2f, rms %.3f", meters.peakBeforeLimiter, body.rms))
            // A plucked string may be sudden, but it has to rise from zero.
            let first = body.left.firstIndex { abs($0) > 1e-5 } ?? 0
            let onset = body.left[first..<(first + 8)].map(abs).max() ?? 1
            check("\(score.name): starts and runs without clicks", onset < 0.02 && body.largestJump < 0.20,
                  String(format: "first step %.3f, largest %.3f", onset, body.largestJump))
            if piece == .menu { colors[era] = Spectrum(body.mono).center }
            if isLoop {
                check("\(score.name): goes on after the repeat", meters.isMusicPlaying && body[score.seconds + 0.5, score.seconds + 3].rms > 0.01)
                studio.core.stopMusic()
            }
            let tail = studio.roll(6)
            check("\(score.name): fades to silence with no note left hanging",
                  tail[5.5, 6].peak < 0.0005 && studio.core.meters.activeNotes == 0 && !studio.core.meters.isMusicPlaying,
                  String(format: "%.5f left", tail[5.5, 6].peak))
        }
    }
    check("the three eras have different music", melodies.values.allSatisfy { $0.count == 3 })
    let centers = Era.allCases.map { colors[$0]! }
    check("the three menu themes differ in color", Set(centers.map { ($0 / 40).rounded() }).count == 3,
          centers.map { String(format: "%.0f", $0) }.joined(separator: ", ") + " Hz")

    // The first melody note of the Korean menu theme is B4, 493.88 Hz, on the second beat at 84 per minute.
    let studio = Studio()
    studio.core.playMusic(.menu, era: .korea)
    let clip = studio.roll(3)
    let pitch = Spectrum(clip[0.75, 1.40].left).peak(from: 400, to: 620)
    check("a written B4 sounds at 493.9 Hz", abs(pitch - 493.88) < 2, String(format: "%.1f Hz", pitch))
    let onset = Double(clip.left.indices.first { $0 > 24_000 && abs(clip.left[$0] - clip.left[$0 - 1]) > 0.004 } ?? 0) / Clip.rate
    check("its second beat comes after 0.714 s", abs(onset - 0.7143) < 0.012, String(format: "%.3f s", onset))

    // Changing pieces, also in the middle of a chord.
    let change = Studio()
    change.core.playMusic(.menu, era: .ww2)
    change.roll(3)
    change.core.playMusic(.briefing, era: .vietnam)
    let transition = change.roll(2)
    check("changing the music does not click", transition.largestJump < 0.15, String(format: "largest step %.3f", transition.largestJump))
    change.core.playMusic(.briefing, era: .vietnam)
    let again = change.roll(1)
    check("asking for the same theme again does not restart it", again.rms > 0.02 && envelope(again.left).min()! > 0.0005)
}

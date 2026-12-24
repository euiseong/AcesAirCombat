import Foundation
import SkyCore

/// One note as the audio thread sees it.
struct Note {
    var start: Int32 = 0           // samples from the beginning of the score
    var frames: Int32 = 0          // how long it is held
    var hertz: Float = 0
    var velocity: Float = 0
    var pan: Float = 0
    var instrument = InstrumentID.strings
}

/// One line of a score, written as text: pitches joined with "+" for chords, then ":" and the length
/// in beats. "r" is a rest, "!" marks an accent, "?" a soft note, and "|" a bar line.
@_spi(Checks) public struct Part {
    let instrument: InstrumentID
    let level: Double
    let pan: Double
    /// How much of its written length each note is held.
    let hold: Double
    let text: String

    public init(_ instrument: InstrumentID, level: Double = 1, pan: Double = 0, hold: Double = 0.95, _ text: String) {
        self.instrument = instrument
        self.level = level
        self.pan = pan
        self.hold = hold
        self.text = text
    }
}

@_spi(Checks) public struct Score {
    public let name: String
    public let beatsPerMinute: Double
    public let beatsPerBar: Double
    public let loops: Bool
    public let parts: [Part]

    public struct WrittenNote: Equatable {
        public var beat: Double
        public var beats: Double
        public var midi: Int
        public var velocity: Double
    }

    /// Notes of one part and its length in beats, plus anything wrong with the text.
    public static func read(_ part: Part, beatsPerBar: Double) -> (notes: [WrittenNote], beats: Double, problems: [String]) {
        var notes: [WrittenNote] = []
        var problems: [String] = []
        var beat = 0.0
        var barStart = 0.0
        func closeBar() {
            let bars = (beat - barStart) / beatsPerBar
            if bars < 0.5 || abs(bars - bars.rounded()) > 1e-6 {
                problems.append("\(part.instrument): bar at beat \(barStart) holds \(beat - barStart) beats")
            }
            barStart = beat
        }
        for token in part.text.split(whereSeparator: \.isWhitespace) {
            if token == "|" { closeBar(); continue }
            var word = String(token)
            var velocity = 0.8
            if word.hasSuffix("!") { velocity = 1; word.removeLast() }
            if word.hasSuffix("?") { velocity = 0.5; word.removeLast() }
            let halves = word.split(separator: ":")
            guard halves.count == 2, let beats = Double(halves[1]), beats > 0 else {
                problems.append("\(part.instrument): cannot read \(token)")
                continue
            }
            if halves[0] != "r" {
                for name in halves[0].split(separator: "+") {
                    if let midi = midi(String(name)) {
                        notes.append(WrittenNote(beat: beat, beats: beats, midi: midi, velocity: velocity))
                    } else {
                        problems.append("\(part.instrument): unknown pitch \(name)")
                    }
                }
            }
            beat += beats
        }
        closeBar()
        return (notes, beat, problems)
    }

    /// "a4" is 69, "bb3" is B flat below middle C.
    public static func midi(_ name: String) -> Int? {
        let steps: [Character: Int] = ["c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11]
        var letters = Array(name)
        guard letters.count >= 2, let step = steps[letters.removeFirst()], let octave = letters.removeLast().wholeNumberValue else { return nil }
        var midi = 12 * (octave + 1) + step
        for mark in letters {
            guard mark == "#" || mark == "b" else { return nil }
            midi += mark == "#" ? 1 : -1
        }
        return midi
    }

    var beats: Double { parts.map { Self.read($0, beatsPerBar: beatsPerBar).beats }.max() ?? 0 }
    public var seconds: Double { beats * 60 / beatsPerMinute }

    /// Everything as playable notes, in order of time.
    func notes(sampleRate: Double) -> [Note] {
        let beat = 60 / beatsPerMinute * sampleRate
        return parts.flatMap { part in
            Self.read(part, beatsPerBar: beatsPerBar).notes.map { note in
                Note(
                    start: Int32(note.beat * beat), frames: Int32(note.beats * beat * part.hold),
                    hertz: Float(440 * pow(2, Double(note.midi - 69) / 12)),
                    velocity: Float(note.velocity * part.level), pan: Float(part.pan), instrument: part.instrument
                )
            }
        }.sorted { $0.start < $1.start }
    }

    public static func score(_ piece: MusicPiece, era: Era) -> Score {
        switch (era, piece) {
        case (.ww2, .menu): return ww2Menu
        case (.ww2, .briefing): return ww2Briefing
        case (.ww2, .success): return ww2Success
        case (.ww2, .failure): return ww2Failure
        case (.korea, .menu): return koreaMenu
        case (.korea, .briefing): return koreaBriefing
        case (.korea, .success): return koreaSuccess
        case (.korea, .failure): return koreaFailure
        case (.vietnam, .menu): return vietnamMenu
        case (.vietnam, .briefing): return vietnamBriefing
        case (.vietnam, .success): return vietnamSuccess
        case (.vietnam, .failure): return vietnamFailure
        }
    }

    /// Place of a score in the table that the audio thread reads.
    static func index(_ piece: MusicPiece, era: Era) -> Int {
        Era.allCases.firstIndex(of: era)! * MusicPiece.allCases.count + piece.rawValue
    }

    static var all: [Score] {
        Era.allCases.flatMap { era in MusicPiece.allCases.map { score($0, era: era) } }
    }
}

private func times(_ count: Int, _ text: String) -> String {
    Array(repeating: text, count: count).joined(separator: " | ")
}

// The music, written for this game. Each era has its own key, meter, harmony and players:
// horns and strings in D for the Second World War, bells and a lone reed in E minor for Korea,
// and electric guitar and organ in A Dorian for Vietnam.
extension Score {

    // MARK: Second World War

    static let ww2Menu = Score(name: "Second World War, menu", beatsPerMinute: 70, beatsPerBar: 4, loops: true, parts: [
        Part(.strings, """
            d3+a3+f#4:4 | b2+f#3+d4:4 | g2+d3+b3:4 | e3+g3+b3:2 a2+e3+c#4:2 |
            d3+a3+f#4:4 | f#2+c#3+a3:4 | g2+d3+b3:4 | a2+d3+e4:2 a2+c#4+e4:2 |
            b2+f#3+d4:4 | g2+d3+b3:4 | f#2+d3+a3:4 | e3+g3+d4:4 |
            g2+d3+b3:4 | g2+d3+bb3+e4:4 | d3+a3+f#4:4 | a2+e3+a3:4
            """),
        Part(.horn, """
            r:1 d4:1.5 e4:0.5 a4:1 | f#4:2.5 e4:0.5 d4:1 | b3:1.5 d4:0.5 g4:2 | f#4:1 e4:1 c#4:2 |
            r:1 d4:1.5 f#4:0.5 b4:1 | a4:3 g4:1 | d5:1.5 b4:0.5 g4:2 | a4:3 r:1 |
            r:4 | r:2 d4:1? e4:1? | f#4:3? r:1 | r:4 |
            r:4 | r:4 | d4:1.5 e4:0.5 a4:2 | e4:4?
            """),
        Part(.strings, level: 1.3, pan: 0.5, """
            r:4 | r:4 | r:4 | r:4 | r:4 | r:4 | r:4 | r:4 |
            b4:1.5 c#5:0.5 d5:2 | b4:1 a4:1 g4:2 | a4:1.5 f#4:0.5 d4:2 | g4:1 b4:1 e4:2 |
            b4:1.5 d5:0.5 e5:2 | d5:1 bb4:1 g4:2 | a4:4 | r:4
            """),
        Part(.bass, """
            d2:3 a1:1? | b1:4 | g1:3 d2:1? | e2:2 a1:2 | d2:3 a1:1? | f#1:4 | g1:3 b1:1? | a1:4 |
            b1:4 | g1:4 | f#1:4 | e2:4 | g1:4 | g1:4 | d2:4 | a1:4
            """),
        Part(.timpani, level: 0.6, """
            \(times(7, "r:4")) | r:2 a2:1? a2:1? | d3:4? | \(times(5, "r:4")) | d3:4? | r:3 a2:1?
            """),
    ])

    static let ww2Briefing = Score(name: "Second World War, briefing", beatsPerMinute: 92, beatsPerBar: 4, loops: true, parts: [
        Part(.lowStrings, """
            \(times(4, "d2:0.5! d2:0.5 r:0.5 d2:0.5 eb2:0.5 d2:0.5 r:1")) |
            \(times(2, "bb1:0.5! bb1:0.5 r:0.5 bb1:0.5 c2:0.5 bb1:0.5 r:1")) |
            \(times(2, "a1:0.5! a1:0.5 r:0.5 a1:0.5 bb1:0.5 a1:0.5 r:1")) |
            \(times(4, "d2:0.5! d2:0.5 r:0.5 d2:0.5 eb2:0.5 d2:0.5 f2:0.5 e2:0.5")) |
            \(times(2, "g1:0.5! g1:0.5 r:0.5 g1:0.5 ab1:0.5 g1:0.5 r:1")) |
            a1:0.5! a1:0.5 r:0.5 a1:0.5 c#2:0.5 a1:0.5 e2:0.5 c#2:0.5 | a1:1! r:3
            """),
        Part(.strings, level: 0.8, pan: 0.4, """
            r:4 | r:4 | d4+a4:8? | d4+f4+bb4:8? | c#4+e4+a4:8? | d4+f4+a4:8 | f4+a4+d5:8 | d4+g4+bb4:8 | c#4+g4+a4:8!
            """),
        Part(.horn, """
            r:4 | r:4 | r:2 a3:1.5 bb3:0.5 | a3:4 | r:2 d4:1.5 c4:0.5 | bb3:4 | r:1 e4:1 c#4:2 | a3:4 |
            r:2 a3:1.5 bb3:0.5 | d4:2 c4:2 | r:2 f4:1.5 e4:0.5 | d4:4 | bb3:3 g3:1 | bb3:2 d4:2 | c#4:4 | e4:2 r:2
            """),
        Part(.snare, level: 0.75, """
            \(times(4, "r:3 c4:0.25? c4:0.25? c4:0.5")) |
            \(times(10, "c4:0.5 r:0.5 c4:0.25? c4:0.25? c4:0.5 r:1 c4:0.25? c4:0.25? c4:0.5")) |
            \(times(2, "c4:0.25? c4:0.25? c4:0.25? c4:0.25? c4:0.5 c4:0.5 r:2"))
            """),
        Part(.timpani, """
            d2:4 | r:4 | r:4 | r:3 d2:1? | bb2:4? | r:4 | a2:4? | r:3 a2:1? |
            d2:4 | r:4 | r:4 | r:3 d2:1? | g2:4? | r:4 | a2:2 a2:1? a2:1? | a2:4!
            """),
    ])

    static let ww2Success = Score(name: "Second World War, success", beatsPerMinute: 104, beatsPerBar: 4, loops: false, parts: [
        Part(.horn, "d4:0.5 f#4:0.5 b4:1 a4:0.5 g4:0.5 c#5:1 | d5:4!"),
        Part(.horn, level: 0.7, pan: 0.6, "r:1 g4:1 e4:1 e4:1 | f#4+a4:4"),
        Part(.strings, level: 1.2, "r:1 g2+d3+b3:1 a2+e3+c#4:2 | d3+a3+d4+f#4:4"),
        Part(.bass, "d2:1 g1:1 a1:2 | d2:4"),
        Part(.timpani, "r:3 a2:0.5? a2:0.5 | d2:4!"),
    ])

    static let ww2Failure = Score(name: "Second World War, failure", beatsPerMinute: 64, beatsPerBar: 4, loops: false, parts: [
        Part(.horn, "f4:1 e4:0.5 c#4:0.5 d4:2 | a3:4?"),
        Part(.strings, level: 1.1, "d3+a3+f4:1 a2+g3+e4:1 bb2+f3+d4:2 | d3+a3+f4:4?"),
        Part(.bass, "d2:1 a1:1 bb1:2 | d2:4?"),
        Part(.timpani, level: 0.7, "r:4 | d2:4?"),
    ])

    // MARK: Korea

    static let koreaMenu = Score(name: "Korea, menu", beatsPerMinute: 84, beatsPerBar: 3, loops: true, parts: [
        Part(.bell, level: 0.8, """
            r:1 b4:1? e5:1? | g5:2 f#5:1? | r:1 g4:1? e5:1? | b5:3 | r:1 e4:1? c5:1? | g5:2 e5:1? | r:1 f#4:1? d5:1? | a5:3 |
            r:1 b4:1? e5:1? | f#5:2 g5:1? | r:1 d5:1? g5:1? | b5:3 | r:1 e5:1? a5:1? | c6:2 b5:1? | r:1 f#5:1? b5:1? | d#5:3 |
            r:1 g4:1? e5:1? | g5:2 d5:1? | r:1 a4:1? f#5:1? | e5:3 | r:1 c5:1? g5:1? | e5:2 c5:1? | r:1 b4:1? f#5:1? | e5:3
            """),
        Part(.reed, """
            r:6 | r:3 e4:2? g4:1? | a4:4 g4:1 e4:1 | f#4:4.5 d4:1.5 | b3:3 e4:2 f#4:1 | g4:4 b4:2 |
            c5:3 b4:1.5 a4:1.5 | b4:3 f#4:3 | e5:4 d5:1 b4:1 | a4:4 f#4:2 | g4:2 e4:1 c4:3 | b3:6?
            """),
        Part(.strings, level: 0.75, """
            e2+b2+g3:6 | c3+g3+b3:6 | a2+e3+g3:6 | b2+f#3+d4:6 | e2+b2+g3:6 | g2+d3+b3:6 |
            a2+e3+c4:6 | b2+f#3+e4:3 b2+f#3+d#4:3 | c3+g3+e4:6 | d3+a3+f#4:6 | a2+e3+g3+c4:6 | e2+b2+f#3+g3:6
            """),
        Part(.bass, level: 0.6, """
            e2:6 | c2:6 | a1:6 | b1:6 | e2:6 | g1:6 | a1:6 | b1:6 | c2:6 | d2:6 | a1:6 | e2:6
            """),
    ])

    static let koreaBriefing = Score(name: "Korea, briefing", beatsPerMinute: 112, beatsPerBar: 5, loops: true, parts: [
        Part(.tick, times(12, "c5:1! c5:1? c5:1? c5:1 c5:0.5? c5:0.5?")),
        Part(.reed, level: 0.8, hold: 0.7, """
            \(times(4, "c#3:1.5 c#3:0.5 e3:1 d3:1 c#3:1")) | \(times(2, "a2:1.5 a2:0.5 c#3:1 b#2:1 a2:1")) |
            \(times(2, "f#2:1.5 f#2:0.5 a2:1 g2:1 f#2:1")) | \(times(3, "c#3:1.5 c#3:0.5 e3:1 d3:1 g3:1")) | g#2:3 r:2
            """),
        Part(.bell, level: 0.7, """
            r:5 | r:5 | g#5:2 r:3 | a5:2 d5:3 | r:5 | c#5:1 e5:1 g5:3 | r:5 | d5:2 a4:3 |
            g#5:2 r:3 | a5:1 g#5:1 d5:3 | b5:2 e5:3 | f#5+c6:5
            """),
        Part(.strings, level: 0.75, """
            r:5 | r:5 | c#3+g#3+d4:10? | a2+e3+g#3+d4:10 | f#2+c#3+g3+a3:10 | c#3+g#3+d4+e4:15 | g#2+d3+f#3+b#3:5!
            """),
        Part(.timpani, level: 0.8, """
            c#3:5 | r:5 | r:4 c#3:1? | c#3:5? | a2:5? | r:5 | f#2:5? | r:4 f#2:1? | c#3:5 | r:5 | r:4 c#3:1? | g#2:3! g#2:2?
            """),
    ])

    static let koreaSuccess = Score(name: "Korea, success", beatsPerMinute: 96, beatsPerBar: 3, loops: false, parts: [
        Part(.bell, level: 1.2, "b4:0.5 e5:0.5 a5:1 g#5:0.5 f#5:0.5 | b5:3! | r:3"),
        Part(.reed, "r:1 c#4:1 e4:1 | g#4:2 f#4:1 | e4:3?"),
        Part(.strings, level: 1.1, "a2+e3+c#4:3 | e3+b3+g#4:6"),
        Part(.bass, "a1:2 b1:1 | e2:6"),
    ])

    static let koreaFailure = Score(name: "Korea, failure", beatsPerMinute: 72, beatsPerBar: 3, loops: false, parts: [
        Part(.reed, "g4:1.5 f#4:0.5 d#4:1 | e4:1 b3:2? | r:3"),
        Part(.bell, level: 0.7, "r:3 | r:2 c6:1? | b4:3?"),
        Part(.strings, level: 1.1, "c3+g3+e4:2 b2+a3+d#4:1 | e2+b2+g3:6?"),
        Part(.bass, level: 0.8, "c2:2 b1:1 | e2:6?"),
    ])

    // MARK: Vietnam

    static let vietnamMenu = Score(name: "Vietnam, menu", beatsPerMinute: 88, beatsPerBar: 4, loops: true, parts: [
        Part(.organ, """
            g3+c4+e4:4 | f#3+c4+e4:4 | g3+c4+e4:4 | f#3+c4+e4:4 | a3+c4+e4:4 | g3+b3+e4:4 | g3+c4+e4:4 | g3+b3+d4:4 |
            f3+a3+c4:4 | g3+b3+d4:4 | g3+b3+e4:4 | f3+a3+c4:4 | f3+a3+d4:4 | a3+b3+e4:4 | g3+c4+e4:4 | f#3+a3+e4:4
            """),
        Part(.guitar, """
            r:1 e4:0.5 g4:0.5 a4:2 | r:0.5 b4:0.5 a4:1 f#4:2 | r:1 a4:0.5 c5:0.5 d5:1 e5:1 | d5:1.5 b4:0.5 a4:2 |
            r:1 c5:0.5 a4:0.5 e4:2 | r:0.5 g4:0.5 b4:1 d5:2 | c5:1 a4:0.5 g4:0.5 e4:2 | r:4 |
            r:0.5 f4:0.5 a4:1 d5:2 | b4:1.5 d5:0.5 g4:2 | e5:1.5 d5:0.5 b4:1 g4:1 | a4:3 r:1 |
            r:1 d4:0.5 f4:0.5 a4:1 c5:1 | b4:2 e5:2 | a4:4 | r:4
            """),
        Part(.electricBass, """
            a1:2.5 c2:0.5? e2:1? | d2:3 a1:1? | a1:2.5 c2:0.5? e2:1? | d2:3 f#1:1? | f1:3 c2:1? | g1:3 d2:1? | a1:2.5 g1:0.5? e1:1? | e1:4 |
            d2:3 a1:1? | g1:3 b1:1? | c2:3 g1:1? | f1:4 | d2:3 a1:1? | e2:2 e1:2 | a1:2.5 c2:0.5? e2:1? | d2:3 e2:1?
            """),
        Part(.brush, times(16, "r:1 c5:1 r:0.5 c5:0.5? c5:1")),
        Part(.tick, level: 0.5, times(16, "c5:0.5 c5:0.5? c5:0.5 c5:0.5? c5:0.5 c5:0.5? c5:0.5 c5:0.5?")),
    ])

    static let vietnamBriefing = Score(name: "Vietnam, briefing", beatsPerMinute: 100, beatsPerBar: 4, loops: true, parts: [
        Part(.electricBass, hold: 0.8, """
            \(times(6, "e1:0.75! e1:0.25? r:0.5 f1:0.5 e1:1 r:0.5 d1:0.5")) |
            \(times(2, "g1:0.75! g1:0.25? r:0.5 ab1:0.5 g1:1 r:0.5 f1:0.5")) |
            \(times(6, "e1:0.75! e1:0.25? r:0.5 f1:0.5 e1:0.5 g1:0.5 bb1:0.5 b1:0.5")) |
            c2:1! b1:1 bb1:1 a1:1 | b1:2! r:2
            """),
        Part(.mutedGuitar, """
            r:4 | r:4 |
            \(times(6, "e3:0.5? b3:0.25 b3:0.25? e3:0.5? c4:0.5 b3:0.25? b3:0.25? e3:0.5 r:0.5 e3:0.5?")) |
            \(times(6, "e3:0.5? b3:0.25 b3:0.25? g3:0.5? c4:0.5 bb3:0.25? b3:0.25? e3:0.5 r:0.5 f3:0.5?")) |
            r:4 | b3:0.5! r:3.5
            """),
        Part(.organ, level: 0.9, """
            r:4 | r:4 | e3+b3+f4:8? | e3+a3+c4:8? | g3+d4+ab4:8 | e3+b3+f4:8 | e3+bb3+d4:8 | e3+b3+g4:8 | c3+g3+f#4:4 | b2+f#3+c4:4!
            """),
        Part(.guitar, level: 0.9, """
            r:4 | r:4 | r:4 | r:4 | r:1 b4:0.5 c5:0.5 e4:2 | r:4 | r:1 d5:0.5 b4:0.5 ab4:2 | r:4 |
            r:1 e5:0.5 d5:0.5 bb4:2 | b4:3 r:1 | r:2 g4:1 bb4:1 | e4:4 | r:1 b4:0.5 c5:0.5 e5:2 | r:4 | r:4 | c5:4?
            """),
        Part(.tick, level: 0.8, times(16, "c5:0.5 c5:0.25? c5:0.25? c5:0.5 c5:0.5? c5:0.5 c5:0.25? c5:0.25? c5:0.5! c5:0.5?")),
        Part(.brush, level: 1.1, times(16, "r:1 c5:1 r:1 c5:1")),
        Part(.timpani, level: 0.7, """
            e2:4 | r:4 | r:4 | r:4 | r:4 | r:4 | g2:4? | r:4 | e2:4 | r:4 | r:4 | r:4 | r:4 | r:3 e2:1? | c3:4? | b2:4!
            """),
    ])

    static let vietnamSuccess = Score(name: "Vietnam, success", beatsPerMinute: 108, beatsPerBar: 4, loops: false, parts: [
        Part(.guitar, level: 1.2, "e4:0.5 a4:0.5 b4:0.5 e5:0.5 d5:0.5 b4:0.5 c#5:1 | a4+e5:4!"),
        Part(.organ, level: 1.3, "d3+f#3+b3:2 e3+g3+d4:2 | a3+c#4+e4:4"),
        Part(.electricBass, "d2:1.5 d2:0.5? e2:1.5 g2:0.5? | a1:4!"),
        Part(.brush, level: 1.3, "r:1 c5:1 r:0.5 c5:0.5 c5:1 | c5:4!"),
        Part(.timpani, level: 0.7, "r:4 | a2:4"),
    ])

    static let vietnamFailure = Score(name: "Vietnam, failure", beatsPerMinute: 76, beatsPerBar: 4, loops: false, parts: [
        Part(.guitar, level: 1.1, "c5:1 a4:0.5 eb4:0.5 d4:2 | a3:4"),
        Part(.organ, level: 1.1, "f3+a3+c4:2 bb2+f3+ab3:2 | a2+e3+g3+c4:4?"),
        Part(.electricBass, "f1:2 bb1:2 | a1:4?"),
        Part(.brush, "r:1 c5:1? r:2 | c5:4?"),
    ])
}

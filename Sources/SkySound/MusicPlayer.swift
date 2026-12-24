/// Plays one score at a time, sample-accurately, and moves between them without a cut.
struct MusicPlayer {
    private static var voiceCount: Int { 40 }
    private static var none: Int32 { -1 }

    /// A score as the audio thread reads it.
    private struct Reel {
        var notes: UnsafeMutablePointer<Note>
        var count: Int32
        var frames: Int32          // length, and where a loop starts over
        var loops: Bool
    }

    private let reels: UnsafeMutablePointer<Reel>
    private let instruments: UnsafeMutablePointer<Instrument>
    private let voices: UnsafeMutablePointer<NoteVoice>
    private let scratch: Samples
    private(set) var current: Int32 = MusicPlayer.none
    private var upcoming: Int32 = MusicPlayer.none
    private var gap: Int32 = 0            // samples of quiet left before `upcoming` starts
    private var position: Int32 = 0
    private var nextNote: Int32 = 0
    private var cut = CutSmoother()

    init(sampleRate: Double, in memory: AudioMemory) {
        let scores = Score.all
        let made = scores.map { score -> Reel in
            let notes = score.notes(sampleRate: sampleRate)
            let pointer = memory.items(max(notes.count, 1), Note())
            for (i, note) in notes.enumerated() { pointer[i] = note }
            return Reel(notes: pointer, count: Int32(notes.count), frames: Int32(score.seconds * sampleRate), loops: score.loops)
        }
        reels = memory.items(made.count, made[0])
        for (i, reel) in made.enumerated() { reels[i] = reel }
        instruments = memory.items(InstrumentID.allCases.count, Instrument(.strings))
        for id in InstrumentID.allCases { instruments[Int(id.rawValue)] = Instrument(id) }
        voices = memory.items(Self.voiceCount, NoteVoice())
        scratch = memory.floats(blockFrames)
    }

    var isPlaying: Bool { current != Self.none || upcoming != Self.none }

    var activeNotes: Int {
        var count = 0
        for i in 0..<Self.voiceCount where voices[i].isActive { count += 1 }
        return count
    }

    mutating func play(_ score: Int32, sampleRate: Float) {
        // Asking again for what is already playing must not restart it, unless it is a sting.
        if score == current && reels[Int(score)].loops { return }
        // A change that is already under way keeps its pause.
        if current != Self.none { gap = Int32(0.25 * sampleRate) } else if upcoming == Self.none { gap = 0 }
        letGo(within: 0.22, sampleRate: sampleRate)
        current = Self.none
        upcoming = score
    }

    mutating func end(sampleRate: Float) {
        letGo(within: 0.35, sampleRate: sampleRate)
        current = Self.none
        upcoming = Self.none
    }

    private func letGo(within seconds: Float, sampleRate: Float) {
        for i in 0..<Self.voiceCount { voices[i].release(within: seconds, sampleRate: sampleRate) }
    }

    mutating func reset() {
        for i in 0..<Self.voiceCount { voices[i] = NoteVoice() }
        cut = CutSmoother()
    }

    mutating func render(noise: inout Noise, sampleRate: Float, busL: Samples, busR: Samples, send: Samples) {
        if upcoming != Self.none {
            if gap > 0 {
                gap -= Int32(blockFrames)
            } else {
                current = upcoming
                upcoming = Self.none
                position = 0
                nextNote = 0
            }
        }
        if current != Self.none { sequence(sampleRate: sampleRate) }
        for i in 0..<Self.voiceCount {
            voices[i].render(noise: &noise, scratch: scratch, sampleRate: sampleRate, busL: busL, busR: busR, send: send)
        }
        cut.render(busL, busR)
    }

    /// Starts every note that falls into this block.
    private mutating func sequence(sampleRate: Float) {
        let reel = reels[Int(current)]
        var blockStart: Int32 = 0             // moves when the loop starts over inside the block
        while true {
            let end = position + Int32(blockFrames) - blockStart
            while nextNote < reel.count && reel.notes[Int(nextNote)].start < min(end, reel.frames) {
                let note = reel.notes[Int(nextNote)]
                begin(note, delay: blockStart + max(0, note.start - position), sampleRate: sampleRate)
                nextNote += 1
            }
            guard end >= reel.frames else { position = end; return }
            guard reel.loops else { current = Self.none; return }
            blockStart += reel.frames - position
            position = 0
            nextNote = 0
            if blockStart >= Int32(blockFrames) { return }
        }
    }

    private mutating func begin(_ note: Note, delay: Int32, sampleRate: Float) {
        var chosen = 0
        var quietest = Float.greatestFiniteMagnitude
        for i in 0..<Self.voiceCount {
            if !voices[i].isActive { chosen = i; break }
            if voices[i].envelope < quietest { quietest = voices[i].envelope; chosen = i }
        }
        cut.add(left: voices[chosen].lastL, right: voices[chosen].lastR)
        voices[chosen].start(note, with: instruments[Int(note.instrument.rawValue)], delay: min(delay, Int32(blockFrames - 1)), sampleRate: sampleRate)
    }
}

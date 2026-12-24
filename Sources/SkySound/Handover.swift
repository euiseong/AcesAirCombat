import CSkyAtomics

// Lock-free ways to hand plain values from the game thread to the audio thread.
// Both work with one writer thread and one reader thread, never wait, and never
// allocate after they are set up. SoundCheck sees them through the Checks SPI; the app has no use for them.

/// Owns memory that the audio thread uses, so that it is all freed in one place.
@_spi(Checks) public final class AudioMemory {
    private var blocks: [UnsafeMutableRawPointer] = []

    public init() {}

    func items<Value>(_ count: Int, _ initial: Value) -> UnsafeMutablePointer<Value> {
        // Anything reference counted could free or lock on the audio thread.
        precondition(_isPOD(Value.self), "\(Value.self) must be plain data")
        let pointer = UnsafeMutablePointer<Value>.allocate(capacity: count)
        pointer.initialize(repeating: initial, count: count)
        blocks.append(UnsafeMutableRawPointer(pointer))
        return pointer
    }

    func floats(_ count: Int) -> UnsafeMutablePointer<Float> { items(count, 0) }

    deinit { blocks.forEach { $0.deallocate() } }
}

/// One end of a triple buffer that carries the newest value only.
///
/// There are three slots: one belongs to the writer, one to the reader, and one waits
/// in the middle. Each side swaps its own slot with the middle one, so neither can
/// ever see a half-written value.
@_spi(Checks) public struct Mailbox<Value> {
    private static var fresh: UInt32 { 4 }

    private let slots: UnsafeMutablePointer<Value>
    private let middle: UnsafeMutablePointer<UInt32>
    private var mine: UInt32

    public static func pair(_ initial: Value, in memory: AudioMemory) -> (writer: Mailbox, reader: Mailbox) {
        let slots = memory.items(3, initial)
        // Alone on its cache line, away from data that only one side touches.
        let middle = memory.items(32, UInt32(0))
        middle[0] = 1
        return (Mailbox(slots: slots, middle: middle, mine: 0), Mailbox(slots: slots, middle: middle, mine: 2))
    }

    public mutating func post(_ value: Value) {
        slots[Int(mine)] = value
        mine = sky_atomic_exchange(middle, mine | Self.fresh) & 3
    }

    /// Valid until the next call on the same end.
    public mutating func latest() -> UnsafePointer<Value> {
        if sky_atomic_load(middle) & Self.fresh != 0 {
            mine = sky_atomic_exchange(middle, mine) & 3
        }
        return UnsafePointer(slots + Int(mine))
    }
}

/// A fixed-size queue for things that must all arrive, in order.
@_spi(Checks) public struct HandoverQueue<Value> {
    public static var capacity: UInt32 { 256 }

    private let slots: UnsafeMutablePointer<Value>
    private let written: UnsafeMutablePointer<UInt32>
    private let read: UnsafeMutablePointer<UInt32>

    public init(filler: Value, in memory: AudioMemory) {
        slots = memory.items(Int(Self.capacity), filler)
        written = memory.items(32, 0)
        read = memory.items(32, 0)
    }

    /// False when the queue is full; the value is then dropped rather than waiting.
    public func push(_ value: Value) -> Bool {
        let head = sky_atomic_load(written)
        guard head &- sky_atomic_load(read) < Self.capacity else { return false }
        slots[Int(head % Self.capacity)] = value
        sky_atomic_store(written, head &+ 1)
        return true
    }

    public func pop() -> Value? {
        let tail = sky_atomic_load(read)
        guard tail != sky_atomic_load(written) else { return nil }
        let value = slots[Int(tail % Self.capacity)]
        sky_atomic_store(read, tail &+ 1)
        return value
    }
}

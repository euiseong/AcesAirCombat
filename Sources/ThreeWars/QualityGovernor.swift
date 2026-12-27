import Foundation
import Metal

/// How much work goes into the clouds, which are the costliest part of the picture and the one that can give the most.
enum Quality: Int { case full = 0, less, least }

/// Watches whether the GPU keeps up with sixty pictures a second. When it does not, because the machine is hot or something
/// else is using it, the clouds get by with less until there is room again.
///
/// How long a picture takes says little by itself: with little to do the GPU slows its clock down until the time is nearly
/// used up. So the quality only goes down when the pictures also come out farther apart than they should.
final class QualityGovernor: @unchecked Sendable {
    private static let limit = 0.0138       // s for one picture, of the 0.0167 there are
    private static let comfort = 0.0125
    private static let apart = 0.0182       // s from one picture to the next: less than 55 a second

    private let lock = NSLock()
    private var average = 0.0, interval = 1.0 / 60
    private var last = 0.0                  // when the last picture was done
    private var calm = 0                    // pictures in a row with room
    private var patience = 900              // so many of them before it tries again, more after each time it had to give in
    private var wait = 0                    // pictures until the next change
    private var present = Quality.full

    var quality: Quality {
        lock.lock()
        defer { lock.unlock() }
        return present
    }

    func watch(_ buffer: MTLCommandBuffer) {
        buffer.addCompletedHandler { [self] buffer in note(buffer.gpuEndTime - buffer.gpuStartTime, at: buffer.gpuEndTime) }
    }

    /// A picture that took `time` was done at `moment`.
    func note(_ time: Double, at moment: Double) {
        guard time > 0, time < 0.2 else { return }
        lock.lock()
        defer { lock.unlock() }
        average += (time - average) * 0.06
        // A long gap is a pause, not a slow picture.
        if moment - last < 0.2 { interval += (max(moment - last, 0) - interval) * 0.03 }
        last = moment
        wait -= 1
        let keepsUp = interval < Self.apart
        calm = keepsUp && average < Self.comfort ? calm + 1 : 0
        guard wait < 0 else { return }
        if !keepsUp, average > Self.limit, let lower = Quality(rawValue: present.rawValue + 1) {
            (present, wait, calm, patience) = (lower, 90, 0, min(patience * 2, 14_400))
        } else if calm > patience, let higher = Quality(rawValue: present.rawValue - 1) {
            (present, wait, calm) = (higher, 240, 0)
        }
    }
}

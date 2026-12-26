import Dispatch
import Foundation
import SkyCore

/// The printed ground of the regions flown over lately.
enum Charts {
    private static let coarse = 256, fine = 2_048    // points along a side
    private static let shelf = Shelf()

    /// The best one there is right now. The first time that is a coarse one, and the fine one follows about a second later.
    static func sheet(of region: Region) -> MapPicture {
        prepare(region)
        return shelf.sheet(of: region)
    }

    /// Starts printing in the background, so that the fine one is there when it is wanted.
    static func prepare(_ region: Region) {
        guard shelf.startsNow(region) else { return }
        DispatchQueue.global(qos: .utility).async {
            shelf.put(ChartGround.paint(Countries.terrain(region), side: fine), of: region)
        }
    }

    /// Waits for the fine one, for test pictures.
    static func finish(_ region: Region) {
        prepare(region)
        shelf.waitForPrinting()
    }

    private final class Shelf: @unchecked Sendable {
        /// Each takes 16 MB.
        private static let room = 4
        private let lock = NSLock()
        private let printing = DispatchGroup()
        private var sheets: [Region: MapPicture] = [:]
        private var started: Set<Region> = []
        /// The one wanted last comes last.
        private var wanted: [Region] = []

        /// True once for each region, until its sheet has been thrown away.
        func startsNow(_ region: Region) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            if wanted.last != region {
                wanted.removeAll { $0 == region }
                wanted.append(region)
            }
            guard started.insert(region).inserted else { return false }
            printing.enter()
            return true
        }

        func put(_ sheet: MapPicture, of region: Region) {
            lock.lock()
            sheets[region] = sheet
            // One that is still being printed is not to be thrown away: it would come back and stay.
            while wanted.count > Self.room, let old = wanted.first, sheets[old]?.width == Charts.fine {
                wanted.removeFirst()
                sheets[old] = nil
                started.remove(old)
            }
            lock.unlock()
            printing.leave()
        }

        func sheet(of region: Region) -> MapPicture {
            lock.lock()
            defer { lock.unlock() }
            if let sheet = sheets[region] { return sheet }
            let sheet = ChartGround.paint(Countries.terrain(region), side: coarse)
            sheets[region] = sheet
            return sheet
        }

        func waitForPrinting() { printing.wait() }
    }
}

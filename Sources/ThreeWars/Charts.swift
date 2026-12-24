import Dispatch
import Foundation
import SkyCore

/// The printed ground of each theater, kept for as long as the game runs.
enum Charts {
    private static let coarse = 256, fine = 2_048    // points along a side
    private static let shelf = Shelf()

    /// The best one there is right now. The first time that is a coarse one, and the fine one follows about a second later.
    static func sheet(of theater: Theater) -> MapPicture {
        prepare(theater)
        return shelf.sheet(of: theater)
    }

    /// Starts printing in the background, so that the fine one is there when it is wanted.
    static func prepare(_ theater: Theater) {
        guard shelf.startsNow(theater) else { return }
        DispatchQueue.global(qos: .utility).async {
            shelf.put(ChartGround.paint(Theaters.terrain(theater), side: fine), of: theater)
        }
    }

    /// Waits for the fine one, for test pictures.
    static func finish(_ theater: Theater) {
        prepare(theater)
        shelf.waitForPrinting()
    }

    private final class Shelf: @unchecked Sendable {
        private let lock = NSLock()
        private let printing = DispatchGroup()
        private var sheets: [Theater: MapPicture] = [:]
        private var started: Set<Theater> = []

        /// True once for each theater.
        func startsNow(_ theater: Theater) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            guard started.insert(theater).inserted else { return false }
            printing.enter()
            return true
        }

        func put(_ sheet: MapPicture, of theater: Theater) {
            lock.lock()
            sheets[theater] = sheet
            lock.unlock()
            printing.leave()
        }

        func sheet(of theater: Theater) -> MapPicture {
            lock.lock()
            defer { lock.unlock() }
            if let sheet = sheets[theater] { return sheet }
            let sheet = ChartGround.paint(Theaters.terrain(theater), side: coarse)
            sheets[theater] = sheet
            return sheet
        }

        func waitForPrinting() { printing.wait() }
    }
}

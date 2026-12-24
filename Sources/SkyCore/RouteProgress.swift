import Foundation
import simd

/// Moving on from one point of the route to the next.
extension Sortie {
    /// The present point is not one to pass: the player waits there until something is decided, or has arrived.
    public var staysAtNextPoint: Bool { nextPoint >= route.count - 1 || isWaitingPlace(nextPoint) }

    /// The last place where a goal can be met is not done with before the goals are.
    private func isWaitingPlace(_ index: Int) -> Bool {
        route.indices.contains(index) && route[index].kind == .objective && !route[(index + 1)...].contains { $0.kind == .objective }
            && report.goals.contains { $0.status == .open }
    }

    /// The player picks the next one by hand. After the last comes the first again, but nobody takes off twice.
    public mutating func chooseNextPoint() {
        guard route.count > 1 else { return }
        nextPoint = (nextPoint + 1) % route.count
        if route[nextPoint].kind == .takeOff { nextPoint += 1 }
    }

    mutating func turnHome() {
        if let home = route.lastIndex(where: { $0.kind == .home }) { nextPoint = home }
    }

    mutating func followRoute() {
        while playerIsFlying, !staysAtNextPoint, route[nextPoint].isReached(by: player, over: battle.terrain) { nextPoint += 1 }
    }
}

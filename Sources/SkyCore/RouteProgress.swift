import Foundation
import simd

/// Moving on from one point of the route to the next.
extension Sortie {
    /// The present point is not one to pass: the player waits there until something is decided, or has arrived.
    public var staysAtNextPoint: Bool { nextPoint >= route.count - 1 || isWaitingPlace(nextPoint) }

    /// Where to fly now: to the next point, or along with those to be guarded wherever they are.
    public var aim: RoutePoint? { formation ?? (route.indices.contains(nextPoint) ? route[nextPoint] : nil) }

    /// Those to be guarded, a little above them, while the way goes along with them.
    public var formation: RoutePoint? {
        guard route.indices.contains(nextPoint), route[nextPoint].kind == .objective, let ward else { return nil }
        return RoutePoint(kind: .objective, name: tr("호위할 편대", "Formation to guard"), position: ward.position + Vec3(0, 500, 0))
    }

    /// Whether to go round that place instead of over it.
    public var circlesAim: Bool {
        guard route.indices.contains(nextPoint) else { return false }
        // Over the assembly point only until the height is right.
        if isGathering { return !isHighEnough }
        return staysAtNextPoint || formation != nil
    }

    /// On the way to those who wait at the assembly point.
    private var isGathering: Bool { !hasOpened && route.indices.contains(nextPoint) && route[nextPoint].kind == .assembly }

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
        while playerIsFlying, !isGathering, route.indices.contains(nextPoint), route[nextPoint].isReached(by: player, over: battle.terrain) {
            // As long as those to be stopped fly on, the way goes after them and not to the next place.
            if let quarry { return follow(quarry) }
            if staysAtNextPoint { return }
            nextPoint += 1
        }
    }
}

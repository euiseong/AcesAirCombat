import Foundation

/// What the game asks of a computer pilot. A pilot who is attacked defends itself whatever the order.
public enum MissionOrder: Sendable {
    /// Fight any enemy. With nobody in sight, the ground controller points to the nearest one.
    case attackAnything
    /// Circle a place at the height of `center` and fight enemies that come inside the radius.
    case patrol(center: Vec3, radius: Double)
    /// Stay with these aircraft and fight whoever comes near them. Once all are lost, fight any enemy.
    case escort([CombatantID])
    /// Go for these aircraft and leave others alone. The ground controller gives a rough position.
    /// Given in flight, it takes a wingman off the leader's wing until they are gone. Then fight any enemy.
    case intercept([CombatantID])
    /// Fly to this place and circle it.
    case goHome(Vec3)
}

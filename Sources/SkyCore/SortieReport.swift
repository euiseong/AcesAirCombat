public struct GoalState: Sendable {
    public enum Status: Sendable { case open, done, lost }

    public let goal: Goal
    public var count = 0            // shot down, brought through or let through so far
    public var status = Status.open
}

/// How a sortie went, for the result page and the logbook.
public struct SortieReport: Sendable {
    public enum Fate: Sendable {
        case flying, bailedOut, shotDown, crashed
        /// Stopped on its wheels on a field of the player's own side.
        case landed
        /// Down in one piece, but on its belly or in the wrong place. The pilot lives.
        case forcedDown

        public var isLoss: Bool { self == .bailedOut || self == .shotDown || self == .crashed }
    }

    public var goals: [GoalState]
    public var fate = Fate.flying
    public var landing: Landing?
    public var victories = 0            // the player's own
    public var flightVictories = 0      // the wingmen's
    public var wingmenLost = 0
    public var roundsFired = 0
    public var hits = 0
    public var missilesFired = 0
    public var duration = 0.0           // s

    public init(goals: [Goal]) { self.goals = goals.map { GoalState(goal: $0) } }

    public var succeeded: Bool { !goals.isEmpty && goals.allSatisfy { $0.status == .done } }
    public var failed: Bool { goals.contains { $0.status == .lost } || (fate.isLoss && !succeeded) }
}

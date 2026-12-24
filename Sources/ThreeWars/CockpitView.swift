import SkyCore
import simd

/// The cockpit the player sits in, for the picture. Nil in SceneFrame for every other view.
struct CockpitView {
    var aircraft: String
    var position: Vec3
    var attitude: Quat
    var readings: PanelReadings

    /// The eye of the pilot who sits upright, body axes: the cockpit is built round it. `Posture` says where he sits
    /// while he looks ahead.
    var eye: Vec3 { PilotSeat.eye(in: aircraft) }
}

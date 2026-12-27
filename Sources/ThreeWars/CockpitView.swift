import SkyCore
import simd

/// How a cockpit is built round the camera.
enum CockpitStyle: CaseIterable, Hashable {
    /// As it was in the aircraft.
    case real
    /// Its frame and a few large instruments, to leave as much of the view as there can be.
    case simple
}

/// The cockpit the player sits in, for the picture. Nil in SceneFrame for every other view.
struct CockpitView {
    var aircraft: String
    var position: Vec3
    var attitude: Quat
    var readings: PanelReadings
    var style = CockpitStyle.real

    /// The eye of the pilot who sits upright, body axes: the cockpit is built round it. `Posture` says where he sits
    /// while he looks ahead.
    var eye: Vec3 { PilotSeat.eye(in: aircraft) }
}

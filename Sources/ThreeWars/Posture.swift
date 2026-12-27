import Foundation
import simd
import SkyCore

/// How the pilot sits while he looks ahead, in the real cockpit: bent forward from the place the cockpit was drawn round,
/// so that the frame of the windscreen stands near the edge of the picture and the sky fills more of it. He sits back to
/// read the dials below him and to look over his shoulder.
struct Posture {
    /// Forward of the eye of the pilot who sits upright, m.
    var lean: Double
    /// Above it, m.
    var rise = 0.0
    /// Where he looks while he looks ahead, degrees above the nose: a little down, so that the panel stays in the picture.
    var down = -6.0
    /// The mirrors are measured from the eye, so they come forward with it. From there the ones at the sides hang so much
    /// farther out, higher and farther back, m, and the one in the middle so much higher and farther back: under the bow
    /// that is nearer now, and inside the glass, which is lower farther forward.
    var hang = SIMD3<Float>.zero
    var hangTop = SIMD3<Float>.zero
    /// The mirror in the middle stands on the bow, outside. From so far forward it is seen through the windscreen, under
    /// the bow, and its stalk goes up to the frame.
    var isUnderBow = false

    var rest: Double { down.radians }

    /// From the eye of the pilot who sits upright to the one that looks ahead, body axes.
    var shift: Vec3 { Vec3(0, rise, -lean) }

    /// In the simple cockpit he sits upright and looks straight ahead: it is built round that eye.
    static let upright = Posture(lean: 0, down: 0)

    static func of(_ id: String, _ style: CockpitStyle) -> Posture { style == .simple ? upright : of(id) }

    static func of(_ id: String) -> Posture {
        var posture = table[id] ?? Posture(lean: 0.14)
        trial?(&posture)
        return posture
    }

    /// For test pictures: what the command line changes in the posture of every aircraft. Nil in the game.
    static var trial: ((inout Posture) -> Void)?

    /// Reads `--lean 0.2 --rise 0.01 --rest -5` (m, m, degrees) from the command line, and `--hang 0.01,0,0.1`, which
    /// moves the mirrors at the sides (m out, up and back), and `--hang-top 0,0.02,0.1` for the one in the middle. What
    /// is not given stays as the table has it for each aircraft.
    static func tryOut(_ arguments: [String]) {
        var values: [String: String] = [:]
        for (name, value) in zip(arguments, arguments.dropFirst()) where name.hasPrefix("--") { values[String(name.dropFirst(2))] = value }
        func place(_ name: String) -> SIMD3<Float>? {
            let hang = (values[name] ?? "").split(separator: ",").compactMap { Float($0) }
            return hang.count == 3 ? SIMD3(hang[0], hang[1], hang[2]) : nil
        }
        let lean = values["lean"].flatMap(Double.init), rise = values["rise"].flatMap(Double.init), down = values["rest"].flatMap(Double.init)
        let hang = place("hang"), hangTop = place("hang-top")
        guard lean != nil || rise != nil || down != nil || hang != nil || hangTop != nil else { return }
        trial = { posture in
            posture.lean = lean ?? posture.lean
            posture.rise = rise ?? posture.rise
            posture.down = down ?? posture.down
            posture.hang = hang ?? posture.hang
            posture.hangTop = hangTop ?? posture.hangTop
        }
    }

    /// Tried in each cockpit, picture by picture: as far forward as the sight and the mirrors allow, the frame of the
    /// windscreen at the edge of a picture of 16:10 and still in one of 4:3.
    private static let table: [String: Posture] = [
        "p51d": Posture(lean: 0.20, hangTop: SIMD3(0, -0.095, 0.100), isUnderBow: true),
        "p47d": Posture(lean: 0.15, hangTop: SIMD3(0, -0.020, 0.055)),
        "f6f5": Posture(lean: 0.08, hangTop: SIMD3(0, -0.005, 0.030)),
        "f4u1d": Posture(lean: 0.09, rise: -0.012, hangTop: SIMD3(0, 0.002, 0.030)),
        "bf109g": Posture(lean: 0.19, rise: 0.005, down: -7.5),
        "fw190d9": Posture(lean: 0.19, rise: 0.004),
        "a6m5": Posture(lean: 0.18, down: -8),
        "ki84": Posture(lean: 0.18),

        "f86f": Posture(lean: 0.16, rise: -0.020, hangTop: SIMD3(0, -0.040, 0)),
        "f80c": Posture(lean: 0.14, hang: SIMD3(0.003, -0.050, 0)),
        "f9f2": Posture(lean: 0.15, hangTop: SIMD3(0, -0.015, 0.025)),
        "la11": Posture(lean: 0.18),
        "yak9p": Posture(lean: 0.16, rise: 0.003),
        "mig15bis": Posture(lean: 0.18),

        "f4e": Posture(lean: 0.10, hang: SIMD3(0, -0.020, 0.020), hangTop: SIMD3(0, 0, 0.055)),
        "f8e": Posture(lean: 0.12, hang: SIMD3(0, -0.025, 0.020), hangTop: SIMD3(0, -0.015, 0.020)),
        "f105d": Posture(lean: 0.12, hang: SIMD3(0.027, -0.056, 0.020)),
        "mig17f": Posture(lean: 0.18, down: -7, hangTop: SIMD3(0, -0.020, 0)),
        "mig19": Posture(lean: 0.18),
        "mig21": Posture(lean: 0.20, hangTop: SIMD3(0, -0.030, 0.050)),
    ]
}

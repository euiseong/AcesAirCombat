import simd

/// Paint scheme of one type. The fragment shader works it out per pixel, on the near and the distant mesh alike.
struct Livery {
    enum Pattern: Int {
        case plain = 0      // one finish all over
        case twoTone = 1    // upper and under color
        case graded = 2     // upper, `second` on the sides, under
        case splinter = 3   // straight-edged upper/second, mottled sides in `third`
        case blotches = 4   // large irregular areas of upper/second/third
    }

    var pattern = Pattern.plain
    var upper: Paint
    var second: Paint
    var third: Paint
    var under: Paint
    /// The under color starts where the skin normal's y drops below this.
    var edge: Float = -0.3
    /// Size of the pattern, m.
    var scale: Float = 1.6

    init(
        _ pattern: Pattern, upper: Paint, second: Paint? = nil, third: Paint? = nil, under: Paint? = nil,
        edge: Float = -0.3, scale: Float = 1.6
    ) {
        self.pattern = pattern
        self.upper = upper
        self.second = second ?? upper
        self.third = third ?? second ?? upper
        self.under = under ?? upper
        self.edge = edge
        self.scale = scale
    }

    /// Average paint for a piece of skin facing `normal`.
    func paint(normal: Float3) -> Paint {
        var paint: Paint
        switch pattern {
        case .plain: paint = upper
        case .twoTone, .blotches: paint = normal.y < edge ? under : upper
        case .graded: paint = normal.y > 0.45 ? upper : (normal.y < edge ? under : second)
        case .splinter: paint = normal.y > 0.45 ? upper : under
        }
        paint.isSkin = true
        return paint
    }
}

/// Finishes used by more than one type.
extension Paint {
    static let bareMetal = Paint(0xC2C5C8, gloss: 0.88)
    static let dullMetal = Paint(0x9A9C9E, gloss: 0.74)
    static let hotMetal = Paint(0x5E5A56, gloss: 0.72)
    static let gunMetal = Paint(0x2B2D30, gloss: 0.5)
    static let black = Paint(0x141516, gloss: 0.25)
    static let rubber = Paint(0x1B1B1C, gloss: 0.08)
    static let duct = Paint(0x101113, gloss: 0.05)
    static let cockpit = Paint(0x20241F, gloss: 0.08)
    static let steel = Paint(0x8F9294, gloss: 0.6)
    static let glass = Paint(0x5B7078, gloss: 0.95)
    static let bladeBlack = Paint(0x1A1B1C, gloss: 0.3)
}

/// A national marking or a flat patch of paint, projected onto the skin along `cross(u, v)`.
struct Mark {
    enum Kind: Int {
        case patch = 0            // rectangle in `color`
        case usStarBar = 1        // 1943-47: white star and bars, blue outline
        case usStarBarRed = 2     // from 1947: a red stripe in each bar
        case germanCross = 3      // black cross, white borders
        case japaneseDisc = 4     // red disc
        case japaneseDiscWhite = 5   // red disc with a white rim, over dark paint
        case sovietStar = 6       // red star, white and red outline
        case koreanStar = 7       // red star on a white disc, red and blue rings
        case chineseStar = 8      // red star and bars, yellow outline
        case vietnameseStar = 9   // yellow star on a red disc, red bars with yellow edges
        case soot = 10            // what the exhaust leaves on the skin behind it; `u` points aft
    }

    var kind: Kind
    var center: Float3            // builder space: x, y, station
    var u: Float3                 // half extents along the marking's right and up
    var v: Float3
    var depth: Float              // how far off the plane skin may lie, m
    var color = Paint.black
}

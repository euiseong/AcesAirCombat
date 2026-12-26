import SkyCore

/// Headline numbers for the fighter page, read from the same flight model the game flies.
struct FighterFigures {
    let topSpeed: Double     // m/s, best over all heights
    let bestAltitude: Double
    let climb: Double        // m/s at sea level
    let turn: Double         // deg/s, sustained, near the ground

    private init(_ aircraft: HistoricalAircraft) {
        func performance(_ altitude: Double) -> Performance {
            Performance(spec: aircraft.spec, altitude: altitude, mass: aircraft.testMass, boost: true)
        }
        let speeds = stride(from: 0.0, through: 12_000, by: 1_000).map { (altitude: $0, speed: performance($0).maxLevelSpeed) }
        let best = speeds.filter { $0.speed.isFinite }.max { $0.speed < $1.speed } ?? (0, 0)
        topSpeed = best.speed
        bestAltitude = best.altitude
        climb = performance(0).bestClimbRate
        turn = performance(0).bestSustainedTurn.rate
    }

    static let all: [String: FighterFigures] = Dictionary(
        uniqueKeysWithValues: (Roster.europe + Roster.pacific + Roster.korea + Roster.vietnam).map { ($0.spec.id, FighterFigures($0)) }
    )
}

extension MenuPainter {
    /// `hard`: the titles of the missions this fighter is a poor choice for.
    mutating func fighterCard(_ spec: AircraftSpec, rivals: [HistoricalAircraft], hard: [String], in area: Area) {
        guard let figures = FighterFigures.all[spec.id] else { return }
        panel(area)
        let inset = 22 * unit
        let x = area.origin.x + inset
        let width = area.extent.x - 2 * inset
        var y = area.origin.y + 36 * unit
        canvas.text(spec.name, at: SIMD2(x, y), size: 22 * unit, color: Self.ink)
        canvas.text(spec.theater.title, at: SIMD2(x + width, y), size: 13 * unit, color: accent, align: .right)
        y = canvas.paragraph(spec.character, at: SIMD2(x, y + 28 * unit), width: width, size: 14 * unit, color: Self.ink)

        // Bars compare with everything flown in the same war, both sides.
        func share(_ value: (FighterFigures) -> Double) -> Float {
            let best = rivals.compactMap { FighterFigures.all[$0.spec.id].map(value) }.max() ?? 1
            return Float(value(figures) / best)
        }
        let rows: [(String, String, Float)] = [
            (tr("최고 속도", "Top speed"), String(format: tr("%.0f km/h (고도 %.0f m)", "%.0f km/h (at %.0f m)"), figures.topSpeed * 3.6, figures.bestAltitude), share(\.topSpeed)),
            (tr("상승력", "Climb"), String(format: tr("분속 %.0f m", "%.0f m/min"), figures.climb * 60), share(\.climb)),
            (tr("선회력", "Turn"), String(format: tr("한 바퀴 %.0f초", "%.0f s full circle"), 360 / figures.turn), share(\.turn)),
        ]
        y += 14 * unit
        for (label, value, fraction) in rows {
            bar(label, value: value, fraction: fraction, at: SIMD2(x, y), width: width)
            y += 38 * unit
        }
        canvas.text(tr("무장", "Armament"), at: SIMD2(x, y), size: 13 * unit, color: Self.dim)
        y = canvas.paragraph(spec.armament, at: SIMD2(x, y + 21 * unit), width: width, size: 13.5 * unit, color: Self.ink)
        guard !hard.isEmpty else { return }
        canvas.text(tr("이 기체로 불리한 임무", "A poor match for"), at: SIMD2(x, y + 8 * unit), size: 13 * unit, color: Self.caution)
        canvas.paragraph(hard.joined(separator: ", "), at: SIMD2(x, y + 29 * unit), width: width, size: 13.5 * unit, color: Self.ink)
    }
}

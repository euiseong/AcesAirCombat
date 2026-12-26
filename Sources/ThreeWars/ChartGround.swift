import Dispatch
import simd
import SkyCore

/// Prints the ground of a theater the way a pilot's chart shows it: tinted by height, with the hills lit from the
/// north-west, and water, woods, fields, towns and roads on top.
enum ChartGround {
    /// Metres from the middle of the sheet to its edges: all of the playable country.
    static let reach = 100_000.0

    /// Ink and paper, as sRGB values.
    private enum Ink {
        static let lowland = SIMD3<Float>(0.925, 0.905, 0.820)
        /// Tints from each height upward, m.
        static let layers: [(from: Float, color: SIMD3<Float>)] = [
            (100, SIMD3(0.915, 0.875, 0.755)), (250, SIMD3(0.900, 0.830, 0.680)), (500, SIMD3(0.870, 0.770, 0.590)),
            (900, SIMD3(0.820, 0.695, 0.505)), (1_400, SIMD3(0.760, 0.615, 0.435)), (2_000, SIMD3(0.690, 0.535, 0.375)),
        ]
        static let contour = SIMD3<Float>(0.52, 0.36, 0.22)
        /// Woods and shade tint what lies below them.
        static let wood = SIMD3<Float>(0.80, 0.885, 0.76)
        static let shade = SIMD3<Float>(0.48, 0.38, 0.42)
        static let light = SIMD3<Float>(1, 0.99, 0.95)
        static let field = SIMD3<Float>(0.935, 0.925, 0.800)
        static let town = SIMD3<Float>(0.770, 0.640, 0.535)
        static let road = SIMD3<Float>(0.660, 0.440, 0.340)
        static let shallows = SIMD3<Float>(0.745, 0.855, 0.875)
        static let sea = SIMD3<Float>(0.640, 0.775, 0.835)
        static let river = SIMD3<Float>(0.540, 0.700, 0.790)
        static let shore = SIMD3<Float>(0.300, 0.450, 0.560)
        static let mud = SIMD3<Float>(0.800, 0.800, 0.735)
    }

    /// A square sheet of `side` by `side` points, north up.
    static func paint(_ terrain: any TerrainSource, side: Int) -> MapPicture {
        let bands = 64
        let pixels = [UInt8](unsafeUninitializedCapacity: side * side * 4) { buffer, count in
            nonisolated(unsafe) let out = buffer
            DispatchQueue.concurrentPerform(iterations: bands) { band in
                paint(rows: band * side / bands..<(band + 1) * side / bands, of: side, terrain, into: out)
            }
            count = side * side * 4
        }
        return MapPicture(width: side, height: side, pixels: pixels)
    }

    private static func paint(rows: Range<Int>, of side: Int, _ terrain: any TerrainSource, into out: UnsafeMutableBufferPointer<UInt8>) {
        let step = 2 * reach / Double(side)
        func place(_ index: Int) -> Double { (Double(index) + 0.5) * step - reach }

        // One point more on every side, for the slopes.
        let width = side + 2
        var ground: [Relief] = []
        ground.reserveCapacity(width * (rows.count + 2))
        for row in rows.lowerBound - 1...rows.upperBound {
            for column in -1...side { ground.append(terrain.relief(x: place(column), z: place(row))) }
        }
        for row in rows {
            for column in 0..<side {
                let index = (row - rows.lowerBound + 1) * width + column + 1
                let around = Surroundings(
                    here: ground[index], east: ground[index + 1], west: ground[index - 1],
                    south: ground[index + width], north: ground[index - width], step: step
                )
                let cover = terrain.cover(x: place(column), z: place(row), relief: around.here, slope: simd_length(around.slope))
                let color = tint(around, cover, step: Float(step))
                let bytes = SIMD3<UInt8>(clamping: SIMD3<Int32>(color * 255 + 0.5))
                let at = (row * side + column) * 4
                out[at] = bytes.x
                out[at + 1] = bytes.y
                out[at + 2] = bytes.z
                out[at + 3] = 255
            }
        }
    }

    private struct Surroundings {
        let here: Relief
        let slope: SIMD2<Double>        // rise over run, to the east and to the south
        let deepening: SIMD2<Double>    // of the water, m from one point to the next

        init(here: Relief, east: Relief, west: Relief, south: Relief, north: Relief, step: Double) {
            self.here = here
            slope = SIMD2(east.height - west.height, south.height - north.height) / (2 * step)
            deepening = SIMD2(east.depth - west.depth, south.depth - north.depth) / 2
        }
    }

    @inline(__always)
    private static func blend(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ share: Float) -> SIMD3<Float> { a + (b - a) * share.clamped(0, 1) }

    @inline(__always)
    private static func tint(_ around: Surroundings, _ cover: GroundCover, step: Float) -> SIMD3<Float> {
        let here = around.here, depth = Float(here.depth), height = Float(here.height)
        // Points of the picture from here to the water's edge, positive on the water. Lines drawn by it come out smooth.
        let edge = depth / Float(max(simd_length(around.deepening), 0.02))
        // Rivers are drawn a little wider than they are, as on any map.
        let wet = (edge + (here.fresh > 0.5 ? 0.9 : 0.5)).clamped(0, 1)

        var color = Ink.lowland
        if wet < 1 {
            let slope = SIMD2<Float>(around.slope)
            let rise = simd_length(slope) * step + 0.01    // m from one point to the next
            var line: Float = 0
            for layer in Ink.layers {
                let past = (height - layer.from) / rise
                color = blend(color, layer.color, past + 0.5)
                line = max(line, 1 - abs(past))
            }
            color = blend(color, Ink.field, (Float(cover.farm) - 0.5) * 2 * (1 - height / 400))
            color = blend(color, color * Ink.wood, (Float(cover.forest) - 0.42) * 6)
            color = blend(color, Ink.contour, line * 0.3 * min(1, 40 / rise))
            // The square root helps gentle country more than steep country.
            let toLight = (slope.x + slope.y) * 2.6
            let light = toLight / (1 + abs(toLight)).squareRoot() * 0.36
            color = light > 0 ? blend(color, Ink.light, light * 0.5) : blend(color, color * Ink.shade, -light * 0.8)
            // What the tide leaves bare.
            if here.fresh < 0.5, depth > -0.7, height < 0.8 { color = blend(color, Ink.mud, 0.8) }
            color = blend(color, Ink.road, (1 - Float(cover.road) / step) * 0.6)
            color = blend(color, Ink.town, (Float(cover.town) - 0.35) * 5)
        }
        let water = here.fresh > 0.5 ? Ink.river : blend(Ink.shallows, Ink.sea, depth / 25)
        color = blend(color, water, wet)
        // The banks of a river would run together into one dark band.
        return here.fresh > 0.5 ? color : blend(color, Ink.shore, (1 - abs(edge) / 1.1) * 0.75)
    }
}

import Foundation
import Metal
import simd

/// One finished cockpit on the GPU.
final class CockpitModel {
    enum Layer: Int, CaseIterable { case solid, decals, glass, shade }

    let id: String
    let vertices: MTLBuffer
    let vertexCount: Int
    let baked: MTLBuffer            // light per vertex, see CockpitBaker
    let atlasTexture: MTLTexture
    private(set) var surround: MTLTexture?
    let atlas: CockpitAtlas
    let movers: [CockpitBuilder.Mover]
    let sight: Gunsight?
    let night: NightLight
    let lamps: [Float3]
    /// A sphere round everything that casts shadows.
    let middle: Float3
    let reach: Float
    private let indices: MTLBuffer
    private let ranges: [Range<Int>]
    private let runs: [[Run]]

    /// Neighbouring triangles that are drawn or left out together.
    private struct Run {
        static let longest = 768 * 3

        var range: Range<Int>
        var middle: Float3
        var reach: Float        // endless when they move

        init(_ range: Range<Int>, _ triangles: [UInt32], _ corners: [CockpitVertex]) {
            var low = Float3(repeating: .infinity), high = -low, moves = false
            for i in range {
                let corner = corners[Int(triangles[i])]
                low = simd_min(low, corner.position)
                high = simd_max(high, corner.position)
                moves = moves || corner.tags & 0xFFFF != 0
            }
            self.range = range
            middle = (low + high) / 2
            reach = moves ? .infinity : simd_length(high - low) / 2
        }
    }

    init(_ id: String, _ builder: CockpitBuilder, baker: CockpitBaker) throws {
        self.id = id
        let layers = [builder.solid, builder.decals, builder.glass, builder.shade]
        var corners: [CockpitVertex] = [], triangles: [UInt32] = [], ranges: [Range<Int>] = []
        for mesh in layers {
            let base = UInt32(corners.count)
            ranges.append(triangles.count..<triangles.count + mesh.indices.count)
            corners += mesh.vertices
            triangles += mesh.indices.map { $0 + base }
        }
        self.ranges = ranges
        runs = ranges.map { layer in
            stride(from: layer.lowerBound, to: layer.upperBound, by: Run.longest).map { Run($0..<min($0 + Run.longest, layer.upperBound), triangles, corners) }
        }
        vertexCount = corners.count
        var low = Float3(repeating: .infinity), high = -low
        for vertex in corners {
            low = simd_min(low, vertex.position)
            high = simd_max(high, vertex.position)
        }
        middle = (low + high) / 2
        reach = simd_length(high - low) / 2 + 0.02
        let device = baker.device
        guard let vertices = device.makeBuffer(bytes: corners, length: corners.count * MemoryLayout<CockpitVertex>.stride, options: .storageModeShared),
              let indices = device.makeBuffer(bytes: triangles, length: triangles.count * 4, options: .storageModeShared),
              let baked = device.makeBuffer(length: corners.count * 16, options: .storageModePrivate)
        else { throw RenderError.resourceCreationFailed }
        vertices.label = "Cockpit \(id)"
        (self.vertices, self.indices, self.baked) = (vertices, indices, baked)
        (atlas, movers, sight, night, lamps) = (builder.atlas, builder.movers, builder.sight, builder.night, builder.lamps)
        atlasTexture = try baker.paint(builder.atlas)
        surround = try baker.bake(self)
    }

    func draw(_ layer: Layer, _ encoder: MTLRenderCommandEncoder, copies: Int = 1) {
        draw(ranges[layer.rawValue], encoder, copies: copies)
    }

    /// Leaves out what lies outside the picture.
    func draw(_ layer: Layer, _ encoder: MTLRenderCommandEncoder, seenBy clip: simd_float4x4) {
        let rows = clip.transpose
        let sides = [rows[3] + rows[0], rows[3] - rows[0], rows[3] + rows[1], rows[3] - rows[1]].map { $0 / simd_length(SIMD3($0.x, $0.y, $0.z)) }
        var waiting = 0..<0
        for run in runs[layer.rawValue] where sides.allSatisfy({ simd_dot($0, SIMD4(run.middle, 1)) > -run.reach }) {
            if waiting.upperBound != run.range.lowerBound {
                draw(waiting, encoder)
                waiting = run.range
            } else {
                waiting = waiting.lowerBound..<run.range.upperBound
            }
        }
        draw(waiting, encoder)
    }

    private func draw(_ range: Range<Int>, _ encoder: MTLRenderCommandEncoder, copies: Int = 1) {
        guard !range.isEmpty else { return }
        encoder.drawIndexedPrimitives(type: .triangle, indexCount: range.count, indexType: .uint32, indexBuffer: indices, indexBufferOffset: range.lowerBound * 4, instanceCount: copies)
    }
}

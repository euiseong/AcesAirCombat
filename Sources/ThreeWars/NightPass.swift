import Metal

/// Darkens everything drawn before it. Fire, tracers and the panel come after it and stay bright; the inside of the
/// cockpit, which is drawn first, has lamps of its own and lies nearer than this.
final class NightPass: ScenePass {
    private let pipeline: MTLRenderPipelineState
    private let depth: MTLDepthStencilState

    init(device: MTLDevice) throws {
        pipeline = try device.makeScenePipeline(
            label: "Night", source: Self.shaders, vertex: "nightVertex", fragment: "nightFragment", blended: true
        )
        depth = try device.makeDepthState(compare: .greaterEqual, writes: false)
    }

    func draw(_ frame: SceneFrame, view: ViewConstants, encoder: MTLRenderCommandEncoder) {
        guard frame.darkness > 0.01 else { return }
        var darkness = Float(frame.darkness)
        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(depth)
        encoder.setFragmentBytes(&darkness, length: MemoryLayout<Float>.size, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }

    private static let shaders = """
    vertex float4 nightVertex(uint id [[vertex_id]]) {
        return float4(id == 1 ? 3.0 : -1.0, id == 2 ? 3.0 : -1.0, 0.85, 1.0);
    }

    fragment float4 nightFragment(constant float &darkness [[buffer(0)]]) {
        float cover = 0.935 * darkness;
        return float4(float3(0.0012, 0.0020, 0.0042) * darkness, cover);
    }
    """
}

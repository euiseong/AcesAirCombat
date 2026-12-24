import Metal

/// Sky and sun, drawn behind everything else, wherever the cockpit leaves a view. Below the horizon it continues the
/// haze past the last of the ground.
final class SkyPass: ScenePass {
    private let pipeline: MTLRenderPipelineState
    private let depth: MTLDepthStencilState

    init(device: MTLDevice) throws {
        pipeline = try device.makeScenePipeline(label: "Sky", source: Shaders.sky, vertex: "skyVertex", fragment: "skyFragment")
        depth = try device.makeDepthState(compare: .greaterEqual, writes: false)
    }

    func draw(_ frame: SceneFrame, view: ViewConstants, encoder: MTLRenderCommandEncoder) {
        var view = view
        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(depth)
        encoder.setFragmentBytes(&view, length: MemoryLayout<ViewConstants>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }
}

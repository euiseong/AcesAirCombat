import Metal
import simd
import SkyCore

/// A drag chute behind a landing aircraft.
struct DragChute {
    var attachment: Vec3
    var direction: Vec3         // unit vector from the aircraft to the canopy
    var radius: Double          // m
    var opening: Double         // 0 just thrown out ... 1 full
}

extension DragChute {
    init?(behind craft: Combatant, position: Vec3, attitude: Quat, time: Double) {
        guard let gear = craft.flight.undercarriage, gear.chute > 0, let area = gear.plan.chuteDragArea else { return nil }
        attachment = position + attitude.act(Vec3(0, 0.1, craft.spec.length - craft.spec.noseStation - 0.3))
        let speed = simd_length(craft.velocity)
        let astern = speed > 1 ? craft.velocity / -speed : attitude.act(-BodyAxis.forward)
        // It rides a little above the wake, and never quite still.
        direction = simd_normalize(astern + attitude.act(BodyAxis.right) * sin(time * 3.1) * 0.03 + Vec3(0, 0.05 + sin(time * 4.3) * 0.02, 0))
        radius = (area / 0.55 / .pi).squareRoot()
        opening = gear.chute
    }
}

/// Draws the chutes: a ribbed canopy with a hole in the middle, and its lines.
final class ChutePass: ScenePass {
    /// Must match Chute in the shader below.
    private struct Chute {
        var attachment: SIMD4<Float>    // relative to the camera; w is the radius
        var direction: SIMD4<Float>     // w is the opening
    }

    private static let gores = 24, rings = 7, lines = 12

    private let canopy: MTLRenderPipelineState
    private let cord: MTLRenderPipelineState
    private let depth: MTLDepthStencilState

    init(device: MTLDevice) throws {
        canopy = try device.makeScenePipeline(label: "Drag chute", source: Self.shaders, vertex: "canopyVertex", fragment: "canopyFragment")
        cord = try device.makeScenePipeline(label: "Chute lines", source: Self.shaders, vertex: "cordVertex", fragment: "cordFragment")
        depth = try device.makeDepthState(compare: .greaterEqual, writes: true)
    }

    func draw(_ frame: SceneFrame, view: ViewConstants, encoder: MTLRenderCommandEncoder) {
        guard !frame.chutes.isEmpty else { return }
        var view = view
        encoder.setDepthStencilState(depth)
        encoder.setCullMode(.none)
        encoder.setVertexBytes(&view, length: MemoryLayout<ViewConstants>.stride, index: 0)
        encoder.setFragmentBytes(&view, length: MemoryLayout<ViewConstants>.stride, index: 0)
        for chute in frame.chutes {
            var chute = Chute(attachment: SIMD4(SIMD3<Float>(chute.attachment - frame.camera.position), Float(chute.radius)),
                              direction: SIMD4(SIMD3<Float>(chute.direction), Float(chute.opening)))
            encoder.setVertexBytes(&chute, length: MemoryLayout<Chute>.stride, index: 1)
            encoder.setRenderPipelineState(canopy)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: Self.gores * Self.rings * 6)
            encoder.setRenderPipelineState(cord)
            encoder.drawPrimitives(type: .line, vertexStart: 0, vertexCount: Self.lines * 2)
        }
    }

    private static let shaders = """
    struct Chute { float4 attachment; float4 direction; };

    struct CanopyVertex {
        float4 position [[position]];
        float3 offset;
        float3 normal;
        float2 place;      // round the canopy in gores, and from the middle to the skirt
    };

    // `around` is in radians, `out` 0 in the middle ... 1 at the skirt.
    static float3 canopyPoint(constant Chute &chute, float around, float out, thread float3 &normal) {
        float3 back = chute.direction.xyz;
        float3 side = normalize(cross(back, float3(0, 1, 0)));
        float3 top = cross(side, back);
        float open = chute.direction.w, radius = chute.attachment.w * (0.12 + 0.88 * open);
        float3 round = side * cos(around) + top * sin(around);
        float bend = out * 1.45;
        // The skirt lies four radii behind the aircraft and the crown bulges out beyond it.
        float length = chute.attachment.w * (4.0 - 1.2 * (1.0 - open));
        normal = normalize(round * sin(bend) + back * cos(bend) * 1.3);
        return chute.attachment.xyz + back * (length + radius * 0.75 * cos(bend)) + round * radius * sin(bend);
    }

    vertex CanopyVertex canopyVertex(uint id [[vertex_id]], constant ViewConstants &view [[buffer(0)]], constant Chute &chute [[buffer(1)]]) {
        const uint gores = 24, rings = 7;
        uint cell = id / 6, corner = id % 6;
        uint2 step = corner == 0 ? uint2(0, 0) : corner == 1 || corner == 3 ? uint2(1, 0) : corner == 2 || corner == 5 ? uint2(0, 1) : uint2(1, 1);
        float gore = float(cell % gores + step.x);
        float out = mix(0.10, 1.0, float(cell / gores + step.y) / float(rings));
        CanopyVertex result;
        result.offset = canopyPoint(chute, gore / float(gores) * 2.0 * M_PI_F, out, result.normal);
        result.position = view.viewProjection * float4(result.offset, 1.0);
        result.place = float2(gore, out);
        return result;
    }

    fragment float4 canopyFragment(CanopyVertex in [[stage_in]], constant ViewConstants &view [[buffer(0)]]) {
        // Ribbons with gaps between them.
        float ribbon = fract(in.place.y * 9.0);
        if (ribbon < 0.13 && in.place.y > 0.2) discard_fragment();
        float seam = smoothstep(0.0, 0.10, 0.5 - abs(fract(in.place.x) - 0.5));
        float3 normal = normalize(in.normal);
        float toSun = dot(normal, view.sun.xyz);
        bool isInside = dot(normal, in.offset) > 0.0;
        // Thin cloth: the sun shines through, more weakly.
        float light = isInside ? 0.42 + 0.30 * max(toSun, 0.0) + 0.10 * max(-toSun, 0.0) : 0.45 + 0.60 * max(toSun, 0.0) + 0.20 * max(-toSun, 0.0);
        float3 cloth = float3(0.80, 0.78, 0.71) * mix(0.72, 1.0, seam);
        return float4(applyHaze(cloth * light, in.offset, view), 1.0);
    }

    struct CordVertex {
        float4 position [[position]];
        float3 offset;
    };

    vertex CordVertex cordVertex(uint id [[vertex_id]], constant ViewConstants &view [[buffer(0)]], constant Chute &chute [[buffer(1)]]) {
        float3 normal;
        float3 skirt = canopyPoint(chute, float(id / 2) / 12.0 * 2.0 * M_PI_F, 1.0, normal);
        CordVertex out;
        out.offset = (id & 1) ? skirt : chute.attachment.xyz;
        out.position = view.viewProjection * float4(out.offset, 1.0);
        return out;
    }

    fragment float4 cordFragment(CordVertex in [[stage_in]], constant ViewConstants &view [[buffer(0)]]) {
        return float4(applyHaze(float3(0.22, 0.21, 0.19), in.offset, view), 1.0);
    }
    """
}

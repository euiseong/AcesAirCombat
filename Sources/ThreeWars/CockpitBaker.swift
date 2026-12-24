import Foundation
import Metal
import simd

/// Work done once per cockpit: the printed pictures, how much sky each corner sees, and the cockpit as its own
/// glasses reflect it.
final class CockpitBaker {
    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let occluder: MTLRenderPipelineState
    private let mirror: MTLRenderPipelineState
    private let gather: MTLComputePipelineState
    private let depth: MTLDepthStencilState
    /// Blotches, broad patches, wrinkles and fine grain; and the slopes of crackle paint and of leather.
    let grain: MTLTexture
    let relief: MTLTexture

    private static let looks = 32       // directions in one batch
    private static let batches = 4
    private static let side = 512

    /// Matches Gathering in CockpitShaders.
    private struct Gathering {
        var vertices: UInt32
        var looks: UInt32
        var isFirst: UInt32
        var isLast: UInt32
    }

    init(device: MTLDevice, queue: MTLCommandQueue, library: MTLLibrary) throws {
        self.device = device
        self.queue = queue
        func pipeline(_ label: String, _ vertex: String, _ fragment: String?) throws -> MTLRenderPipelineState {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.label = label
            descriptor.vertexFunction = library.makeFunction(name: vertex)
            descriptor.fragmentFunction = fragment.flatMap(library.makeFunction)
            descriptor.inputPrimitiveTopology = .triangle
            descriptor.depthAttachmentPixelFormat = .depth32Float
            if fragment != nil { descriptor.colorAttachments[0].pixelFormat = .rgba16Float }
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }
        occluder = try pipeline("Cockpit occluder", "occluderVertex", nil)
        mirror = try pipeline("Cockpit surround", "surroundVertex", "surroundFragment")
        guard let kernel = library.makeFunction(name: "gatherSky") else { throw RenderError.missingShader("gatherSky") }
        gather = try device.makeComputePipelineState(function: kernel)
        depth = try device.makeDepthState(compare: .less, writes: true)
        grain = try Self.upload(CockpitGrain.values(), device, queue)
        relief = try Self.upload(CockpitGrain.slopes(), device, queue)
    }

    private static func upload(_ pixels: [UInt8], _ device: MTLDevice, _ queue: MTLCommandQueue) throws -> MTLTexture {
        let side = CockpitGrain.side
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: side, height: side, mipmapped: true)
        guard let texture = device.makeTexture(descriptor: descriptor), let buffer = queue.makeCommandBuffer(), let blit = buffer.makeBlitCommandEncoder()
        else { throw RenderError.resourceCreationFailed }
        texture.replace(region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, withBytes: pixels, bytesPerRow: side * 4)
        blit.generateMipmaps(for: texture)
        blit.endEncoding()
        buffer.commit()
        return texture
    }

    // MARK: Pictures

    func paint(_ atlas: CockpitAtlas) throws -> MTLTexture {
        let width = CockpitAtlas.width, height = atlas.height
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: width, height: height, mipmapped: true)
        descriptor.mipmapLevelCount = 5     // beyond that, neighbours would run into each other
        descriptor.storageMode = .private
        guard let pixels = device.makeBuffer(length: width * height * 4, options: .storageModeShared), let texture = device.makeTexture(descriptor: descriptor),
              let buffer = queue.makeCommandBuffer(), let blit = buffer.makeBlitCommandEncoder()
        else { throw RenderError.resourceCreationFailed }
        texture.label = "Cockpit pictures"
        atlas.paint(into: pixels.contents())
        blit.copy(from: pixels, sourceOffset: 0, sourceBytesPerRow: width * 4, sourceBytesPerImage: width * height * 4, sourceSize: MTLSize(width: width, height: height, depth: 1),
                  to: texture, destinationSlice: 0, destinationLevel: 0, destinationOrigin: MTLOrigin())
        blit.generateMipmaps(for: texture)
        blit.endEncoding()
        buffer.commit()
        return texture
    }

    // MARK: Light

    /// Looks at the cockpit from many sides and notes for each corner from which of them it can be seen. Then takes
    /// the picture for reflections, which it returns.
    func bake(_ model: CockpitModel) throws -> MTLTexture {
        let shallow = MTLTextureDescriptor()
        shallow.textureType = .type2DArray
        shallow.pixelFormat = .depth32Float
        shallow.width = Self.side
        shallow.height = Self.side
        shallow.arrayLength = Self.looks
        shallow.usage = [.renderTarget, .shaderRead]
        shallow.storageMode = .private
        guard let depths = device.makeTexture(descriptor: shallow), let buffer = queue.makeCommandBuffer() else { throw RenderError.resourceCreationFailed }

        let count = Self.looks * Self.batches
        for batch in 0..<Self.batches {
            var ways: [SIMD4<Float>] = [], looks: [simd_float4x4] = []
            for i in 0..<Self.looks {
                // Evenly over the sphere, and each batch over all of it.
                let n = Float(i * Self.batches + batch) + 0.5, y = 1 - 2 * n / Float(count), a = n * 2.399963
                let r = max(1 - y * y, 0).squareRoot(), way = Float3(cos(a) * r, y, sin(a) * r)
                ways.append(SIMD4(way, 4 / Float(count)))
                looks.append(Self.look(against: way, model.middle, model.reach))
            }
            let pass = MTLRenderPassDescriptor()
            pass.depthAttachment.texture = depths
            pass.depthAttachment.loadAction = .clear
            pass.depthAttachment.clearDepth = 1
            pass.depthAttachment.storeAction = .store
            pass.renderTargetArrayLength = Self.looks
            guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { throw RenderError.resourceCreationFailed }
            encoder.setRenderPipelineState(occluder)
            encoder.setDepthStencilState(depth)
            encoder.setVertexBuffer(model.vertices, offset: 0, index: 0)
            encoder.setVertexBytes(looks, length: looks.count * MemoryLayout<simd_float4x4>.stride, index: 1)
            model.draw(.solid, encoder, copies: Self.looks)
            model.draw(.shade, encoder, copies: Self.looks)
            encoder.endEncoding()

            guard let compute = buffer.makeComputeCommandEncoder() else { throw RenderError.resourceCreationFailed }
            var gathering = Gathering(vertices: UInt32(model.vertexCount), looks: UInt32(Self.looks), isFirst: batch == 0 ? 1 : 0, isLast: batch == Self.batches - 1 ? 1 : 0)
            compute.setComputePipelineState(gather)
            compute.setBuffer(model.vertices, offset: 0, index: 0)
            compute.setBytes(looks, length: looks.count * MemoryLayout<simd_float4x4>.stride, index: 1)
            compute.setBytes(ways, length: ways.count * 16, index: 2)
            compute.setBytes(&gathering, length: MemoryLayout<Gathering>.stride, index: 3)
            compute.setBuffer(model.baked, offset: 0, index: 4)
            compute.setTexture(depths, index: 0)
            compute.dispatchThreads(MTLSize(width: model.vertexCount, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: gather.threadExecutionWidth, height: 1, depth: 1))
            compute.endEncoding()
        }
        let surround = try reflect(model, buffer)
        buffer.commit()
        buffer.waitUntilCompleted()
        return surround
    }

    /// Seen from far away in the direction `way`: what is nearest hides the rest.
    private static func look(against way: Float3, _ middle: Float3, _ reach: Float) -> simd_float4x4 {
        let side = simd_normalize(simd_cross(abs(way.y) < 0.9 ? Float3(0, 1, 0) : Float3(1, 0, 0), way)), rise = simd_cross(way, side)
        func row(_ v: Float3, _ scale: Float, _ shift: Float) -> SIMD4<Float> { SIMD4(v * scale, shift - simd_dot(v, middle) * scale) }
        return simd_float4x4(rows: [row(side, 1 / reach, 0), row(rise, 1 / reach, 0), row(way, -0.5 / reach, 0.5), SIMD4(0, 0, 0, 1)])
    }

    private func reflect(_ model: CockpitModel, _ buffer: MTLCommandBuffer) throws -> MTLTexture {
        let side = 128
        let picture = MTLTextureDescriptor.textureCubeDescriptor(pixelFormat: .rgba16Float, size: side, mipmapped: true)
        picture.usage = [.renderTarget, .shaderRead]
        picture.storageMode = .private
        let shallow = MTLTextureDescriptor.textureCubeDescriptor(pixelFormat: .depth32Float, size: side, mipmapped: false)
        shallow.usage = .renderTarget
        shallow.storageMode = .private
        guard let cube = device.makeTexture(descriptor: picture), let depths = device.makeTexture(descriptor: shallow) else { throw RenderError.resourceCreationFailed }

        // Between the panel and the pilot. Faces in Metal's order, each with its own right, up and ahead.
        let from = Float3(0, -0.20, -0.42)
        let faces: [(Float3, Float3, Float3)] = [
            (Float3(0, 0, -1), Float3(0, 1, 0), Float3(1, 0, 0)), (Float3(0, 0, 1), Float3(0, 1, 0), Float3(-1, 0, 0)),
            (Float3(1, 0, 0), Float3(0, 0, -1), Float3(0, 1, 0)), (Float3(1, 0, 0), Float3(0, 0, 1), Float3(0, -1, 0)),
            (Float3(1, 0, 0), Float3(0, 1, 0), Float3(0, 0, 1)), (Float3(-1, 0, 0), Float3(0, 1, 0), Float3(0, 0, -1)),
        ]
        let looks = faces.map { right, up, ahead -> simd_float4x4 in
            func row(_ v: Float3) -> SIMD4<Float> { SIMD4(v, -simd_dot(v, from)) }
            return simd_float4x4(rows: [row(right), row(up), row(ahead) - SIMD4(0, 0, 0, 0.03), row(ahead)])
        }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = cube
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = depths
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.storeAction = .dontCare
        pass.renderTargetArrayLength = 6
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { throw RenderError.resourceCreationFailed }
        encoder.setRenderPipelineState(mirror)
        encoder.setDepthStencilState(depth)
        encoder.setVertexBuffer(model.vertices, offset: 0, index: 0)
        encoder.setVertexBytes(looks, length: looks.count * MemoryLayout<simd_float4x4>.stride, index: 1)
        encoder.setVertexBuffer(model.baked, offset: 0, index: 2)
        model.draw(.solid, encoder, copies: 6)
        encoder.endEncoding()
        guard let blit = buffer.makeBlitCommandEncoder() else { throw RenderError.resourceCreationFailed }
        blit.generateMipmaps(for: cube)
        blit.endEncoding()
        return cube
    }
}

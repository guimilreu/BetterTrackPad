import Metal
import QuartzCore

/// A moldura preta da tela é um campo de distância: o que nasce perto dela se funde a ela, como líquido.
final class Renderer {
    // Compilado ao abrir: assim o projeto não depende do Metal Toolchain, que o Xcode baixa à parte.
    private static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Frame { float2 size; float scale, melt, solid, count; };
    struct Blob { float4 box, shape; };
    struct Shape { float4 box, style, color; };
    struct Fragment { float4 position [[position]]; float2 local; float2 half_; float4 style; float4 color; };

    float roundedBox(float2 p, float2 b, float r) {
        float2 d = abs(p) - b + r;
        return min(max(d.x, d.y), 0.0) + length(max(d, 0.0)) - r;
    }
    float smoothMin(float a, float b, float k) {
        float h = max(k - abs(a - b), 0.0) / k;
        return min(a, b) - h * h * k * 0.25;
    }
    float4 place(float2 p, constant Frame &f) { return float4(p.x / f.size.x * 2 - 1, 1 - p.y / f.size.y * 2, 0, 1); }

    vertex float4 screen(uint i [[vertex_id]]) { return float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0, 1); }

    fragment float4 liquid(float4 position [[position]], constant Frame &f [[buffer(0)]], constant Blob *blobs [[buffer(1)]]) {
        float2 p = position.xy / f.scale;
        float frame = -roundedBox(p - f.size * 0.5, f.size * 0.5, 0), shape = 1e4;
        for (int i = 0; i < int(f.count); i++) shape = smoothMin(shape, roundedBox(p - blobs[i].box.xy, blobs[i].box.zw, blobs[i].shape.x), blobs[i].shape.y);
        float d = smoothMin(frame, shape, f.melt), near = smoothstep(70.0, 0.0, shape);
        float a = 1 - smoothstep(-0.7 / f.scale, 0.7 / f.scale, d);
        float3 rim = float3(0.25, 0.28, 0.34) * smoothstep(-2.6, -0.2, d) * near;
        float shadow = 0.30 * exp(-max(d, 0.0) / 11.0) * near;
        // Longe das formas, a moldura some: a tela de verdade já tem a dela.
        a *= smoothstep(0.0, 0.02, near);
        return float4(rim * a, a * f.solid + shadow * (1 - a));
    }

    vertex Fragment shapeVertex(uint v [[vertex_id]], uint i [[instance_id]], constant Frame &f [[buffer(0)]], constant Shape *shapes [[buffer(1)]]) {
        constant Shape &s = shapes[i];
        float2 corner = float2(v & 1 ? 1 : -1, v & 2 ? 1 : -1), local = corner * (s.box.zw + s.style.y + 1);
        return { place(s.box.xy + local, f), local, s.box.zw, s.style, s.color };
    }
    fragment float4 shapeFragment(Fragment in [[stage_in]], constant Frame &f [[buffer(0)]]) {
        float d = roundedBox(in.local, in.half_, in.style.x);
        if (in.style.y > 0) d = abs(d) - in.style.y * 0.5;
        return in.color * (1 - smoothstep(-0.6 / f.scale, 0.6 / f.scale, d));
    }

    struct Stamp { float4 position [[position]]; float2 uv; float4 color; };
    vertex Stamp stampVertex(uint v [[vertex_id]], constant Frame &f [[buffer(0)]], constant float4 *data [[buffer(1)]]) {
        float2 corner = float2(v & 1 ? 1 : -1, v & 2 ? 1 : -1);
        return { place(data[0].xy + corner * data[0].zw, f), corner * 0.5 + 0.5, data[1] };
    }
    fragment float4 stampFragment(Stamp in [[stage_in]], texture2d<float> image [[texture(0)]]) {
        constexpr sampler smooth(filter::linear, address::clamp_to_edge);
        return image.sample(smooth, in.uv) * in.color;
    }
    """

    private struct Frame { var size: SIMD2<Float>; var scale, melt, solid, count: Float }

    let device: any MTLDevice
    let sprites: Sprites
    static let format = MTLPixelFormat.bgra8Unorm
    private let queue: any MTLCommandQueue
    private let liquid, shapes, stamps: any MTLRenderPipelineState

    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: Self.source, options: nil) else { return nil }
        func pipeline(_ vertex: String, _ fragment: String) -> (any MTLRenderPipelineState)? {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: vertex)
            descriptor.fragmentFunction = library.makeFunction(name: fragment)
            let target = descriptor.colorAttachments[0]!
            target.pixelFormat = Self.format
            target.isBlendingEnabled = true
            (target.sourceRGBBlendFactor, target.sourceAlphaBlendFactor) = (.one, .one)
            (target.destinationRGBBlendFactor, target.destinationAlphaBlendFactor) = (.oneMinusSourceAlpha, .oneMinusSourceAlpha)
            return try? device.makeRenderPipelineState(descriptor: descriptor)
        }
        guard let liquid = pipeline("screen", "liquid"), let shapes = pipeline("shapeVertex", "shapeFragment"), let stamps = pipeline("stampVertex", "stampFragment") else { return nil }
        (self.device, self.queue, self.liquid, self.shapes, self.stamps) = (device, queue, liquid, shapes, stamps)
        sprites = Sprites(device: device)
    }

    /// A parte da tela que o líquido e a sombra dele podem alcançar.
    private func reach(_ canvas: Canvas, _ texture: any MTLTexture) -> MTLScissorRect? {
        guard let first = canvas.blobs.first else { return nil }
        let bounds = canvas.blobs.dropFirst().reduce((first.box.x - first.box.z, first.box.y - first.box.w, first.box.x + first.box.z, first.box.y + first.box.w)) {
            (min($0.0, $1.box.x - $1.box.z), min($0.1, $1.box.y - $1.box.w), max($0.2, $1.box.x + $1.box.z), max($0.3, $1.box.y + $1.box.w))
        }
        let margin: Float = 74, scale = Float(sprites.scale)
        let x0 = max(0, Int((bounds.0 - margin) * scale)), y0 = max(0, Int((bounds.1 - margin) * scale))
        let x1 = min(texture.width, Int((bounds.2 + margin) * scale)), y1 = min(texture.height, Int((bounds.3 + margin) * scale))
        return x1 > x0 && y1 > y0 ? MTLScissorRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0) : nil
    }

    func draw(_ canvas: Canvas, to texture: any MTLTexture, background: MTLClearColor = MTLClearColor(), then finish: (any MTLCommandBuffer) -> Void) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = background
        guard let buffer = queue.makeCommandBuffer(), let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        var frame = Frame(size: SIMD2(Float(canvas.width), Float(canvas.height)), scale: Float(sprites.scale), melt: Float(canvas.melt), solid: Float(canvas.solid), count: Float(canvas.blobs.count))
        encoder.setVertexBytes(&frame, length: MemoryLayout<Frame>.stride, index: 0)
        encoder.setFragmentBytes(&frame, length: MemoryLayout<Frame>.stride, index: 0)

        if let area = reach(canvas, texture) {
            encoder.setRenderPipelineState(liquid)
            encoder.setScissorRect(area)
            encoder.setFragmentBytes(canvas.blobs, length: canvas.blobs.count * MemoryLayout<Canvas.Blob>.stride, index: 1)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.setScissorRect(MTLScissorRect(x: 0, y: 0, width: texture.width, height: texture.height))
        }
        if !canvas.shapes.isEmpty, let data = device.makeBuffer(bytes: canvas.shapes, length: canvas.shapes.count * MemoryLayout<Canvas.Shape>.stride) {
            encoder.setRenderPipelineState(shapes)
            encoder.setVertexBuffer(data, offset: 0, index: 1)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: canvas.shapes.count)
        }
        encoder.setRenderPipelineState(stamps)
        for stamp in canvas.stamps {
            var data = (stamp.box, stamp.color)
            encoder.setVertexBytes(&data, length: 32, index: 1)
            encoder.setFragmentTexture(stamp.sprite.texture, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }
        encoder.endEncoding()
        finish(buffer)
        buffer.commit()
    }
}

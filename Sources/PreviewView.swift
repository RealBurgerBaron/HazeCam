import MetalKit
import CoreImage

/// Shows the filtered live picture.
final class PreviewView: MTKView, MTKViewDelegate {
    private let queue: MTLCommandQueue?
    private let ci: CIContext?
    private var image: CIImage?
    private var done: (() -> Void)?
    private let space = CGColorSpaceCreateDeviceRGB()

    init() {
        let d = MTLCreateSystemDefaultDevice()
        let q = d?.makeCommandQueue()
        queue = q
        ci = q.map { CIContext(mtlCommandQueue: $0, options: Look.options) }
        super.init(frame: .zero, device: d)
        framebufferOnly = false
        isPaused = true
        enableSetNeedsDisplay = false
        autoResizeDrawable = false
        drawableSize = CGSize(width: 720, height: 960)
        delegate = self
        backgroundColor = .black
        (layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// `done` runs once the GPU has finished, so frames never pile up.
    func show(_ i: CIImage, done: @escaping () -> Void) {
        image = i
        self.done = done
        draw()
        if let d = self.done {
            self.done = nil
            d()
        }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let i = image, let ci = ci, let drawable = currentDrawable,
              let buffer = queue?.makeCommandBuffer() else { return }
        let size = drawableSize
        let k = max(size.width / i.extent.width, size.height / i.extent.height)
        let fitted = i.transformed(by: CGAffineTransform(scaleX: k, y: k))
        ci.render(fitted, to: drawable.texture, commandBuffer: buffer,
                  bounds: CGRect(origin: .zero, size: size), colorSpace: space)
        let d = done
        done = nil
        buffer.addCompletedHandler { _ in d?() }
        buffer.present(drawable)
        buffer.commit()
    }
}

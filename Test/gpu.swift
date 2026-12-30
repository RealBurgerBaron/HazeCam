import CoreImage
import Foundation
import ImageIO
import Metal

// Does this Mac have a graphics chip, and does the live picture's way of drawing (Look on a Metal texture) give a picture?
guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue() else { print("no Metal device here, so no live picture in the simulator either"); exit(0) }
print("Metal device:", d.name)
let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL, nil)!
let picture = CIImage(cgImage: CGImageSourceCreateImageAtIndex(source, 0, nil)!)
let ci = CIContext(mtlCommandQueue: q, options: Look.options)
let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 540, height: 720, mipmapped: false)
t.usage = [.shaderRead, .shaderWrite, .renderTarget]; t.storageMode = .shared
for look in Look.all {
    let texture = d.makeTexture(descriptor: t)!, buffer = q.makeCommandBuffer()!
    let i = look.apply(to: picture), k = max(540 / i.extent.width, 720 / i.extent.height)
    ci.render(i.transformed(by: CGAffineTransform(scaleX: k, y: k)), to: texture, commandBuffer: buffer, bounds: CGRect(x: 0, y: 0, width: 540, height: 720), colorSpace: CGColorSpaceCreateDeviceRGB())
    buffer.commit(); buffer.waitUntilCompleted()
    var px = [UInt8](repeating: 0, count: 540 * 720 * 4)
    texture.getBytes(&px, bytesPerRow: 540 * 4, from: MTLRegionMake2D(0, 0, 540, 720), mipmapLevel: 0)
    var sum = 0, n = 0
    for o in stride(from: 1, to: px.count, by: 4 * 97) { sum += Int(px[o]); n += 1 }
    print(sum / n > 8 ? "ok " : "BAD", look.name, "mean brightness", sum / n)
}

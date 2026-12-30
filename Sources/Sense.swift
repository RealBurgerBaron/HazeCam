import CoreGraphics
import Foundation
import Vision

/// Knows the filler scenes from Apple's own picture features, with a small classifier trained on public photos.
final class Sense {
    /// The same features on iOS 13 and later. The whole picture is squeezed into Vision's square, in training too.
    static func request() -> VNGenerateImageFeaturePrintRequest {
        let r = VNGenerateImageFeaturePrintRequest()
        r.revision = VNGenerateImageFeaturePrintRequestRevision1
        r.imageCropAndScaleOption = .scaleFill
        #if targetEnvironment(simulator)
        r.usesCPUOnly = true
        #endif
        return r
    }

    /// The plain numbers of a finished request.
    static func numbers(_ r: VNGenerateImageFeaturePrintRequest) -> [Float]? {
        guard let p = (r.results as [Any]?)?.first as? VNFeaturePrintObservation, p.elementType == .float, p.data.count == p.elementCount * 4 else { return nil }
        var out = [Float](repeating: 0, count: p.elementCount)
        _ = out.withUnsafeMutableBytes { p.data.copyBytes(to: $0) }
        return out
    }
}

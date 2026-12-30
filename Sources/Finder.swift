import CoreGraphics
import CoreML
import Foundation
import Vision

/// Finds things with names and boxes, and writing. Everything still works when the model is missing.
/// Always use it on one queue: the vision queue.
final class Finder {
    static let shared = Finder(folder: Bundle.main.bundleURL)

    private let file: URL
    private var model: VNCoreMLModel?
    private var tried = false
    private let mark = "finderTries"

    init(folder: URL) { file = folder.appendingPathComponent("Things.mlmodelc") }

    /// Nil when there is no usable model. The first call takes a moment.
    func request() -> VNCoreMLRequest? {
        if !tried {
            tried = true
            // Should the model ever crash this phone, stop using it after two tries
            let store = UserDefaults.standard
            let tries = store.integer(forKey: mark)
            if tries < 2 && FileManager.default.fileExists(atPath: file.path) {
                store.set(tries + 1, forKey: mark)
                do { model = try VNCoreMLModel(for: MLModel(contentsOf: file)) } catch { NSLog("No object finder: \(error)") }
            }
        }
        guard let m = model else { return nil }
        let r = VNCoreMLRequest(model: m)
        r.imageCropAndScaleOption = .scaleFill
        return r
    }

    /// Reads the result. Call it once after the request ran.
    func things(_ r: VNCoreMLRequest?) -> [Found] {
        guard let r = r else { return [] }
        if UserDefaults.standard.integer(forKey: mark) != 0 { UserDefaults.standard.set(0, forKey: mark) }
        return ((r.results as [Any]?) ?? []).compactMap { $0 as? VNRecognizedObjectObservation }.compactMap { o in
            guard let name = o.labels.first, name.confidence > 0.25 else { return nil }
            return Found(name: name.identifier.lowercased(), box: Finder.flip(o.boundingBox), confidence: Double(name.confidence))
        }
    }

    /// Writing big enough to be a sign.
    static func textRequest() -> VNRecognizeTextRequest {
        let r = VNRecognizeTextRequest()
        r.recognitionLevel = .fast
        r.usesLanguageCorrection = false
        r.minimumTextHeight = 0.035
        return r
    }

    static func texts(_ r: VNRecognizeTextRequest) -> [CGRect] {
        ((r.results as [Any]?) ?? []).compactMap { $0 as? VNRecognizedTextObservation }.map { flip($0.boundingBox) }
    }

    /// Vision counts from the bottom left.
    static func flip(_ b: CGRect) -> CGRect { CGRect(x: b.minX, y: 1 - b.maxY, width: b.width, height: b.height) }
}

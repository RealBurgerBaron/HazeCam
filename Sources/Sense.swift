import CoreGraphics
import CoreML
import Foundation
import Vision

/// Knows the filler scenes: a small network trained on public photos (Test/see/train.py).
/// Without it the hand-made rules in Evidence are used.
final class Sense {
    static let shared = Sense(folder: Bundle.main.bundleURL)

    private let folder: URL
    private let lock = NSLock()
    private var model: VNCoreMLModel?
    private var sure: [String: Double] = [:]
    private var tried = false
    private let mark = "senseTries-" + (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0") // A new version gets a new chance

    init(folder: URL) { self.folder = folder }

    /// Nil while there is no usable model. The first call takes a moment.
    func request(part: CGRect? = nil) -> VNCoreMLRequest? {
        lock.lock()
        let first = !tried
        tried = true
        lock.unlock()
        if first { load() }
        lock.lock()
        let ready = model
        lock.unlock()
        guard let m = ready else { return nil }
        let r = VNCoreMLRequest(model: m)
        r.imageCropAndScaleOption = .scaleFill       // As in training
        if let b = part { r.regionOfInterest = Finder.flip(b).intersection(CGRect(x: 0, y: 0, width: 1, height: 1)) }
        return r
    }

    /// Reads the result, once the request ran: 0...1 for each shot.
    func fits(_ r: VNCoreMLRequest?) -> [ShotKind: Double]? {
        guard let r = r else { return nil }
        if UserDefaults.standard.integer(forKey: mark) != 0 { UserDefaults.standard.set(0, forKey: mark) }
        var chances: [String: Double] = [:]
        for case let o as VNClassificationObservation in (r.results as [Any]?) ?? [] { chances[o.identifier] = Double(o.confidence) }
        return chances.isEmpty ? nil : Evidence.fits(chances, sure: sure)
    }

    private func load() {
        // Should the model ever crash this phone, stop using it after four tries
        let store = UserDefaults.standard, tries = store.integer(forKey: mark)
        guard tries < 4 else { return }
        let built = folder.appendingPathComponent("Scenes.mlmodelc"), plain = folder.appendingPathComponent("Scenes.mlmodel")
        if FileManager.default.fileExists(atPath: built.path) {
            store.set(tries + 1, forKey: mark)
            open(built)
        } else if FileManager.default.fileExists(atPath: plain.path) {
            // The build machine did not prepare it: do that here, once, out of the way
            store.set(tries + 1, forKey: mark)
            DispatchQueue.global(qos: .utility).async { self.prepare(plain) }
        }
    }

    private func open(_ url: URL) {
        do {
            let m = try MLModel(contentsOf: url)
            let notes = m.modelDescription.metadata[.creatorDefinedKey] as? [String: String]
            let lines = try JSONDecoder().decode([String: Double].self, from: Data((notes?["sure"] ?? "").utf8))
            let v = try VNCoreMLModel(for: m)
            lock.lock()
            sure = lines
            model = v
            lock.unlock()
        } catch { NSLog("No scene network: \(error)") }
    }

    private func prepare(_ plain: URL) {
        let files = FileManager.default
        guard let home = try? files.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true) else { return }
        let size = ((try? files.attributesOfItem(atPath: plain.path))?[.size] as? NSNumber)?.intValue ?? 0
        let day = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        let kept = home.appendingPathComponent("Scenes-\(day)-\(size).mlmodelc")
        if !files.fileExists(atPath: kept.path) {
            do { try files.moveItem(at: MLModel.compileModel(at: plain), to: kept) } catch {
                NSLog("Scene network not prepared: \(error)")
                return
            }
        }
        open(kept)
    }
}

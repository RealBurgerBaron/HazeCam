import UIKit
import Photos
import Vision

/// Learns a style from the photos in an album called "BurgerBooth". Everything stays on the phone.
/// It keeps a numeric fingerprint of each photo, never the photo itself.
final class Taste {
    static let shared = Taste()
    static let album = "BurgerBooth"
    static let needed = 5

    private let queue = DispatchQueue(label: "haze.taste", qos: .utility)
    private let lock = NSLock()
    private var prints: [String: VNFeaturePrintObservation] = [:]
    private var near: Float = 0
    private var far: Float = 0

    private var file: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("taste.dat")
    }

    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return prints.count
    }

    private init() {
        if let d = try? Data(contentsOf: file),
           let o = try? NSKeyedUnarchiver.unarchivedObject(ofClasses: [NSDictionary.self, NSString.self, VNFeaturePrintObservation.self], from: d),
           let p = o as? [String: VNFeaturePrintObservation] {
            replace(p)
        }
    }

    // MARK: Learning

    /// Reads the album, learns new photos and forgets removed ones. `done` runs on the main queue.
    func learn(progress: @escaping (Int, Int) -> Void, done: @escaping (String) -> Void) {
        let finish: (String) -> Void = { text in DispatchQueue.main.async { done(text) } }
        let go: (PHAuthorizationStatus) -> Void = { status in
            var ok = status == .authorized
            if #available(iOS 14, *) { ok = ok || status == .limited }
            guard ok else {
                finish("Allow Photos access in Settings first.")
                return
            }
            self.queue.async { self.read(progress: progress, finish: finish) }
        }
        if #available(iOS 14, *) {
            PHPhotoLibrary.requestAuthorization(for: .readWrite, handler: go)
        } else {
            PHPhotoLibrary.requestAuthorization(go)
        }
    }

    private func read(progress: @escaping (Int, Int) -> Void, finish: (String) -> Void) {
        var found: PHAssetCollection?
        PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil).enumerateObjects { c, _, stop in
            if c.localizedTitle?.lowercased() == Taste.album.lowercased() {
                found = c
                stop.pointee = true
            }
        }
        guard let collection = found else {
            try? PHPhotoLibrary.shared().performChangesAndWait {
                PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: Taste.album)
            }
            finish("I made an album called \(Taste.album) in Photos. Add photos you love, then come back.")
            return
        }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
        var assets: [PHAsset] = []
        PHAsset.fetchAssets(in: collection, options: options).enumerateObjects { a, _, _ in assets.append(a) }
        assets = Array(assets.suffix(120))
        guard !assets.isEmpty else {
            finish("The \(Taste.album) album is empty. Add photos you love, then come back.")
            return
        }
        lock.lock()
        let known = prints
        lock.unlock()
        var next: [String: VNFeaturePrintObservation] = [:]
        for (i, a) in assets.enumerated() {
            autoreleasepool {
                if let p = known[a.localIdentifier] {
                    next[a.localIdentifier] = p
                } else if let cg = picture(a), let p = Taste.fingerprint(cg) {
                    next[a.localIdentifier] = p
                }
            }
            DispatchQueue.main.async { progress(i + 1, assets.count) }
        }
        store(next)
        if next.isEmpty {
            finish("Those photos could not be read. Try others.")
        } else if next.count < Taste.needed {
            finish("Learned \(next.count). Add \(Taste.needed - next.count) more to switch this on.")
        } else {
            finish("Learned \(next.count) photos. Your score now includes your style.")
        }
    }

    func forget() {
        store([:])
    }

    private func store(_ p: [String: VNFeaturePrintObservation]) {
        replace(p)
        if let d = try? NSKeyedArchiver.archivedData(withRootObject: p as NSDictionary, requiringSecureCoding: true) {
            try? d.write(to: file, options: .atomic)
        }
    }

    private func picture(_ a: PHAsset) -> CGImage? {
        let o = PHImageRequestOptions()
        o.isSynchronous = true
        o.isNetworkAccessAllowed = true
        o.deliveryMode = .highQualityFormat
        o.resizeMode = .fast
        var out: CGImage?
        PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: 900, height: 900),
                                              contentMode: .aspectFit, options: o) { image, _ in
            out = image?.cgImage
        }
        guard let cg = out else { return nil }
        // Tall pictures are usually app screenshots, so keep the middle where the photo sits.
        let w = cg.width, h = cg.height
        if h * 10 > w * 17 {
            let keep = min(h, w * 5 / 4)
            return cg.cropping(to: CGRect(x: 0, y: max(0, h * 46 / 100 - keep / 2), width: w, height: keep))
        }
        return cg
    }

    // MARK: Comparing

    static func request() -> VNGenerateImageFeaturePrintRequest {
        let r = VNGenerateImageFeaturePrintRequest()
        r.imageCropAndScaleOption = .scaleFill
        #if targetEnvironment(simulator)
        r.usesCPUOnly = true
        #endif
        return r
    }

    static func fingerprint(_ cg: CGImage) -> VNFeaturePrintObservation? {
        let r = request()
        try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([r])
        return r.results?.first as? VNFeaturePrintObservation
    }

    private static func distance(_ a: VNFeaturePrintObservation, _ b: VNFeaturePrintObservation) -> Float? {
        var d: Float = 0
        guard (try? a.computeDistance(&d, to: b)) != nil else { return nil }
        return d
    }

    /// Average distance to the three closest saved photos.
    private static func closeness(_ p: VNFeaturePrintObservation, _ all: [VNFeaturePrintObservation]) -> Float? {
        let d = all.compactMap { distance(p, $0) }.sorted().prefix(3)
        return d.isEmpty ? nil : d.reduce(0, +) / Float(d.count)
    }

    private func replace(_ p: [String: VNFeaturePrintObservation]) {
        // How far apart the saved photos are from each other sets the scale.
        let all = Array(p.values)
        var inner: [Float] = []
        for (i, a) in all.enumerated() {
            var rest = all
            rest.remove(at: i)
            if let c = Taste.closeness(a, rest) { inner.append(c) }
        }
        inner.sort()
        let mid = inner.isEmpty ? 0 : inner[inner.count / 2]
        lock.lock()
        prints = p
        near = mid
        far = mid * 1.45
        lock.unlock()
    }

    /// 0 = nothing like the saved photos, 1 = could be one of them. Nil until enough are saved.
    func match(_ p: VNFeaturePrintObservation) -> Double? {
        lock.lock()
        let all = Array(prints.values), n = near, f = far
        lock.unlock()
        guard all.count >= Taste.needed, f > n, let c = Taste.closeness(p, all) else { return nil }
        return Double(min(1, max(0, (f - c) / (f - n))))
    }

    #if targetEnvironment(simulator)
    /// Test only: learns some pictures, then rates others.
    func selfTest(learn: [CGImage], rate: [(String, CGImage)]) -> String {
        var p: [String: VNFeaturePrintObservation] = [:]
        for (i, c) in learn.enumerated() { p["\(i)"] = Taste.fingerprint(c) }
        replace(p)
        let lines = rate.map { r -> String in
            guard let f = Taste.fingerprint(r.1) else { return r.0 + " failed" }
            let c = Taste.closeness(f, Array(p.values)) ?? -1
            return r.0 + String(format: " %.2f d%.2f", match(f) ?? -1, c)
        }
        return "learned \(p.count) near \(near)\n" + lines.joined(separator: "\n")
    }
    #endif
}

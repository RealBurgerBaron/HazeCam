import AVFoundation
import CoreImage
import CoreMotion
import QuartzCore
import Vision
import UIKit

protocol CameraDelegate: AnyObject {
    /// Called on a background queue.
    func camera(_ camera: Camera, frame: CIImage)
    /// Called on the main queue.
    func camera(_ camera: Camera, advice: Advice)
    func camera(_ camera: Camera, photo: Data?)
    func cameraFailed(_ camera: Camera, message: String)
}

final class Camera: NSObject {
    weak var delegate: CameraDelegate?

    private let session = AVCaptureSession()
    private let video = AVCaptureVideoDataOutput()
    private let still = AVCapturePhotoOutput()
    private let sessionQueue = DispatchQueue(label: "haze.session")
    private let videoQueue = DispatchQueue(label: "haze.video", autoreleaseFrequency: .workItem)
    private let visionQueue = DispatchQueue(label: "haze.vision", qos: .utility, autoreleaseFrequency: .workItem)

    // Session queue only
    private var input: AVCaptureDeviceInput?
    private var configured = false
    private var bias: Float = 0
    private var wantsFlash = false
    private var flashAlways = false

    // Video queue only
    private let director = Director()
    private var front = false
    private var people = false
    private var flashMode = false
    private var lastJudge = 0.0
    private var lastFaces = 0.0
    private var lastScene = 0.0
    private var visionBusy = false
    private var generation = 0
    private var faces: [CGRect] = []
    private var bodies: [CGRect] = []
    private var salient: [CGRect] = []
    private var salientName: String?
    private var labels: [String: Double] = [:]
    private var style: Double?
    private var smoothScore = 0.0
    private var shake = 0.0

    private let motion = CMMotionManager()

    // Photo callbacks only
    private var shot: Data?

    override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(runtimeError),
                                               name: .AVCaptureSessionRuntimeError, object: session)
    }

    @objc private func runtimeError() {
        sessionQueue.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let s = self, s.configured, !s.session.isRunning else { return }
            s.session.startRunning()
        }
    }

    func start() {
        #if targetEnvironment(simulator)
        startDemo()
        #else
        startReal()
        #endif
    }

    private func startReal() {
        if motion.isDeviceMotionAvailable && !motion.isDeviceMotionActive {
            motion.deviceMotionUpdateInterval = 0.1
            motion.startDeviceMotionUpdates()
        }
        AVCaptureDevice.requestAccess(for: .video) { [weak self] ok in
            guard let self = self else { return }
            guard ok else {
                self.fail("Turn on Camera in Settings")
                return
            }
            self.sessionQueue.async {
                if !self.configured { self.configure() }
                if self.configured && !self.session.isRunning { self.session.startRunning() }
            }
        }
    }

    func stop() {
        motion.stopDeviceMotionUpdates()
        sessionQueue.async { if self.session.isRunning { self.session.stopRunning() } }
    }

    /// Flash for the next photos. Without `always` it fires only when it is dark.
    func setFlash(_ on: Bool, always: Bool) {
        sessionQueue.async {
            self.wantsFlash = on
            self.flashAlways = always
            guard let d = self.input?.device else { return }
            self.applyFlashBias(d)
        }
        videoQueue.async { self.flashMode = on }
    }

    /// Keeps the background dark behind a flash-lit person.
    private func applyFlashBias(_ d: AVCaptureDevice) {
        guard (try? d.lockForConfiguration()) != nil else { return }
        bias = wantsFlash ? max(d.minExposureTargetBias, -0.7) : 0
        d.setExposureTargetBias(bias, completionHandler: nil)
        d.unlockForConfiguration()
    }

    /// Switches between directing a person and framing a scene.
    func setPeople(_ on: Bool) {
        videoQueue.async {
            self.people = on
            self.lastFaces = 0
            self.director.reset()
        }
    }

    /// Asks the director for a different shot of the same place.
    func anotherIdea() {
        videoQueue.async { self.director.another() }
    }

    func flip() {
        sessionQueue.async {
            guard self.configured else { return }
            let next: AVCaptureDevice.Position = self.input?.device.position == .front ? .back : .front
            self.session.beginConfiguration()
            self.use(next)
            self.session.commitConfiguration()
        }
    }

    func focus(at point: CGPoint) {
        // `point` is 0...1 from the top left of the upright frame. The sensor is rotated.
        sessionQueue.async {
            guard let d = self.input?.device, (try? d.lockForConfiguration()) != nil else { return }
            let x = d.position == .front ? 1 - point.x : point.x
            let p = CGPoint(x: point.y, y: 1 - x)
            if d.isFocusPointOfInterestSupported && d.isFocusModeSupported(.continuousAutoFocus) {
                d.focusPointOfInterest = p
                d.focusMode = .continuousAutoFocus
            }
            if d.isExposurePointOfInterestSupported && d.isExposureModeSupported(.continuousAutoExposure) {
                d.exposurePointOfInterest = p
                d.exposureMode = .continuousAutoExposure
            }
            d.unlockForConfiguration()
        }
    }

    func shoot() {
        #if targetEnvironment(simulator)
        let jpg = demoFrame().flatMap { UIImage(cgImage: $0).jpegData(compressionQuality: 0.95) }
        delegate?.camera(self, photo: jpg)
        #else
        shootReal()
        #endif
    }

    private func shootReal() {
        sessionQueue.async {
            guard self.session.isRunning, let c = self.still.connection(with: .video), c.isActive else {
                DispatchQueue.main.async { self.delegate?.camera(self, photo: nil) }
                return
            }
            let s: AVCapturePhotoSettings
            if self.still.availablePhotoCodecTypes.contains(.jpeg) {
                s = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            } else {
                s = AVCapturePhotoSettings()
            }
            let flash: AVCaptureDevice.FlashMode = !self.wantsFlash ? .off : self.flashAlways ? .on : .auto
            s.flashMode = self.still.supportedFlashModes.contains(flash) ? flash : .off
            self.still.capturePhoto(with: s, delegate: self)
        }
    }

    private func fail(_ message: String) {
        DispatchQueue.main.async { self.delegate?.cameraFailed(self, message: message) }
    }

    private func configure() {
        session.beginConfiguration()
        session.sessionPreset = .photo
        session.automaticallyConfiguresCaptureDeviceForWideColor = false
        video.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        video.alwaysDiscardsLateVideoFrames = true
        video.setSampleBufferDelegate(self, queue: videoQueue)
        guard session.canAddOutput(video), session.canAddOutput(still) else {
            session.commitConfiguration()
            fail("The camera would not start")
            return
        }
        session.addOutput(video)
        session.addOutput(still)
        configured = use(.back)
        session.commitConfiguration()
        if !configured { fail("No camera found") }
    }

    @discardableResult
    private func use(_ position: AVCaptureDevice.Position) -> Bool {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
              let next = try? AVCaptureDeviceInput(device: device) else { return false }
        let old = input
        if let o = old { session.removeInput(o) }
        guard session.canAddInput(next) else {
            if let o = old, session.canAddInput(o) { session.addInput(o) }
            return false
        }
        session.addInput(next)
        input = next
        bias = device.exposureTargetBias
        applyFlashBias(device)
        for output in [video, still] as [AVCaptureOutput] {
            guard let c = output.connection(with: .video) else { continue }
            if c.isVideoOrientationSupported { c.videoOrientation = .portrait }
            if c.isVideoMirroringSupported {
                c.automaticallyAdjustsVideoMirroring = false
                c.isVideoMirrored = position == .front
            }
        }
        let isFront = position == .front
        videoQueue.async {
            self.front = isFront
            self.generation += 1
            self.faces = []
            self.bodies = []
            self.salient = []
            self.labels = [:]
            self.style = nil
            self.smoothScore = 0
            self.director.reset()
        }
        return true
    }

    /// Nudges exposure so the middle tone stays dim, as in the look.
    private func steer(_ median: Double) {
        sessionQueue.async {
            guard let d = self.input?.device else { return }
            var b = self.bias
            if median > 110 { b -= 0.12 } else if median < 45 { b += 0.12 } else { return }
            b = max(-1.8, min(0.6, b))
            b = max(d.minExposureTargetBias, min(d.maxExposureTargetBias, b))
            guard abs(b - self.bias) > 0.01, (try? d.lockForConfiguration()) != nil else { return }
            d.setExposureTargetBias(b, completionHandler: nil)
            d.unlockForConfiguration()
            self.bias = b
        }
    }
}

extension Camera: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let image = CIImage(cvPixelBuffer: buffer)
        delegate?.camera(self, frame: image)

        let now = CACurrentMediaTime()
        if !visionBusy {
            if now - lastScene > (people ? 4 : 1.6) {
                lastScene = now
                lastFaces = now
                look(at: buffer, deep: true)
            } else if now - lastFaces > (people ? 0.22 : 0.5) {
                lastFaces = now
                look(at: buffer, deep: false)
            }
        }
        if now - lastJudge > 0.2 {
            lastJudge = now
            let grid = Camera.luma(buffer)
            if !flashMode && faces.isEmpty { steer(grid.sorted()[grid.count / 2]) }
            var r = Reading(luma: grid)
            r.faces = faces
            r.bodies = bodies
            r.salient = salient
            r.labels = labels
            r.salientName = salientName
            r.front = front
            r.people = people
            r.time = now
            if let m = motion.deviceMotion {
                let g = m.gravity
                if hypot(g.x, g.y) > 0.35 { r.roll = atan2(g.x, -g.y) * 180 / .pi }
                r.pitch = asin(max(-1, min(1, -g.z))) * (front ? -180 : 180) / .pi
                let w = m.rotationRate
                let speed = (w.x * w.x + w.y * w.y + w.z * w.z).squareRoot()
                shake = shake * 0.6 + min(1, speed / 1.2) * 0.4
                r.shake = shake
            }
            let a = finishing(director.next(r))
            DispatchQueue.main.async { self.delegate?.camera(self, advice: a) }
        }
    }

    /// Mixes in the learned style and steadies the number.
    private func finishing(_ advice: Advice) -> Advice {
        var a = advice
        var score = Double(a.score)
        if let s = style {
            a.parts.append(Part(name: "Your style", value: s))
            score = score * 0.88 + 12 * s
        }
        smoothScore = smoothScore == 0 ? score : smoothScore * 0.5 + score * 0.5
        let whole = Int(smoothScore.rounded())
        a.score = a.ready ? min(100, max(85, whole)) : min(84, whole)
        return a
    }

    /// Averages a few pixels per cell straight from the BGRA buffer.
    private static func luma(_ buffer: CVPixelBuffer) -> [Double] {
        let cols = Coach.cols, rows = Coach.rows
        var out = [Double](repeating: 0, count: cols * rows)
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let raw = CVPixelBufferGetBaseAddress(buffer) else { return out }
        let p = raw.assumingMemoryBound(to: UInt8.self)
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer)
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        for y in 0..<rows {
            for x in 0..<cols {
                var sum = 0.0
                for j in 0..<3 {
                    for i in 0..<3 {
                        let cx: Int = (x * 3 + i) * w / (cols * 3)
                        let cy: Int = (y * 3 + j) * h / (rows * 3)
                        let px: Int = min(w - 1, cx + w / (cols * 6))
                        let py: Int = min(h - 1, cy + h / (rows * 6))
                        let o = py * stride + px * 4
                        let blue = Double(p[o])
                        let green = Double(p[o + 1])
                        let red = Double(p[o + 2])
                        sum += 0.11 * blue
                        sum += 0.59 * green
                        sum += 0.30 * red
                    }
                }
                out[y * cols + x] = sum / 9
            }
        }
        return out
    }

    /// Finds people often, and studies the place less often because it is slower.
    private func look(at buffer: CVPixelBuffer, deep: Bool) {
        visionBusy = true
        let g = generation
        let wantsBodies = people
        visionQueue.async {
            let face = VNDetectFaceRectanglesRequest()
            let body = VNDetectHumanRectanglesRequest()
            let attention = VNGenerateAttentionBasedSaliencyImageRequest()
            let scene = Scene.request()
            let print = Taste.request()
            var requests: [VNRequest] = [face]
            if wantsBodies { requests.append(body) }
            if deep {
                requests.append(attention)
                requests.append(scene)
                if Taste.shared.count >= Taste.needed { requests.append(print) }
            }
            try? VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:]).perform(requests)
            let faces = Camera.boxes(face.results).filter { $0.width > 0.035 }
            let bodies = Camera.boxes((body as VNRequest).results)
            let salient = Camera.boxes((attention.results?.first as? VNSaliencyImageObservation)?.salientObjects)
            let labels = Scene.labels(from: scene)
            // Look once more at the thing that stands out, to name it
            var name: String?
            if deep, let s = salient.max(by: { $0.width * $0.height < $1.width * $1.height }), s.width > 0.08, s.height > 0.08 {
                let close = Scene.request()
                close.regionOfInterest = CGRect(x: s.minX, y: 1 - s.maxY, width: s.width, height: s.height)
                    .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
                try? VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:]).perform([close])
                name = Scene.name(from: close)
            }
            let match = (print.results?.first as? VNFeaturePrintObservation).flatMap { Taste.shared.match($0) }
            self.videoQueue.async {
                self.visionBusy = false
                guard g == self.generation else { return }
                self.faces = faces
                self.bodies = bodies
                if deep {
                    self.salient = salient
                    self.salientName = name
                    self.labels = labels
                    if let m = match { self.style = self.style.map { $0 * 0.5 + m * 0.5 } ?? m } else { self.style = nil }
                }
            }
        }
    }

    /// Vision counts from the bottom left, so flip y.
    private static func boxes(_ found: [Any]?) -> [CGRect] {
        (found ?? []).compactMap { $0 as? VNDetectedObjectObservation }.map {
            let b = $0.boundingBox
            return CGRect(x: b.minX, y: 1 - b.maxY, width: b.width, height: b.height)
        }
    }
}

extension Camera: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        shot = error == nil ? photo.fileDataRepresentation() : nil
    }

    /// Always the last callback, even when a capture is cut short.
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        let data = shot
        shot = nil
        DispatchQueue.main.async { self.delegate?.camera(self, photo: data) }
    }
}

#if targetEnvironment(simulator)
/// The simulator has no camera, so tests look at a picture instead.
extension Camera {
    private static let street = Bundle.main.path(forResource: "demo", ofType: "jpg").flatMap { UIImage(contentsOfFile: $0)?.cgImage }

    func demoFrame() -> CGImage? {
        guard let s = Camera.street else { return nil }
        let env = ProcessInfo.processInfo.environment
        let x = Double(env["HAZE_X"] ?? "") ?? 0.2
        let y = Double(env["HAZE_Y"] ?? "") ?? 0.3
        let h = Double(s.height) * 0.62, w = h * 0.75
        return s.cropping(to: CGRect(x: x * (Double(s.width) - w), y: y * (Double(s.height) - h), width: w, height: h))
    }

    func startDemo() {
        guard let cg = demoFrame() else { return }
        let image = CIImage(cgImage: cg)
        let env = ProcessInfo.processInfo.environment
        var r = Reading(luma: Coach.sample(cg).luma)
        r.people = env["HAZE_PEOPLE"] == "1"
        r.roll = 5
        r.labels = ["street": 0.2]
        r.pitch = Double(env["HAZE_PITCH"] ?? "") ?? 0
        let numbers = (env["HAZE_FACE"] ?? "").split(separator: ",").compactMap { Double(String($0)) }
        if numbers.count == 4 { r.faces = [CGRect(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3])] }
        let onSpot = env["HAZE_FACE"] == "spot"
        let test = Director()
        for _ in 0..<(Int(env["HAZE_IDEA"] ?? "") ?? 0) {
            r.time += 1
            _ = test.next(r)
            test.another()
        }
        Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            r.time += 0.25
            let a = test.next(r)
            if onSpot, let h = a.plan?.head { r.faces = [h] }
            DispatchQueue.global().async { self.delegate?.camera(self, frame: image) }
            self.delegate?.camera(self, advice: a)
        }
    }
}
#endif

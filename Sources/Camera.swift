import AVFoundation
import CoreImage
import QuartzCore
import Vision
import UIKit

protocol CameraDelegate: AnyObject {
    /// Called on a background queue.
    func camera(_ camera: Camera, frame: CIImage)
    /// Called on the main queue.
    func camera(_ camera: Camera, advice: Advice)
    /// Called on the main queue with an index into Look.all.
    func camera(_ camera: Camera, scene: Int)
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

    // Video queue only
    private var front = false
    private var lastJudge = 0.0
    private var lastVision = 0.0
    private var visionBusy = false
    private var face: CGPoint?
    private var faceBox: CGRect?
    private var flashMode = false
    private var interest: CGPoint?
    private var style: Double?
    private var sceneGuess: Int?
    private var misses = 0
    private var held: Advice?
    private var smoothScore = 0.0
    private var lastTarget: CGPoint?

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
        sessionQueue.async { if self.session.isRunning { self.session.stopRunning() } }
    }

    /// Turns the flash and the flash guide on or off.
    func setFlash(_ on: Bool) {
        sessionQueue.async {
            self.wantsFlash = on
            // Keeps the background dark behind a flash-lit person
            guard on, let d = self.input?.device, (try? d.lockForConfiguration()) != nil else { return }
            self.bias = max(d.minExposureTargetBias, -0.7)
            d.setExposureTargetBias(self.bias, completionHandler: nil)
            d.unlockForConfiguration()
        }
        videoQueue.async {
            self.flashMode = on
            self.held = nil
            self.misses = 0
            self.smoothScore = 0
            self.lastTarget = nil
        }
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
            s.flashMode = self.wantsFlash && self.still.supportedFlashModes.contains(.on) ? .on : .off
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
        if wantsFlash, (try? device.lockForConfiguration()) != nil {
            bias = max(device.minExposureTargetBias, -0.7)
            device.setExposureTargetBias(bias, completionHandler: nil)
            device.unlockForConfiguration()
        }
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
            self.face = nil
            self.faceBox = nil
            self.held = nil
            self.misses = 0
            self.smoothScore = 0
            self.sceneGuess = nil
            self.interest = nil
            self.style = nil
            self.lastTarget = nil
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
        if now - lastVision > 1.0 && !visionBusy {
            lastVision = now
            look(at: buffer)
        }
        if now - lastJudge > 0.2 {
            lastJudge = now
            let grid = Camera.luma(buffer)
            var a = flashMode
                ? Coach.judgeFlash(luma: grid, face: faceBox, front: front, last: lastTarget)
                : Coach.judge(luma: grid, face: face, interest: interest, front: front, last: lastTarget)
            lastTarget = (flashMode || face == nil) ? a.target : nil
            if let s = style, !flashMode { a = Coach.blend(a, style: s) }
            smoothScore = smoothScore * 0.6 + Double(a.score) * 0.4
            a.score = Int(smoothScore.rounded())
            a.score = a.ready ? max(85, a.score) : min(84, a.score)
            // One shaky frame should not cancel a good shot
            if a.ready {
                misses = 0
                held = a
            } else if let h = held, misses < 1 {
                misses += 1
                a = h
            } else {
                held = nil
            }
            if !flashMode { steer(a.median) }
            DispatchQueue.main.async { self.delegate?.camera(self, advice: a) }
        }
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

    private func look(at buffer: CVPixelBuffer) {
        visionBusy = true
        visionQueue.async {
            let faces = VNDetectFaceRectanglesRequest()
            let saliency = VNGenerateAttentionBasedSaliencyImageRequest()
            let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:])
            let looks = Taste.request()
            let learned = Taste.shared.count >= Taste.needed
            let scene = Scene.request()
            try? handler.perform(learned ? [faces, saliency, scene, looks] : [faces, saliency, scene])
            let guess = Scene.look(from: scene)
            let match = (looks.results?.first as? VNFeaturePrintObservation).flatMap { Taste.shared.match($0) }
            // Vision counts from the bottom left, so flip y.
            let f = faces.results?
                .filter { $0.boundingBox.width > 0.05 }
                .max { $0.boundingBox.width < $1.boundingBox.width }
                .map { CGRect(x: $0.boundingBox.minX, y: 1 - $0.boundingBox.maxY, width: $0.boundingBox.width, height: $0.boundingBox.height) }
            let s = saliency.results?.first?.salientObjects?
                .filter { $0.boundingBox.width * $0.boundingBox.height < 0.35 }
                .max { $0.confidence < $1.confidence }
                .map { CGPoint(x: $0.boundingBox.midX, y: 1 - $0.boundingBox.midY) }
            self.videoQueue.async {
                self.face = f.map { CGPoint(x: $0.midX, y: $0.midY) }
                self.faceBox = f
                self.interest = s
                // Two matching guesses in a row, so the look does not jump around
                if let g = guess {
                    if g == self.sceneGuess { DispatchQueue.main.async { self.delegate?.camera(self, scene: g) } }
                    self.sceneGuess = g
                }
                if let m = match { self.style = self.style.map { $0 * 0.5 + m * 0.5 } ?? m } else { self.style = nil }
                self.visionBusy = false
            }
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
        let advice = Coach.judge(luma: Coach.sample(cg).luma, face: nil, interest: nil, front: false, last: nil)
        print("HAZE advice \(advice)")
        Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            DispatchQueue.global().async { self.delegate?.camera(self, frame: image) }
            self.delegate?.camera(self, advice: advice)
        }
    }
}
#endif

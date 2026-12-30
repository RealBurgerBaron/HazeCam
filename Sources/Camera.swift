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
    /// The picture is taken, though not finished yet.
    func cameraTook(_ camera: Camera)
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
    private var aimsAtPeople = true
    private var dark = false
    private var deep = false
    private var plain = false
    private var photoSide = 0
    private var zoom: CGFloat = 1
    private var shooting = false
    private var shotZoom: CGFloat = 1  // The raw picture is always whole, so it is cut to the zoom afterwards

    // Video queue only
    private let director = Director()
    private var front = false
    private var mode = GuideMode.any
    private var solo = false
    private var lens: AVCaptureDevice?
    private var side = 0  // Phone on its side: -1 with the home button right, 1 with it left
    private var flashMode = false
    private var lastJudge = 0.0
    private var lastFaces = 0.0
    private var lastScene = 0.0
    private var lastTap = -100.0
    private var lastAim = 0.0
    private var lastFaceSeen = 0.0
    private var aimed: CGPoint?
    private var visionBusy = false
    private var generation = 0
    private var faces: [CGRect] = []
    private var bodies: [CGRect] = []
    private var salient: [CGRect] = []
    private var things: [Found] = []
    private var texts: [CGRect] = []
    private var inBox: [String: Double]?
    private var boxFits: [ShotKind: Double]?
    private var fits: [ShotKind: Double]?
    private var boxSeen: CGRect?    // The box that inBox is about
    private var lastFind = 0.0
    private var labels: [String: Double] = [:]
    private var style: Double?
    private var smoothScore = 0.0
    private var autoLook = AutoLook()
    private var sight = AutoLook.Sight()
    private var shake = 0.0

    private let motion = CMMotionManager()

    // Photo callbacks only
    private var shot: Data?
    private var rawShot: Data?
    private let darkroom = DispatchQueue(label: "haze.raw", qos: .userInitiated, autoreleaseFrequency: .workItem)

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
                self.fail("BurgerBooth needs the camera to work.")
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

    /// Holds places darker, for the Deep look.
    func setDeep(_ on: Bool) {
        sessionQueue.async { self.deep = on }
    }

    /// Normal exposure, for photos without a filter.
    func setPlain(_ on: Bool) {
        sessionQueue.async { self.plain = on }
    }

    /// Keeps the background dark behind a flash-lit person.
    private func applyFlashBias(_ d: AVCaptureDevice) {
        guard (try? d.lockForConfiguration()) != nil else { return }
        bias = wantsFlash ? max(d.minExposureTargetBias, -0.5) : 0
        d.setExposureTargetBias(bias, completionHandler: nil)
        d.unlockForConfiguration()
    }

    /// Limits blur: 1/30 s with a person, 1/15 s for a place. Session queue, after commitConfiguration, which resets it.
    private func limitExposure() {
        guard let d = input?.device, (try? d.lockForConfiguration()) != nil else { return }
        let f = d.activeFormat
        let wanted = CMTime(value: 1, timescale: aimsAtPeople ? 30 : 15)
        d.activeMaxExposureDuration = CMTimeMaximum(f.minExposureDuration, CMTimeMinimum(f.maxExposureDuration, wanted))
        d.unlockForConfiguration()
    }

    /// Any shot, only poses, or only pictures without people. Solo is for one person and a propped-up phone.
    func setMode(_ mode: GuideMode, solo: Bool) {
        sessionQueue.async {
            self.aimsAtPeople = mode != .scene
            if self.configured { self.limitExposure() }
        }
        videoQueue.async {
            self.mode = mode
            self.solo = solo
            self.autoLook = AutoLook()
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
            self.limitExposure()
            if let d = self.input?.device { self.applyFlashBias(d) }
        }
    }

    /// 1 is the whole picture.
    func setZoom(_ z: CGFloat) {
        sessionQueue.async {
            self.zoom = z
            if self.shooting { return }
            guard let d = self.input?.device, (try? d.lockForConfiguration()) != nil else { return }
            d.videoZoomFactor = min(d.activeFormat.videoMaxZoomFactor, max(1, z))
            d.unlockForConfiguration()
        }
    }

    func focus(at point: CGPoint) {
        videoQueue.async {
            self.lastTap = CACurrentMediaTime()
            self.aimed = nil
        }
        aim(at: point)
    }

    /// Focuses and exposes on the largest face, and returns to the middle when it has gone. Video queue.
    private func followFace(_ now: Double) {
        guard now - lastTap > 6 else { return }
        guard let f = faces.max(by: { $0.width * $0.height < $1.width * $1.height }) else {
            if aimed != nil && now - lastFaceSeen > 3 {
                aimed = nil
                aim(at: CGPoint(x: 0.5, y: 0.5))
            }
            return
        }
        lastFaceSeen = now
        // Faces are in the picture as the person sees it; turn them back to the upright frame
        let u = min(1, max(0, f.midX)), v = min(1, max(0, f.midY))
        let p = side == 0 ? CGPoint(x: u, y: v) : side < 0 ? CGPoint(x: 1 - v, y: u) : CGPoint(x: v, y: 1 - u)
        if let a = aimed, hypot(a.x - p.x, a.y - p.y) < 0.08 { return }
        guard now - lastAim > 0.8 else { return }
        lastAim = now
        aimed = p
        aim(at: p)
    }

    private func aim(at point: CGPoint) {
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
                self.darkroom.async { DispatchQueue.main.async { self.delegate?.camera(self, photo: nil) } }
                return
            }
            let s: AVCapturePhotoSettings
            var raw = self.still.availableRawPhotoPixelFormatTypes.first
            self.shotZoom = 1
            if raw != nil, let d = self.input?.device, d.videoZoomFactor != 1 {
                // The sensor's data can only be saved without zoom
                if (try? d.lockForConfiguration()) != nil {
                    self.shotZoom = d.videoZoomFactor
                    d.videoZoomFactor = 1
                    d.unlockForConfiguration()
                    Thread.sleep(forTimeInterval: 0.12)
                } else {
                    raw = nil
                }
            }
            if let r = raw, self.still.availablePhotoCodecTypes.contains(.jpeg) {
                // The sensor's own data, plus the phone's version in case the first cannot be used
                s = AVCapturePhotoSettings(rawPixelFormatType: r, processedFormat: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            } else if self.still.availablePhotoCodecTypes.contains(.jpeg) {
                s = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            } else {
                s = AVCapturePhotoSettings()
            }
            s.photoQualityPrioritization = .speed  // No merging of several pictures
            let flash: AVCaptureDevice.FlashMode = !self.wantsFlash || self.input?.device.position == .front ? .off : self.flashAlways ? .on : .auto
            if c.isVideoOrientationSupported {
                c.videoOrientation = self.photoSide == 0 || self.input?.device.position == .front ? .portrait : self.photoSide < 0 ? .landscapeRight : .landscapeLeft
            }
            s.flashMode = self.still.supportedFlashModes.contains(flash) ? flash : .off
            self.shooting = true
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
        limitExposure()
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
        if (try? device.lockForConfiguration()) != nil {
            if device.isLowLightBoostSupported { device.automaticallyEnablesLowLightBoostWhenAvailable = false }
            device.unlockForConfiguration()
        }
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
        photoSide = 0
        videoQueue.async {
            self.front = isFront
            self.lens = device
            self.side = 0
            self.generation += 1
            self.aimed = nil
            self.lastTap = -100
            self.faces = []
            self.bodies = []
            self.salient = []
            self.things = []
            self.texts = []
            self.inBox = nil
            self.boxFits = nil
            self.labels = [:]
            self.fits = nil
            self.style = nil
            self.smoothScore = 0
            self.director.reset()
        }
        return true
    }

    /// Without flash. A lit face at night sits 0.7 stop under normal; with no face the middle tone is kept dim.
    private func steer(_ median: Double, face: Bool) {
        sessionQueue.async {
            guard let d = self.input?.device else { return }
            // Seconds times ISO: high means little light
            let need = d.exposureDuration.seconds * Double(d.iso)
            if need > 7 { self.dark = true } else if need < 3 { self.dark = false }
            var b = self.bias
            if self.plain {
                b += max(-0.12, min(0.12, 0 - b))
            } else if face || self.wantsFlash {
                let goal: Float = self.wantsFlash ? (self.dark ? -0.5 : 0) : (self.dark ? -0.7 : -0.2)
                b += max(-0.12, min(0.12, goal - b))
            } else {
                let low: Double = self.deep || self.dark ? 35 : 45
                let high: Double = self.deep ? 60 : self.dark ? 80 : 110
                if median > high { b -= 0.12 } else if median < low { b += 0.12 } else { return }
                b = max(self.dark && !self.deep ? -1.5 : -1.8, min(self.dark ? 0.3 : 0.6, b))
            }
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
            let people = mode != .scene
            if now - lastScene > (director.directing ? 4 : 1.6) {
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
            let m = motion.deviceMotion
            if let g = m?.gravity { turn(g) }
            let grid = Camera.luma(buffer, side: side)
            steer(grid.sorted()[grid.count / 2], face: !faces.isEmpty || !bodies.isEmpty)
            followFace(now)
            var r = Reading(luma: grid)
            r.faces = faces
            r.bodies = bodies
            r.salient = salient
            r.labels = labels
            r.things = things
            r.texts = texts
            r.inBox = director.box == boxSeen ? inBox : nil
            r.boxFits = director.box == boxSeen ? boxFits : nil
            r.fits = fits
            r.front = front
            r.people = mode == .pose
            r.scenes = mode == .scene
            r.solo = solo
            r.wide = side != 0
            r.time = now
            if let m = m {
                let g = m.gravity
                if hypot(g.x, g.y) > 0.35 { r.roll = atan2(g.x, -g.y) * 180 / .pi - 90 * Double(side) }
                r.pitch = asin(max(-1, min(1, -g.z))) * (front ? -180 : 180) / .pi
                let w = m.rotationRate
                let speed = (w.x * w.x + w.y * w.y + w.z * w.z).squareRoot()
                shake = shake * 0.6 + min(1, speed / 1.2) * 0.4
                r.shake = shake
            }
            var a = finishing(director.next(r))
            a.side = side
            measure(buffer, grid)
            a.look = autoLook.follow(sight, a.plan, ready: a.ready, time: now)
            DispatchQueue.main.async { self.delegate?.camera(self, advice: a) }
        }
    }

    /// Light, its colour and glare, for the automatic look.
    private func measure(_ buffer: CVPixelBuffer, _ grid: [Double]) {
        if let d = lens {
            let now = d.exposureDuration.seconds * Double(d.iso) * pow(2, -Double(d.exposureTargetBias))
            if now.isFinite && now > 0 { sight.light = sight.light * 0.7 + now * 0.3 }
        }
        sight.middle = min(255, grid.sorted()[grid.count / 2] * pow(2, -Double(lens?.exposureTargetBias ?? 0) / 2.2))
        sight.glare = Double(grid.filter { $0 > 235 }.count) / Double(grid.count)
        sight.warmth = sight.warmth * 0.7 + Camera.warmth(buffer) * 0.3
        sight.labels = labels
    }

    /// Mean red minus blue over a coarse set of pixels.
    private static func warmth(_ buffer: CVPixelBuffer) -> Double {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let raw = CVPixelBufferGetBaseAddress(buffer) else { return 0 }
        let p = raw.assumingMemoryBound(to: UInt8.self)
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer)
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        var sum = 0
        for y in 0..<24 {
            for x in 0..<18 {
                let o = (y * 2 + 1) * h / 48 * stride + (x * 2 + 1) * w / 36 * 4
                sum += Int(p[o + 2]) - Int(p[o])
            }
        }
        return Double(sum) / 432
    }

    /// Notices when the phone is held sideways. The front camera stays upright.
    private func turn(_ g: CMAcceleration) {
        var next = side
        if front {
            next = 0
        } else if abs(g.x) > 0.6 && abs(g.x) > abs(g.y) * 1.6 {
            next = g.x < 0 ? -1 : 1
        } else if abs(g.y) > 0.6 && abs(g.y) > abs(g.x) * 1.6 {
            next = 0
        }
        guard next != side else { return }
        side = next
        generation += 1
        faces = []
        bodies = []
        salient = []
        things = []
        texts = []
        inBox = nil
        boxFits = nil
        lastFaces = 0
        lastScene = 0
        sessionQueue.async { self.photoSide = next }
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
    /// On its side, the grid covers the picture the way the person sees it.
    private static func luma(_ buffer: CVPixelBuffer, side: Int) -> [Double] {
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
                        let u = (Double(x * 3 + i) + 0.5) / Double(cols * 3)
                        let v = (Double(y * 3 + j) + 0.5) / Double(rows * 3)
                        let across = side == 0 ? u : side < 0 ? 1 - v : v
                        let down = side == 0 ? v : side < 0 ? u : 1 - u
                        let px: Int = min(w - 1, Int(across * Double(w)))
                        let py: Int = min(h - 1, Int(down * Double(h)))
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

    /// Finds people often. Studies the place, the things in it and the inside of the box less often, because that is slower.
    /// Estimates for an A10: faces 15 ms, bodies 20, things 60, names 40, attention 40, writing 40.
    private func look(at buffer: CVPixelBuffer, deep: Bool) {
        visionBusy = true
        let g = generation
        let wantsBodies = mode != .scene || solo
        let way: CGImagePropertyOrientation = side == 0 ? .up : side < 0 ? .left : .right
        let now = CACurrentMediaTime()
        // Things twice a second, or every 2 s while guiding a person
        let find = now - lastFind > (director.directing ? 2 : 0.5)
        if find { lastFind = now }
        // The inside of the box: with every slow look, and at once when the box is new
        let box = director.box
        let part = box != nil && (deep || box != boxSeen) ? box : nil
        let words = deep && !director.directing
        let lastThings = things
        visionQueue.async {
            let face = VNDetectFaceRectanglesRequest()
            let body = VNDetectHumanRectanglesRequest()
            let attention = VNGenerateAttentionBasedSaliencyImageRequest()
            let scene = Scene.request()
            let print = Sense.request()
            let text = Finder.textRequest()
            let close = Scene.request()
            let finder = find ? Finder.shared.request() : nil
            var requests: [VNRequest] = [face]
            if wantsBodies { requests.append(body) }
            if deep {
                requests.append(attention)
                requests.append(scene)
                if words { requests.append(text) }
                if Taste.shared.count >= Taste.needed || Sense.shared != nil { requests.append(print) }
            }
            if let b = part {
                close.regionOfInterest = Finder.flip(b).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
                requests.append(close)
            }
            let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: way, options: [:])
            try? handler.perform(requests)
            // On its own, so trouble with the model cannot stop the rest
            if let f = finder { try? handler.perform([f]) }
            let faces = Camera.boxes(face.results).filter { $0.width > 0.035 }
            let bodies = Camera.boxes((body as VNRequest).results)
            let salient = Camera.boxes((attention.results?.first as? VNSaliencyImageObservation)?.salientObjects)
            let labels = Scene.labels(from: scene)
            let things = Finder.shared.things(finder)
            let texts = Finder.texts(text)
            let inside = Scene.labels(from: close)
            var fits: [ShotKind: Double]?, boxFits: [ShotKind: Double]?
            if let sense = Sense.shared {
                if deep { fits = sense.fits(print: Sense.numbers(print), labels: labels, things: finder == nil ? lastThings : things, texts: texts, wide: way != .up) }
                if part != nil { boxFits = sense.fits(print: nil, labels: inside, things: [], texts: [], wide: way != .up) }
            }
            let match = (print.results?.first as? VNFeaturePrintObservation).flatMap { Taste.shared.match($0) }
            self.videoQueue.async {
                self.visionBusy = false
                guard g == self.generation else { return }
                self.faces = faces
                self.bodies = bodies
                if find { self.things = things }
                if part != nil {
                    self.inBox = inside
                    self.boxFits = boxFits
                    self.boxSeen = part
                }
                if deep {
                    self.salient = salient
                    self.texts = texts
                    self.labels = labels
                    self.fits = fits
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
        guard error == nil else { return }
        if photo.isRawPhoto { rawShot = photo.fileDataRepresentation() } else { shot = photo.fileDataRepresentation() }
    }

    /// Always the last callback, even when a capture is cut short.
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        let data = shot, raw = rawShot
        shot = nil
        rawShot = nil
        sessionQueue.async {
            self.shooting = false
            let cut = self.shotZoom
            self.shotZoom = 1
            self.setZoom(self.zoom)
            DispatchQueue.main.async { self.delegate?.cameraTook(self) }
            self.darkroom.async {
                var final = data
                // In the background the graphics chip is off limits and would give a black picture
                let away = { DispatchQueue.main.sync { UIApplication.shared.applicationState == .background } }
                if let r = raw, let d = data, !away(), let clean = Untouched.develop(raw: r, like: d), !away() { final = clean }
                if cut > 1, let d = final { final = Untouched.crop(d, zoom: cut, slow: true) ?? d }
                DispatchQueue.main.async { self.delegate?.camera(self, photo: final) }
            }
        }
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
        r.wide = env["HAZE_WIDE"] == "1"
        r.scenes = env["HAZE_ACT"] == "filler"
        r.roll = 5
        r.labels = ["street": 0.2]
        for word in (env["HAZE_LABELS"] ?? "").split(separator: ",") { r.labels[String(word)] = 0.7 }
        if env["HAZE_LABELS"] == "food" { r.salient = [CGRect(x: 0.3, y: 0.35, width: 0.4, height: 0.3)] }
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
            var a = test.next(r)
            if r.wide { a.side = -1 }
            a.look = AutoLook.choose(AutoLook.Sight(light: 20, warmth: 5, glare: 0.01, middle: 50, labels: r.labels), a.plan)
            if onSpot, let h = a.plan?.head { r.faces = [h] }
            DispatchQueue.global().async { self.delegate?.camera(self, frame: image) }
            self.delegate?.camera(self, advice: a)
        }
    }
}
#endif

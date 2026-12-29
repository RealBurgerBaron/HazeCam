import UIKit
import Photos
import CoreImage
import CoreMotion

final class CameraViewController: UIViewController {
    private let camera = Camera()
    private let frameBox = UIView()
    private let preview = PreviewView()
    private let guide = GuideView()
    private let meter = MeterView()
    private let hint = UILabel()
    private let prompt = UIButton(type: .custom)
    private let stamp = UILabel()
    private let slider = UISlider()
    private let sliderBox = UIView()
    private let shutter = UIButton(type: .custom)
    private let shutterHeart = CAShapeLayer()
    private let thumb = UIButton(type: .custom)
    private let bow = BowView()
    private var autoButton = UIButton()
    private var dateButton = UIButton()
    private var lookButtons: [LookButton] = []
    private let haptic = UIImpactFeedbackGenerator(style: .medium)
    private let work = DispatchQueue(label: "haze.save", qos: .userInitiated)
    private let motion = CMMotionManager()

    // Shared between the main queue and the video queue.
    private let lock = NSLock()
    private var sharedLook = Look.all[0]
    private var drawing = false

    private var picked = 0
    private var auto = false
    private var dated = false
    private var promptIndex = 0
    private var last: (image: UIImage, data: Data)?
    private var readySince: CFTimeInterval?
    private var lastAuto: CFTimeInterval = 0
    private var sayUntil: CFTimeInterval = 0
    private var wasReady = false
    private var busy = false
    private var hideSlider: DispatchWorkItem?

    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.orange
        camera.delegate = self
        let d = UserDefaults.standard
        picked = min(Look.all.count - 1, max(0, d.integer(forKey: "look")))
        auto = d.bool(forKey: "auto")
        dated = d.bool(forKey: "date")
        promptIndex = d.integer(forKey: "prompt") % Copy.prompts.count
        slider.minimumValue = 0
        slider.maximumValue = 1.4
        slider.value = d.object(forKey: "strength") == nil ? 1 : d.float(forKey: "strength")
        build()
        refresh()
        NotificationCenter.default.addObserver(self, selector: #selector(wake),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(rest),
                                               name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    @objc private func wake() {
        UIApplication.shared.isIdleTimerDisabled = true
        if motion.isDeviceMotionAvailable { motion.startDeviceMotionUpdates() }
        camera.start()
        #if targetEnvironment(simulator)
        let act = ProcessInfo.processInfo.environment["HAZE_ACT"]
        if act == "slider" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.showSlider() } }
        if act == "shoot" || act == "result" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.shoot() } }
        if act == "result" { DispatchQueue.main.asyncAfter(deadline: .now() + 6) { self.openLast() } }
        #endif
    }

    @objc private func rest() {
        UIApplication.shared.isIdleTimerDisabled = false
        motion.stopDeviceMotionUpdates()
        camera.stop()
    }

    // MARK: Layout

    private func build() {
        autoButton = chip("timer", "Auto shot", #selector(toggleAuto))
        dateButton = chip("calendar", "Date stamp", #selector(toggleDate))
        let open = chip("photo.on.rectangle", "Add haze to a saved photo", #selector(pick))
        let tools = UIStackView(arrangedSubviews: [autoButton, dateButton, open])
        tools.spacing = 8

        frameBox.backgroundColor = Theme.black
        frameBox.clipsToBounds = true
        Theme.outline(frameBox, radius: 26)
        frameBox.layer.borderWidth = 3
        frameBox.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped(_:))))

        prompt.titleLabel?.font = Theme.font(15, .bold)
        prompt.setTitleColor(Theme.black, for: .normal)
        prompt.backgroundColor = Theme.cream
        prompt.contentEdgeInsets = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
        prompt.accessibilityHint = "Shows another idea"
        prompt.addTarget(self, action: #selector(nextPrompt), for: .touchUpInside)
        Theme.outline(prompt, radius: 18)

        hint.font = Theme.font(19, .heavy)
        hint.textColor = Theme.black
        hint.backgroundColor = Theme.pink
        hint.textAlignment = .center
        hint.adjustsFontSizeToFitWidth = true
        hint.minimumScaleFactor = 0.6
        hint.clipsToBounds = true
        hint.text = "point at a light"
        Theme.outline(hint, radius: 23)

        stamp.font = .monospacedDigitSystemFont(ofSize: 17, weight: .bold)
        stamp.textColor = CameraViewController.stampColor
        stamp.text = CameraViewController.stampText()

        sliderBox.backgroundColor = Theme.cream
        Theme.outline(sliderBox, radius: 23)
        sliderBox.isHidden = true
        slider.minimumTrackTintColor = Theme.orange
        slider.maximumTrackTintColor = UIColor.black.withAlphaComponent(0.2)
        slider.accessibilityLabel = "Haze amount"
        slider.addTarget(self, action: #selector(slid), for: .valueChanged)
        let less = small("less"), more = small("more haze")

        let swatches: [(UIColor, UIColor)] = [
            (UIColor(red: 1, green: 0.85, blue: 0.55, alpha: 1), UIColor(red: 0.36, green: 0.2, blue: 0.1, alpha: 1)),
            (UIColor(red: 0.74, green: 0.79, blue: 0.95, alpha: 1), UIColor(red: 0.2, green: 0.24, blue: 0.4, alpha: 1)),
            (UIColor(red: 0.85, green: 0.95, blue: 1, alpha: 1), UIColor(red: 0.6, green: 0.55, blue: 0.4, alpha: 1)),
            (UIColor(red: 1, green: 0.95, blue: 0.85, alpha: 1), UIColor(red: 0.95, green: 0.55, blue: 0.65, alpha: 1)),
            (UIColor(red: 0.95, green: 0.95, blue: 0.93, alpha: 1), UIColor(red: 0.42, green: 0.42, blue: 0.42, alpha: 1))
        ]
        for (i, l) in Look.all.enumerated() {
            let c = swatches[i % swatches.count]
            let b = LookButton(name: l.name, top: c.0, bottom: c.1)
            b.tag = i
            b.accessibilityHint = "Tap again to change the haze amount"
            b.addTarget(self, action: #selector(choose(_:)), for: .touchUpInside)
            lookButtons.append(b)
        }
        let looks = UIStackView(arrangedSubviews: lookButtons)
        looks.distribution = .fillEqually

        shutter.backgroundColor = Theme.cream
        Theme.outline(shutter, radius: 38)
        shutter.layer.borderWidth = 4
        shutterHeart.path = Theme.heart(17).cgPath
        shutterHeart.position = CGPoint(x: 38, y: 38)
        shutterHeart.fillColor = Theme.orange.cgColor
        shutterHeart.contentsScale = UIScreen.main.scale
        shutter.layer.addSublayer(shutterHeart)
        shutter.accessibilityLabel = "Take photo"
        shutter.addTarget(self, action: #selector(shoot), for: .touchUpInside)

        thumb.backgroundColor = Theme.cream
        thumb.clipsToBounds = true
        thumb.imageView?.contentMode = .scaleAspectFill
        thumb.accessibilityLabel = "Last photo"
        thumb.addTarget(self, action: #selector(openLast), for: .touchUpInside)
        thumb.isEnabled = false
        Theme.outline(thumb, radius: 14)
        let flip = chip("camera.rotate", "Switch camera", #selector(flipCamera))
        flip.backgroundColor = Theme.cream

        for v in [meter, tools, frameBox, bow, looks, shutter, thumb, flip] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        for v in [preview, guide, prompt, stamp, hint, sliderBox] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            frameBox.addSubview(v)
        }
        for v in [less, slider, more] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            sliderBox.addSubview(v)
        }
        let s = view.safeAreaLayoutGuide
        let wide = frameBox.widthAnchor.constraint(equalTo: view.widthAnchor, constant: -20)
        wide.priority = .defaultHigh
        let centred = frameBox.centerYAnchor.constraint(equalTo: s.centerYAnchor, constant: -50)
        centred.priority = .defaultLow
        NSLayoutConstraint.activate([
            meter.topAnchor.constraint(equalTo: s.topAnchor, constant: 10),
            meter.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 16),
            meter.trailingAnchor.constraint(equalTo: tools.leadingAnchor, constant: -8),
            meter.heightAnchor.constraint(equalToConstant: 50),
            tools.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -14),
            tools.centerYAnchor.constraint(equalTo: meter.centerYAnchor),
            frameBox.topAnchor.constraint(greaterThanOrEqualTo: meter.bottomAnchor, constant: 8),
            frameBox.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            frameBox.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -20),
            frameBox.heightAnchor.constraint(equalTo: frameBox.widthAnchor, multiplier: 4.0 / 3),
            wide, centred,
            bow.widthAnchor.constraint(equalToConstant: 60),
            bow.heightAnchor.constraint(equalToConstant: 48),
            bow.centerXAnchor.constraint(equalTo: frameBox.leadingAnchor, constant: 20),
            bow.centerYAnchor.constraint(equalTo: frameBox.bottomAnchor, constant: -4),
            prompt.topAnchor.constraint(equalTo: frameBox.topAnchor, constant: 14),
            prompt.centerXAnchor.constraint(equalTo: frameBox.centerXAnchor),
            prompt.heightAnchor.constraint(equalToConstant: 36),
            hint.bottomAnchor.constraint(equalTo: frameBox.bottomAnchor, constant: -16),
            hint.centerXAnchor.constraint(equalTo: frameBox.centerXAnchor),
            hint.heightAnchor.constraint(equalToConstant: 46),
            hint.widthAnchor.constraint(equalTo: frameBox.widthAnchor, multiplier: 0.74),
            stamp.trailingAnchor.constraint(equalTo: frameBox.trailingAnchor, constant: -16),
            stamp.bottomAnchor.constraint(equalTo: hint.topAnchor, constant: -8),
            sliderBox.centerXAnchor.constraint(equalTo: hint.centerXAnchor),
            sliderBox.bottomAnchor.constraint(equalTo: hint.bottomAnchor),
            sliderBox.heightAnchor.constraint(equalTo: hint.heightAnchor),
            sliderBox.widthAnchor.constraint(equalTo: frameBox.widthAnchor, constant: -28),
            less.leadingAnchor.constraint(equalTo: sliderBox.leadingAnchor, constant: 14),
            less.centerYAnchor.constraint(equalTo: sliderBox.centerYAnchor),
            slider.leadingAnchor.constraint(equalTo: less.trailingAnchor, constant: 8),
            slider.trailingAnchor.constraint(equalTo: more.leadingAnchor, constant: -8),
            slider.centerYAnchor.constraint(equalTo: sliderBox.centerYAnchor),
            more.trailingAnchor.constraint(equalTo: sliderBox.trailingAnchor, constant: -14),
            more.centerYAnchor.constraint(equalTo: sliderBox.centerYAnchor),
            looks.topAnchor.constraint(greaterThanOrEqualTo: frameBox.bottomAnchor, constant: 10),
            looks.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 10),
            looks.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -10),
            looks.heightAnchor.constraint(equalToConstant: 68),
            shutter.topAnchor.constraint(equalTo: looks.bottomAnchor, constant: 8),
            shutter.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            shutter.widthAnchor.constraint(equalToConstant: 76),
            shutter.heightAnchor.constraint(equalToConstant: 76),
            shutter.bottomAnchor.constraint(equalTo: s.bottomAnchor, constant: -10),
            thumb.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 26),
            thumb.centerYAnchor.constraint(equalTo: shutter.centerYAnchor),
            thumb.widthAnchor.constraint(equalToConstant: 54),
            thumb.heightAnchor.constraint(equalToConstant: 54),
            flip.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -30),
            flip.centerYAnchor.constraint(equalTo: shutter.centerYAnchor)
        ])
        for v in [preview, guide] as [UIView] {
            NSLayoutConstraint.activate([
                v.topAnchor.constraint(equalTo: frameBox.topAnchor), v.bottomAnchor.constraint(equalTo: frameBox.bottomAnchor),
                v.leadingAnchor.constraint(equalTo: frameBox.leadingAnchor), v.trailingAnchor.constraint(equalTo: frameBox.trailingAnchor)
            ])
        }
        bow.transform = CGAffineTransform(rotationAngle: -0.25)
        prompt.transform = CGAffineTransform(rotationAngle: -0.025)
    }

    private func small(_ t: String) -> UILabel {
        let l = UILabel()
        l.text = t
        l.font = Theme.font(14, .bold)
        l.textColor = Theme.black
        l.setContentCompressionResistancePriority(.required, for: .horizontal)
        l.setContentHuggingPriority(.required, for: .horizontal)
        return l
    }

    private func chip(_ name: String, _ title: String, _ action: Selector) -> UIButton {
        let b = UIButton(type: .custom)
        b.setImage(UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .bold)), for: .normal)
        b.tintColor = Theme.black
        b.accessibilityLabel = title
        b.addTarget(self, action: action, for: .touchUpInside)
        b.widthAnchor.constraint(equalToConstant: 46).isActive = true
        b.heightAnchor.constraint(equalToConstant: 46).isActive = true
        Theme.outline(b, radius: 23)
        return b
    }

    private func refresh() {
        for b in lookButtons { b.pick(b.tag == picked) }
        for (b, on) in [(autoButton, auto), (dateButton, dated)] {
            b.backgroundColor = on ? Theme.pink : .clear
            b.accessibilityTraits = on ? [.button, .selected] : .button
        }
        stamp.isHidden = !dated
        prompt.setTitle("go find: " + Copy.prompts[promptIndex], for: .normal)
        let next = Look.all[picked].scaled(CGFloat(slider.value))
        lock.lock()
        sharedLook = next
        lock.unlock()
        let d = UserDefaults.standard
        d.set(picked, forKey: "look")
        d.set(auto, forKey: "auto")
        d.set(dated, forKey: "date")
        d.set(promptIndex, forKey: "prompt")
        d.set(slider.value, forKey: "strength")
    }

    // MARK: Actions

    @objc private func choose(_ b: LookButton) {
        if b.tag == picked { showSlider() } else { picked = b.tag }
        refresh()
    }

    private func showSlider() {
        sliderBox.isHidden = false
        hint.isHidden = true
        hideSlider?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.sliderBox.isHidden = true
            self?.hint.isHidden = false
        }
        hideSlider = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: item)
    }

    @objc private func slid() {
        showSlider()
        refresh()
    }

    @objc private func toggleAuto() {
        auto.toggle()
        readySince = nil
        say(auto ? "auto shot is on" : "auto shot is off")
        refresh()
    }

    @objc private func toggleDate() {
        dated.toggle()
        refresh()
    }

    @objc private func nextPrompt() {
        promptIndex = (promptIndex + 1) % Copy.prompts.count
        refresh()
    }

    @objc private func flipCamera() { camera.flip() }

    @objc private func tapped(_ g: UITapGestureRecognizer) {
        let p = g.location(in: frameBox)
        guard frameBox.bounds.width > 0, sliderBox.isHidden else { return }
        camera.focus(at: CGPoint(x: p.x / frameBox.bounds.width, y: p.y / frameBox.bounds.height))
    }

    @objc private func shoot() {
        guard !busy else { return }
        busy = true
        haptic.impactOccurred()
        UIView.animate(withDuration: 0.09, animations: {
            self.shutter.transform = CGAffineTransform(scaleX: 0.86, y: 0.86)
        }, completion: { _ in
            UIView.animate(withDuration: 0.2) { self.shutter.transform = .identity }
        })
        preview.alpha = 0.15
        UIView.animate(withDuration: 0.3) { self.preview.alpha = 1 }
        camera.shoot()
    }

    @objc private func openLast() {
        guard let l = last, presentedViewController == nil else { return }
        present(ResultViewController(image: l.image, data: l.data), animated: true)
    }

    @objc private func pick() {
        let p = UIImagePickerController()
        p.sourceType = .photoLibrary
        p.delegate = self
        present(p, animated: true)
    }

    /// Shows a short message where the tips go.
    private func say(_ t: String) {
        sayUntil = CACurrentMediaTime() + 1.4
        hint.text = t
    }

    private func finish(_ message: String) {
        DispatchQueue.main.async {
            self.busy = false
            self.say(message)
        }
    }

    /// The new photo pops out like a print, then drops into the corner.
    private func popOut(_ image: UIImage) {
        let w = frameBox.bounds.width * 0.62
        let h = w * image.size.height / max(1, image.size.width)
        let card = UIView(frame: CGRect(x: 0, y: 0, width: w + 16, height: h + 40))
        card.backgroundColor = .white
        card.layer.shadowOpacity = 0.4
        card.layer.shadowRadius = 12
        let pic = UIImageView(image: image)
        pic.frame = CGRect(x: 8, y: 8, width: w, height: h)
        card.addSubview(pic)
        card.isUserInteractionEnabled = false
        card.center = frameBox.center
        card.transform = CGAffineTransform(scaleX: 0.2, y: 0.2)
        view.addSubview(card)
        UIView.animate(withDuration: 0.45, delay: 0, usingSpringWithDamping: 0.6, initialSpringVelocity: 0.5, options: [], animations: {
            card.transform = CGAffineTransform(rotationAngle: -0.07)
        }, completion: { _ in
            UIView.animate(withDuration: 0.35, delay: 0.6, options: .curveEaseIn, animations: {
                card.center = self.thumb.center
                card.transform = CGAffineTransform(rotationAngle: 0.3).scaledBy(x: 0.12, y: 0.12)
            }, completion: { _ in
                card.removeFromSuperview()
                self.thumb.setImage(image, for: .normal)
                self.thumb.isEnabled = true
            })
        })
    }

    // MARK: Saving

    static let stampColor = UIColor(red: 1, green: 0.62, blue: 0.25, alpha: 1)

    static func stampText() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "''yy MM dd"
        return f.string(from: Date())
    }

    private static func stamped(_ cg: CGImage) -> UIImage {
        let size = CGSize(width: cg.width, height: cg.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIImage(cgImage: cg).draw(in: CGRect(origin: .zero, size: size))
            let glow = NSShadow()
            glow.shadowColor = UIColor(red: 1, green: 0.3, blue: 0.1, alpha: 0.9)
            glow.shadowBlurRadius = size.width * 0.012
            let text = NSAttributedString(string: stampText(), attributes: [
                .font: UIFont.monospacedDigitSystemFont(ofSize: size.width * 0.045, weight: .bold),
                .foregroundColor: stampColor, .shadow: glow
            ])
            let t = text.size()
            text.draw(at: CGPoint(x: size.width * 0.95 - t.width, y: size.height * 0.95 - t.height))
        }
    }

    private static func askToSave(_ done: @escaping (Bool) -> Void) {
        if #available(iOS 14, *) {
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { done($0 == .authorized || $0 == .limited) }
        } else {
            PHPhotoLibrary.requestAuthorization { done($0 == .authorized) }
        }
    }

    /// Adds the look, then saves a JPEG to Photos.
    private func develop(_ data: Data) {
        let look = lockedLook()
        let withDate = dated
        work.async {
            autoreleasepool {
                guard var img = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
                    self.finish("can't read that photo")
                    return
                }
                let k = min(1, 2400 / max(img.extent.width, img.extent.height))
                if k < 1 {
                    let size = CGRect(x: 0, y: 0, width: floor(img.extent.width * k), height: floor(img.extent.height * k))
                    img = img.clampedToExtent()
                        .applyingFilter("CILanczosScaleTransform", parameters: ["inputScale": k, "inputAspectRatio": 1.0])
                        .cropped(to: size)
                }
                let out = look.apply(to: img)
                guard let cg = Look.context.createCGImage(out, from: out.extent, format: .RGBA8,
                                                          colorSpace: CGColorSpace(name: CGColorSpace.sRGB)) else {
                    self.finish("that didn't work, try again")
                    return
                }
                let final = withDate ? CameraViewController.stamped(cg) : UIImage(cgImage: cg)
                guard let jpg = final.jpegData(compressionQuality: 0.9) else {
                    self.finish("that didn't work, try again")
                    return
                }
                DispatchQueue.main.async {
                    self.last = (final, jpg)
                    self.popOut(final)
                }
                CameraViewController.askToSave { allowed in
                    guard allowed else {
                        self.finish("turn on Photos in Settings")
                        return
                    }
                    PHPhotoLibrary.shared().performChanges({
                        PHAssetCreationRequest.forAsset().addResource(with: .photo, data: jpg, options: nil)
                    }, completionHandler: { ok, _ in
                        self.finish(ok ? "saved to Photos" : "couldn't save, check storage")
                    })
                }
            }
        }
    }

    private func lockedLook() -> Look {
        lock.lock()
        defer { lock.unlock() }
        return sharedLook
    }

    /// Sideways lean in degrees. Nil when the phone points up or down, or there is no sensor.
    private func lean() -> Double? {
        guard let g = motion.deviceMotion?.gravity, hypot(g.x, g.y) > 0.5 else { return nil }
        return abs(atan2(g.x, -g.y) * 180 / .pi)
    }
}

extension CameraViewController: CameraDelegate {
    func camera(_ camera: Camera, frame: CIImage) {
        // Skip a frame when the last one is still being drawn.
        lock.lock()
        let skip = drawing
        if !skip { drawing = true }
        let look = sharedLook
        lock.unlock()
        if skip { return }
        let k = min(1, 720 / frame.extent.width)
        let out = look.apply(to: frame.transformed(by: CGAffineTransform(scaleX: k, y: k)))
        DispatchQueue.main.async {
            self.preview.show(out) {
                self.lock.lock()
                self.drawing = false
                self.lock.unlock()
            }
        }
    }

    func camera(_ camera: Camera, advice: Advice) {
        meter.show(advice.score, ready: advice.ready)
        guide.update(advice)
        shutter.backgroundColor = advice.ready ? Theme.pink : Theme.cream
        if CACurrentMediaTime() > sayUntil {
            var text = advice.text
            if advice.ready, let l = lean(), l < 2.5 { text = "tilt it a bit, then snap" }
            if hint.text != text { hint.text = text }
        }
        if advice.ready && !wasReady { haptic.impactOccurred() }
        wasReady = advice.ready

        let now = CACurrentMediaTime()
        guard advice.ready else {
            readySince = nil
            return
        }
        let since = readySince ?? now
        readySince = since
        if auto, presentedViewController == nil, !busy, now - since > 0.8, now - lastAuto > 4 {
            lastAuto = now
            shoot()
        }
    }

    func camera(_ camera: Camera, photo: Data?) {
        if let d = photo { develop(d) } else { finish("that didn't work, try again") }
    }

    func cameraFailed(_ camera: Camera, message: String) {
        sayUntil = .greatestFiniteMagnitude
        hint.numberOfLines = 2
        hint.text = message
    }
}

extension CameraViewController: UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    func imagePickerController(_ picker: UIImagePickerController,
                               didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        picker.dismiss(animated: true)
        let url = info[.imageURL] as? URL
        let image = info[.originalImage] as? UIImage
        busy = true
        say("adding haze")
        DispatchQueue.global(qos: .userInitiated).async {
            var data: Data?
            if let u = url { data = try? Data(contentsOf: u) }
            if data == nil { data = image?.jpegData(compressionQuality: 0.95) }
            DispatchQueue.main.async {
                if let d = data { self.develop(d) } else { self.finish("can't open that photo") }
            }
        }
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
    }
}

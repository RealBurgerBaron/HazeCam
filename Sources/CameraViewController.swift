import UIKit
import Photos
import CoreImage

final class CameraViewController: UIViewController {
    private let camera = Camera()
    private let box = UIView()
    private let preview = PreviewView()
    private let guide = GuideView()
    private let card = ScoreCard()
    private let stamp = UILabel()
    private let slider = UISlider()
    private let sliderBox = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterialDark))
    private let shutter = UIButton(type: .custom)
    private let shutterFill = UIView()
    private let thumb = UIButton(type: .custom)
    private var autoButton = UIButton()
    private var dateButton = UIButton()
    private var hazeButton = UIButton()
    private var lookButtons: [UIButton] = []
    private let haptic = UIImpactFeedbackGenerator(style: .medium)
    private let work = DispatchQueue(label: "haze.save", qos: .userInitiated)

    // Shared between the main queue and the video queue.
    private let lock = NSLock()
    private var sharedLook = Look.all[0]
    private var drawing = false

    private var picked = 0
    private var auto = false
    private var dated = false
    private var last: Shot?
    private var advice: Advice?
    private var shotAdvice: Advice?
    private var readySince: CFTimeInterval?
    private var lastAuto: CFTimeInterval = 0
    private var sayUntil: CFTimeInterval = 0
    private var wasReady = false
    private var busy = false

    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        camera.delegate = self
        let d = UserDefaults.standard
        picked = min(Look.all.count - 1, max(0, d.integer(forKey: "look")))
        auto = d.bool(forKey: "auto")
        dated = d.bool(forKey: "date")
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
        busy = false
        UIApplication.shared.isIdleTimerDisabled = true
        camera.start()
        #if targetEnvironment(simulator)
        let act = ProcessInfo.processInfo.environment["HAZE_ACT"]
        if act == "teach" || act == "taste" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.teach() } }
        if act == "slider" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.toggleSlider() } }
        if act == "shoot" || act == "result" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.shoot() } }
        if act == "result" { DispatchQueue.main.asyncAfter(deadline: .now() + 6) { self.openLast() } }
        #endif
    }

    @objc private func rest() {
        UIApplication.shared.isIdleTimerDisabled = false
        camera.stop()
    }

    // MARK: Layout

    private func build() {
        autoButton = icon("a.circle", "Auto shot", #selector(toggleAuto))
        dateButton = icon("calendar", "Date stamp", #selector(toggleDate))
        hazeButton = icon("slider.horizontal.3", "Haze amount", #selector(toggleSlider))
        let tools = UIStackView(arrangedSubviews: [autoButton, dateButton, hazeButton,
                                                   icon("heart", "Teach it your style", #selector(teach)),
                                                   icon("photo.on.rectangle", "Add haze to a saved photo", #selector(pick))])
        tools.distribution = .equalSpacing

        box.clipsToBounds = true
        box.backgroundColor = UIColor(white: 0.08, alpha: 1)
        box.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped(_:))))

        stamp.font = .monospacedDigitSystemFont(ofSize: 16, weight: .semibold)
        stamp.textColor = CameraViewController.stampColor
        stamp.text = CameraViewController.stampText()

        sliderBox.layer.cornerRadius = 22
        sliderBox.clipsToBounds = true
        sliderBox.isHidden = true
        slider.minimumTrackTintColor = .white
        slider.accessibilityLabel = "Haze amount"
        slider.addTarget(self, action: #selector(refresh), for: .valueChanged)
        slider.translatesAutoresizingMaskIntoConstraints = false
        sliderBox.contentView.addSubview(slider)
        let name = UILabel()
        name.text = "Haze"
        name.font = .systemFont(ofSize: 15)
        name.textColor = .white
        name.setContentCompressionResistancePriority(.required, for: .horizontal)
        name.setContentHuggingPriority(.required, for: .horizontal)
        name.translatesAutoresizingMaskIntoConstraints = false
        sliderBox.contentView.addSubview(name)
        name.leadingAnchor.constraint(equalTo: sliderBox.leadingAnchor, constant: 18).isActive = true
        name.centerYAnchor.constraint(equalTo: sliderBox.centerYAnchor).isActive = true

        for (i, l) in Look.all.enumerated() {
            let b = UIButton(type: .custom)
            b.tag = i
            b.setTitle(l.name, for: .normal)
            b.addTarget(self, action: #selector(choose(_:)), for: .touchUpInside)
            lookButtons.append(b)
        }
        let looks = UIStackView(arrangedSubviews: lookButtons)
        looks.distribution = .fillEqually

        shutter.layer.cornerRadius = 36
        shutter.layer.borderWidth = 4
        shutter.layer.borderColor = UIColor.white.cgColor
        shutterFill.isUserInteractionEnabled = false
        shutterFill.layer.cornerRadius = 29
        shutterFill.backgroundColor = .white
        shutterFill.frame = CGRect(x: 7, y: 7, width: 58, height: 58)
        shutter.addSubview(shutterFill)
        shutter.accessibilityLabel = "Take photo"
        shutter.addTarget(self, action: #selector(shoot), for: .touchUpInside)

        thumb.backgroundColor = UIColor(white: 0.14, alpha: 1)
        thumb.layer.cornerRadius = 10
        thumb.clipsToBounds = true
        thumb.imageView?.contentMode = .scaleAspectFill
        thumb.accessibilityLabel = "Last photo"
        thumb.addTarget(self, action: #selector(openLast), for: .touchUpInside)
        thumb.isEnabled = false
        thumb.isHidden = true
        let flip = icon("camera.rotate", "Switch camera", #selector(flipCamera))

        for v in [tools, box, looks, shutter, thumb, flip] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        for v in [preview, guide, stamp, card, sliderBox] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            box.addSubview(v)
        }
        let s = view.safeAreaLayoutGuide
        let wide = box.widthAnchor.constraint(equalTo: view.widthAnchor)
        wide.priority = .defaultHigh
        let low = UILayoutGuide()
        view.addLayoutGuide(low)
        NSLayoutConstraint.activate([
            tools.topAnchor.constraint(equalTo: s.topAnchor),
            tools.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 14),
            tools.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -14),
            tools.heightAnchor.constraint(equalToConstant: 46),
            box.topAnchor.constraint(equalTo: tools.bottomAnchor),
            box.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            box.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor),
            box.heightAnchor.constraint(equalTo: box.widthAnchor, multiplier: 4.0 / 3),
            wide,
            card.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 12),
            card.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -12),
            card.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -12),
            card.heightAnchor.constraint(equalToConstant: 68),
            stamp.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -16),
            stamp.bottomAnchor.constraint(equalTo: card.topAnchor, constant: -10),
            sliderBox.topAnchor.constraint(equalTo: box.topAnchor, constant: 12),
            sliderBox.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            sliderBox.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            sliderBox.heightAnchor.constraint(equalToConstant: 48),
            slider.leadingAnchor.constraint(equalTo: name.trailingAnchor, constant: 14),
            slider.trailingAnchor.constraint(equalTo: sliderBox.trailingAnchor, constant: -18),
            slider.centerYAnchor.constraint(equalTo: sliderBox.centerYAnchor),
            looks.topAnchor.constraint(equalTo: box.bottomAnchor, constant: 2),
            looks.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 12),
            looks.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -12),
            looks.heightAnchor.constraint(equalToConstant: 42),
            low.topAnchor.constraint(equalTo: looks.bottomAnchor),
            low.bottomAnchor.constraint(equalTo: s.bottomAnchor),
            low.heightAnchor.constraint(greaterThanOrEqualToConstant: 76),
            shutter.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            shutter.centerYAnchor.constraint(equalTo: low.centerYAnchor),
            shutter.widthAnchor.constraint(equalToConstant: 72),
            shutter.heightAnchor.constraint(equalToConstant: 72),
            thumb.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 28),
            thumb.centerYAnchor.constraint(equalTo: shutter.centerYAnchor),
            thumb.widthAnchor.constraint(equalToConstant: 48),
            thumb.heightAnchor.constraint(equalToConstant: 48),
            flip.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -28),
            flip.centerYAnchor.constraint(equalTo: shutter.centerYAnchor)
        ])
        for v in [preview, guide] as [UIView] {
            NSLayoutConstraint.activate([
                v.topAnchor.constraint(equalTo: box.topAnchor), v.bottomAnchor.constraint(equalTo: box.bottomAnchor),
                v.leadingAnchor.constraint(equalTo: box.leadingAnchor), v.trailingAnchor.constraint(equalTo: box.trailingAnchor)
            ])
        }
    }

    private func icon(_ name: String, _ title: String, _ action: Selector) -> UIButton {
        let b = UIButton(type: .custom)
        b.setImage(UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .regular)), for: .normal)
        b.tintColor = .white
        b.accessibilityLabel = title
        b.addTarget(self, action: action, for: .touchUpInside)
        b.widthAnchor.constraint(equalToConstant: 48).isActive = true
        b.heightAnchor.constraint(equalToConstant: 46).isActive = true
        return b
    }

    @objc private func refresh() {
        for b in lookButtons {
            let on = b.tag == picked
            b.titleLabel?.font = .systemFont(ofSize: 15, weight: on ? .semibold : .regular)
            b.setTitleColor(on ? Theme.accent : Theme.quiet, for: .normal)
            b.accessibilityTraits = on ? [.button, .selected] : .button
        }
        for (b, on) in [(autoButton, auto), (dateButton, dated), (hazeButton, !sliderBox.isHidden)] {
            b.tintColor = on ? Theme.accent : .white
            b.accessibilityTraits = on ? [.button, .selected] : .button
        }
        stamp.isHidden = !dated
        let next = Look.all[picked].scaled(CGFloat(slider.value))
        lock.lock()
        sharedLook = next
        lock.unlock()
        let d = UserDefaults.standard
        d.set(picked, forKey: "look")
        d.set(auto, forKey: "auto")
        d.set(dated, forKey: "date")
        d.set(slider.value, forKey: "strength")
    }

    // MARK: Actions

    @objc private func choose(_ b: UIButton) {
        picked = b.tag
        refresh()
    }

    @objc private func toggleSlider() {
        UIView.transition(with: sliderBox, duration: 0.2, options: .transitionCrossDissolve,
                          animations: { self.sliderBox.isHidden.toggle() })
        refresh()
    }

    @objc private func toggleAuto() {
        auto.toggle()
        readySince = nil
        say(auto ? "Auto shot on" : "Auto shot off", auto ? "Hold still when the popup turns white" : "Press the button to shoot")
        refresh()
    }

    @objc private func toggleDate() {
        dated.toggle()
        refresh()
    }

    @objc private func flipCamera() { camera.flip() }

    @objc private func tapped(_ g: UITapGestureRecognizer) {
        let p = g.location(in: box)
        guard box.bounds.width > 0 else { return }
        camera.focus(at: CGPoint(x: p.x / box.bounds.width, y: p.y / box.bounds.height))
    }

    @objc private func shoot() {
        guard !busy else { return }
        busy = true
        haptic.impactOccurred()
        UIView.animate(withDuration: 0.08, animations: {
            self.shutterFill.transform = CGAffineTransform(scaleX: 0.84, y: 0.84)
        }, completion: { _ in
            UIView.animate(withDuration: 0.18) { self.shutterFill.transform = .identity }
        })
        preview.alpha = 0.1
        UIView.animate(withDuration: 0.25) { self.preview.alpha = 1 }
        shotAdvice = advice
        camera.shoot()
    }

    @objc private func openLast() {
        guard let l = last, presentedViewController == nil else { return }
        present(ResultViewController(shot: l), animated: true)
    }

    @objc private func teach() {
        guard presentedViewController == nil else { return }
        present(TeachViewController(), animated: true)
    }

    @objc private func pick() {
        let p = UIImagePickerController()
        p.sourceType = .photoLibrary
        p.delegate = self
        present(p, animated: true)
    }

    /// Shows a short message in the popup.
    private func say(_ title: String, _ detail: String, score: Int? = nil) {
        sayUntil = CACurrentMediaTime() + 1.8
        card.show(score: score, title: title, detail: detail, move: .stay, ready: false)
    }

    private func finish(_ title: String, _ detail: String, score: Int? = nil) {
        DispatchQueue.main.async {
            self.busy = false
            self.say(title, detail, score: score)
        }
    }

    /// The new photo shrinks into the corner.
    private func tuckAway(_ image: UIImage) {
        thumb.setImage(image, for: .normal)
        thumb.isEnabled = true
        thumb.isHidden = false
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let pic = UIImageView(image: image)
        pic.contentMode = .scaleAspectFill
        pic.clipsToBounds = true
        pic.frame = box.frame
        view.addSubview(pic)
        thumb.alpha = 0
        UIView.animate(withDuration: 0.4, delay: 0.15, usingSpringWithDamping: 0.9, initialSpringVelocity: 0, options: [], animations: {
            pic.frame = self.thumb.frame
            pic.layer.cornerRadius = 10
        }, completion: { _ in
            self.thumb.alpha = 1
            pic.removeFromSuperview()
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
                .font: UIFont.monospacedDigitSystemFont(ofSize: size.width * 0.04, weight: .semibold),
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
    private func develop(_ data: Data, score: Int?, tip: String) {
        let look = lockedLook()
        let withDate = dated
        work.async {
            autoreleasepool {
                guard var img = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
                    self.finish("Can't read that photo", "Try another one")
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
                // Phones refuse graphics work from apps in the background, so use the processor there.
                let away = DispatchQueue.main.sync { UIApplication.shared.applicationState == .background }
                let ctx = away ? CIContext(options: Look.options.merging([.useSoftwareRenderer: true]) { $1 }) : Look.context
                guard let cg = ctx.createCGImage(out, from: out.extent, format: .RGBA8,
                                                          colorSpace: CGColorSpace(name: CGColorSpace.sRGB)) else {
                    self.finish("That didn't work", "Try again")
                    return
                }
                let final = withDate ? CameraViewController.stamped(cg) : UIImage(cgImage: cg)
                guard let jpg = final.jpegData(compressionQuality: 0.9) else {
                    self.finish("That didn't work", "Try again")
                    return
                }
                DispatchQueue.main.async {
                    self.last = Shot(image: final, data: jpg, score: score, tip: tip)
                    self.tuckAway(final)
                }
                CameraViewController.askToSave { allowed in
                    guard allowed else {
                        self.finish("Not saved", "Turn on Photos in Settings")
                        return
                    }
                    PHPhotoLibrary.shared().performChanges({
                        PHAssetCreationRequest.forAsset().addResource(with: .photo, data: jpg, options: nil)
                    }, completionHandler: { ok, _ in
                        if ok {
                            self.finish(score.map { "Saved, " + ScoreCard.rating($0).lowercased() } ?? "Saved", tip, score: score)
                        } else {
                            self.finish("Not saved", "Check your storage")
                        }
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
        let k = min(1, 540 / frame.extent.width)
        let out = look.apply(to: frame.transformed(by: CGAffineTransform(scaleX: k, y: k)))
        DispatchQueue.main.async {
            let done = {
                self.lock.lock()
                self.drawing = false
                self.lock.unlock()
            }
            guard self.preview.window != nil else {
                done()
                return
            }
            self.preview.show(out, done: done)
        }
    }

    func camera(_ camera: Camera, advice a: Advice) {
        advice = a
        guide.update(a)
        shutterFill.backgroundColor = a.ready ? Theme.accent : .white
        if CACurrentMediaTime() > sayUntil {
            let detail = a.ready && auto ? "Hold still" : a.text
            card.show(score: a.score, title: a.ready ? "This is the shot" : ScoreCard.rating(a.score),
                      detail: detail, move: a.move, ready: a.ready)
        }
        if a.ready && !wasReady { haptic.impactOccurred() }
        wasReady = a.ready

        let now = CACurrentMediaTime()
        guard a.ready else {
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
        guard let d = photo else {
            finish("That didn't work", "Try again")
            return
        }
        let tip = shotAdvice.map { $0.ready ? "Light and framing both work" : "Next time: " + $0.text.lowercased() } ?? ""
        develop(d, score: shotAdvice?.score, tip: tip)
    }

    func cameraFailed(_ camera: Camera, message: String) {
        sayUntil = .greatestFiniteMagnitude
        card.show(score: nil, title: "Camera is off", detail: message, move: .stay, ready: false)
    }
}

extension CameraViewController: UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    func imagePickerController(_ picker: UIImagePickerController,
                               didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        picker.dismiss(animated: true)
        let url = info[.imageURL] as? URL
        let image = info[.originalImage] as? UIImage
        busy = true
        say("Adding haze", "One moment")
        DispatchQueue.global(qos: .userInitiated).async {
            var data: Data?
            if let u = url { data = try? Data(contentsOf: u) }
            if data == nil { data = image?.jpegData(compressionQuality: 0.95) }
            DispatchQueue.main.async {
                if let d = data { self.develop(d, score: nil, tip: "Haze added") } else { self.finish("Can't open that photo", "Try another one") }
            }
        }
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
    }
}

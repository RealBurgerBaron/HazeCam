import UIKit
import Photos
import CoreImage

final class CameraViewController: UIViewController {
    private let camera = Camera()
    private let preview = PreviewView()
    private let guide = GuideView()
    private let scoreLabel = UILabel()
    private let hintLabel = UILabel()
    private let looks = UISegmentedControl(items: Look.all.map { $0.name })
    private let strength = UISlider()
    private let autoSwitch = UISwitch()
    private let shutter = UIButton(type: .custom)
    private let toast = UILabel()
    private let haptic = UIImpactFeedbackGenerator(style: .medium)
    private let work = DispatchQueue(label: "haze.save", qos: .userInitiated)

    // Read on the video queue, written on the main queue.
    private let lock = NSLock()
    private var sharedLook = Look.all[0]
    private var drawing = false

    private var readySince: CFTimeInterval?
    private var lastAuto: CFTimeInterval = 0
    private var wasReady = false
    private var busy = false

    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.back
        camera.delegate = self
        build()
        lookChanged()
        NotificationCenter.default.addObserver(self, selector: #selector(wake),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(sleep),
                                               name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    @objc private func wake() {
        UIApplication.shared.isIdleTimerDisabled = true
        camera.start()
    }

    @objc private func sleep() {
        UIApplication.shared.isIdleTimerDisabled = false
        camera.stop()
    }

    // MARK: Layout

    private func build() {
        let saved = UserDefaults.standard

        scoreLabel.font = .monospacedDigitSystemFont(ofSize: 32, weight: .bold)
        scoreLabel.textColor = Theme.ink
        scoreLabel.textAlignment = .center
        scoreLabel.text = "0"
        scoreLabel.widthAnchor.constraint(equalToConstant: 64).isActive = true
        hintLabel.font = .systemFont(ofSize: 18, weight: .semibold)
        hintLabel.textColor = Theme.ink
        hintLabel.numberOfLines = 2
        hintLabel.text = "Point at a light"
        let top = UIStackView(arrangedSubviews: [scoreLabel, hintLabel])
        top.spacing = 10
        top.alignment = .center

        looks.selectedSegmentIndex = min(Look.all.count - 1, max(0, saved.integer(forKey: "look")))
        looks.addTarget(self, action: #selector(lookChanged), for: .valueChanged)
        looks.selectedSegmentTintColor = Theme.pink
        looks.setTitleTextAttributes([.foregroundColor: UIColor.black], for: .selected)
        looks.setTitleTextAttributes([.foregroundColor: Theme.ink], for: .normal)

        strength.minimumValue = 0
        strength.maximumValue = 1.4
        strength.value = saved.object(forKey: "strength") == nil ? 1 : saved.float(forKey: "strength")
        strength.addTarget(self, action: #selector(lookChanged), for: .valueChanged)
        strength.accessibilityLabel = "Haze strength"

        autoSwitch.isOn = saved.bool(forKey: "auto")
        autoSwitch.onTintColor = Theme.pink
        autoSwitch.addTarget(self, action: #selector(autoChanged), for: .valueChanged)
        autoSwitch.accessibilityLabel = "Auto shot"
        let row = UIStackView(arrangedSubviews: [label("Haze"), strength, label("Auto shot"), autoSwitch])
        row.spacing = 10
        row.alignment = .center

        shutter.backgroundColor = Theme.ink
        shutter.layer.cornerRadius = 34
        shutter.layer.borderWidth = 5
        shutter.layer.borderColor = Theme.panel.cgColor
        shutter.accessibilityLabel = "Take photo"
        shutter.addTarget(self, action: #selector(shoot), for: .touchUpInside)
        shutter.widthAnchor.constraint(equalToConstant: 68).isActive = true
        shutter.heightAnchor.constraint(equalToConstant: 68).isActive = true
        let open = icon("photo.on.rectangle", "Add haze to a saved photo", #selector(pick))
        let flip = icon("camera.rotate", "Switch camera", #selector(flipCamera))
        let bottom = UIStackView(arrangedSubviews: [open, shutter, flip])
        bottom.distribution = .equalCentering
        bottom.alignment = .center

        toast.backgroundColor = Theme.panel
        toast.textColor = Theme.ink
        toast.font = .systemFont(ofSize: 16, weight: .semibold)
        toast.textAlignment = .center
        toast.numberOfLines = 0
        toast.layer.cornerRadius = 12
        toast.clipsToBounds = true
        toast.alpha = 0

        for v in [preview, guide, top, looks, row, bottom, toast] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        let s = view.safeAreaLayoutGuide
        let fullWidth = preview.widthAnchor.constraint(equalTo: view.widthAnchor)
        fullWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            top.topAnchor.constraint(equalTo: s.topAnchor, constant: 4),
            top.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 10),
            top.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -14),
            top.heightAnchor.constraint(equalToConstant: 48),
            preview.topAnchor.constraint(equalTo: top.bottomAnchor, constant: 4),
            preview.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            preview.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor),
            fullWidth,
            preview.heightAnchor.constraint(equalTo: preview.widthAnchor, multiplier: 4.0 / 3),
            guide.topAnchor.constraint(equalTo: preview.topAnchor),
            guide.bottomAnchor.constraint(equalTo: preview.bottomAnchor),
            guide.leadingAnchor.constraint(equalTo: preview.leadingAnchor),
            guide.trailingAnchor.constraint(equalTo: preview.trailingAnchor),
            looks.topAnchor.constraint(greaterThanOrEqualTo: preview.bottomAnchor, constant: 8),
            looks.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 16),
            looks.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -16),
            looks.heightAnchor.constraint(equalToConstant: 34),
            row.topAnchor.constraint(equalTo: looks.bottomAnchor, constant: 6),
            row.leadingAnchor.constraint(equalTo: looks.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: looks.trailingAnchor),
            row.heightAnchor.constraint(equalToConstant: 36),
            bottom.topAnchor.constraint(equalTo: row.bottomAnchor, constant: 6),
            bottom.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 28),
            bottom.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -28),
            bottom.heightAnchor.constraint(equalToConstant: 68),
            bottom.bottomAnchor.constraint(equalTo: s.bottomAnchor, constant: -8),
            toast.centerXAnchor.constraint(equalTo: preview.centerXAnchor),
            toast.bottomAnchor.constraint(equalTo: preview.bottomAnchor, constant: -16),
            toast.widthAnchor.constraint(equalTo: view.widthAnchor, multiplier: 0.8),
            toast.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
        preview.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped(_:))))
    }

    private func label(_ t: String) -> UILabel {
        let l = UILabel()
        l.text = t
        l.textColor = Theme.ink
        l.font = .systemFont(ofSize: 15)
        l.setContentHuggingPriority(.required, for: .horizontal)
        l.setContentCompressionResistancePriority(.required, for: .horizontal)
        return l
    }

    private func icon(_ name: String, _ title: String, _ action: Selector) -> UIButton {
        let b = UIButton(type: .system)
        b.setImage(UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 24)), for: .normal)
        b.tintColor = Theme.ink
        b.accessibilityLabel = title
        b.addTarget(self, action: action, for: .touchUpInside)
        b.widthAnchor.constraint(equalToConstant: 56).isActive = true
        b.heightAnchor.constraint(equalToConstant: 56).isActive = true
        return b
    }

    // MARK: Actions

    @objc private func lookChanged() {
        let next = Look.all[looks.selectedSegmentIndex].scaled(CGFloat(strength.value))
        lock.lock()
        sharedLook = next
        lock.unlock()
        UserDefaults.standard.set(looks.selectedSegmentIndex, forKey: "look")
        UserDefaults.standard.set(strength.value, forKey: "strength")
    }

    private func currentLook() -> Look {
        lock.lock()
        defer { lock.unlock() }
        return sharedLook
    }

    @objc private func autoChanged() {
        UserDefaults.standard.set(autoSwitch.isOn, forKey: "auto")
        readySince = nil
    }

    @objc private func flipCamera() { camera.flip() }

    @objc private func tapped(_ g: UITapGestureRecognizer) {
        let p = g.location(in: preview)
        guard preview.bounds.width > 0 else { return }
        camera.focus(at: CGPoint(x: p.x / preview.bounds.width, y: p.y / preview.bounds.height))
    }

    @objc private func shoot() {
        guard !busy else { return }
        busy = true
        haptic.impactOccurred()
        preview.alpha = 0.2
        UIView.animate(withDuration: 0.25) { self.preview.alpha = 1 }
        camera.shoot()
    }

    @objc private func pick() {
        let p = UIImagePickerController()
        p.sourceType = .photoLibrary
        p.delegate = self
        present(p, animated: true)
    }

    private func say(_ t: String) {
        toast.text = t
        toast.layer.removeAllAnimations()
        toast.alpha = 1
        UIView.animate(withDuration: 0.4, delay: 1.8, options: []) { self.toast.alpha = 0 }
    }

    private func finish(_ message: String) {
        DispatchQueue.main.async {
            self.busy = false
            self.say(message)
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
        let look = currentLook()
        work.async {
            autoreleasepool {
                guard var img = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
                    self.finish("That photo could not be read")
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
                                                          colorSpace: CGColorSpace(name: CGColorSpace.sRGB)),
                      let jpg = UIImage(cgImage: cg).jpegData(compressionQuality: 0.9) else {
                    self.finish("The photo could not be processed")
                    return
                }
                CameraViewController.askToSave { allowed in
                    guard allowed else {
                        self.finish("Allow Photos access in Settings to save")
                        return
                    }
                    PHPhotoLibrary.shared().performChanges({
                        PHAssetCreationRequest.forAsset().addResource(with: .photo, data: jpg, options: nil)
                    }, completionHandler: { ok, _ in
                        self.finish(ok ? "Saved to Photos" : "Saving failed. Check your storage")
                    })
                }
            }
        }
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
        scoreLabel.text = "\(advice.score)"
        scoreLabel.textColor = advice.ready ? Theme.pink : Theme.ink
        hintLabel.text = advice.ready ? "This one. Take it now" : advice.text
        shutter.backgroundColor = advice.ready ? Theme.pink : Theme.ink
        guide.update(advice)
        if advice.ready && !wasReady { haptic.impactOccurred() }
        wasReady = advice.ready

        let now = CACurrentMediaTime()
        guard advice.ready else {
            readySince = nil
            return
        }
        let since = readySince ?? now
        readySince = since
        if autoSwitch.isOn, presentedViewController == nil, !busy, now - since > 0.8, now - lastAuto > 4 {
            lastAuto = now
            shoot()
        }
    }

    func camera(_ camera: Camera, photo: Data?) {
        if let d = photo { develop(d) } else { finish("The photo did not work. Try again") }
    }

    func cameraFailed(_ camera: Camera, message: String) {
        hintLabel.text = message
    }
}

extension CameraViewController: UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    func imagePickerController(_ picker: UIImagePickerController,
                               didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        picker.dismiss(animated: true)
        let url = info[.imageURL] as? URL
        let image = info[.originalImage] as? UIImage
        busy = true
        say("Adding haze")
        work.async {
            var data: Data?
            if let u = url { data = try? Data(contentsOf: u) }
            if data == nil { data = image?.jpegData(compressionQuality: 0.95) }
            if let d = data { self.develop(d) } else { self.finish("That photo could not be opened") }
        }
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
    }
}

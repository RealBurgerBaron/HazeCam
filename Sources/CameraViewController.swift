import UIKit
import Photos
import CoreImage
import AVFoundation

final class CameraViewController: UIViewController {
    private let camera = Camera()
    private let box = UIView()
    private let preview = PreviewView()
    private let guide = GuideView()
    private let card = HintBar()
    private let zoomButton = UIButton(type: .custom)
    private var zoom: CGFloat = 1
    private var pinchStart: CGFloat = 1
    private var welcome: UIView?
    private let stamp = UILabel()
    private let slider = UISlider()
    private let sliderBox = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterialDark))
    private let shutter = UIButton(type: .custom)
    private let shutterFill = UIView()
    private let shutterGlow = CALayer()
    private var readyLevel = -1  // 0 not yet, 1 looks okay, 2 now
    private let thumb = UIButton(type: .custom)
    private var autoButton = UIButton()
    private var modeButtons: [UIButton] = []
    private var turning: [UIView] = []  // Icons that follow the phone when it is on its side
    private var side = 0
    private let voice = Voice()
    private var moreButton = UIButton()
    private var lookButtons: [UIButton] = []
    private let lookScroll = UIScrollView()
    private let haptic = UIImpactFeedbackGenerator(style: .medium)
    private let work = DispatchQueue(label: "haze.save", qos: .userInitiated)

    // Shared between the main queue and the video queue.
    private let lock = NSLock()
    private var sharedLook = Look.all[0]
    private var drawing = false

    /// Look in use. When `autoLook` is on, the camera picks it.
    private var picked = 0
    private var autoLook = true
    private var flashState = 0  // 0 off, 1 only when dark, 2 always
    private var mode = GuideMode.any
    private var wantedLook = -1
    private var auto = false
    private var dated = false
    private var last: Shot?
    private var advice: Advice?
    /// How each photo should look, in the order they were taken.
    private var orders: [(job: Outbox.Job, look: Look, advice: Advice?)] = []
    private let outbox = Outbox.standard()
    private var working: Set<String> = []  // Photos being finished right now
    private var asked = false
    private var retried: Set<String> = []
    private var restedAt: Date?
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
        autoLook = true  // A filter picked last week should not surprise anyone today
        auto = false  // Never surprise someone who just picked up the phone
        dated = d.bool(forKey: "date")
        slider.minimumValue = 0
        slider.maximumValue = 1.4
        slider.value = d.object(forKey: "strength") == nil ? 1 : d.float(forKey: "strength")
        build()
        refresh()
        var greet = !d.bool(forKey: "welcomed")
        #if targetEnvironment(simulator)
        greet = ProcessInfo.processInfo.environment["HAZE_ACT"] == "welcome"
        #endif
        if greet { showWelcome() }
        NotificationCenter.default.addObserver(self, selector: #selector(wake),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(rest),
                                               name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    @objc private func wake() {
        busy = false
        if let t = restedAt, Date().timeIntervalSince(t) > 600 {
            autoLook = true
            refresh()
        }
        UIApplication.shared.isIdleTimerDisabled = true
        retryWaiting()
        warnExpiry()
        camera.start()
        camera.setMode(mode, solo: auto)
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["HAZE_PEOPLE"] == "1" { mode = .pose }
        refresh()
        let act = ProcessInfo.processInfo.environment["HAZE_ACT"]
        if act == "filler" { mode = .scene; refresh() }
        if act == "teach" || act == "taste" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.teach() } }
        if act == "edit", let cg = camera.demoFrame(), let d = UIImage(cgImage: cg).jpegData(compressionQuality: 0.95) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.openEditor(d) }
        }
        if act == "wardrobe" || act == "outfit" {
            WardrobeViewController.demoCloset()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.outfits() }
        }
        if act == "dump" {
            PhotoShelf.demo()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.dump() }
        }
        if act == "flash" { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.autoLook = false; self.picked = 5; self.refresh() } }
        if act == "zoom" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.stepZoom() } }
        if act == "more" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.more() } }
        if act == "slider" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.toggleSlider() } }
        if act == "shoot" || act == "result" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.shoot() } }
        if act == "burst" { for i in 0..<3 { DispatchQueue.main.asyncAfter(deadline: .now() + 1 + 0.3 * Double(i)) { self.shoot() } } }
        if act == "result" { DispatchQueue.main.asyncAfter(deadline: .now() + 6) { self.openLast() } }
        #endif
    }

    @objc private func rest() {
        UIApplication.shared.isIdleTimerDisabled = false
        voice.stop()
        restedAt = Date()
        camera.stop()
    }

    // MARK: Layout

    private func build() {
        autoButton = icon("timer", "Hands free", #selector(toggleAuto))
        for (i, name) in ["For you", "Pose", "Filler"].enumerated() {
            let b = UIButton(type: .custom)
            b.tag = i
            b.setTitle(name, for: .normal)
            b.heightAnchor.constraint(equalToConstant: 46).isActive = true
            b.addTarget(self, action: #selector(chooseMode(_:)), for: .touchUpInside)
            modeButtons.append(b)
        }
        let modes = UIStackView(arrangedSubviews: modeButtons)
        modes.spacing = 22
        moreButton = icon("ellipsis", "More", #selector(more))
        let tools = UIStackView(arrangedSubviews: [modes, UIStackView(arrangedSubviews: [autoButton, moreButton])])
        turning = [autoButton, moreButton]
        tools.distribution = .equalSpacing

        box.clipsToBounds = true
        box.backgroundColor = UIColor(white: 0.08, alpha: 1)
        box.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped(_:))))

        stamp.font = .monospacedDigitSystemFont(ofSize: 16, weight: .semibold)
        stamp.textColor = Developer.stampColor
        stamp.text = Developer.stampText()

        sliderBox.layer.cornerRadius = 22
        sliderBox.clipsToBounds = true
        sliderBox.isHidden = true
        slider.minimumTrackTintColor = .white
        slider.accessibilityLabel = "Filter strength"
        slider.addTarget(self, action: #selector(refresh), for: .valueChanged)
        slider.translatesAutoresizingMaskIntoConstraints = false
        sliderBox.contentView.addSubview(slider)
        card.another.addTarget(self, action: #selector(another), for: .touchUpInside)
        box.addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinched(_:))))
        zoomButton.titleLabel?.font = .monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
        zoomButton.setTitle("1x", for: .normal)
        zoomButton.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        zoomButton.layer.cornerRadius = 21
        zoomButton.accessibilityLabel = "Zoom"
        zoomButton.addTarget(self, action: #selector(stepZoom), for: .touchUpInside)
        let name = UILabel()
        name.text = "Strength"
        name.font = .systemFont(ofSize: 15)
        name.textColor = .white
        name.setContentCompressionResistancePriority(.required, for: .horizontal)
        name.setContentHuggingPriority(.required, for: .horizontal)
        name.translatesAutoresizingMaskIntoConstraints = false
        sliderBox.contentView.addSubview(name)
        name.leadingAnchor.constraint(equalTo: sliderBox.leadingAnchor, constant: 18).isActive = true
        name.centerYAnchor.constraint(equalTo: sliderBox.centerYAnchor).isActive = true

        for i in [-1] + Look.order {
            let name = i < 0 ? "Auto" : Look.all[i].name
            let b = UIButton(type: .custom)
            b.tag = i
            b.setTitle(name, for: .normal)
            b.addTarget(self, action: #selector(choose(_:)), for: .touchUpInside)
            lookButtons.append(b)
        }
        let strip = UIStackView(arrangedSubviews: lookButtons)
        strip.spacing = 24
        strip.translatesAutoresizingMaskIntoConstraints = false
        let looks = lookScroll
        looks.showsHorizontalScrollIndicator = false
        looks.contentInset = UIEdgeInsets(top: 0, left: 22, bottom: 0, right: 22)
        looks.addSubview(strip)
        NSLayoutConstraint.activate([
            strip.topAnchor.constraint(equalTo: looks.contentLayoutGuide.topAnchor),
            strip.bottomAnchor.constraint(equalTo: looks.contentLayoutGuide.bottomAnchor),
            strip.leadingAnchor.constraint(equalTo: looks.contentLayoutGuide.leadingAnchor),
            strip.trailingAnchor.constraint(equalTo: looks.contentLayoutGuide.trailingAnchor),
            strip.heightAnchor.constraint(equalTo: looks.heightAnchor)
        ])

        shutter.layer.cornerRadius = 36
        shutter.layer.borderWidth = 4
        shutter.layer.borderColor = UIColor.white.cgColor
        shutterGlow.frame = CGRect(x: 0, y: 0, width: 72, height: 72)
        shutterGlow.shadowPath = UIBezierPath(ovalIn: shutterGlow.bounds).cgPath
        shutterGlow.shadowColor = Theme.good.cgColor
        shutterGlow.shadowOpacity = 0.9
        shutterGlow.shadowRadius = 16
        shutterGlow.shadowOffset = .zero
        shutterGlow.opacity = 0
        shutter.layer.addSublayer(shutterGlow)
        shutterFill.isUserInteractionEnabled = false
        shutterFill.layer.cornerRadius = 29
        shutterFill.backgroundColor = .white
        shutterFill.frame = CGRect(x: 7, y: 7, width: 58, height: 58)
        shutter.addSubview(shutterFill)
        showReady(0)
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
        turning += [flip, thumb]

        for v in [tools, box, looks, shutter, thumb, flip] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        for v in [preview, guide, stamp, card, zoomButton, sliderBox] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = v === guide || v === card || v === zoomButton  // These two turn with the phone
            box.addSubview(v)
        }
        let s = view.safeAreaLayoutGuide
        let wide = box.widthAnchor.constraint(equalTo: view.widthAnchor)
        wide.priority = .defaultHigh
        let low = UILayoutGuide()
        view.addLayoutGuide(low)
        NSLayoutConstraint.activate([
            tools.topAnchor.constraint(equalTo: s.topAnchor),
            tools.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 16),
            tools.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -8),
            tools.heightAnchor.constraint(equalToConstant: 46),
            box.topAnchor.constraint(equalTo: tools.bottomAnchor),
            box.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            box.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor),
            box.heightAnchor.constraint(equalTo: box.widthAnchor, multiplier: 4.0 / 3),
            wide,
            stamp.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -16),
            stamp.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -90),
            sliderBox.topAnchor.constraint(equalTo: box.topAnchor, constant: 12),
            sliderBox.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 12),
            sliderBox.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -12),
            sliderBox.heightAnchor.constraint(equalToConstant: 48),
            slider.leadingAnchor.constraint(equalTo: name.trailingAnchor, constant: 14),
            slider.trailingAnchor.constraint(equalTo: sliderBox.trailingAnchor, constant: -18),
            slider.centerYAnchor.constraint(equalTo: sliderBox.centerYAnchor),
            looks.topAnchor.constraint(equalTo: box.bottomAnchor, constant: 2),
            looks.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            looks.trailingAnchor.constraint(equalTo: view.trailingAnchor),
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
        for v in [preview] as [UIView] {
            NSLayoutConstraint.activate([
                v.topAnchor.constraint(equalTo: box.topAnchor), v.bottomAnchor.constraint(equalTo: box.bottomAnchor),
                v.leadingAnchor.constraint(equalTo: box.leadingAnchor), v.trailingAnchor.constraint(equalTo: box.trailingAnchor)
            ])
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        view.layoutIfNeeded()
        placeGuide()
    }

    /// Puts the box and the popup the way up that the phone is held.
    private func placeGuide() {
        let w = box.bounds.width, h = box.bounds.height
        guard w > 0 else { return }
        let turn = CGAffineTransform(rotationAngle: -.pi / 2 * CGFloat(side))
        guide.transform = turn
        guide.bounds = CGRect(x: 0, y: 0, width: side == 0 ? w : h, height: side == 0 ? h : w)
        guide.center = CGPoint(x: w / 2, y: h / 2)
        card.transform = turn
        card.bounds = CGRect(x: 0, y: 0, width: min(side == 0 ? w - 24 : h - 24, 420), height: 68)
        card.center = side == 0 ? CGPoint(x: w / 2, y: h - 46) : CGPoint(x: side < 0 ? 46 : w - 46, y: h / 2)
        zoomButton.bounds = CGRect(x: 0, y: 0, width: 42, height: 42)
        zoomButton.center = CGPoint(x: side < 0 ? w - 30 : side > 0 ? 30 : w - 30, y: side == 0 ? h - 108 : side < 0 ? h - 30 : 30)
        zoomButton.transform = turn
        for v in turning { v.transform = turn }
    }

    private func icon(_ name: String, _ title: String, _ action: Selector) -> UIButton {
        let b = UIButton(type: .custom)
        b.setImage(UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .regular)), for: .normal)
        b.tintColor = .white
        b.accessibilityLabel = title
        b.addTarget(self, action: action, for: .touchUpInside)
        b.widthAnchor.constraint(equalToConstant: 44).isActive = true
        b.heightAnchor.constraint(equalToConstant: 44).isActive = true
        return b
    }

    @objc private func refresh() {
        for b in lookButtons {
            let on = autoLook ? b.tag == -1 : b.tag == picked
            if b.tag == -1 { b.setTitle("Auto", for: .normal) }
            b.titleLabel?.font = .systemFont(ofSize: 15, weight: on ? .semibold : .regular)
            b.setTitleColor(on ? Theme.accent : Theme.quiet, for: .normal)
            b.accessibilityTraits = on ? [.button, .selected] : .button
        }
        for (b, on) in [(autoButton, auto)] {
            b.tintColor = on ? .black : .white
            b.backgroundColor = on ? Theme.accent : .clear
            b.layer.cornerRadius = 22
            b.accessibilityTraits = on ? [.button, .selected] : .button
        }
        for b in modeButtons {
            let on = b.tag == mode.rawValue
            b.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
            b.setTitleColor(on ? .white : Theme.quiet, for: .normal)
            b.alpha = 1
            b.accessibilityTraits = on ? [.button, .selected] : .button
        }
        if let b = lookButtons.first(where: { autoLook ? $0.tag == -1 : $0.tag == picked }), lookScroll.bounds.width > 0 {
            lookScroll.scrollRectToVisible(b.frame.insetBy(dx: -40, dy: 0), animated: true)
        }
        stamp.isHidden = !dated
        guide.isHidden = !sliderBox.isHidden
        let next = Look.all[picked].scaled(CGFloat(slider.value))
        lock.lock()
        sharedLook = next
        lock.unlock()
        camera.setDeep(next.name == "Dark")
        camera.setPlain(next.name == "No filter")
        let flash = next.flash && mode != .scene ? 2 : 0  // Always on: automatic flash skips bright places
        if flash != flashState {
            flashState = flash
            camera.setFlash(flash > 0, always: flash == 2)
        }
        let d = UserDefaults.standard
        d.set(picked, forKey: "look")
        d.set(auto, forKey: "auto")
        d.set(dated, forKey: "date")
        d.set(slider.value, forKey: "strength")
    }

    // MARK: Actions

    @objc private func choose(_ b: UIButton) {
        autoLook = b.tag == -1
        if !autoLook { picked = b.tag } else if Look.all[picked].flash { picked = 0 }
        refresh()
        if autoLook {
            say("Auto picks the filter for you", "")
        } else {
            let n = Look.all[picked].name
            say(Look.about(n), "")
        }
    }

    /// Everything that is not needed for a shot, in words.
    @objc private func more() {
        guard presentedViewController == nil else { return }
        let m = UIAlertController(title: Expiry.text(Expiry.date()), message: nil, preferredStyle: .actionSheet)
        m.overrideUserInterfaceStyle = .dark
        m.view.tintColor = .white
        m.addAction(UIAlertAction(title: auto ? "Hands free: on" : "Hands free: off", style: .default) { _ in self.toggleAuto() })
        m.addAction(UIAlertAction(title: "Photo dump", style: .default) { _ in self.dump() })
        m.addAction(UIAlertAction(title: "Edit a photo", style: .default) { _ in self.pick() })
        m.addAction(UIAlertAction(title: "Outfit ideas", style: .default) { _ in self.outfits() })
        m.addAction(UIAlertAction(title: "Filter strength", style: .default) { _ in self.toggleSlider() })
        m.addAction(UIAlertAction(title: dated ? "Date on photo: on" : "Date on photo: off", style: .default) { _ in self.toggleDate() })
        m.addAction(UIAlertAction(title: "How it works", style: .default) { _ in self.showWelcome() })
        m.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        m.popoverPresentationController?.sourceView = moreButton
        present(m, animated: true)
    }

    @objc private func toggleSlider() {
        UIView.transition(with: sliderBox, duration: 0.2, options: .transitionCrossDissolve,
                          animations: { self.sliderBox.isHidden.toggle() })
        refresh()
    }

    @objc private func toggleAuto() {
        auto.toggle()
        readySince = nil
        camera.setMode(mode, solo: auto)
        say(auto ? "Hands free on" : "Hands free off", auto ? "Stand the phone up" : "Press the button to take a photo")
        if auto { voice.say("Hands free is on. Stand in front of the phone.", now: true) } else { voice.stop() }
        refresh()
    }

    @objc private func chooseMode(_ b: UIButton) {
        mode = GuideMode(rawValue: b.tag) ?? .any
        camera.setMode(mode, solo: auto)
        sayUntil = 0
        refresh()
    }

    @objc private func another() {
        guard advice?.plan != nil else { return }
        haptic.impactOccurred()
        sayUntil = 0
        camera.anotherIdea()
    }

    @objc private func toggleDate() {
        dated.toggle()
        refresh()
    }

    @objc private func flipCamera() {
        setZoom(1)
        camera.flip()
    }

    @objc private func pinched(_ g: UIPinchGestureRecognizer) {
        if g.state == .began { pinchStart = zoom }
        setZoom(pinchStart * g.scale)
    }

    @objc private func stepZoom() {
        haptic.impactOccurred()
        setZoom(zoom > 1.05 ? 1 : 2)
    }

    private func setZoom(_ z: CGFloat) {
        zoom = min(5, max(1, z))
        let whole = abs(zoom - zoom.rounded()) < 0.05
        zoomButton.setTitle(whole ? "\(Int(zoom.rounded()))x" : String(format: "%.1fx", Double(zoom)), for: .normal)
        zoomButton.setTitleColor(zoom > 1.05 ? Theme.accent : .white, for: .normal)
        camera.setZoom(zoom)
    }

    /// The button fills up and glows when it is time.
    private func showReady(_ level: Int) {
        guard level != readyLevel else { return }
        readyLevel = level
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.25)
        shutterGlow.opacity = level == 2 ? 1 : 0
        CATransaction.commit()
        UIView.animate(withDuration: 0.25, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState], animations: {
            self.shutterFill.backgroundColor = Theme.good.withAlphaComponent(level == 0 ? 0.88 : 1)
        }, completion: nil)
    }

    @objc private func startGuide() {
        UserDefaults.standard.set(true, forKey: "welcomed")
        let w = welcome
        welcome = nil
        UIView.animate(withDuration: 0.25, animations: { w?.alpha = 0 }, completion: { _ in w?.removeFromSuperview() })
    }

    /// The name sits in a box that glows, the way the guide does.
    private func showWelcome() {
        guard welcome == nil else { return }
        let v = UIView()
        v.backgroundColor = .black
        v.accessibilityViewIsModal = true
        let sample = UIView()
        sample.layer.cornerRadius = 26
        sample.layer.borderWidth = 3
        sample.layer.borderColor = UIColor.white.cgColor
        sample.layer.shadowColor = Theme.good.cgColor
        sample.layer.shadowRadius = 18
        sample.layer.shadowOffset = .zero
        sample.layer.shadowOpacity = 0
        let logo = UILabel()
        logo.text = Theme.name
        logo.font = Theme.font(42)
        logo.textColor = .white
        logo.textAlignment = .center
        logo.adjustsFontSizeToFitWidth = true
        logo.accessibilityLabel = "BurgerBooth"
        let l = UILabel()
        l.numberOfLines = 0
        l.textAlignment = .center
        l.textColor = .white
        l.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: Theme.font(20), maximumPointSize: 28)
        l.text = "Fill the box.\nWhen it glows, take the photo."
        let b = UIButton(type: .custom)
        b.setTitle("Got it", for: .normal)
        b.setTitleColor(.black, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        b.backgroundColor = Theme.good
        b.layer.cornerRadius = 26
        b.addTarget(self, action: #selector(startGuide), for: .touchUpInside)
        view.addSubview(v)
        v.frame = view.bounds
        v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        for x in [sample, logo, l, b] as [UIView] {
            x.translatesAutoresizingMaskIntoConstraints = false
            v.addSubview(x)
        }
        let s = v.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            sample.centerXAnchor.constraint(equalTo: v.centerXAnchor),
            sample.centerYAnchor.constraint(equalTo: v.centerYAnchor, constant: -110),
            sample.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 40),
            sample.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -40),
            sample.heightAnchor.constraint(equalToConstant: 210),
            logo.centerYAnchor.constraint(equalTo: sample.centerYAnchor),
            logo.leadingAnchor.constraint(equalTo: sample.leadingAnchor, constant: 24),
            logo.trailingAnchor.constraint(equalTo: sample.trailingAnchor, constant: -24),
            l.topAnchor.constraint(equalTo: sample.bottomAnchor, constant: 44),
            l.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 20),
            l.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -20),
            b.bottomAnchor.constraint(equalTo: s.bottomAnchor, constant: -28),
            b.centerXAnchor.constraint(equalTo: v.centerXAnchor),
            b.widthAnchor.constraint(equalToConstant: 200),
            b.heightAnchor.constraint(equalToConstant: 52)
        ])
        welcome = v
        if UIAccessibility.isReduceMotionEnabled {
            sample.layer.borderWidth = 8
            sample.layer.shadowOpacity = 1
            return
        }
        for (path, low, high) in [("borderWidth", 3, 8), ("shadowOpacity", 0, 1)] as [(String, CGFloat, CGFloat)] {
            let a = CABasicAnimation(keyPath: path)
            a.fromValue = low
            a.toValue = high
            a.duration = 1.4
            a.autoreverses = true
            a.repeatCount = .infinity
            a.isRemovedOnCompletion = false
            a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            sample.layer.add(a, forKey: path)
        }
    }

    @objc private func tapped(_ g: UITapGestureRecognizer) {
        if !sliderBox.isHidden {
            toggleSlider()
            return
        }
        let p = g.location(in: box)
        guard box.bounds.width > 0 else { return }
        camera.focus(at: CGPoint(x: p.x / box.bounds.width, y: p.y / box.bounds.height))
    }

    @objc private func shoot() {
        guard !busy else { return }
        guard orders.count + working.count < 5 else {
            say("Saving photos. One moment", "")
            return
        }
        busy = true
        haptic.impactOccurred()
        UIView.animate(withDuration: 0.08, animations: {
            self.shutterFill.transform = CGAffineTransform(scaleX: 0.84, y: 0.84)
        }, completion: { _ in
            UIView.animate(withDuration: 0.18) { self.shutterFill.transform = .identity }
        })
        preview.alpha = 0.1
        UIView.animate(withDuration: 0.25) { self.preview.alpha = 1 }
        let look = lockedLook()
        let job = Outbox.Job(id: UUID().uuidString, look: look.name, strength: Double(slider.value), dated: dated, taken: Date())
        orders.append((job, look, advice))
        camera.shoot()
    }

    @objc private func openLast() {
        guard let l = last, presentedViewController == nil else { return }
        let r = ResultViewController(shot: l)
        r.onEdit = { [weak self] in self?.openEditor(l.original) }
        present(r, animated: true)
    }

    private func openEditor(_ data: Data) {
        guard presentedViewController == nil else {
            dismiss(animated: false) { self.present(EditViewController(data: data), animated: true) }
            return
        }
        present(EditViewController(data: data), animated: true)
    }

    @objc private func outfits() {
        guard presentedViewController == nil else { return }
        let w = WardrobeViewController()
        w.onShoot = { [weak self] name in
            guard let self = self, let i = Look.all.firstIndex(where: { $0.name == name }) else { return }
            self.autoLook = false
            self.picked = i
            self.refresh()
            self.say(name + " filter is on", "")
        }
        present(w, animated: true)
    }

    private func dump() {
        guard presentedViewController == nil else { return }
        present(DumpViewController(), animated: true)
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
    private func say(_ title: String, _ detail: String) {
        sayUntil = CACurrentMediaTime() + 1.8
        card.show(detail.isEmpty ? title : title + ". " + detail, ready: false, ideas: false)
    }

    private func finish(_ title: String, _ detail: String) {
        DispatchQueue.main.async {
            self.say(title, detail)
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

    /// Adds the look and saves to Photos. The photo stays in the outbox until that worked.
    private func develop(_ data: Data, _ start: Outbox.Job, look: Look, advice: Advice?, quiet: Bool = false) {
        var job = start
        working.insert(job.id)
        // On disk before anything else, so closing the app cannot lose it
        let kept = quiet || outbox.add(data, job)
        var task = UIBackgroundTaskIdentifier.invalid
        let end = {
            if task != .invalid {
                UIApplication.shared.endBackgroundTask(task)
                task = .invalid
            }
        }
        task = UIApplication.shared.beginBackgroundTask(expirationHandler: end)
        work.async {
            autoreleasepool {
                job.tries += 1
                if kept { self.outbox.update(job) }
                // After two failed starts, save the plain photo rather than nothing
                var jpg = data
                if job.tries <= 2, let img = Developer.open(data, longest: 2400),
                   let final = Developer.render(img, look: look, dated: job.dated, taken: job.taken),
                   let made = final.jpegData(compressionQuality: 0.9) {
                    jpg = made
                    if !quiet { PhotoShelf.add(made) }
                    DispatchQueue.main.async {
                        if quiet { return }
                        self.last = Shot(image: final, data: made, original: data, advice: advice, tip: "")
                        if !quiet { self.tuckAway(final) }
                    }
                }
                let gate = DispatchSemaphore(value: 0)
                Developer.save(jpg, taken: job.taken) { error in
                    if error == nil {
                        self.outbox.remove(job)
                    } else if kept {
                        job.tries = 0  // Only a crash counts as a try
                        self.outbox.update(job)
                    }
                    DispatchQueue.main.async {
                        self.working.remove(job.id)
                        end()
                        if quiet { self.retryWaiting(fresh: false) }
                        if let e = error {
                            self.notSaved(e, kept: kept)
                        } else if !quiet && self.working.isEmpty && self.orders.isEmpty {
                            self.say("Saved", "")
                        }
                    }
                    gate.signal()
                }
                gate.wait()
            }
        }
    }

    /// Photos that could not be saved before get another chance, one after the other.
    private func retryWaiting(fresh: Bool = true) {
        guard Developer.maySave else { return }
        if fresh { retried = [] }
        for job in outbox.waiting() where !working.contains(job.id) && !retried.contains(job.id) {
            retried.insert(job.id)
            guard let d = outbox.original(job) else { continue }
            let look = (Look.all.first { $0.name == job.look } ?? Look.all[0]).scaled(CGFloat(job.strength))
            develop(d, job, look: look, advice: nil, quiet: true)
            return
        }
    }

    private func notSaved(_ why: String, kept: Bool) {
        say(kept ? "Not in Photos yet. It is kept safe" : "Not saved. " + why, "")
        guard !asked, presentedViewController == nil else { return }
        asked = true
        let count = outbox.waiting().count
        let a = UIAlertController(title: why, message: kept ? "\(count) photo\(count == 1 ? " is" : "s are") waiting inside the app and will be saved when you come back." : nil, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Try again", style: .default) { _ in
            self.asked = false
            self.retryWaiting()
        })
        a.addAction(UIAlertAction(title: "Open Settings", style: .default) { _ in self.openSettings() })
        a.addAction(UIAlertAction(title: "Later", style: .cancel))
        present(a, animated: true)
    }

    private func openSettings() {
        asked = false
        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
    }

    /// Says once a day that the app is about to stop opening.
    private func warnExpiry() {
        guard let d = Expiry.date(), d.timeIntervalSinceNow < 2 * 86400, let words = Expiry.text(d) else { return }
        let today = Int(Date().timeIntervalSince1970 / 86400)
        guard UserDefaults.standard.integer(forKey: "warned") != today else { return }
        UserDefaults.standard.set(today, forKey: "warned")
        say(words, "")
        sayUntil = CACurrentMediaTime() + 4
    }

    /// In Auto, uses the look that suits the chosen shot once it is asked for twice.
    private func follow(_ name: String?) {
        guard autoLook, let n = name, let j = Look.all.firstIndex(where: { $0.name == n }) else { return }
        // The flash is only for poses
        let posing = mode != .scene && advice?.plan?.head != nil
        let i = Look.all[j].flash && !posing ? 0 : j
        defer { wantedLook = i }
        guard i == wantedLook, i != picked else { return }
        picked = i
        refresh()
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
        guard presentedViewController == nil else {
            readySince = nil
            wasReady = false
            voice.stop()
            return
        }
        if a.side != side {
            side = a.side
            UIView.animate(withDuration: 0.25) { self.placeGuide() }
        }
        guide.update(a)
        follow(a.look)
        showReady(a.ready ? (a.sure ? 2 : 1) : 0)
        if CACurrentMediaTime() > sayUntil {
            let words = !sliderBox.isHidden ? "Tap the picture when done" : a.ready && auto ? "Hold still" : a.text
            card.show(words, ready: a.ready, sure: a.sure, ideas: a.plan != nil && !auto)
        }
        if a.ready && !wasReady { haptic.impactOccurred() }
        wasReady = a.ready

        let now = CACurrentMediaTime()
        guard a.ready else {
            if auto && !busy && readySince != nil { voice.stop() }
            readySince = nil
            if auto && !busy { voice.say(a.text, now: false) }
            return
        }
        if auto && (busy || now - lastAuto <= 6) {
            readySince = nil
            return
        }
        let since = readySince ?? now
        readySince = since
        if auto, presentedViewController == nil, !busy, now - lastAuto > 6 {
            if readySince == now { voice.say("Hold still. Three. Two. One.", now: true) }
            if now - since > 3 && (!voice.talking || now - since > 7) {
                lastAuto = now
                shoot()
                readySince = nil
            }
        }
    }

    /// The picture is taken. The rest happens in the background, so the next one can be taken now.
    func cameraTook(_ camera: Camera) {
        busy = false
        guard auto else { return }
        voice.say("Got it. Next pose.", now: true)
        camera.anotherIdea()
    }

    func camera(_ camera: Camera, photo: Data?) {
        if orders.count <= 1 { busy = false }  // A newer photo may still be on its way
        guard !orders.isEmpty else { return }
        let o = orders.removeFirst()
        guard let d = photo else {
            finish("No photo. Try again", "")
            return
        }
        develop(d, o.job, look: o.look, advice: o.advice)
    }

    func cameraFailed(_ camera: Camera, message: String) {
        sayUntil = .greatestFiniteMagnitude
        card.show("Camera is off. Turn it on in Settings", ready: false, ideas: false)
        guard presentedViewController == nil else { return }
        let a = UIAlertController(title: "Camera is off", message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Open Settings", style: .default) { _ in self.openSettings() })
        a.addAction(UIAlertAction(title: "OK", style: .cancel))
        present(a, animated: true)
    }
}

extension CameraViewController: UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    func imagePickerController(_ picker: UIImagePickerController,
                               didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        let url = info[.imageURL] as? URL
        let image = info[.originalImage] as? UIImage
        DispatchQueue.global(qos: .userInitiated).async {
            var data: Data?
            if let u = url { data = try? Data(contentsOf: u) }
            if data == nil { data = image?.jpegData(compressionQuality: 0.95) }
            DispatchQueue.main.async {
                picker.dismiss(animated: false) {
                    if let d = data { self.openEditor(d) } else { self.say("Can't open that photo", "Try another one") }
                }
            }
        }
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
    }
}

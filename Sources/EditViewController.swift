import UIKit
import CoreImage

/// Edits any photo with the same looks as the camera. Hold the picture to see the original.
final class EditViewController: UIViewController {
    private struct Tool {
        let name: String
        let low: Float
        let high: Float
        let get: (Edit) -> CGFloat
        let set: (inout Edit, CGFloat) -> Void
    }

    private struct Edit {
        var look: Look
        var angle: CGFloat = 0
    }

    private static let tools: [Tool] = [
        Tool(name: "Haze", low: 0, high: 1, get: { $0.look.haze }, set: { $0.look.haze = $1 }),
        Tool(name: "Glow", low: 0, high: 1.2, get: { $0.look.glow }, set: { $0.look.glow = $1 }),
        Tool(name: "Brightness", low: -1, high: 1, get: { $0.look.light }, set: { $0.look.light = $1 }),
        Tool(name: "Contrast", low: 0, high: 1, get: { $0.look.contrast }, set: { $0.look.contrast = $1 }),
        Tool(name: "Blur", low: 0, high: 0.8, get: { $0.look.soft }, set: { $0.look.soft = $1 }),
        Tool(name: "Warmth", low: -1, high: 0.6, get: { -$0.look.cool }, set: { $0.look.cool = -$1 }),
        Tool(name: "Faded blacks", low: 0, high: 1, get: { $0.look.fade }, set: { $0.look.fade = $1 }),
        Tool(name: "Light streaks", low: 0, high: 1, get: { $0.look.streak }, set: { $0.look.streak = $1 }),
        Tool(name: "Grain", low: 0, high: 0.6, get: { $0.look.grain }, set: { $0.look.grain = $1 }),
        Tool(name: "Dark corners", low: 0, high: 1, get: { $0.look.falloff }, set: { $0.look.falloff = $1 }),
        Tool(name: "Rotate", low: -12, high: 12, get: { $0.angle }, set: { $0.angle = $1 })
    ]

    private let data: Data
    private let pic = UIImageView()
    private let note = UILabel()
    private let slider = UISlider()
    private let saveButton = UIButton(type: .custom)
    private var toolButtons: [UIButton] = []
    private var lookButtons: [UIButton] = []
    private let work = DispatchQueue(label: "haze.edit", qos: .userInitiated)

    private var edit = Edit(look: Look.all[0])
    private var tool = 0
    private var lookIndex = 0
    private var autoLook: Int?
    private var autoLight: CGFloat = 0
    private var source: CIImage?
    private var original: UIImage?
    private var shown: UIImage?
    private var drawing = false
    private var dirty = false

    init(data: Data) {
        self.data = data
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
        modalTransitionStyle = .crossDissolve
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        build()
        refresh()
        work.async {
            guard let img = Developer.open(self.data, longest: 1080),
                  let cg = Look.context.createCGImage(img, from: img.extent, format: .RGBA8,
                                                      colorSpace: CGColorSpace(name: CGColorSpace.sRGB)) else {
                DispatchQueue.main.async { self.note.text = "Can't open that photo" }
                return
            }
            let s = Coach.sample(cg)
            let median = max(4, s.luma.sorted()[s.luma.count / 2])
            let index = Scene.look(for: cg, data: self.data, luma: s.luma, warmth: s.warmth)
            // Bring the middle tone to the dim level of the style
            let power = min(1.7, max(0.7, log(88 / 255.0) / log(min(250, median) / 255)))
            DispatchQueue.main.async {
                self.source = CIImage(cgImage: cg)
                self.original = UIImage(cgImage: cg)
                self.autoLook = index
                self.autoLight = CGFloat(-log2(power))
                self.auto()
            }
        }
    }

    // MARK: Layout

    private func build() {
        let close = text("Cancel", #selector(back))
        let auto = text("Auto", #selector(auto))
        saveButton.setTitle("Save", for: .normal)
        saveButton.setTitleColor(Theme.accent, for: .normal)
        saveButton.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        saveButton.addTarget(self, action: #selector(save), for: .touchUpInside)
        let top = UIStackView(arrangedSubviews: [close, auto, saveButton])
        top.distribution = .equalSpacing

        pic.contentMode = .scaleAspectFit
        pic.isUserInteractionEnabled = true
        pic.isAccessibilityElement = true
        pic.accessibilityLabel = "Your photo"
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(compare(_:)))
        hold.minimumPressDuration = 0.12
        pic.addGestureRecognizer(hold)

        note.font = .systemFont(ofSize: 15)
        note.textColor = Theme.quiet
        note.textAlignment = .center
        note.text = "Hold the photo to see the original"

        slider.minimumTrackTintColor = .white
        slider.addTarget(self, action: #selector(slid), for: .valueChanged)

        let strip = UIStackView()
        strip.spacing = 22
        for (i, t) in EditViewController.tools.enumerated() {
            let b = text(t.name, #selector(chooseTool(_:)))
            b.tag = i
            toolButtons.append(b)
            strip.addArrangedSubview(b)
        }
        let scroll = UIScrollView()
        scroll.showsHorizontalScrollIndicator = false
        scroll.contentInset = UIEdgeInsets(top: 0, left: 20, bottom: 0, right: 20)
        strip.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(strip)

        for i in Look.order {
            let l = Look.all[i]
            let b = text(l.name, #selector(chooseLook(_:)))
            b.tag = i
            lookButtons.append(b)
        }
        let row = UIStackView(arrangedSubviews: lookButtons)
        row.spacing = 24
        row.translatesAutoresizingMaskIntoConstraints = false
        let looks = UIScrollView()
        looks.showsHorizontalScrollIndicator = false
        looks.contentInset = UIEdgeInsets(top: 0, left: 20, bottom: 0, right: 20)
        looks.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: looks.contentLayoutGuide.topAnchor),
            row.bottomAnchor.constraint(equalTo: looks.contentLayoutGuide.bottomAnchor),
            row.leadingAnchor.constraint(equalTo: looks.contentLayoutGuide.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: looks.contentLayoutGuide.trailingAnchor),
            row.heightAnchor.constraint(equalTo: looks.heightAnchor)
        ])

        for v in [top, pic, note, slider, scroll, looks] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        let s = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            top.topAnchor.constraint(equalTo: s.topAnchor),
            top.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 18),
            top.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -18),
            top.heightAnchor.constraint(equalToConstant: 48),
            pic.topAnchor.constraint(equalTo: top.bottomAnchor),
            pic.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            pic.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            pic.bottomAnchor.constraint(equalTo: note.topAnchor, constant: -8),
            note.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 16),
            note.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -16),
            note.bottomAnchor.constraint(equalTo: slider.topAnchor, constant: -4),
            slider.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 28),
            slider.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -28),
            slider.heightAnchor.constraint(equalToConstant: 44),
            slider.bottomAnchor.constraint(equalTo: scroll.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.heightAnchor.constraint(equalToConstant: 44),
            scroll.bottomAnchor.constraint(equalTo: looks.topAnchor, constant: -2),
            strip.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            strip.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            strip.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            strip.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            strip.heightAnchor.constraint(equalTo: scroll.heightAnchor),
            looks.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            looks.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            looks.heightAnchor.constraint(equalToConstant: 48),
            looks.bottomAnchor.constraint(equalTo: s.bottomAnchor, constant: -8)
        ])
    }

    private func text(_ t: String, _ action: Selector) -> UIButton {
        let b = UIButton(type: .custom)
        b.setTitle(t, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: 17)
        b.addTarget(self, action: action, for: .touchUpInside)
        return b
    }

    private func refresh() {
        for (list, chosen, tint) in [(toolButtons, tool, UIColor.white), (lookButtons, lookIndex, Theme.accent)] {
            for b in list {
                let on = b.tag == chosen
                b.titleLabel?.font = .systemFont(ofSize: 15, weight: on ? .semibold : .regular)
                b.setTitleColor(on ? tint : Theme.quiet, for: .normal)
                b.accessibilityTraits = on ? [.button, .selected] : .button
            }
        }
        let t = EditViewController.tools[tool]
        slider.minimumValue = t.low
        slider.maximumValue = t.high
        slider.value = Float(t.get(edit))
        slider.accessibilityLabel = t.name
    }

    // MARK: Actions

    @objc private func auto() {
        lookIndex = autoLook ?? 0
        edit = Edit(look: Look.all[lookIndex])
        edit.look.light = max(-1, min(1, autoLight + edit.look.light))
        refresh()
        render()
    }

    @objc private func chooseTool(_ b: UIButton) {
        tool = b.tag
        refresh()
    }

    @objc private func chooseLook(_ b: UIButton) {
        // Keep the brightness that was set by hand, and swap only the filter's own
        let light = edit.look.light - Look.all[lookIndex].light
        lookIndex = b.tag
        edit.look = Look.all[lookIndex]
        edit.look.light = max(-1, min(1, light + edit.look.light))
        refresh()
        render()
    }

    @objc private func slid() {
        EditViewController.tools[tool].set(&edit, CGFloat(slider.value))
        render()
    }

    @objc private func compare(_ g: UILongPressGestureRecognizer) {
        pic.image = g.state == .began || g.state == .changed ? original : shown
    }

    /// Draws the newest settings and skips the ones in between.
    private func render() {
        guard let s = source else { return }
        dirty = true
        guard !drawing else { return }
        drawing = true
        dirty = false
        let e = edit
        work.async {
            let out = Developer.render(s, look: e.look, angle: e.angle)
            DispatchQueue.main.async {
                self.drawing = false
                if let o = out {
                    self.shown = o
                    self.pic.image = o
                }
                if self.dirty { self.render() }
            }
        }
    }

    @objc private func back() { dismiss(animated: true) }

    @objc private func save() {
        guard source != nil, saveButton.isEnabled else { return }
        saveButton.isEnabled = false
        saveButton.alpha = 0.4
        note.text = "Saving"
        let e = edit
        let finish: (String) -> Void = { t in
            DispatchQueue.main.async {
                self.note.text = t
                self.saveButton.isEnabled = true
                self.saveButton.alpha = 1
            }
        }
        work.async {
            guard let img = Developer.open(self.data, longest: 2400),
                  let out = Developer.render(img, look: e.look, angle: e.angle),
                  let jpg = out.jpegData(compressionQuality: 0.92) else {
                finish("Photo didn't save. Try again")
                return
            }
            PhotoShelf.add(jpg)
            Developer.save(jpg) { finish($0.map { "Not saved. " + $0 } ?? "Saved to Photos as a new copy") }
        }
    }
}

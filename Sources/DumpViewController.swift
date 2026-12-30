import UIKit

/// Where the photos go on a 1080 x 1350 page. Each place is left, top, width. Photos keep their own shape inside it.
enum DumpPage {
    static let size = CGSize(width: 1080, height: 1350)
    static let most = 6

    /// For upright photos, places are 3:4.
    private static let tall: [Int: [[[CGFloat]]]] = [
        2: [[[60, 60, 600], [684, 842, 336]],
            [[60, 60, 468], [552, 666, 468]],
            [[720, 60, 300], [60, 442, 636]]],
        3: [[[60, 60, 600], [684, 300, 336], [356, 884, 304]],
            [[396, 458, 624], [60, 60, 312], [60, 500, 312]],
            [[60, 60, 312], [384, 467, 312], [708, 874, 312]]],
        4: [[[60, 60, 588], [672, 204, 348], [672, 692, 348], [331, 868, 317]],
            [[444, 522, 576], [60, 60, 304], [388, 60, 304], [716, 60, 304]],
            [[552, 666, 468], [60, 60, 468], [552, 216, 320], [208, 708, 320]]],
        5: [[[60, 60, 504], [588, 60, 276], [588, 452, 432], [60, 756, 400], [588, 1052, 178]],
            [[374, 60, 646], [60, 81, 290], [60, 492, 290], [60, 903, 290], [374, 945, 259]],
            [[60, 60, 304], [388, 60, 304], [716, 60, 304], [60, 489, 468], [552, 666, 468]]],
        6: [[[60, 60, 504], [588, 60, 204], [816, 60, 204], [588, 356, 432], [60, 756, 400], [588, 956, 250]],
            [[60, 105, 304], [388, 255, 304], [716, 405, 304], [60, 534, 304], [388, 684, 304], [716, 834, 304]],
            [[374, 60, 479], [374, 723, 425], [60, 81, 290], [60, 492, 290], [60, 903, 290], [823, 723, 197]]]
    ]

    /// For sideways photos, places are 4:3.
    private static let wide: [Int: [[[CGFloat]]]] = [
        2: [[[60, 60, 900], [312, 759, 708]],
            [[60, 60, 804], [216, 687, 804]]],
        3: [[[60, 60, 960], [60, 804, 468], [552, 939, 468]],
            [[60, 60, 616], [540, 546, 480], [60, 930, 480]]],
        4: [[[60, 60, 800], [60, 684, 468], [552, 684, 468], [552, 1059, 308]],
            [[60, 60, 600], [420, 534, 600], [60, 1008, 376], [460, 1008, 376]]],
        5: [[[60, 60, 600], [684, 258, 336], [60, 534, 336], [420, 534, 600], [60, 1008, 376]],
            [[60, 60, 960], [60, 804, 468], [552, 804, 300], [552, 1053, 316], [60, 1179, 148]]],
        6: [[[60, 60, 468], [552, 189, 468], [60, 435, 468], [552, 564, 468], [60, 810, 468], [552, 939, 468]],
            [[60, 60, 600], [684, 258, 336], [60, 534, 336], [420, 534, 600], [60, 1008, 376], [460, 1008, 376]]]
    ]

    /// Safe to call away from the main thread.
    static func draw(_ photos: [UIImage], layout: Int, light: Bool) -> UIImage? {
        let sideways = photos.filter { $0.size.width > $0.size.height }.count * 2 > photos.count
        guard let choices = (sideways ? wide : tall)[photos.count], !choices.isEmpty else { return nil }
        let places = choices[layout % choices.count]
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { c in
            (light ? UIColor(red: 0.93, green: 0.96, blue: 0.98, alpha: 1) : UIColor.black).setFill()
            c.fill(CGRect(origin: .zero, size: size))
            for (photo, p) in zip(photos, places) {
                let box = CGRect(x: p[0], y: p[1], width: p[2], height: p[2] * (sideways ? 0.75 : 4.0 / 3))
                photo.draw(in: fit(photo.size, box))
            }
            let ink = light ? UIColor(white: 0.08, alpha: 1) : Theme.good
            let logo = NSAttributedString(string: Theme.name, attributes: [.font: Theme.font(26), .foregroundColor: ink])
            let l = logo.size()
            logo.draw(at: CGPoint(x: size.width - 60 - l.width, y: 1320 - l.height / 2))
        }
    }

    /// Never stretched and never cut. Leans on the page edge that is closer, so the margins stay even.
    private static func fit(_ photo: CGSize, _ box: CGRect) -> CGRect {
        guard photo.width > 0, photo.height > 0 else { return box }
        let k = min(box.width / photo.width, box.height / photo.height)
        let w = photo.width * k, h = photo.height * k
        let x = box.midX < size.width / 2 ? box.minX : box.maxX - w
        let y = box.midY < size.height / 2 ? box.minY : box.maxY - h
        return CGRect(x: x, y: y, width: w, height: h)
    }
}

/// Pick 2 to 6 photos, get one picture to share.
final class DumpViewController: UIViewController {
    private let page = UIImageView()
    private let note = UILabel()
    private let strip = UIStackView()
    private let work = DispatchQueue(label: "haze.dump", qos: .userInitiated)
    private var layoutButton = UIButton()
    private var backButton = UIButton()
    private var saveButton = UIButton()
    private var shareButton = UIButton()

    private var urls: [URL] = []
    private var picks: [Int] = []
    private var thumbs: [UIButton] = []
    private var marks: [UILabel] = []
    private var layout = 0
    private var light = false
    private var result: UIImage?
    private var turn = 0                 // Only the newest drawing is shown
    private var opened: [URL: UIImage] = [:]  // Used only on the work queue

    init() {
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
        modalTransitionStyle = .crossDissolve
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(white: 0.07, alpha: 1)
        build()
        refresh()
        loadPhotos()
    }

    private func build() {
        let close = UIButton(type: .system)
        close.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .medium)), for: .normal)
        close.tintColor = .white
        close.accessibilityLabel = "Close"
        close.addTarget(self, action: #selector(back), for: .touchUpInside)

        layoutButton = plain("Layout", #selector(nextLayout))
        layoutButton.accessibilityLabel = "Change layout"
        backButton = plain("White", #selector(swapBackground))
        let options = UIStackView(arrangedSubviews: [layoutButton, backButton])
        options.spacing = 20

        page.contentMode = .scaleAspectFit
        page.isUserInteractionEnabled = true
        page.isAccessibilityElement = true
        page.accessibilityTraits = [.image, .button]
        page.accessibilityHint = "Changes the layout"
        page.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(nextLayout)))

        note.font = .systemFont(ofSize: 15)
        note.textColor = Theme.quiet
        note.textAlignment = .center
        note.numberOfLines = 2

        strip.spacing = 8
        strip.translatesAutoresizingMaskIntoConstraints = false
        let scroll = UIScrollView()
        scroll.showsHorizontalScrollIndicator = false
        scroll.contentInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
        scroll.addSubview(strip)

        saveButton = pill("Save", Theme.panel, .white, #selector(save))
        shareButton = pill("Share", Theme.good, .black, #selector(send))
        let row = UIStackView(arrangedSubviews: [saveButton, shareButton])
        row.distribution = .fillEqually
        row.spacing = 10

        for v in [close, options, page, note, scroll, row] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        let s = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            close.topAnchor.constraint(equalTo: s.topAnchor),
            close.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 6),
            close.widthAnchor.constraint(equalToConstant: 48),
            close.heightAnchor.constraint(equalToConstant: 48),
            options.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -18),
            options.centerYAnchor.constraint(equalTo: close.centerYAnchor),
            options.heightAnchor.constraint(equalToConstant: 48),
            page.topAnchor.constraint(equalTo: close.bottomAnchor, constant: 4),
            page.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 16),
            page.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -16),
            page.bottomAnchor.constraint(equalTo: note.topAnchor, constant: -8),
            note.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 16),
            note.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -16),
            note.heightAnchor.constraint(equalToConstant: 38),
            note.bottomAnchor.constraint(equalTo: scroll.topAnchor, constant: -8),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.heightAnchor.constraint(equalToConstant: 80),
            scroll.bottomAnchor.constraint(equalTo: row.topAnchor, constant: -14),
            strip.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            strip.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            strip.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            strip.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            strip.heightAnchor.constraint(equalTo: scroll.heightAnchor),
            row.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -16),
            row.bottomAnchor.constraint(equalTo: s.bottomAnchor, constant: -16),
            row.heightAnchor.constraint(equalToConstant: 52)
        ])
    }

    private func plain(_ title: String, _ action: Selector) -> UIButton {
        let b = UIButton(type: .custom)
        b.setTitle(title, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: 17)
        b.addTarget(self, action: action, for: .touchUpInside)
        b.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return b
    }

    private func pill(_ title: String, _ fill: UIColor, _ ink: UIColor, _ action: Selector) -> UIButton {
        let b = UIButton(type: .custom)
        b.setTitle(title, for: .normal)
        b.setTitleColor(ink, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        b.backgroundColor = fill
        b.layer.cornerRadius = 26
        b.addTarget(self, action: action, for: .touchUpInside)
        return b
    }

    // MARK: Photos

    private func loadPhotos() {
        work.async {
            var found: [(URL, UIImage)] = []
            for u in PhotoShelf.all() {
                if let i = PhotoShelf.picture(u, longest: 240) { found.append((u, i)) }
            }
            DispatchQueue.main.async { self.fill(found) }
        }
    }

    private func fill(_ found: [(URL, UIImage)]) {
        urls = found.map { $0.0 }
        for (i, f) in found.enumerated() {
            let b = UIButton(type: .custom)
            b.tag = i
            b.setImage(f.1, for: .normal)
            b.imageView?.contentMode = .scaleAspectFill
            b.contentHorizontalAlignment = .fill
            b.contentVerticalAlignment = .fill
            b.clipsToBounds = true
            b.layer.cornerRadius = 8
            b.layer.borderColor = Theme.good.cgColor
            b.widthAnchor.constraint(equalToConstant: 60).isActive = true
            b.addTarget(self, action: #selector(choose(_:)), for: .touchUpInside)
            let mark = UILabel(frame: CGRect(x: 5, y: 5, width: 22, height: 22))
            mark.font = .systemFont(ofSize: 13, weight: .bold)
            mark.textAlignment = .center
            mark.textColor = .black
            mark.backgroundColor = Theme.good
            mark.layer.cornerRadius = 11
            mark.clipsToBounds = true
            b.addSubview(mark)
            thumbs.append(b)
            marks.append(mark)
            strip.addArrangedSubview(b)
        }
        picks = Array(0..<min(4, found.count))
        refresh()
        redraw()
    }

    @objc private func choose(_ b: UIButton) {
        if let at = picks.firstIndex(of: b.tag) {
            picks.remove(at: at)
        } else if picks.count < DumpPage.most {
            picks.append(b.tag)
        } else {
            note.text = "\(DumpPage.most) is the most. Tap one to take it out"
            return
        }
        refresh()
        redraw()
    }

    private func refresh() {
        for (i, b) in thumbs.enumerated() {
            let at = picks.firstIndex(of: i)
            b.layer.borderWidth = at == nil ? 0 : 3
            b.imageView?.alpha = at == nil ? 0.55 : 1
            marks[i].isHidden = at == nil
            marks[i].text = at.map { "\($0 + 1)" }
            b.accessibilityLabel = "Photo \(i + 1)" + (at.map { ", place \($0 + 1)" } ?? "")
            b.accessibilityTraits = at == nil ? .button : [.button, .selected]
        }
        if urls.count < 2 {
            note.text = "Take two photos first. They show up here"
        } else {
            note.text = picks.count < 2 ? "Pick 2 to 6 photos" : "Tap the picture to change the layout"
        }
        backButton.setTitle(light ? "Black page" : "White page", for: .normal)
        backButton.accessibilityLabel = light ? "Black background" : "White background"
        page.accessibilityLabel = "Photo dump with \(picks.count) photos"
        let on = picks.count >= 2 && result != nil
        for b in [saveButton, shareButton, layoutButton, backButton] {
            b.isEnabled = on
            b.alpha = on ? 1 : urls.count < 2 ? 0 : 0.4
        }
    }

    /// Draws in the background. Old drawings that finish late are dropped.
    private func redraw() {
        turn += 1
        let mine = turn
        guard picks.count >= 2 else {
            result = nil
            page.image = nil
            refresh()
            return
        }
        let chosen = picks.map { urls[$0] }
        let layout = self.layout, light = self.light
        work.async {
            autoreleasepool {
                self.opened = self.opened.filter { chosen.contains($0.key) }
                for u in chosen where self.opened[u] == nil { self.opened[u] = PhotoShelf.picture(u, longest: 1300) }
                let photos = chosen.compactMap { self.opened[$0] }
                let out = DumpPage.draw(photos, layout: layout, light: light)
                DispatchQueue.main.async {
                    guard mine == self.turn else { return }
                    self.result = out
                    UIView.transition(with: self.page, duration: 0.2, options: [.transitionCrossDissolve, .allowUserInteraction],
                                      animations: { self.page.image = out })
                    self.refresh()
                }
            }
        }
    }

    // MARK: Actions

    @objc private func nextLayout() {
        guard picks.count >= 2 else { return }
        layout += 1
        redraw()
    }

    @objc private func swapBackground() {
        light.toggle()
        redraw()
    }

    @objc private func back() { dismiss(animated: true) }

    @objc private func save() {
        guard let image = result else { return }
        saveButton.isEnabled = false
        saveButton.alpha = 0.4
        note.text = "Saving"
        let finish: (String) -> Void = { t in
            DispatchQueue.main.async {
                self.refresh()
                self.note.text = t
            }
        }
        work.async {
            guard let jpg = image.jpegData(compressionQuality: 0.92) else {
                finish("Not saved. Try again")
                return
            }
            Developer.save(jpg) { finish($0.map { "Not saved. " + $0 } ?? "Saved to Photos") }
        }
    }

    @objc private func send() {
        guard let image = result, presentedViewController == nil else { return }
        shareButton.isEnabled = false
        work.async {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("photo-dump.jpg")
            let ok = (try? image.jpegData(compressionQuality: 0.92)?.write(to: url)) != nil
            DispatchQueue.main.async {
                self.shareButton.isEnabled = true
                let item: Any = ok ? url : image
                self.present(UIActivityViewController(activityItems: [item], applicationActivities: nil), animated: true)
            }
        }
    }
}

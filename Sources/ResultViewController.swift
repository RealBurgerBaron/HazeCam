import UIKit

struct Shot {
    let image: UIImage
    let data: Data
    let original: Data
    let advice: Advice?
    let tip: String
}

/// The last photo, and what to do with it.
final class ResultViewController: UIViewController {
    private let shot: Shot
    private let pic = UIImageView()
    var onEdit: (() -> Void)?

    init(shot: Shot) {
        self.shot = shot
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
        modalTransitionStyle = .crossDissolve
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        pic.image = shot.image
        pic.contentMode = .scaleAspectFit
        pic.isAccessibilityElement = true
        pic.accessibilityLabel = "Your photo"
        let close = UIButton(type: .system)
        close.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .medium)), for: .normal)
        close.tintColor = .white
        close.accessibilityLabel = "Close"
        close.addTarget(self, action: #selector(back), for: .touchUpInside)
        let edit = pill("Edit", #selector(change))
        let dump = pill("Photo dump", #selector(collage))
        dump.accessibilityLabel = "Photo dump"
        let share = pill("Share", #selector(send))
        share.setTitleColor(.black, for: .normal)
        share.backgroundColor = Theme.good
        let row = UIStackView(arrangedSubviews: [edit, dump, share])
        row.distribution = .fillEqually
        row.spacing = 10
        let zoomer = UIScrollView()
        zoomer.maximumZoomScale = 6
        zoomer.showsVerticalScrollIndicator = false
        zoomer.showsHorizontalScrollIndicator = false
        zoomer.delegate = self
        zoomer.addSubview(pic)
        let twice = UITapGestureRecognizer(target: self, action: #selector(doubleTapped(_:)))
        twice.numberOfTapsRequired = 2
        zoomer.addGestureRecognizer(twice)
        for v in [zoomer, close, row] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        let s = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            close.topAnchor.constraint(equalTo: s.topAnchor),
            close.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 6),
            close.widthAnchor.constraint(equalToConstant: 48),
            close.heightAnchor.constraint(equalToConstant: 48),
            zoomer.topAnchor.constraint(equalTo: close.bottomAnchor),
            zoomer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            zoomer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            zoomer.bottomAnchor.constraint(equalTo: row.topAnchor, constant: -16),
            row.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -16),
            row.bottomAnchor.constraint(equalTo: s.bottomAnchor, constant: -16),
            row.heightAnchor.constraint(equalToConstant: 52)
        ])
    }

    private func pill(_ title: String, _ action: Selector) -> UIButton {
        let b = UIButton(type: .custom)
        b.setTitle(title, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        b.titleLabel?.adjustsFontSizeToFitWidth = true
        b.titleEdgeInsets = UIEdgeInsets(top: 0, left: 8, bottom: 0, right: 8)
        b.backgroundColor = Theme.panel
        b.layer.cornerRadius = 26
        b.addTarget(self, action: action, for: .touchUpInside)
        return b
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let z = pic.superview as? UIScrollView, z.zoomScale == 1, pic.frame.size != z.bounds.size else { return }
        pic.frame = CGRect(origin: .zero, size: z.bounds.size)
        z.contentSize = z.bounds.size
    }

    @objc private func doubleTapped(_ g: UITapGestureRecognizer) {
        guard let z = g.view as? UIScrollView else { return }
        if z.zoomScale > 1.05 {
            z.setZoomScale(1, animated: true)
        } else {
            let p = g.location(in: pic)
            z.zoom(to: CGRect(x: p.x - z.bounds.width / 5, y: p.y - z.bounds.height / 5, width: z.bounds.width / 2.5, height: z.bounds.height / 2.5), animated: true)
        }
    }

    @objc private func change() { onEdit?() }

    @objc private func collage() { present(DumpViewController(), animated: true) }

    @objc private func back() { dismiss(animated: true) }

    @objc private func send() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("burgerbooth.jpg")
        let item: Any = (try? shot.data.write(to: url)) == nil ? shot.image : url
        present(UIActivityViewController(activityItems: [item], applicationActivities: nil), animated: true)
    }
}

extension ResultViewController: UIScrollViewDelegate {
    func viewForZooming(in scrollView: UIScrollView) -> UIView? { pic }
}

import UIKit

struct Shot {
    let image: UIImage
    let data: Data
    let original: Data
    let advice: Advice?
    let tip: String
}

/// The last photo with its score and a share button.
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
        let share = UIButton(type: .custom)
        share.setTitle("Share", for: .normal)
        share.setTitleColor(.black, for: .normal)
        share.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        share.backgroundColor = .white
        share.layer.cornerRadius = 26
        share.addTarget(self, action: #selector(send), for: .touchUpInside)
        let card = UILabel()
        card.font = .systemFont(ofSize: 17, weight: .semibold)
        card.textColor = .white
        card.textAlignment = .center
        card.numberOfLines = 2
        if let a = shot.advice, a.plan != nil { card.text = "\(a.score) out of 100" + (shot.tip.isEmpty ? "" : "\n" + shot.tip) }
        let zoomer = UIScrollView()
        zoomer.maximumZoomScale = 6
        zoomer.showsVerticalScrollIndicator = false
        zoomer.showsHorizontalScrollIndicator = false
        zoomer.delegate = self
        zoomer.addSubview(pic)
        let twice = UITapGestureRecognizer(target: self, action: #selector(doubleTapped(_:)))
        twice.numberOfTapsRequired = 2
        zoomer.addGestureRecognizer(twice)
        let edit = UIButton(type: .custom)
        edit.setTitle("Edit", for: .normal)
        edit.titleLabel?.font = .systemFont(ofSize: 17)
        edit.addTarget(self, action: #selector(change), for: .touchUpInside)
        for v in [zoomer, close, edit, card, share] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        let s = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            close.topAnchor.constraint(equalTo: s.topAnchor),
            close.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 6),
            close.widthAnchor.constraint(equalToConstant: 48),
            close.heightAnchor.constraint(equalToConstant: 48),
            edit.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -18),
            edit.centerYAnchor.constraint(equalTo: close.centerYAnchor),
            edit.heightAnchor.constraint(equalToConstant: 48),
            zoomer.topAnchor.constraint(equalTo: close.bottomAnchor),
            zoomer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            zoomer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            zoomer.bottomAnchor.constraint(equalTo: card.topAnchor, constant: -8),
            card.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 12),
            card.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -12),
            card.heightAnchor.constraint(equalToConstant: card.text == nil ? 0 : 52),
            card.bottomAnchor.constraint(equalTo: share.topAnchor, constant: -14),
            share.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 16),
            share.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -16),
            share.bottomAnchor.constraint(equalTo: s.bottomAnchor, constant: -16),
            share.heightAnchor.constraint(equalToConstant: 52)
        ])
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

    @objc private func back() { dismiss(animated: true) }

    @objc private func send() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("haze.jpg")
        let item: Any = (try? shot.data.write(to: url)) == nil ? shot.image : url
        present(UIActivityViewController(activityItems: [item], applicationActivities: nil), animated: true)
    }
}

extension ResultViewController: UIScrollViewDelegate {
    func viewForZooming(in scrollView: UIScrollView) -> UIView? { pic }
}

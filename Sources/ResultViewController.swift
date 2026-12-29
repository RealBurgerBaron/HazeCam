import UIKit

/// Full look at the last photo, with sharing.
final class ResultViewController: UIViewController {
    private let image: UIImage
    private let data: Data

    init(image: UIImage, data: Data) {
        self.image = image
        self.data = data
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
        modalTransitionStyle = .crossDissolve
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.pink
        let card = UIView()
        card.backgroundColor = .white
        card.layer.cornerRadius = 6
        card.layer.shadowOpacity = 0.25
        card.layer.shadowRadius = 16
        card.layer.shadowOffset = CGSize(width: 0, height: 8)
        let pic = UIImageView(image: image)
        pic.isAccessibilityElement = true
        pic.accessibilityLabel = "Your photo"
        let bow = BowView()
        let row = UIStackView(arrangedSubviews: [pill("keep shooting", Theme.cream, #selector(back)),
                                                 pill("share it", Theme.orange, #selector(send))])
        row.spacing = 12
        row.distribution = .fillEqually
        for v in [card, pic, bow, row] as [UIView] { v.translatesAutoresizingMaskIntoConstraints = false }
        view.addSubview(card)
        card.addSubview(pic)
        view.addSubview(bow)
        view.addSubview(row)
        let s = view.safeAreaLayoutGuide
        let wide = pic.widthAnchor.constraint(equalTo: view.widthAnchor, constant: -56)
        wide.priority = .defaultHigh
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -16),
            row.bottomAnchor.constraint(equalTo: s.bottomAnchor, constant: -16),
            row.heightAnchor.constraint(equalToConstant: 56),
            wide,
            pic.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -56),
            pic.heightAnchor.constraint(equalTo: pic.widthAnchor, multiplier: image.size.height / max(1, image.size.width)),
            pic.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            pic.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            pic.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            pic.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -44),
            card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            card.topAnchor.constraint(greaterThanOrEqualTo: s.topAnchor, constant: 32),
            card.bottomAnchor.constraint(lessThanOrEqualTo: row.topAnchor, constant: -24),
            bow.widthAnchor.constraint(equalToConstant: 70),
            bow.heightAnchor.constraint(equalToConstant: 56),
            bow.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            bow.centerYAnchor.constraint(equalTo: card.topAnchor)
        ])
        let mid = card.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -24)
        mid.priority = .defaultLow
        mid.isActive = true
        card.transform = CGAffineTransform(rotationAngle: -0.03)
    }

    private func pill(_ title: String, _ color: UIColor, _ action: Selector) -> UIButton {
        let b = UIButton(type: .custom)
        b.setTitle(title, for: .normal)
        b.setTitleColor(Theme.black, for: .normal)
        b.titleLabel?.font = Theme.font(18, .heavy)
        b.backgroundColor = color
        Theme.outline(b, radius: 28)
        b.addTarget(self, action: action, for: .touchUpInside)
        return b
    }

    @objc private func back() { dismiss(animated: true) }

    @objc private func send() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("haze.jpg")
        let item: Any = (try? data.write(to: url)) == nil ? image : url
        present(UIActivityViewController(activityItems: [item], applicationActivities: nil), animated: true)
    }
}

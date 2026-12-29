import UIKit

struct Shot {
    let image: UIImage
    let data: Data
    let score: Int?
    let tip: String
}

/// The last photo with its score and a share button.
final class ResultViewController: UIViewController {
    private let shot: Shot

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
        let pic = UIImageView(image: shot.image)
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
        let card = ScoreCard()
        if let s = shot.score {
            card.show(score: s, title: ScoreCard.rating(s), detail: shot.tip, move: .stay, ready: false)
        }
        card.isHidden = shot.score == nil
        for v in [pic, close, card, share] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        let s = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            close.topAnchor.constraint(equalTo: s.topAnchor),
            close.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 6),
            close.widthAnchor.constraint(equalToConstant: 48),
            close.heightAnchor.constraint(equalToConstant: 48),
            pic.topAnchor.constraint(equalTo: close.bottomAnchor),
            pic.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            pic.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            pic.bottomAnchor.constraint(equalTo: card.topAnchor, constant: -8),
            card.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 12),
            card.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -12),
            card.heightAnchor.constraint(equalToConstant: shot.score == nil ? 0 : 68),
            card.bottomAnchor.constraint(equalTo: share.topAnchor, constant: -12),
            share.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 16),
            share.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -16),
            share.bottomAnchor.constraint(equalTo: s.bottomAnchor, constant: -16),
            share.heightAnchor.constraint(equalToConstant: 52)
        ])
    }

    @objc private func back() { dismiss(animated: true) }

    @objc private func send() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("haze.jpg")
        let item: Any = (try? shot.data.write(to: url)) == nil ? shot.image : url
        present(UIActivityViewController(activityItems: [item], applicationActivities: nil), animated: true)
    }
}

import UIKit

/// One quiet screen: how to teach it, how much it knows, one button.
final class TeachViewController: UIViewController {
    private let count = UILabel()
    private let unit = UILabel()
    private let status = UILabel()
    private let button = UIButton(type: .custom)

    init() {
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
        modalTransitionStyle = .crossDissolve
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        let close = UIButton(type: .system)
        close.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .medium)), for: .normal)
        close.tintColor = .white
        close.accessibilityLabel = "Close"
        close.addTarget(self, action: #selector(back), for: .touchUpInside)

        let title = UILabel()
        title.text = "Learn my style"
        title.font = .systemFont(ofSize: 34, weight: .semibold)
        title.textColor = .white
        let steps = UILabel()
        steps.numberOfLines = 0
        let para = NSMutableParagraphStyle()
        para.lineSpacing = 4
        para.paragraphSpacing = 12
        steps.attributedText = NSAttributedString(
            string: "Save photos you want yours to look like. Screenshots are fine.\nPut them in an album called BurgerBooth.\nCome back and tap Learn from album.",
            attributes: [.font: UIFont.systemFont(ofSize: 17), .foregroundColor: Theme.quiet, .paragraphStyle: para])
        count.font = .monospacedDigitSystemFont(ofSize: 72, weight: .semibold)
        count.textColor = Theme.accent
        unit.font = .systemFont(ofSize: 17)
        unit.textColor = .white
        status.font = .systemFont(ofSize: 15)
        status.textColor = Theme.quiet
        status.numberOfLines = 0
        status.text = "20 to 40 different photos work best. They stay on this phone."
        button.setTitle("Learn from album", for: .normal)
        button.setTitleColor(.black, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        button.backgroundColor = .white
        button.layer.cornerRadius = 26
        button.addTarget(self, action: #selector(learn), for: .touchUpInside)

        for v in [close, title, steps, count, unit, status, button] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        let s = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            close.topAnchor.constraint(equalTo: s.topAnchor),
            close.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 6),
            close.widthAnchor.constraint(equalToConstant: 48),
            close.heightAnchor.constraint(equalToConstant: 48),
            title.topAnchor.constraint(equalTo: close.bottomAnchor, constant: 20),
            steps.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 16),
            count.bottomAnchor.constraint(equalTo: unit.topAnchor, constant: 4),
            unit.bottomAnchor.constraint(equalTo: status.topAnchor, constant: -12),
            status.bottomAnchor.constraint(equalTo: button.topAnchor, constant: -24),
            button.bottomAnchor.constraint(equalTo: s.bottomAnchor, constant: -16),
            button.heightAnchor.constraint(equalToConstant: 52),
            button.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 16),
            button.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -16)
        ])
        for v in [title, steps, count, unit, status] as [UIView] {
            v.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 22).isActive = true
            v.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -22).isActive = true
        }
        refresh()
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["HAZE_ACT"] == "taste" { test() }
        #endif
    }

    private func refresh() {
        let n = Taste.shared.count
        count.text = "\(n)"
        unit.text = n == 1 ? "photo learned" : "photos learned"
    }

    @objc private func back() { dismiss(animated: true) }

    @objc private func learn() {
        button.isEnabled = false
        button.alpha = 0.4
        Taste.shared.learn(progress: { [weak self] i, all in
            self?.status.text = "Looking at \(i) of \(all)"
        }, done: { [weak self] text in
            self?.status.text = text
            self?.button.isEnabled = true
            self?.button.alpha = 1
            self?.refresh()
        })
    }

    #if targetEnvironment(simulator)
    private func test() {
        status.text = "testing"
        DispatchQueue.global().async {
            func load(_ n: String) -> CGImage? {
                Bundle.main.path(forResource: n, ofType: "jpg").flatMap { UIImage(contentsOfFile: $0)?.cgImage }
            }
            let teach = (0..<8).compactMap { load("good\($0)") }
            let names = ["good8", "good9", "bad0", "bad1", "bad2", "bad3", "bad4"]
            let rate = names.compactMap { n in load(n).map { (n, $0) } }
            let text = Taste.shared.selfTest(learn: teach, rate: rate)
            DispatchQueue.main.async {
                self.status.text = text
                self.refresh()
            }
        }
    }
    #endif
}

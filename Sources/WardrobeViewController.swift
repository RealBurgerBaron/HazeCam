import UIKit

/// Outfits to copy and the clothes you own.
final class WardrobeViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    /// Called with the look name once this screen has gone.
    var onShoot: ((String) -> Void)?

    private let table = UITableView(frame: .zero, style: .plain)
    private let hint = UILabel()
    private let hotRow = UIStackView()
    private let hotSwitch = UISwitch()
    private var tabs: [UIButton] = []
    private var page = 0
    private var matches: [OutfitMatch] = []
    private var opened = false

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
        title.text = "Outfits"
        title.font = .systemFont(ofSize: 34, weight: .semibold)
        title.textColor = .white

        for (i, name) in ["Ideas", "My clothes"].enumerated() {
            let b = UIButton(type: .custom)
            b.tag = i
            b.setTitle(name, for: .normal)
            b.addTarget(self, action: #selector(chooseTab(_:)), for: .touchUpInside)
            b.heightAnchor.constraint(equalToConstant: 44).isActive = true
            tabs.append(b)
        }
        let tabRow = UIStackView(arrangedSubviews: tabs)
        tabRow.spacing = 24

        let hotLabel = UILabel()
        hotLabel.text = "Hot weather"
        hotLabel.font = .systemFont(ofSize: 17)
        hotLabel.textColor = .white
        hotSwitch.onTintColor = Theme.accent
        hotSwitch.isOn = Wardrobe.shared.hot
        hotSwitch.accessibilityLabel = "Hot weather"
        hotSwitch.addTarget(self, action: #selector(hotChanged), for: .valueChanged)
        hotRow.addArrangedSubview(hotLabel)
        hotRow.addArrangedSubview(hotSwitch)
        hotRow.alignment = .center
        hotRow.distribution = .equalSpacing

        hint.font = .systemFont(ofSize: 15)
        hint.textColor = Theme.quiet
        hint.numberOfLines = 0

        let top = UIStackView(arrangedSubviews: [hotRow, hint])
        top.axis = .vertical
        top.spacing = 12

        table.backgroundColor = .black
        table.separatorStyle = .none
        table.indicatorStyle = .white
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 72
        table.dataSource = self
        table.delegate = self
        table.register(WardrobeCell.self, forCellReuseIdentifier: "row")

        for v in [close, title, tabRow, top, table] as [UIView] {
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
            title.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 22),
            title.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -22),
            tabRow.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 8),
            tabRow.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 22),
            top.topAnchor.constraint(equalTo: tabRow.bottomAnchor, constant: 8),
            top.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 22),
            top.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -22),
            table.topAnchor.constraint(equalTo: top.bottomAnchor, constant: 12),
            table.leadingAnchor.constraint(equalTo: s.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: s.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        refresh()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        #if targetEnvironment(simulator)
        if !opened, ProcessInfo.processInfo.environment["HAZE_ACT"] == "outfit", let first = matches.first {
            opened = true
            open(first)
        }
        #endif
    }

    private func refresh() {
        let closet = Wardrobe.shared
        for b in tabs {
            let on = b.tag == page
            b.titleLabel?.font = .systemFont(ofSize: 17, weight: on ? .semibold : .regular)
            b.setTitleColor(on ? .white : Theme.quiet, for: .normal)
            b.accessibilityTraits = on ? [.button, .selected] : .button
        }
        matches = closet.ranked()
        hotRow.isHidden = page == 1
        if page == 1 {
            hint.text = "Tap what you own. Something similar is fine."
        } else if closet.isEmpty {
            hint.text = "Open My clothes and tap what you own. Then see what you can wear."
        } else {
            hint.text = closet.bestNext()?.text ?? "You can wear every outfit here."
        }
        table.reloadData()
    }

    private func open(_ match: OutfitMatch) {
        let detail = OutfitViewController(match: match)
        detail.onShoot = { [weak self] look in
            guard let me = self else { return }
            let done: ((String) -> Void)? = me.onShoot
            if let host = me.presentingViewController {
                host.dismiss(animated: true) { done?(look) }
            } else {
                me.dismiss(animated: true) { done?(look) }
            }
        }
        present(detail, animated: true)
    }

    // MARK: Actions

    @objc private func back() { dismiss(animated: true) }

    @objc private func chooseTab(_ b: UIButton) {
        page = b.tag
        refresh()
        table.layoutIfNeeded()
        table.setContentOffset(.zero, animated: false)
    }

    @objc private func hotChanged() {
        Wardrobe.shared.hot = hotSwitch.isOn
        refresh()
    }

    // MARK: List

    func numberOfSections(in tableView: UITableView) -> Int {
        return page == 0 ? 1 : Garment.Group.allCases.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if page == 0 { return matches.count }
        return Wardrobe.garments(in: Garment.Group.allCases[section]).count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let base = tableView.dequeueReusableCell(withIdentifier: "row", for: indexPath)
        guard let cell = base as? WardrobeCell else { return base }
        if page == 0 {
            let m = matches[indexPath.row]
            var sub = "\(m.total) pieces"
            if !Wardrobe.shared.isEmpty {
                sub = m.countText
                if !m.missing.isEmpty {
                    sub += ". You need " + m.missing.map { $0.lower }.joined(separator: ", ")
                }
            }
            cell.show(title: m.outfit.name, detail: sub, symbol: "chevron.right", tint: Theme.quiet)
            cell.accessibilityTraits = .button
        } else {
            let g = Wardrobe.garments(in: Garment.Group.allCases[indexPath.section])[indexPath.row]
            let on = Wardrobe.shared.owns(g.id)
            cell.show(title: g.name, detail: nil, symbol: on ? "checkmark" : nil, tint: Theme.accent)
            cell.accessibilityTraits = on ? [.button, .selected] : .button
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        if page == 0 {
            open(matches[indexPath.row])
        } else {
            let g = Wardrobe.garments(in: Garment.Group.allCases[indexPath.section])[indexPath.row]
            Wardrobe.shared.toggle(g.id)
            tableView.reloadRows(at: [indexPath], with: .none)
        }
    }

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        return page == 0 ? 0 : 44
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        if page == 0 { return nil }
        let box = UIView()
        box.backgroundColor = .black
        let label = UILabel()
        label.text = Garment.Group.allCases[section].rawValue
        label.font = .systemFont(ofSize: 15)
        label.textColor = Theme.quiet
        label.accessibilityTraits = .header
        label.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 22),
            label.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -6)
        ])
        return box
    }

    #if targetEnvironment(simulator)
    /// Fills the closet for screenshots.
    static func demoCloset() {
        Wardrobe.shared.replace(with: [
            "plainTee", "blackTee", "stripedTop", "thinShirt", "greyHoodie", "darkCardigan",
            "straightJeans", "baggyJeans", "boots", "beanie", "silver", "earphones"
        ])
    }
    #endif
}

/// A line of text, a quieter line under it and a small symbol.
private final class WardrobeCell: UITableViewCell {
    private let name = UILabel()
    private let detail = UILabel()
    private let icon = UIImageView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .black
        contentView.backgroundColor = .black
        selectionStyle = .none
        isAccessibilityElement = true
        name.font = .systemFont(ofSize: 17)
        name.textColor = .white
        name.numberOfLines = 0
        detail.font = .systemFont(ofSize: 15)
        detail.textColor = Theme.quiet
        detail.numberOfLines = 0
        icon.contentMode = .center
        let words = UIStackView(arrangedSubviews: [name, detail])
        words.axis = .vertical
        words.spacing = 3
        for v in [words, icon] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(v)
        }
        NSLayoutConstraint.activate([
            words.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            words.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12),
            words.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 22),
            words.trailingAnchor.constraint(equalTo: icon.leadingAnchor, constant: -12),
            icon.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -22),
            icon.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 20),
            icon.heightAnchor.constraint(equalToConstant: 20)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(title: String, detail text: String?, symbol: String?, tint: UIColor) {
        name.text = title
        detail.text = text
        detail.isHidden = text == nil
        var image: UIImage?
        if let s = symbol {
            image = UIImage(systemName: s, withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .medium))
        }
        icon.image = image
        icon.tintColor = tint
        accessibilityLabel = title
        accessibilityValue = text
    }
}

/// One outfit: what to wear, where to stand, how to pose.
final class OutfitViewController: UIViewController {
    var onShoot: ((String) -> Void)?
    private let match: OutfitMatch

    init(match: OutfitMatch) {
        self.match = match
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

        let shoot = UIButton(type: .custom)
        shoot.setTitle("Use this filter", for: .normal)
        shoot.setTitleColor(.black, for: .normal)
        shoot.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        shoot.backgroundColor = .white
        shoot.layer.cornerRadius = 26
        shoot.addTarget(self, action: #selector(shootThis), for: .touchUpInside)

        let outfit = match.outfit
        let column = UIStackView()
        column.axis = .vertical
        column.spacing = 14
        let title = label(outfit.name, size: 34, weight: .semibold, color: .white)
        column.addArrangedSubview(title)
        column.setCustomSpacing(8, after: title)
        let count = label(match.countText, size: 17, weight: .regular, color: Theme.quiet)
        column.addArrangedSubview(count)
        column.setCustomSpacing(24, after: count)
        var last: UIView = count
        for piece in match.pieces {
            let row = pieceRow(piece)
            column.addArrangedSubview(row)
            last = row
        }
        column.setCustomSpacing(28, after: last)
        let notes: [(String, String)] = [
            ("In hot weather", outfit.hotSwap),
            ("Where to shoot", outfit.place),
            ("Pose", outfit.pose),
            ("Filter", outfit.look)
        ]
        for (head, body) in notes {
            let h = label(head, size: 15, weight: .regular, color: Theme.quiet)
            let b = label(body, size: 17, weight: .regular, color: .white)
            column.addArrangedSubview(h)
            column.setCustomSpacing(4, after: h)
            column.addArrangedSubview(b)
            column.setCustomSpacing(20, after: b)
        }

        let scroll = UIScrollView()
        scroll.indicatorStyle = .white
        scroll.alwaysBounceVertical = true
        column.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(column)
        for v in [close, scroll, shoot] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        let s = view.safeAreaLayoutGuide
        let c = scroll.contentLayoutGuide
        NSLayoutConstraint.activate([
            close.topAnchor.constraint(equalTo: s.topAnchor),
            close.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 6),
            close.widthAnchor.constraint(equalToConstant: 48),
            close.heightAnchor.constraint(equalToConstant: 48),
            scroll.topAnchor.constraint(equalTo: close.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: s.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: s.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: shoot.topAnchor, constant: -16),
            column.topAnchor.constraint(equalTo: c.topAnchor, constant: 20),
            column.bottomAnchor.constraint(equalTo: c.bottomAnchor, constant: -8),
            column.leadingAnchor.constraint(equalTo: c.leadingAnchor, constant: 22),
            column.trailingAnchor.constraint(equalTo: c.trailingAnchor, constant: -22),
            column.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -44),
            shoot.bottomAnchor.constraint(equalTo: s.bottomAnchor, constant: -16),
            shoot.heightAnchor.constraint(equalToConstant: 52),
            shoot.leadingAnchor.constraint(equalTo: s.leadingAnchor, constant: 16),
            shoot.trailingAnchor.constraint(equalTo: s.trailingAnchor, constant: -16)
        ])
    }

    private func label(_ text: String, size: CGFloat, weight: UIFont.Weight, color: UIColor) -> UILabel {
        let l = UILabel()
        l.text = text
        l.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: size, weight: weight), maximumPointSize: size * 1.6)
        l.textColor = color
        l.numberOfLines = 0
        return l
    }

    private func pieceRow(_ piece: OutfitPiece) -> UIView {
        let have = piece.owned != nil
        let name = label(piece.ideal.name, size: 17, weight: .regular, color: have ? .white : Theme.quiet)
        let words = UIStackView(arrangedSubviews: [name])
        words.axis = .vertical
        words.spacing = 3
        var spoken = have ? "You have it" : "You don't have it"
        if let mine = piece.owned, piece.isSubstitute {
            spoken = "Use your \(mine.lower)"
            words.addArrangedSubview(label(spoken, size: 15, weight: .regular, color: Theme.quiet))
        }
        let tick = UIImageView()
        if have {
            tick.image = UIImage(systemName: "checkmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .medium))
        }
        tick.tintColor = Theme.accent
        tick.contentMode = .center
        tick.widthAnchor.constraint(equalToConstant: 20).isActive = true
        tick.heightAnchor.constraint(equalToConstant: 20).isActive = true
        let row = UIStackView(arrangedSubviews: [words, tick])
        row.alignment = .center
        row.spacing = 12
        row.isAccessibilityElement = true
        row.accessibilityLabel = piece.ideal.name
        row.accessibilityValue = spoken
        return row
    }

    @objc private func back() { dismiss(animated: true) }

    @objc private func shootThis() { onShoot?(match.outfit.look) }
}

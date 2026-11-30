import UIKit

/// The top bar of Flusso Keyboard: paste last dictation (or cancel while
/// listening), status text with a level meter, and the mic button.
final class DictationBar: UIView {
    enum Mode: Equatable {
        /// No Full Access: the keyboard types but can't dictate.
        case noFullAccess
        /// Ready; `sessionLive` = the mic works without opening the app.
        case ready(sessionLive: Bool)
        case starting
        case listening(level: Float)
        /// `note`: e.g. the length limit was reached.
        case transcribing(note: String?)
        case message(String)
    }

    /// 50 pt, taller at large text sizes so two lines of status fit. From
    /// the label's own (scaled, capped) font: a keyboard's trait collection
    /// can report an unspecified size category.
    var preferredHeight: CGFloat {
        max(50, (statusLabel.font.lineHeight * 2 + 14).rounded(.up))
    }

    private static let maxCategory = UIContentSizeCategory.accessibilityMedium

    var onMic: (() -> Void)?
    var onPasteLast: (() -> Void)?
    var onCancel: (() -> Void)?

    private let leftButton = UIButton(type: .system)
    private let statusLabel = UILabel()
    private let meter = LevelMeter()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let micButton = UIButton(type: .custom)
    private var indicatorView: UIView?
    private var mode: Mode = .ready(sessionLive: false)
    private var canPasteLast = false
    private let accent = UIColor(named: "AccentColor") ?? .systemIndigo

    override init(frame: CGRect) {
        super.init(frame: frame)

        leftButton.addAction(UIAction { [weak self] _ in self?.leftTapped() }, for: .touchUpInside)
        leftButton.tintColor = .label

        statusLabel.font = .preferredFont(forTextStyle: .footnote)
        statusLabel.adjustsFontForContentSizeCategory = true
        statusLabel.maximumContentSizeCategory = Self.maxCategory
        statusLabel.textColor = .secondaryLabel
        statusLabel.numberOfLines = 2
        statusLabel.adjustsFontSizeToFitWidth = true
        statusLabel.minimumScaleFactor = 0.75

        spinner.hidesWhenStopped = true

        var config = UIButton.Configuration.filled()
        config.cornerStyle = .capsule
        config.baseBackgroundColor = accent
        config.baseForegroundColor = .white
        config.image = UIImage(systemName: "mic.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold))
        micButton.configuration = config
        micButton.addAction(UIAction { [weak self] _ in self?.onMic?() }, for: .touchUpInside)
        micButton.accessibilityLabel = "Dictate"

        // Hidden views collapse, so the status text moves left when there
        // is nothing before it.
        let indicator = UIView()
        indicator.translatesAutoresizingMaskIntoConstraints = false
        for view in [meter, spinner] as [UIView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            indicator.addSubview(view)
        }
        indicatorView = indicator
        let stack = UIStackView(arrangedSubviews: [leftButton, indicator, statusLabel, UIView(), micButton])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.isLayoutMarginsRelativeArrangement = true
        stack.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 8)
        addSubview(stack)
        statusLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        statusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),

            leftButton.widthAnchor.constraint(equalToConstant: 36),
            leftButton.heightAnchor.constraint(equalToConstant: 40),

            indicator.widthAnchor.constraint(equalToConstant: 30),
            indicator.heightAnchor.constraint(equalToConstant: 22),
            meter.leadingAnchor.constraint(equalTo: indicator.leadingAnchor),
            meter.trailingAnchor.constraint(equalTo: indicator.trailingAnchor),
            meter.topAnchor.constraint(equalTo: indicator.topAnchor),
            meter.bottomAnchor.constraint(equalTo: indicator.bottomAnchor),
            spinner.centerXAnchor.constraint(equalTo: indicator.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: indicator.centerYAnchor),

            micButton.widthAnchor.constraint(equalToConstant: 72),
            micButton.heightAnchor.constraint(equalToConstant: 38),
        ])
        apply()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func update(_ mode: Mode, canPasteLast: Bool) {
        self.mode = mode
        self.canPasteLast = canPasteLast
        if case .listening(let level) = mode { meter.level = level }
        apply()
    }

    private func apply() {
        var config = micButton.configuration ?? .filled()
        let symbolConfig = UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        var micSymbol = "mic.fill"
        var micColor = accent
        var micEnabled = true
        var micLabel = "Dictate"
        var left: (symbol: String, label: String)? = canPasteLast ? ("text.badge.plus", "Paste last dictation") : nil
        meter.isHidden = true
        spinner.stopAnimating()
        var showIndicator = false

        switch mode {
        case .noFullAccess:
            statusLabel.text = "Full Access needed"
            micColor = .systemGray
            left = nil
        case .ready(let live):
            statusLabel.text = live ? "Ready" : KeyboardLaunch.opensContainerApp ? "Tap mic to start" : "Open Flusso to start"
        case .starting:
            statusLabel.text = "Starting…"
            micEnabled = false
            spinner.startAnimating()
            showIndicator = true
        case .listening:
            statusLabel.text = "Listening…"
            micSymbol = "stop.fill"
            micColor = .systemRed
            micLabel = "Stop and insert"
            meter.isHidden = false
            showIndicator = true
            left = ("xmark", "Cancel dictation")
        case .transcribing(let note):
            statusLabel.text = note.map { "\($0), transcribing…" } ?? "Transcribing…"
            micEnabled = false
            spinner.startAnimating()
            showIndicator = true
            left = nil
        case .message(let text):
            statusLabel.text = text
        }

        indicatorView?.isHidden = !showIndicator
        config.image = UIImage(systemName: micSymbol, withConfiguration: symbolConfig)
        config.baseBackgroundColor = micColor
        micButton.configuration = config
        micButton.isEnabled = micEnabled
        micButton.accessibilityLabel = micLabel
        statusLabel.accessibilityLabel = statusLabel.text

        if let left {
            leftButton.isHidden = false
            leftButton.setImage(UIImage(systemName: left.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .regular)), for: .normal)
            leftButton.accessibilityLabel = left.label
        } else {
            leftButton.isHidden = true
        }
    }

    private func leftTapped() {
        if case .listening = mode {
            onCancel?()
        } else {
            onPasteLast?()
        }
    }
}

/// Five bars following the microphone level.
private final class LevelMeter: UIView {
    var level: Float = 0 { didSet { setNeedsLayout() } }
    private let bars = (0..<5).map { _ in UIView() }
    private let shape: [CGFloat] = [0.5, 0.85, 1, 0.75, 0.55]

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = false
        for bar in bars {
            bar.backgroundColor = .systemRed
            bar.layer.cornerRadius = 1.5
            addSubview(bar)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width: CGFloat = 3
        let spacing = (bounds.width - width * CGFloat(bars.count)) / CGFloat(bars.count - 1)
        let amount = CGFloat(max(0.1, min(1, level)))
        UIView.animate(withDuration: 0.1) {
            for (i, bar) in self.bars.enumerated() {
                let h = max(3, self.bounds.height * amount * self.shape[i])
                bar.frame = CGRect(x: CGFloat(i) * (width + spacing), y: (self.bounds.height - h) / 2, width: width, height: h)
            }
        }
    }
}

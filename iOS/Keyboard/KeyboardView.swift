import UIKit

@MainActor
protocol KeyboardViewDelegate: AnyObject {
    func keyboardInsert(_ text: String)
    func keyboardDelete()
    func keyboardSpace()
    func keyboardReturn()
    func keyboardMoveCursor(by offset: Int)
    func keyboardPlayClick()
    func keyboardDidChangeShift()
}

/// A QWERTY keyboard with 123 and #+= pages. Touches are handled by this
/// view (each touch goes to the nearest key), like the system keyboard, so
/// fast two-thumb typing never drops a key. Only the globe key is a real
/// control: iOS requires `handleInputModeList(from:with:)` on it.
///
/// Assistive technologies (VoiceOver, Switch Control, Voice Control) don't
/// send touches: each key implements `accessibilityActivate()` and runs the
/// same action as a tap.
final class KeyboardView: UIView {
    enum Page { case letters, numbers, symbols }
    enum Shift { case off, on, locked }

    enum KeyKind: Equatable {
        case character(String)
        case shift, delete, space, returnKey, globe
        case page(Page)
    }

    weak var delegate: KeyboardViewDelegate?
    let globeButton = GlobeButton(type: .custom)

    var page: Page = .letters { didSet { if page != oldValue { rebuild() } } }
    var shift: Shift = .off { didSet { if shift != oldValue { refreshLabels() } } }
    var showsGlobe = false { didSet { if showsGlobe != oldValue { rebuild() } } }
    var returnTitle: String? = nil { didSet { refreshLabels() } }
    var returnIsAction = false { didSet { refreshLabels() } }

    private var keyViews: [KeyView] = []
    private var active: [ObjectIdentifier: TouchState] = [:]
    private let popup = KeyPopup()
    private var repeatTimer: Timer?
    private var lastShiftTap = Date.distantPast
    private var repeatCount = 0

    private struct TouchState {
        var key: KeyView
        var start: CGPoint
        var cursorMode = false
        var cursorAnchor: CGFloat = 0
    }

    private let rowCount: CGFloat = 4
    private let side: CGFloat = 3
    private let gap: CGFloat = 6
    private let vGap: CGFloat = 11

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        globeButton.setImage(UIImage(systemName: "globe", withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .regular)), for: .normal)
        globeButton.accessibilityLabel = "Next keyboard"
        globeButton.accessibilityTraits = [.keyboardKey]
        globeButton.accessibilityHint = "Switches to your next keyboard"
        globeButton.layer.cornerRadius = 8.5
        globeButton.layer.cornerCurve = .continuous
        popup.isHidden = true
        popup.accessibilityElementsHidden = true
        rebuild()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: KeyboardView, _) in
            view.refreshLabels()
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: - Keys

    private func rows() -> [[KeyKind]] {
        func chars(_ s: String) -> [KeyKind] { s.map { .character(String($0)) } }
        var bottom: [KeyKind] = [.page(page == .letters ? .numbers : .letters)]
        if showsGlobe { bottom.append(.globe) }
        bottom += [.space, .returnKey]
        switch page {
        case .letters:
            return [chars("qwertyuiop"), chars("asdfghjkl"), [.shift] + chars("zxcvbnm") + [.delete], bottom]
        case .numbers:
            return [chars("1234567890"), chars("-/:;()$&@\""), [.page(.symbols)] + chars(".,?!'") + [.delete], bottom]
        case .symbols:
            return [chars("[]{}#%^*+="), chars("_\\|~<>€£¥•"), [.page(.numbers)] + chars(".,?!'") + [.delete], bottom]
        }
    }

    private func rebuild() {
        keyViews.forEach { $0.removeFromSuperview() }
        keyViews = []
        for (rowIndex, row) in rows().enumerated() {
            for kind in row {
                let key = KeyView(kind: kind, row: rowIndex)
                if kind == .globe {
                    key.isHidden = true // drawn by globeButton
                }
                key.onActivate = { [weak self, weak key] in
                    guard let self, let key else { return }
                    self.activate(key)
                }
                addSubview(key)
                keyViews.append(key)
            }
        }
        addSubview(globeButton)
        globeButton.isHidden = !showsGlobe
        addSubview(popup)
        refreshLabels()
        setNeedsLayout()
    }

    func refreshLabels() {
        let dark = traitCollection.userInterfaceStyle == .dark
        for key in keyViews {
            key.configure(shift: shift, returnTitle: returnTitle, returnIsAction: returnIsAction, dark: dark)
        }
        globeButton.backgroundColor = KeyView.functionColor(dark: dark)
        globeButton.tintColor = dark ? .white : .black
        popup.configure(dark: dark)
    }


    // MARK: - Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = bounds.width
        let rowHeight = bounds.height / rowCount
        let keyHeight = rowHeight - vGap
        let unit = (width - 2 * side - 9 * gap) / 10
        let rows = rows()
        var index = 0
        for (r, row) in rows.enumerated() {
            let y = CGFloat(r) * rowHeight + vGap / 2
            let frames = rowFrames(row, row: r, unit: unit, width: width)
            for frame in frames {
                let key = keyViews[index]
                key.frame = CGRect(x: frame.minX, y: y, width: frame.width, height: keyHeight)
                key.hitFrame = key.frame.insetBy(dx: -gap / 2, dy: -vGap / 2)
                if key.kind == .globe { globeButton.frame = key.frame }
                index += 1
            }
        }
    }

    /// x and width of each key in a row.
    private func rowFrames(_ row: [KeyKind], row r: Int, unit: CGFloat, width: CGFloat) -> [CGRect] {
        func rect(_ x: CGFloat, _ w: CGFloat) -> CGRect { CGRect(x: x, y: 0, width: w, height: 0) }
        switch r {
        case 0, 1:
            let n = CGFloat(row.count)
            let total = n * unit + (n - 1) * gap
            var x = (width - total) / 2
            return row.map { _ in defer { x += unit + gap }; return rect(x, unit) }
        case 2:
            let fn = unit * 1.35
            let middle = row.count - 2
            var frames = [rect(side, fn)]
            let keyWidth: CGFloat
            if page == .letters {
                keyWidth = unit
            } else {
                let available = width - 2 * side - 2 * fn - 4 * gap
                keyWidth = (available - CGFloat(middle - 1) * gap) / CGFloat(middle)
            }
            let total = CGFloat(middle) * keyWidth + CGFloat(middle - 1) * gap
            var x = (width - total) / 2
            for _ in 0..<middle {
                frames.append(rect(x, keyWidth))
                x += keyWidth + gap
            }
            frames.append(rect(width - side - fn, fn))
            return frames
        default:
            let small = unit * 1.25 + gap * 0.25
            let returnWidth = unit * 2.5 + gap * 1.5
            let smallCount = CGFloat(row.count - 2)
            let space = width - 2 * side - smallCount * small - returnWidth - CGFloat(row.count - 1) * gap
            var x = side
            return row.map { kind in
                let w: CGFloat = switch kind {
                case .space: space
                case .returnKey: returnWidth
                default: small
                }
                defer { x += w + gap }
                return rect(x, w)
            }
        }
    }

    // MARK: - Touches

    private func key(at point: CGPoint) -> KeyView? {
        let candidates = keyViews.filter { $0.kind != .globe }
        if let hit = candidates.first(where: { $0.hitFrame.contains(point) }) { return hit }
        return candidates.min { distance($0.frame, point) < distance($1.frame, point) }
    }

    private func distance(_ rect: CGRect, _ point: CGPoint) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return dx * dx + dy * dy
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            // A new finger lands: commit the character still held by another one.
            for (id, state) in active where isCharacter(state.key.kind) {
                commit(state)
                active[id] = nil
            }
            guard let key = key(at: touch.location(in: self)) else { continue }
            let state = TouchState(key: key, start: touch.location(in: self))
            active[ObjectIdentifier(touch)] = state
            pressBegan(key)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let id = ObjectIdentifier(touch)
            guard var state = active[id] else { continue }
            let point = touch.location(in: self)
            switch state.key.kind {
            case .space:
                if !state.cursorMode, abs(point.x - state.start.x) > 14 {
                    state.cursorMode = true
                    state.cursorAnchor = point.x
                }
                if state.cursorMode {
                    let steps = Int((point.x - state.cursorAnchor) / 9)
                    if steps != 0 {
                        delegate?.keyboardMoveCursor(by: steps)
                        state.cursorAnchor += CGFloat(steps) * 9
                    }
                }
                active[id] = state
            case .character:
                if let key = key(at: point), key !== state.key, isCharacter(key.kind) {
                    state.key.setPressed(false)
                    state.key = key
                    key.setPressed(true)
                    showPopup(for: key)
                    active[id] = state
                }
            default:
                break
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let id = ObjectIdentifier(touch)
            guard let state = active[id] else { continue }
            active[id] = nil
            commit(state)
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let id = ObjectIdentifier(touch)
            guard let state = active[id] else { continue }
            active[id] = nil
            state.key.setPressed(false)
            stopRepeat()
        }
        if active.isEmpty { popup.isHidden = true }
    }

    private func isCharacter(_ kind: KeyKind) -> Bool {
        if case .character = kind { return true }
        return false
    }

    private func pressBegan(_ key: KeyView) {
        key.setPressed(true)
        delegate?.keyboardPlayClick()
        switch key.kind {
        case .character:
            showPopup(for: key)
        case .delete:
            delegate?.keyboardDelete()
            startRepeat()
        case .shift:
            toggleShift()
        default:
            break
        }
    }

    /// Tap: on/off. Double tap: caps lock.
    private func toggleShift() {
        let now = Date()
        if shift == .locked {
            shift = .off
        } else if now.timeIntervalSince(lastShiftTap) < 0.35 {
            shift = .locked
        } else {
            shift = shift == .off ? .on : .off
        }
        lastShiftTap = now
        delegate?.keyboardDidChangeShift()
    }

    /// A key activated by an assistive technology: the tap action, once.
    private func activate(_ key: KeyView) {
        delegate?.keyboardPlayClick()
        let previousPage = page
        switch key.kind {
        case .character(let value):
            let text = shift == .off ? value : value.uppercased()
            delegate?.keyboardInsert(text)
            if shift == .on { shift = .off }
            if page != .letters, value == "'" { page = .letters }
        case .delete:
            delegate?.keyboardDelete()
        case .shift:
            // VoiceOver's double tap is slow: no caps lock by timing here.
            shift = shift == .off ? .on : shift == .on ? .locked : .off
            delegate?.keyboardDidChangeShift()
        case .space:
            delegate?.keyboardSpace()
            if page != .letters { page = .letters }
        case .returnKey:
            delegate?.keyboardReturn()
        case .page(let target):
            page = target
        case .globe:
            globeButton.onActivate?()
        }
        // The keys were rebuilt: let VoiceOver find the new ones.
        if page != previousPage { UIAccessibility.post(notification: .layoutChanged, argument: nil) }
    }

    private func commit(_ state: TouchState) {
        let key = state.key
        key.setPressed(false)
        popup.isHidden = true
        switch key.kind {
        case .character(let value):
            let text = shift == .off ? value : value.uppercased()
            delegate?.keyboardInsert(text)
            if shift == .on { shift = .off }
            // An apostrophe on 123 brings back the letters, like the system keyboard.
            if page != .letters, value == "'" { page = .letters }
        case .space:
            if !state.cursorMode {
                delegate?.keyboardSpace()
                if page != .letters { page = .letters }
            }
        case .returnKey:
            delegate?.keyboardReturn()
        case .page(let target):
            page = target
        case .delete:
            stopRepeat()
        case .shift, .globe:
            break
        }
    }

    private func startRepeat() {
        stopRepeat()
        repeatCount = 0
        repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.repeatCount += 1
                        self.delegate?.keyboardDelete()
                        if self.repeatCount % 4 == 0 { self.delegate?.keyboardPlayClick() }
                    }
                }
            }
        }
    }

    private func stopRepeat() {
        repeatTimer?.invalidate()
        repeatTimer = nil
    }

    private func showPopup(for key: KeyView) {
        guard case .character = key.kind else { return }
        popup.show(text: key.displayText, above: key.frame, in: bounds)
        bringSubviewToFront(popup)
    }
}

// MARK: - Globe

/// The globe key. Touches go to `handleInputModeList(from:with:)`;
/// accessibility activation calls `onActivate` (`advanceToNextInputMode()`).
final class GlobeButton: UIButton {
    var onActivate: (() -> Void)?

    override func accessibilityActivate() -> Bool {
        guard let onActivate else { return false }
        onActivate()
        return true
    }
}

// MARK: - Key view

final class KeyView: UIView {
    let kind: KeyboardView.KeyKind
    let row: Int
    var hitFrame: CGRect = .zero
    /// Accessibility activation (VoiceOver double tap or touch typing lift).
    var onActivate: (() -> Void)?
    private let label = UILabel()
    private let icon = UIImageView()
    private var baseColor: UIColor = .white
    private var pressedColor: UIColor = .lightGray
    private(set) var displayText = ""

    init(kind: KeyboardView.KeyKind, row: Int) {
        self.kind = kind
        self.row = row
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        layer.cornerRadius = 8.5
        layer.cornerCurve = .continuous
        layer.shadowOffset = CGSize(width: 0, height: 1)
        layer.shadowRadius = 0
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        icon.contentMode = .center
        addSubview(label)
        addSubview(icon)
        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    static func functionColor(dark: Bool) -> UIColor {
        dark ? UIColor(white: 0.30, alpha: 1) : UIColor(red: 0.67, green: 0.69, blue: 0.73, alpha: 1)
    }

    static func characterColor(dark: Bool) -> UIColor {
        dark ? UIColor(white: 0.44, alpha: 1) : .white
    }

    func configure(shift: KeyboardView.Shift, returnTitle: String?, returnIsAction: Bool, dark: Bool) {
        let text: UIColor = dark ? .white : .black
        label.textColor = text
        icon.tintColor = text
        label.text = nil
        icon.image = nil
        var function = true
        func symbol(_ name: String, _ size: CGFloat = 18) {
            icon.image = UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: .regular))
        }
        switch kind {
        case .character(let value):
            function = false
            displayText = shift == .off ? value : value.uppercased()
            label.text = displayText
            label.font = .systemFont(ofSize: value.first?.isLetter == true ? 23 : 21, weight: .regular)
            accessibilityLabel = displayText
        case .shift:
            symbol(shift == .locked ? "capslock.fill" : shift == .on ? "shift.fill" : "shift")
            accessibilityLabel = "Shift"
            accessibilityValue = shift == .locked ? "Caps Lock" : shift == .on ? "On" : "Off"
            if shift != .off { function = false }
        case .delete:
            symbol("delete.left")
            accessibilityLabel = "Delete"
        case .space:
            function = false
            label.text = "space"
            label.font = .systemFont(ofSize: 16)
            accessibilityLabel = "Space"
        case .returnKey:
            if let returnTitle {
                label.text = returnTitle
                label.font = .systemFont(ofSize: 16)
            } else {
                symbol("return.left")
            }
            accessibilityLabel = returnTitle ?? "Return"
        case .globe:
            accessibilityLabel = "Next keyboard"
        case .page(let target):
            label.text = switch target {
            case .letters: "ABC"
            case .numbers: "123"
            case .symbols: "#+="
            }
            label.font = .systemFont(ofSize: 16)
            accessibilityLabel = switch target {
            case .letters: "Letters"
            case .numbers: "Numbers"
            case .symbols: "Symbols"
            }
        }
        if kind == .returnKey, returnIsAction {
            baseColor = UIColor(named: "AccentColor") ?? .systemBlue
            pressedColor = baseColor.withAlphaComponent(0.7)
            label.textColor = .white
            icon.tintColor = .white
        } else {
            baseColor = function ? Self.functionColor(dark: dark) : Self.characterColor(dark: dark)
            pressedColor = function ? Self.characterColor(dark: dark) : Self.functionColor(dark: dark)
        }
        backgroundColor = baseColor
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = dark ? 0 : 0.28
    }

    override func accessibilityActivate() -> Bool {
        guard let onActivate else { return false }
        onActivate()
        return true
    }

    func setPressed(_ pressed: Bool) {
        // Character keys show a popup instead of changing color.
        if case .character = kind { return }
        backgroundColor = pressed ? pressedColor : baseColor
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = bounds.insetBy(dx: 2, dy: 0)
        icon.frame = bounds
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: layer.cornerRadius).cgPath
    }
}

// MARK: - Popup

private final class KeyPopup: UIView {
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        layer.cornerRadius = 10
        layer.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 3
        layer.shadowOffset = CGSize(width: 0, height: 1)
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 32)
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(dark: Bool) {
        backgroundColor = KeyView.characterColor(dark: dark)
        label.textColor = dark ? .white : .black
    }

    func show(text: String, above key: CGRect, in bounds: CGRect) {
        label.text = text
        let width = key.width + 18
        let height = key.height + 14
        var x = key.midX - width / 2
        x = max(0, min(bounds.width - width, x))
        frame = CGRect(x: x, y: key.minY - height - 2, width: width, height: height)
        label.frame = self.bounds
        isHidden = false
    }
}

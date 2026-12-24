import SwiftUI
import UIKit

struct PillState: Equatable {
    enum Kind { case waiting, listening, reading, done, problem }
    var kind: Kind = .waiting
    var text = ""   // words so far or a status line; empty = only the badge
    var tag = ""    // what happened with the words, shown in blue after a tick
}

/// The pill, modelled on SkySilent's: a badge by itself at rest; the dark capsule grows out of it when there is something
/// to say, follows the length of the words, and shrinks back into the badge. A light runs over the words while they are
/// still being read, and a corrected word is swapped in place.
///
/// The view is as large as the space it may use. The capsule sits in its middle and everything around it is clear.
final class PillView: UIView {
    enum Shell { case solid, glass }

    var state = PillState() { didSet { if state != oldValue { apply(from: oldValue) } } }
    /// The capsule takes the view's whole height. For a floating window that is only as big as the pill.
    var fills = false
    /// The size the capsule wants now. The floating window follows it when iOS paints that window opaque.
    var onResize: ((CGSize) -> Void)?

    static let dark = UIColor(red: 0.075, green: 0.095, blue: 0.115, alpha: 1)
    private static let blue = UIColor(red: 0.5, green: 0.74, blue: 0.95, alpha: 1)

    private let shadow = UIView(), shell: UIVisualEffectView, body = UIView()
    private let badge = CAGradientLayer(), icon = UIImageView(), holder = UIView()
    private let words = UIView(), light = CAGradientLayer(), tagLabel = UILabel()
    private var labels: [UILabel] = []
    private var wanted = CGSize.zero

    init(shell kind: Shell = .solid) {
        shell = UIVisualEffectView(effect: nil)
        super.init(frame: .zero)
        backgroundColor = .clear
        shadow.layer.shadowOpacity = 0.35; shadow.layer.shadowRadius = 10; shadow.layer.shadowOffset = CGSize(width: 0, height: 4)
        if kind == .solid {
            shell.contentView.backgroundColor = Self.dark
            shell.layer.borderWidth = 0.5; shell.layer.borderColor = UIColor(white: 1, alpha: 0.1).cgColor
        } else if #available(iOS 26.0, *) {
            shell.effect = UIGlassEffect(style: .regular)
        } else {
            shell.effect = UIBlurEffect(style: .systemUltraThinMaterialDark)
            shell.layer.borderWidth = 0.5; shell.layer.borderColor = UIColor(white: 1, alpha: 0.25).cgColor
        }
        shell.clipsToBounds = true
        [shadow, shell, body].forEach(addSubview)
        body.clipsToBounds = true
        body.addSubview(words); body.addSubview(tagLabel)
        // The badge lives outside the capsule, so it stays when the capsule is gone.
        addSubview(holder)
        badge.startPoint = CGPoint(x: 0.5, y: 0); badge.endPoint = CGPoint(x: 0.5, y: 1)
        holder.layer.addSublayer(badge)
        icon.tintColor = .white; icon.contentMode = .scaleAspectFit
        holder.addSubview(icon)
        light.startPoint = CGPoint(x: 0, y: 0.5); light.endPoint = CGPoint(x: 1, y: 0.5)
        light.colors = [0.45, 0.45, 1, 0.45, 0.45].map { UIColor(white: 0, alpha: $0).cgColor }
        tagLabel.textColor = Self.blue
        isAccessibilityElement = true
        accessibilityTraits = .updatesFrequently
        apply(from: nil)
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: content

    private static func symbol(_ k: PillState.Kind) -> String {
        switch k {
        case .waiting, .listening, .reading: return "mouth.fill"
        case .done: return "checkmark"
        case .problem: return "exclamationmark"
        }
    }

    private func apply(from old: PillState?) {
        if state.kind != old?.kind {
            // A plain cross-fade: the symbol "replace" effect leaves the badge empty for a moment, just when you glance at it.
            let f = CATransition(); f.type = .fade; f.duration = 0.2
            if old != nil { icon.layer.add(f, forKey: "swap") }
            icon.image = UIImage(systemName: Self.symbol(state.kind), withConfiguration: UIImage.SymbolConfiguration(weight: .bold))
            let c = state.kind.tint
            badge.colors = [c.lighter(0.25).cgColor, c.darker(0.25).cgColor]
        }
        accessibilityLabel = [state.text, state.tag].filter { !$0.isEmpty }.joined(separator: ", ")
        if accessibilityLabel?.isEmpty ?? true { accessibilityLabel = "Silent is ready" }
        swapWords(state.text.split(separator: " ").map(String.init))
        tagLabel.text = state.tag.isEmpty ? nil : "✓ " + state.tag
        guard bounds.width > 0 else { return }
        if old == nil || UIAccessibility.isReduceMotionEnabled { place(); return }
        UIView.animate(springDuration: 0.38, bounce: 0.12, options: [.beginFromCurrentState, .allowUserInteraction]) { self.place() }
    }

    /// Keep the labels of unchanged words; a changed word drops out upwards while the new one rises into its place.
    private func swapWords(_ new: [String]) {
        for (i, w) in new.enumerated() {
            if i < labels.count, labels[i].text == w { continue }
            let l = UILabel()
            l.text = w; l.textColor = .white
            words.addSubview(l)
            if i < labels.count {
                let old = labels[i]
                l.frame = old.frame.offsetBy(dx: 0, dy: old.frame.height * 0.45)
                leave(old)
                labels[i] = l
            } else {
                let x = labels.last?.frame.maxX ?? 0
                l.frame = CGRect(x: x, y: 0, width: 0, height: words.bounds.height)
                labels.append(l)
            }
            l.alpha = 0
        }
        while labels.count > new.count { leave(labels.removeLast()) }
    }

    private func leave(_ l: UILabel) {
        UIView.animate(withDuration: 0.18, animations: { l.alpha = 0; l.transform = CGAffineTransform(translationX: 0, y: -l.bounds.height * 0.3) },
                       completion: { _ in l.removeFromSuperview() })
    }

    // MARK: layout

    override func layoutSubviews() {
        super.layoutSubviews()
        UIView.performWithoutAnimation { place() }
    }

    /// Everything is measured from the pill's height, so it looks the same at any size iOS gives us.
    private func place() {
        let h = fills ? bounds.height : min(bounds.height, bounds.width / 4), pad = h * 0.14, d = h - 2 * pad, gap = h * 0.24
        guard h > 0 else { return }
        let font = UIFont.systemFont(ofSize: h * 0.36, weight: .medium)
        let space = h * 0.1, open = !labels.isEmpty

        // Words, then the tag, on one line.
        var x: CGFloat = 0
        for l in labels {
            l.font = font
            let w = ceil(l.intrinsicContentSize.width)
            l.frame = CGRect(x: x, y: 0, width: w, height: h)
            l.alpha = 1
            x += w + space
        }
        let textWidth = max(0, x - space)
        tagLabel.font = UIFont.systemFont(ofSize: h * 0.29, weight: .medium)
        let tagWidth = tagLabel.text == nil ? 0 : ceil(tagLabel.intrinsicContentSize.width)
        tagLabel.alpha = tagLabel.text == nil ? 0 : 1
        let content = textWidth + (tagWidth > 0 ? tagWidth + gap : 0)

        // The capsule: just the badge's circle when there is nothing to say.
        let full = open ? pad + d + gap * 0.8 + content + gap * 1.3 : h
        let w = min(full, bounds.width)
        let r = CGRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h)
        for v in [shadow, shell] as [UIView] { v.frame = r; v.layer.cornerRadius = h / 2; v.alpha = open ? 1 : 0 }
        shadow.layer.shadowPath = UIBezierPath(roundedRect: CGRect(origin: .zero, size: r.size), cornerRadius: h / 2).cgPath

        // At rest the badge fills the pill's height; inside the capsule it is inset.
        let b = open ? d : h * 0.86
        holder.frame = CGRect(x: r.minX + (h - b) / 2, y: r.midY - b / 2, width: b, height: b)
        badge.frame = holder.bounds; badge.cornerRadius = b * 0.36; badge.cornerCurve = .continuous
        icon.frame = holder.bounds.insetBy(dx: b * 0.22, dy: b * 0.22)

        // Too long for the space: the newest words stay in view.
        let left = r.minX + pad + d + gap * 0.8
        body.frame = CGRect(x: left, y: r.minY, width: max(0, r.maxX - gap - left), height: h)
        let slide = min(0, body.bounds.width - content)
        words.frame = CGRect(x: slide, y: 0, width: textWidth, height: h)
        tagLabel.frame = CGRect(x: slide + textWidth + gap, y: 0, width: tagWidth, height: h)
        shine()

        let size = CGSize(width: full, height: h)
        if size != wanted { wanted = size; onResize?(size) }
    }

    /// The light that runs over the words until they are final.
    private func shine() {
        let on = state.kind == .listening || state.kind == .reading
        guard on, words.bounds.width > 0 else { words.layer.mask = nil; return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        light.frame = words.bounds
        CATransaction.commit()
        if words.layer.mask == nil { words.layer.mask = light }
        guard !UIAccessibility.isReduceMotionEnabled else { light.locations = [0, 0, 0.5, 1, 1]; return }
        guard light.animation(forKey: "run") == nil else { return }
        let a = CABasicAnimation(keyPath: "locations")
        a.fromValue = [-0.8, -0.5, -0.25, 0, 0.3]; a.toValue = [0.7, 1, 1.25, 1.5, 1.8]
        a.duration = 1.5; a.repeatCount = .infinity
        a.isRemovedOnCompletion = false  // survive the app going behind another one
        light.add(a, forKey: "run")
    }
}

private extension UIColor {
    func lighter(_ k: CGFloat) -> UIColor { toward(1, k) }
    func darker(_ k: CGFloat) -> UIColor { toward(0, k) }
    private func toward(_ v: CGFloat, _ k: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(red: r + (v - r) * k, green: g + (v - g) * k, blue: b + (v - b) * k, alpha: a)
    }
}

/// The pill inside the app, on real glass. `solid` is for the white low-light screen, where white words on clear glass would
/// be hard to read. The Picture in Picture window grows out of this view, so it registers itself as the source.
struct InAppPill: UIViewRepresentable {
    let state: PillState
    var pip: PillWindow?
    var solid = false

    func makeUIView(context: Context) -> PillView {
        let v = PillView(shell: solid ? .solid : .glass)
        pip?.sourceView = v
        return v
    }
    func updateUIView(_ v: PillView, context: Context) { v.state = state }
}

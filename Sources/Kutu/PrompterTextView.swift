import AppKit
import SwiftUI

/// Teleprompter metni. TextKit ile dizilir, sabit yükseklikte sayfalara bir kez çizilir;
/// kaydırmada yalnızca sayfaların yeri değişir (yeniden çizim yok → işlemci boşta).
final class PrompterTextView: NSView {
    fileprivate let storage = NSTextStorage()
    fileprivate let layoutManager = NSLayoutManager()
    fileprivate let container = NSTextContainer()
    private let fadeMask = CAGradientLayer()

    private var text = ""
    private var font = NSFont.systemFont(ofSize: 22, weight: .semibold)
    private var color = NSColor.white
    private let lineSpacing: CGFloat = 5
    fileprivate let inset = NSEdgeInsets(top: 12, left: 4, bottom: 10, right: 4)

    fileprivate static let pageHeight: CGFloat = 480
    private var pages: [Int: PageView] = [:]

    var offset: CGFloat = 0 {
        didSet { if offset != oldValue { placePages() } }
    }

    var readUpTo: Int = 0 {
        didSet { if readUpTo != oldValue { applyAttributes() } }
    }

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        layoutManager.addTextContainer(container)
        storage.addLayoutManager(layoutManager)
        container.lineFragmentPadding = 0
        container.widthTracksTextView = false
        wantsLayer = true
        layer?.masksToBounds = true
        fadeMask.colors = [NSColor.clear.cgColor, NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor]
        layer?.mask = fadeMask
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(text: String, fontSize: CGFloat, color: NSColor) {
        let base = NSFont.systemFont(ofSize: fontSize, weight: .semibold)
        if let d = base.fontDescriptor.withDesign(.rounded) {
            font = NSFont(descriptor: d, size: fontSize) ?? base
        } else {
            font = base
        }
        self.text = text
        self.color = color
        applyAttributes()
    }

    private func applyAttributes() {
        let para = NSMutableParagraphStyle()
        para.lineSpacing = lineSpacing
        para.paragraphSpacing = round(font.pointSize * 0.55)
        let full = NSMutableAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: para,
        ])
        let n = min(readUpTo, (text as NSString).length)
        if n > 0 {
            full.addAttribute(.foregroundColor, value: color.withAlphaComponent(0.38), range: NSRange(location: 0, length: n))
        }
        storage.setAttributedString(full)
        redrawPages()
    }

    private func redrawPages() {
        for p in pages.values { p.needsDisplay = true }
        placePages()
    }

    override func layout() {
        super.layout()
        let w = max(10, bounds.width - inset.left - inset.right)
        if container.size.width != w {
            container.size = NSSize(width: w, height: .greatestFiniteMagnitude)
            redrawPages()
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fadeMask.frame = bounds
        let h = max(bounds.height, 1)
        let top = min(0.3, 18 / h)
        let bottom = min(0.3, 22 / h)
        fadeMask.locations = [0, NSNumber(value: Double(top)), NSNumber(value: Double(1 - bottom)), 1]
        CATransaction.commit()
        placePages()
    }

    /// Görünür alana denk gelen sayfaları oluşturur, yerleştirir, uzaktakileri atar.
    private func placePages() {
        guard bounds.width > 0, bounds.height > 0, !text.isEmpty else {
            pages.values.forEach { $0.removeFromSuperview() }
            pages.removeAll()
            return
        }
        let ph = Self.pageHeight
        // Yarım piksele yuvarla: Retina'da yazı bulanıklaşmasın.
        let scale = window?.backingScaleFactor ?? 2
        let o = (offset * scale).rounded() / scale
        let first = max(0, Int(floor((o - inset.top) / ph)))
        let last = max(first, Int(floor((o - inset.top + bounds.height) / ph)))
        let maxPage = Int(ceil(max(contentHeight, 1) / ph))

        for (i, v) in pages where i < first - 1 || i > last + 1 || i > maxPage {
            v.removeFromSuperview()
            pages[i] = nil
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for i in first...min(last, maxPage) {
            let v: PageView
            if let existing = pages[i] {
                v = existing
            } else {
                v = PageView(owner: self, index: i)
                addSubview(v)
                pages[i] = v
            }
            let f = NSRect(x: 0, y: CGFloat(i) * ph - o + inset.top, width: bounds.width, height: ph)
            if v.frame != f { v.frame = f }
        }
        CATransaction.commit()
    }

    var lineHeight: CGFloat {
        layoutManager.defaultLineHeight(for: font) + lineSpacing
    }

    var contentHeight: CGFloat {
        layoutManager.ensureLayout(for: container)
        return layoutManager.usedRect(for: container).height
    }

    /// Verilen karakterin bulunduğu satırın üst kenarı (metin koordinatında).
    func y(ofChar index: Int) -> CGFloat {
        let len = (text as NSString).length
        guard len > 0 else { return 0 }
        let i = max(0, min(index, len - 1))
        layoutManager.ensureLayout(for: container)
        let g = layoutManager.glyphIndexForCharacter(at: i)
        return layoutManager.lineFragmentRect(forGlyphAt: g, effectiveRange: nil).minY
    }

    /// Görünür alanın üstündeki satırın ilk karakteri.
    func charIndex(atY y: CGFloat) -> Int {
        layoutManager.ensureLayout(for: container)
        let g = layoutManager.glyphIndex(for: NSPoint(x: 0, y: max(0, y)), in: container)
        return layoutManager.characterIndexForGlyph(at: g)
    }
}

/// Metnin bir dilimini bir kez çizen sayfa.
private final class PageView: NSView {
    unowned let owner: PrompterTextView
    let index: Int

    init(owner: PrompterTextView, index: Int) {
        self.owner = owner
        self.index = index
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let top = CGFloat(index) * PrompterTextView.pageHeight
        let lm = owner.layoutManager
        let rect = NSRect(x: 0, y: top, width: owner.container.size.width, height: PrompterTextView.pageHeight)
        let range = lm.glyphRange(forBoundingRect: rect, in: owner.container)
        guard range.length > 0 else { return }
        lm.drawGlyphs(forGlyphRange: range, at: NSPoint(x: owner.inset.left, y: -top))
    }
}

struct PrompterRepresentable: NSViewRepresentable {
    let prompter: Prompter

    func makeNSView(context: Context) -> PrompterTextView {
        let v = PrompterTextView(frame: .zero)
        prompter.attach(v)
        return v
    }

    func updateNSView(_ nsView: PrompterTextView, context: Context) {}
}

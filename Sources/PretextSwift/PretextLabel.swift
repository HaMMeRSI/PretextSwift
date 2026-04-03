#if canImport(CoreText)
import Foundation
import CoreText

#if canImport(UIKit) && !os(watchOS)
import UIKit

/// A UIKit label powered by PretextSwift.
///
/// Text is analyzed and measured once on assignment. Drawing and sizing
/// use only cached measurements, making relayout at new widths near-free.
///
///     let label = PretextLabel()
///     label.text = "Hello, world"
///     label.pretextFont = .init(family: "Helvetica", size: 16)
///     label.lineHeight = 24
///
public final class PretextLabel: UIView {

    // Backing storage for properties that invalidate preparation.
    // Using computed properties so `setPrepared` can write the backing
    // font without triggering re-preparation.
    private var _text = ""
    private var _pretextFont: PretextSwift.Font = .init(family: "Helvetica", size: 16)
    private var _whiteSpaceMode: WhiteSpaceMode = .normal

    public var text: String {
        get { _text }
        set { guard newValue != _text else { return }; _text = newValue; prepared = nil; layoutDidChange() }
    }

    public var pretextFont: PretextSwift.Font {
        get { _pretextFont }
        set { guard newValue != _pretextFont else { return }; _pretextFont = newValue; prepared = nil; layoutDidChange() }
    }

    public var whiteSpaceMode: WhiteSpaceMode {
        get { _whiteSpaceMode }
        set { guard newValue != _whiteSpaceMode else { return }; _whiteSpaceMode = newValue; prepared = nil; layoutDidChange() }
    }

    public var lineHeight: Double = 22 {
        didSet { guard lineHeight != oldValue else { return }; layoutDidChange() }
    }

    public var textColor: UIColor = .label {
        didSet { setNeedsDisplay() }
    }

    private let measurer = CoreTextMeasurer()
    private var prepared: PreparedTextWithSegments?

    /// Assign pre-prepared text, bypassing internal preparation.
    public func setPrepared(_ prepared: PreparedTextWithSegments, font: PretextSwift.Font) {
        self.prepared = prepared
        _pretextFont = font
        layoutDidChange()
    }

    // MARK: Init

    public override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        contentMode = .redraw
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        isOpaque = false
        contentMode = .redraw
    }

    // MARK: Sizing

    public override var intrinsicContentSize: CGSize {
        let w = bounds.width > 0 ? bounds.width : CGFloat.greatestFiniteMagnitude
        return sizeThatFits(CGSize(width: w, height: .greatestFiniteMagnitude))
    }

    public override func sizeThatFits(_ size: CGSize) -> CGSize {
        let p = ensurePrepared()
        let maxW = size.width > 0 ? Double(size.width) : Double.greatestFiniteMagnitude
        let result = layout(p, maxWidth: maxW, lineHeight: lineHeight)
        let naturalW = measureNaturalWidth(p)
        return CGSize(width: ceil(min(naturalW, maxW)), height: result.height)
    }

    // MARK: Drawing

    public override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        renderPreparedText(ensurePrepared(), in: ctx, bounds: bounds, lineHeight: lineHeight, font: _pretextFont, color: textColor.cgColor)
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        setNeedsDisplay()
    }

    // MARK: Private

    private func layoutDidChange() {
        invalidateIntrinsicContentSize()
        setNeedsDisplay()
    }

    private func ensurePrepared() -> PreparedTextWithSegments {
        if let p = prepared { return p }
        let p = prepareWithSegments(_text, font: _pretextFont, measurer: measurer, whiteSpaceMode: _whiteSpaceMode)
        prepared = p
        return p
    }
}

// MARK: - AppKit (macOS native)

#elseif canImport(AppKit)
import AppKit

/// An AppKit label powered by PretextSwift.
///
/// Text is analyzed and measured once on assignment. Drawing and sizing
/// use only cached measurements, making relayout at new widths near-free.
public final class PretextLabel: NSView {

    private var _text = ""
    private var _pretextFont: PretextSwift.Font = .init(family: "Helvetica", size: 16)
    private var _whiteSpaceMode: WhiteSpaceMode = .normal

    public var text: String {
        get { _text }
        set { guard newValue != _text else { return }; _text = newValue; prepared = nil; layoutDidChange() }
    }

    public var pretextFont: PretextSwift.Font {
        get { _pretextFont }
        set { guard newValue != _pretextFont else { return }; _pretextFont = newValue; prepared = nil; layoutDidChange() }
    }

    public var whiteSpaceMode: WhiteSpaceMode {
        get { _whiteSpaceMode }
        set { guard newValue != _whiteSpaceMode else { return }; _whiteSpaceMode = newValue; prepared = nil; layoutDidChange() }
    }

    public var lineHeight: Double = 22 {
        didSet { guard lineHeight != oldValue else { return }; layoutDidChange() }
    }

    public var textColor: NSColor = .labelColor {
        didSet { needsDisplay = true }
    }

    public override var isFlipped: Bool { true }

    private let measurer = CoreTextMeasurer()
    private var prepared: PreparedTextWithSegments?

    /// Assign pre-prepared text, bypassing internal preparation.
    public func setPrepared(_ prepared: PreparedTextWithSegments, font: PretextSwift.Font) {
        self.prepared = prepared
        _pretextFont = font
        layoutDidChange()
    }

    // MARK: Init

    public override init(frame: NSRect) {
        super.init(frame: frame)
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    // MARK: Sizing

    public override var intrinsicContentSize: NSSize {
        let w = bounds.width > 0 ? bounds.width : CGFloat.greatestFiniteMagnitude
        return sizeThatFits(NSSize(width: w, height: .greatestFiniteMagnitude))
    }

    public func sizeThatFits(_ size: NSSize) -> NSSize {
        let p = ensurePrepared()
        let maxW = size.width > 0 ? Double(size.width) : Double.greatestFiniteMagnitude
        let result = PretextSwift.layout(p, maxWidth: maxW, lineHeight: lineHeight)
        let naturalW = PretextSwift.measureNaturalWidth(p)
        return NSSize(width: ceil(min(naturalW, maxW)), height: result.height)
    }

    // MARK: Drawing

    public override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        renderPreparedText(ensurePrepared(), in: ctx, bounds: bounds, lineHeight: lineHeight, font: _pretextFont, color: textColor.cgColor)
    }

    // MARK: Private

    private func layoutDidChange() {
        invalidateIntrinsicContentSize()
        needsDisplay = true
    }

    private func ensurePrepared() -> PreparedTextWithSegments {
        if let p = prepared { return p }
        let p = PretextSwift.prepareWithSegments(_text, font: _pretextFont, measurer: measurer, whiteSpaceMode: _whiteSpaceMode)
        prepared = p
        return p
    }
}
#endif

// MARK: - Shared CoreText Rendering

/// Renders prepared text into a CGContext.
/// Expects top-left origin (UIKit or flipped NSView).
func renderPreparedText(
    _ prepared: PreparedTextWithSegments,
    in ctx: CGContext,
    bounds: CGRect,
    lineHeight: Double,
    font: PretextSwift.Font,
    color: CGColor
) {
    let lines = layoutWithLines(prepared, maxWidth: Double(bounds.width), lineHeight: lineHeight)
    guard !lines.lines.isEmpty else { return }

    let ctFont = cachedCTFont(for: font)
    let attrStr = CFAttributedStringCreateMutable(nil, 0)!

    ctx.saveGState()
    ctx.textMatrix = .identity
    ctx.translateBy(x: 0, y: bounds.height)
    ctx.scaleBy(x: 1, y: -1)

    for (i, line) in lines.lines.enumerated() {
        let cfText = line.text as CFString
        let len = CFStringGetLength(cfText)
        let currentLen = CFAttributedStringGetLength(attrStr)
        CFAttributedStringReplaceString(attrStr, CFRangeMake(0, currentLen), cfText)
        CFAttributedStringSetAttribute(attrStr, CFRangeMake(0, len), kCTFontAttributeName, ctFont)
        CFAttributedStringSetAttribute(attrStr, CFRangeMake(0, len), kCTForegroundColorAttributeName, color)

        let ctLine = CTLineCreateWithAttributedString(attrStr)
        var ascent: CGFloat = 0
        CTLineGetTypographicBounds(ctLine, &ascent, nil, nil)

        ctx.textPosition = CGPoint(x: 0, y: bounds.height - CGFloat(i) * CGFloat(lineHeight) - ascent)
        CTLineDraw(ctLine, ctx)
    }

    ctx.restoreGState()
}

#endif

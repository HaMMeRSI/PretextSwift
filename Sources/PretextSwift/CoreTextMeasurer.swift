#if canImport(CoreText)
import CoreText
import Foundation

/// A Core Text backed width measurer for Apple platforms.
///
/// Each instance reuses a single `CFMutableAttributedString` to avoid
/// per-measurement allocation.
///
/// Measurements are cached in the shared cache. Call `clearCache()` to
/// drop the shared width and font caches.
public final class CoreTextMeasurer: TextMeasurer, @unchecked Sendable {
    private let mutableAttrString: CFMutableAttributedString
    private let measurementLock = NSLock()

    public init() {
        self.mutableAttrString = CFAttributedStringCreateMutable(kCFAllocatorDefault, 0)
        CFAttributedStringReplaceString(mutableAttrString, CFRangeMake(0, 0), " " as CFString)
    }

    public func measure(_ text: String, font: Font) -> Double {
        cachedMeasurement(text, font: font) {
            measurementLock.lock()
            defer { measurementLock.unlock() }

            let ctFont = cachedCTFont(for: font)
            let cfStr = text as CFString
            let len = CFStringGetLength(cfStr)
            let currentLen = CFAttributedStringGetLength(mutableAttrString)
            CFAttributedStringReplaceString(mutableAttrString, CFRangeMake(0, currentLen), cfStr)
            CFAttributedStringSetAttribute(mutableAttrString, CFRangeMake(0, len), kCTFontAttributeName, ctFont)
            let line = CTLineCreateWithAttributedString(mutableAttrString)
            return CTLineGetTypographicBounds(line, nil, nil, nil)
        }
    }
}
#endif

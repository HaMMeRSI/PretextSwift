import Foundation
#if canImport(CoreText)
import CoreText
#endif

// MARK: - Font

/// Font descriptor used for text measurement and rendering. Does not load a platform font — that happens inside ``TextMeasurer``.
public struct Font: Hashable, Sendable, CustomStringConvertible {
    public var family: String
    public var size: Double

    public init(family: String, size: Double) {
        self.family = family
        self.size = size
    }

    public var description: String { "\(family) \(size)" }
}

// MARK: - TextMeasurer Protocol

/// Protocol for text measurement — swap real vs fake backends for testing.
public protocol TextMeasurer: Sendable {
    /// Measure width of text in points for the given font.
    func measure(_ text: String, font: Font) -> Double
}

private struct MeasurementCacheKey: Hashable {
    let text: String
    let font: Font
}

private enum SharedMeasurementCache {
    static let lock = NSLock()
    nonisolated(unsafe) static var widths: [MeasurementCacheKey: Double] = [:]
    #if canImport(CoreText)
    nonisolated(unsafe) static var fonts: [Font: CTFont] = [:]
    #endif
}

package func cachedMeasurement(_ text: String, font: Font, measure: () -> Double) -> Double {
    guard !text.isEmpty else { return 0 }

    let key = MeasurementCacheKey(text: text, font: font)
    if let cached = SharedMeasurementCache.lock.withLock({ SharedMeasurementCache.widths[key] }) {
        return cached
    }

    let value = measure()
    SharedMeasurementCache.lock.withLock { SharedMeasurementCache.widths[key] = value }
    return value
}

#if canImport(CoreText)
package func cachedCTFont(for font: Font) -> CTFont {
    if let cached = SharedMeasurementCache.lock.withLock({ SharedMeasurementCache.fonts[font] }) {
        return cached
    }

    let created = CTFontCreateWithName(font.family as CFString, font.size, nil)
    SharedMeasurementCache.lock.withLock { SharedMeasurementCache.fonts[font] = created }
    return created
}
#endif

package func measurementCacheEntryCount() -> Int {
    SharedMeasurementCache.lock.withLock { SharedMeasurementCache.widths.count }
}

// MARK: - Engine Profile

package struct EngineProfile: Sendable {
    package let lineFitEpsilon: Double
    package let carryCJKAfterClosingQuote: Bool
    package let preferPrefixWidthsForBreakableRuns: Bool
    package let preferEarlySoftHyphenBreak: Bool

    package init(
        lineFitEpsilon: Double = 0.001,
        carryCJKAfterClosingQuote: Bool = true,
        preferPrefixWidthsForBreakableRuns: Bool = false,
        preferEarlySoftHyphenBreak: Bool = true
    ) {
        self.lineFitEpsilon = lineFitEpsilon
        self.carryCJKAfterClosingQuote = carryCJKAfterClosingQuote
        self.preferPrefixWidthsForBreakableRuns = preferPrefixWidthsForBreakableRuns
        self.preferEarlySoftHyphenBreak = preferEarlySoftHyphenBreak
    }

    package static func platformDefault() -> EngineProfile {
        EngineProfile(
            lineFitEpsilon: 1.0 / 64.0,
            carryCJKAfterClosingQuote: false,
            preferPrefixWidthsForBreakableRuns: true,
            preferEarlySoftHyphenBreak: true
        )
    }
}

// MARK: - Emoji detection

func textMayContainEmoji(_ text: String) -> Bool {
    text.unicodeScalars.contains { scalar in
        let v = scalar.value
        return (v >= 0x1F300 && v <= 0x1F9FF) ||
               (v >= 0x2600 && v <= 0x26FF) ||
               (v >= 0x2700 && v <= 0x27BF) ||
               (v >= 0x1F600 && v <= 0x1F64F) ||
               (v >= 0x1F680 && v <= 0x1F6FF) ||
               v == 0x200D || v == 0xFE0F
    }
}

// MARK: - Clear cache

/// Clears the shared measurement caches used by the built-in measurers.
public func clearCache() {
    SharedMeasurementCache.lock.withLock {
        SharedMeasurementCache.widths.removeAll(keepingCapacity: false)
        #if canImport(CoreText)
        SharedMeasurementCache.fonts.removeAll(keepingCapacity: false)
        #endif
    }
}

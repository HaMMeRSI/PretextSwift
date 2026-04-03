import Foundation

/// Thread-safe cache for collection and table view cell height calculations.
///
///     let cache = PretextSizingCache()
///
///     // prefetchItemsAt (background-safe):
///     cache.prepare(key: item.id, text: item.body, font: bodyFont)
///
///     // sizeForItemAt (synchronous):
///     let h = cache.height(for: item.id, maxWidth: cellWidth, lineHeight: 22) ?? fallback
///
///     // On content change:
///     cache.invalidate(key: item.id)
///
public final class PretextSizingCache: @unchecked Sendable {

    private let measurer = CoreTextMeasurer()
    private let lock = NSLock()
    private var store: [AnyHashable: PreparedTextWithSegments] = [:]

    public init() {}

    /// Prepare text for a key. Safe to call from any thread.
    public func prepare(key: AnyHashable, text: String, font: Font, whiteSpaceMode: WhiteSpaceMode = .normal) {
        let p = prepareWithSegments(text, font: font, measurer: measurer, whiteSpaceMode: whiteSpaceMode)
        lock.lock()
        store[key] = p
        lock.unlock()
    }

    /// Layout height for a prepared key, or nil if not yet prepared.
    public func height(for key: AnyHashable, maxWidth: Double, lineHeight: Double) -> Double? {
        guard let p = get(key) else { return nil }
        return layout(p, maxWidth: maxWidth, lineHeight: lineHeight).height
    }

    /// Full layout result for a prepared key, or nil if not prepared.
    public func layoutResult(for key: AnyHashable, maxWidth: Double, lineHeight: Double) -> LayoutResult? {
        guard let p = get(key) else { return nil }
        return layout(p, maxWidth: maxWidth, lineHeight: lineHeight)
    }

    /// The prepared text for a key, for advanced usage (e.g. `layoutWithLines`).
    public func prepared(for key: AnyHashable) -> PreparedTextWithSegments? {
        get(key)
    }

    public func invalidate(key: AnyHashable) {
        lock.lock()
        store.removeValue(forKey: key)
        lock.unlock()
    }

    public func invalidateAll() {
        lock.lock()
        store.removeAll()
        lock.unlock()
    }

    private func get(_ key: AnyHashable) -> PreparedTextWithSegments? {
        lock.lock()
        defer { lock.unlock() }
        return store[key]
    }
}

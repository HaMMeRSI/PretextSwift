import Foundation

// MARK: - Inline Flow

/// Whether an ``InlineFlowItem`` can break across lines.
public enum BreakMode: Sendable { case normal, never }

/// Use `extraWidth` for chip padding or inline decorations.
public struct InlineFlowItem: Sendable {
    public var text: String
    public var font: Font
    public var breakMode: BreakMode
    public var extraWidth: Double

    public init(text: String, font: Font, breakMode: BreakMode = .normal, extraWidth: Double = 0) {
        self.text = text
        self.font = font
        self.breakMode = breakMode
        self.extraWidth = extraWidth
    }
}

/// Resumption cursor for ``layoutNextInlineFlowLine(_:maxWidth:start:)``.
public struct InlineFlowCursor: Hashable, Sendable {
    public var itemIndex: Int
    public var segmentIndex: Int
    public var graphemeIndex: Int

    public init(itemIndex: Int = 0, segmentIndex: Int = 0, graphemeIndex: Int = 0) {
        self.itemIndex = itemIndex
        self.segmentIndex = segmentIndex
        self.graphemeIndex = graphemeIndex
    }
}

/// One item's contribution to an ``InlineFlowLine``.
public struct InlineFlowFragment: Sendable {
    public let itemIndex: Int
    public let text: String
    public let gapBefore: Double
    public let occupiedWidth: Double
    public let start: InlineFlowCursor
    public let end: InlineFlowCursor
}

/// A single line produced by the inline flow layout engine.
public struct InlineFlowLine: Sendable {
    public let fragments: [InlineFlowFragment]
    public let width: Double
    public let end: InlineFlowCursor
}

/// Analyzed inline flow items, ready for layout at any width.
public struct PreparedInlineFlow: Sendable {
    fileprivate let entries: [PreparedInlineFlowEntry]

    fileprivate init(entries: [PreparedInlineFlowEntry]) {
        self.entries = entries
    }

    package var items: [InlineFlowItem] { entries.map(\.item) }
    package var preparedItems: [PreparedTextWithSegments] { entries.map(\.prepared) }
}

private struct BoundaryTrimResult {
    let trimmedText: String
    let hasLeadingWhitespace: Bool
    let hasTrailingWhitespace: Bool
    let hadBoundaryWhitespace: Bool
}

struct PreparedInlineFlowEntry: Sendable {
    let sourceItemIndex: Int
    let item: InlineFlowItem
    let prepared: PreparedTextWithSegments
    let gapBefore: Double
    let naturalText: String
    let naturalWidth: Double
    let endCursor: LayoutCursor
}

private let emptyLayoutCursor = LayoutCursor()

private func isCollapsibleBoundary(_ ch: Character) -> Bool {
    ch == " " || ch == "\t" || ch.isNewline
}

private func trimBoundaryWhitespace(_ text: String) -> BoundaryTrimResult {
    let chars = Array(text)
    var start = 0
    var end = chars.count

    while start < end, isCollapsibleBoundary(chars[start]) {
        start += 1
    }
    while end > start, isCollapsibleBoundary(chars[end - 1]) {
        end -= 1
    }

    let hasLeadingWhitespace = start > 0
    let hasTrailingWhitespace = end < chars.count
    let trimmedText = String(chars[start..<end])

    return BoundaryTrimResult(
        trimmedText: trimmedText,
        hasLeadingWhitespace: hasLeadingWhitespace,
        hasTrailingWhitespace: hasTrailingWhitespace,
        hadBoundaryWhitespace: hasLeadingWhitespace || hasTrailingWhitespace
    )
}

private func collapsedSpaceWidth(font: Font, measurer: TextMeasurer, cache: inout [Font: Double]) -> Double {
    if let cached = cache[font] { return cached }

    let joined = prepareWithSegments("A A", font: font, measurer: measurer)
    let compact = prepareWithSegments("AA", font: font, measurer: measurer)
    let width = max(0, measureNaturalWidth(joined) - measureNaturalWidth(compact))
    cache[font] = width
    return width
}

private func cursorsMatch(_ lhs: LayoutCursor, _ rhs: LayoutCursor) -> Bool {
    lhs.segmentIndex == rhs.segmentIndex && lhs.graphemeIndex == rhs.graphemeIndex
}

private func compareCursors(_ lhs: LayoutCursor, _ rhs: LayoutCursor) -> Int {
    if lhs.segmentIndex != rhs.segmentIndex {
        return lhs.segmentIndex - rhs.segmentIndex
    }
    return lhs.graphemeIndex - rhs.graphemeIndex
}

private func isLineStartCursor(_ cursor: LayoutCursor) -> Bool {
    cursor.segmentIndex == 0 && cursor.graphemeIndex == 0
}

private func endsInsideFirstSegment(_ cursor: LayoutCursor) -> Bool {
    cursor.segmentIndex == 0 && cursor.graphemeIndex > 0
}

/// Boundary whitespace between items is collapsed into a single inter-item gap.
public func prepareInlineFlow(items: [InlineFlowItem], measurer: TextMeasurer) -> PreparedInlineFlow {
    var entries: [PreparedInlineFlowEntry] = []
    var collapsedSpaceWidthCache: [Font: Double] = [:]
    var pendingGapWidth: Double = 0

    for (sourceItemIndex, item) in items.enumerated() {
        let trimmed = trimBoundaryWhitespace(item.text)

        if trimmed.trimmedText.isEmpty {
            if trimmed.hadBoundaryWhitespace, pendingGapWidth == 0 {
                pendingGapWidth = collapsedSpaceWidth(font: item.font, measurer: measurer, cache: &collapsedSpaceWidthCache)
            }
            continue
        }

        let gapBefore: Double
        if pendingGapWidth > 0 {
            gapBefore = pendingGapWidth
        } else if trimmed.hasLeadingWhitespace {
            gapBefore = collapsedSpaceWidth(font: item.font, measurer: measurer, cache: &collapsedSpaceWidthCache)
        } else {
            gapBefore = 0
        }

        let trimmedItem = InlineFlowItem(
            text: trimmed.trimmedText,
            font: item.font,
            breakMode: item.breakMode,
            extraWidth: item.extraWidth
        )
        let prepared = prepareWithSegments(trimmed.trimmedText, font: item.font, measurer: measurer)

        guard let wholeLine = layoutNextLine(prepared, start: emptyLayoutCursor, maxWidth: .infinity) else {
            pendingGapWidth = trimmed.hasTrailingWhitespace
                ? collapsedSpaceWidth(font: item.font, measurer: measurer, cache: &collapsedSpaceWidthCache)
                : 0
            continue
        }

        entries.append(
            PreparedInlineFlowEntry(
                sourceItemIndex: sourceItemIndex,
                item: trimmedItem,
                prepared: prepared,
                gapBefore: gapBefore,
                naturalText: wholeLine.text,
                naturalWidth: wholeLine.width,
                endCursor: wholeLine.end
            )
        )

        pendingGapWidth = trimmed.hasTrailingWhitespace
            ? collapsedSpaceWidth(font: item.font, measurer: measurer, cache: &collapsedSpaceWidthCache)
            : 0
    }

    return PreparedInlineFlow(entries: entries)
}

/// Returns `nil` when done. Pass ``InlineFlowLine/end`` back as `start` to iterate.
public func layoutNextInlineFlowLine(_ prepared: PreparedInlineFlow, maxWidth: Double, start: InlineFlowCursor) -> InlineFlowLine? {
    let entries = prepared.entries
    guard !entries.isEmpty, start.itemIndex < entries.count else { return nil }

    let safeWidth = max(1, maxWidth)
    var fragments: [InlineFlowFragment] = []
    var lineWidth: Double = 0
    var remainingWidth = safeWidth
    var itemIndex = start.itemIndex
    var textCursor = LayoutCursor(segmentIndex: start.segmentIndex, graphemeIndex: start.graphemeIndex)

    lineLoop: while itemIndex < entries.count {
        let entry = entries[itemIndex]
        let item = entry.item
        let preparedItem = entry.prepared
        let itemEnd = entry.endCursor

        if !isLineStartCursor(textCursor), cursorsMatch(textCursor, itemEnd) {
            itemIndex += 1
            textCursor = emptyLayoutCursor
            continue
        }

        let gapBefore = fragments.isEmpty ? 0 : entry.gapBefore
        let atItemStart = isLineStartCursor(textCursor)

        if item.breakMode == .never {
            if !atItemStart {
                itemIndex += 1
                textCursor = emptyLayoutCursor
                continue
            }

            let occupiedWidth = entry.naturalWidth + item.extraWidth
            let totalWidth = gapBefore + occupiedWidth
            if !fragments.isEmpty, totalWidth > remainingWidth {
                break lineLoop
            }

            fragments.append(
                InlineFlowFragment(
                    itemIndex: entry.sourceItemIndex,
                    text: entry.naturalText,
                    gapBefore: gapBefore,
                    occupiedWidth: occupiedWidth,
                    start: InlineFlowCursor(itemIndex: itemIndex, segmentIndex: 0, graphemeIndex: 0),
                    end: InlineFlowCursor(itemIndex: itemIndex, segmentIndex: itemEnd.segmentIndex, graphemeIndex: itemEnd.graphemeIndex)
                )
            )
            lineWidth += totalWidth
            remainingWidth = max(0, safeWidth - lineWidth)
            itemIndex += 1
            textCursor = emptyLayoutCursor
            continue
        }

        let reservedWidth = gapBefore + item.extraWidth
        if !fragments.isEmpty, reservedWidth >= remainingWidth {
            break lineLoop
        }

        if atItemStart {
            let totalWidth = reservedWidth + entry.naturalWidth
            if totalWidth <= remainingWidth {
                fragments.append(
                    InlineFlowFragment(
                        itemIndex: entry.sourceItemIndex,
                        text: entry.naturalText,
                        gapBefore: gapBefore,
                        occupiedWidth: entry.naturalWidth + item.extraWidth,
                        start: InlineFlowCursor(itemIndex: itemIndex, segmentIndex: 0, graphemeIndex: 0),
                        end: InlineFlowCursor(itemIndex: itemIndex, segmentIndex: itemEnd.segmentIndex, graphemeIndex: itemEnd.graphemeIndex)
                    )
                )
                lineWidth += totalWidth
                remainingWidth = max(0, safeWidth - lineWidth)
                itemIndex += 1
                textCursor = emptyLayoutCursor
                continue
            }
        }

        let availableWidth = max(1, remainingWidth - reservedWidth)
        guard let line = layoutNextLine(preparedItem, start: textCursor, maxWidth: availableWidth) else {
            itemIndex += 1
            textCursor = emptyLayoutCursor
            continue
        }

        if cursorsMatch(textCursor, line.end) {
            itemIndex += 1
            textCursor = emptyLayoutCursor
            continue
        }

        if atItemStart, !fragments.isEmpty, gapBefore > 0, endsInsideFirstSegment(line.end) {
            let lineWithoutGap = layoutNextLine(
                preparedItem,
                start: emptyLayoutCursor,
                maxWidth: max(1, safeWidth - item.extraWidth)
            )
            if let freshLine = lineWithoutGap, compareCursors(freshLine.end, line.end) > 0 {
                break lineLoop
            }
        }

        fragments.append(
            InlineFlowFragment(
                itemIndex: entry.sourceItemIndex,
                text: line.text,
                gapBefore: gapBefore,
                occupiedWidth: line.width + item.extraWidth,
                start: InlineFlowCursor(itemIndex: itemIndex, segmentIndex: textCursor.segmentIndex, graphemeIndex: textCursor.graphemeIndex),
                end: InlineFlowCursor(itemIndex: itemIndex, segmentIndex: line.end.segmentIndex, graphemeIndex: line.end.graphemeIndex)
            )
        )
        lineWidth += gapBefore + line.width + item.extraWidth
        remainingWidth = max(0, safeWidth - lineWidth)

        if cursorsMatch(line.end, itemEnd) {
            itemIndex += 1
            textCursor = emptyLayoutCursor
            continue
        }

        textCursor = line.end
        break
    }

    guard !fragments.isEmpty else { return nil }

    return InlineFlowLine(
        fragments: fragments,
        width: lineWidth,
        end: InlineFlowCursor(itemIndex: itemIndex, segmentIndex: textCursor.segmentIndex, graphemeIndex: textCursor.graphemeIndex)
    )
}

/// Walk all lines. Returns total line count.
public func walkInlineFlowLines(_ prepared: PreparedInlineFlow, maxWidth: Double, onLine: @escaping (InlineFlowLine) -> Void) -> Int {
    var cursor = InlineFlowCursor()
    var lineCount = 0

    while let line = layoutNextInlineFlowLine(prepared, maxWidth: maxWidth, start: cursor) {
        lineCount += 1
        onLine(line)
        cursor = line.end
    }

    return lineCount
}

/// Line count and total height for an inline flow layout.
public func measureInlineFlow(_ prepared: PreparedInlineFlow, maxWidth: Double, lineHeight: Double) -> LayoutResult {
    let lineCount = walkInlineFlowLines(prepared, maxWidth: maxWidth) { _ in }
    return LayoutResult(lineCount: lineCount, height: Double(lineCount) * lineHeight)
}

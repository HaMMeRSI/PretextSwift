import Foundation

// MARK: - Public Types

/// Resumption cursor for ``layoutNextLine(_:start:maxWidth:)``.
public struct LayoutCursor: Hashable, Sendable {
    public var segmentIndex: Int
    public var graphemeIndex: Int
    public init(segmentIndex: Int = 0, graphemeIndex: Int = 0) {
        self.segmentIndex = segmentIndex
        self.graphemeIndex = graphemeIndex
    }
}

/// A single laid-out line with its text and cursor range.
public struct LayoutLine: Sendable, Equatable {
    public let text: String
    public let width: Double
    public let start: LayoutCursor
    public let end: LayoutCursor
}

/// Like ``LayoutLine`` but without materialized text — cheaper for dimension-only queries.
public struct LayoutLineRange: Sendable, Equatable {
    public let width: Double
    public let start: LayoutCursor
    public let end: LayoutCursor

    public init(width: Double, start: LayoutCursor, end: LayoutCursor) {
        self.width = width
        self.start = start
        self.end = end
    }
}

/// Line count and total height from a layout pass.
public struct LayoutResult: Sendable {
    public let lineCount: Int
    public let height: Double
}

/// Layout result that includes the materialized lines.
public struct LayoutWithLinesResult: Sendable {
    public let lineCount: Int
    public let height: Double
    public let lines: [LayoutLine]
}

/// Timing breakdown from ``profilePrepare(_:font:measurer:whiteSpaceMode:)``. Millisecond precision.
public struct PrepareProfile: Sendable {
    public let analysisMs: Double
    public let measureMs: Double
    public let totalMs: Double
    public let analysisSegments: Int
    public let preparedSegments: Int
    public let breakableSegments: Int
}

private struct PreparedTextCore: Sendable {
    let kinds: [SegmentBreakKind]
    let widths: [Double]
    let lineEndFitAdvances: [Double]
    let lineEndPaintAdvances: [Double]
    let breakableWidths: [ContiguousArray<Double>?]
    let breakablePrefixWidths: [ContiguousArray<Double>?]
    let discretionaryHyphenWidth: Double
    let tabStopAdvance: Double
    let chunks: [AnalysisChunk]
    let simpleLineWalkFastPath: Bool
    let segmentLevels: [UInt8]?
    let profile: EngineProfile
}

/// Analyzed and measured text. Use ``PreparedTextWithSegments`` if you need line strings.
public struct PreparedText: Sendable {
    fileprivate let core: PreparedTextCore

    fileprivate init(core: PreparedTextCore) {
        self.core = core
    }
}

/// Like ``PreparedText`` but retains segment strings for line text and rendering.
public struct PreparedTextWithSegments: Sendable {
    fileprivate let core: PreparedTextCore
    public let segments: [String]

    fileprivate init(core: PreparedTextCore, segments: [String]) {
        self.core = core
        self.segments = segments
    }

    package var kinds: [SegmentBreakKind] { core.kinds }
    package var widths: [Double] { core.widths }
    package var lineEndFitAdvances: [Double] { core.lineEndFitAdvances }
    package var lineEndPaintAdvances: [Double] { core.lineEndPaintAdvances }
    package var breakableWidths: [ContiguousArray<Double>?] { core.breakableWidths }
    package var breakablePrefixWidths: [ContiguousArray<Double>?] { core.breakablePrefixWidths }
    package var discretionaryHyphenWidth: Double { core.discretionaryHyphenWidth }
    package var tabStopAdvance: Double { core.tabStopAdvance }
    package var chunks: [AnalysisChunk] { core.chunks }
    package var simpleLineWalkFastPath: Bool { core.simpleLineWalkFastPath }
    package var segmentLevels: [UInt8]? { core.segmentLevels }
    package var profile: EngineProfile { core.profile }
}

// MARK: - Package helpers

package func canBreakAfter(_ kind: SegmentBreakKind) -> Bool {
    switch kind {
    case .space, .preservedSpace, .tab, .zeroWidthBreak, .softHyphen: return true
    default: return false
    }
}

package func getBreakAdv(_ gw: ContiguousArray<Double>, _ gp: ContiguousArray<Double>?, _ g: Int, _ pref: Bool) -> Double {
    if !pref || gp == nil { return gw[g] }
    let px = gp!
    return px[g] - (g > 0 ? px[g - 1] : 0)
}

package func getTabAdvance(_ lineW: Double, _ tabStop: Double) -> Double {
    guard tabStop > 0 else { return 0 }
    let rem = lineW.truncatingRemainder(dividingBy: tabStop)
    if abs(rem) <= 1e-6 { return tabStop }
    return tabStop - rem
}

private struct SoftHyphenFit { var fitCount: Int; var fittedW: Double }

private func fitSoftHyphen(gw: ContiguousArray<Double>, initialW: Double, maxW: Double, eps: Double,
                           hyphenW: Double, cumulative: Bool) -> SoftHyphenFit {
    var fitCount = 0; var fittedW = initialW
    while fitCount < gw.count {
        let nextW = cumulative ? initialW + gw[fitCount] : fittedW + gw[fitCount]
        let lineW = (fitCount + 1 < gw.count) ? nextW + hyphenW : nextW
        if lineW > maxW + eps { break }
        fittedW = nextW; fitCount += 1
    }
    return SoftHyphenFit(fitCount: fitCount, fittedW: fittedW)
}

// MARK: - Prepare

/// For line count and height only. See ``prepareWithSegments(_:font:measurer:whiteSpaceMode:)`` for line text.
public func prepare(_ text: String, font: Font, measurer: TextMeasurer, whiteSpaceMode: WhiteSpaceMode = .normal) -> PreparedText {
    prepare(text, font: font, measurer: measurer, whiteSpaceMode: whiteSpaceMode, profile: .platformDefault())
}

package func prepare(_ text: String, font: Font, measurer: TextMeasurer, whiteSpaceMode: WhiteSpaceMode = .normal, profile: EngineProfile) -> PreparedText {
    let analysis = analyzeText(text, whiteSpaceMode: whiteSpaceMode)
    let prepared = buildPreparedText(
        analysis: analysis,
        font: font,
        measurer: measurer,
        profile: profile,
        includeSegments: false
    )
    return PreparedText(core: prepared.core)
}

/// Like ``prepare(_:font:measurer:whiteSpaceMode:)`` but retains segment strings for line text and rendering.
public func prepareWithSegments(_ text: String, font: Font, measurer: TextMeasurer, whiteSpaceMode: WhiteSpaceMode = .normal) -> PreparedTextWithSegments {
    prepareWithSegments(text, font: font, measurer: measurer, whiteSpaceMode: whiteSpaceMode, profile: .platformDefault())
}

package func prepareWithSegments(_ text: String, font: Font, measurer: TextMeasurer, whiteSpaceMode: WhiteSpaceMode = .normal, profile: EngineProfile) -> PreparedTextWithSegments {
    let analysis = analyzeText(text, whiteSpaceMode: whiteSpaceMode)
    let prepared = buildPreparedText(
        analysis: analysis,
        font: font,
        measurer: measurer,
        profile: profile,
        includeSegments: true
    )
    return PreparedTextWithSegments(core: prepared.core, segments: prepared.segments)
}

/// Returns a timing breakdown of the prepare phase. Useful for benchmarking.
public func profilePrepare(_ text: String, font: Font, measurer: TextMeasurer, whiteSpaceMode: WhiteSpaceMode = .normal) -> PrepareProfile {
    profilePrepare(text, font: font, measurer: measurer, whiteSpaceMode: whiteSpaceMode, profile: .platformDefault())
}

package func profilePrepare(_ text: String, font: Font, measurer: TextMeasurer, whiteSpaceMode: WhiteSpaceMode = .normal, profile: EngineProfile) -> PrepareProfile {
    let t0 = ProcessInfo.processInfo.systemUptime
    let analysis = analyzeText(text, whiteSpaceMode: whiteSpaceMode)
    let t1 = ProcessInfo.processInfo.systemUptime
    let prepared = buildPreparedText(
        analysis: analysis,
        font: font,
        measurer: measurer,
        profile: profile,
        includeSegments: false
    ).core
    let t2 = ProcessInfo.processInfo.systemUptime

    var breakableSegments = 0
    for widths in prepared.breakableWidths where widths != nil {
        breakableSegments += 1
    }

    return PrepareProfile(
        analysisMs: (t1 - t0) * 1000,
        measureMs: (t2 - t1) * 1000,
        totalMs: (t2 - t0) * 1000,
        analysisSegments: analysis.len,
        preparedSegments: prepared.widths.count,
        breakableSegments: breakableSegments
    )
}

private struct PreparedItem {
    var text: String
    var kind: SegmentBreakKind
    var width: Double
    var lineEndFitAdvance: Double
    var lineEndPaintAdvance: Double
    var breakableWidths: ContiguousArray<Double>?
    var breakablePrefixWidths: ContiguousArray<Double>?
}

private struct PreparedBuildResult {
    let core: PreparedTextCore
    let segments: [String]
}

private func buildPreparedText(analysis: TextAnalysis, font: Font, measurer: TextMeasurer, profile: EngineProfile, includeSegments: Bool) -> PreparedBuildResult {
    let n = analysis.len
    if n == 0 {
        return PreparedBuildResult(
            core: PreparedTextCore(
                kinds: [],
                widths: [],
                lineEndFitAdvances: [],
                lineEndPaintAdvances: [],
                breakableWidths: [],
                breakablePrefixWidths: [],
                discretionaryHyphenWidth: 0,
                tabStopAdvance: 0,
                chunks: [],
                simpleLineWalkFastPath: true,
                segmentLevels: nil,
                profile: profile
            ),
            segments: []
        )
    }

    func measureWidth(_ text: String) -> Double { measurer.measure(text, font: font) }

    let spaceW = measureWidth(" ")
    let tabStop = spaceW * 8
    let hyphenW = measureWidth("\u{2010}")

    var items: [PreparedItem] = []
    var simpleLineWalkFastPath = analysis.chunks.count <= 1
    var preparedStarts: [Int] = []
    var preparedStartByAnalysisIndex = Array(repeating: 0, count: n)
    var preparedEndByAnalysisIndex = Array(repeating: 0, count: n)

    func lineEndFitAdvance(for kind: SegmentBreakKind, width: Double) -> Double {
        switch kind {
        case .space, .preservedSpace, .zeroWidthBreak:
            return 0
        default:
            return width
        }
    }

    func lineEndPaintAdvance(for kind: SegmentBreakKind, width: Double) -> Double {
        switch kind {
        case .space, .zeroWidthBreak:
            return 0
        default:
            return width
        }
    }

    func pushItem(
        text: String,
        kind: SegmentBreakKind,
        start: Int,
        width: Double,
        lineEndFitAdvance: Double,
        lineEndPaintAdvance: Double,
        breakableWidths: ContiguousArray<Double>? = nil,
        breakablePrefixWidths: ContiguousArray<Double>? = nil
    ) {
        items.append(
            PreparedItem(
                text: text,
                kind: kind,
                width: width,
                lineEndFitAdvance: lineEndFitAdvance,
                lineEndPaintAdvance: lineEndPaintAdvance,
                breakableWidths: breakableWidths,
                breakablePrefixWidths: breakablePrefixWidths
            )
        )
        preparedStarts.append(start)
    }

    for mi in 0 ..< n {
        preparedStartByAnalysisIndex[mi] = items.count
        let sText = analysis.texts[mi]
        let sKind = analysis.kinds[mi]
        let sWL = analysis.isWordLike[mi]
        let sStart = analysis.starts[mi]

        switch sKind {
        case .softHyphen:
            pushItem(
                text: sText,
                kind: .softHyphen,
                start: sStart,
                width: 0,
                lineEndFitAdvance: hyphenW,
                lineEndPaintAdvance: hyphenW
            )
        case .hardBreak:
            pushItem(text: sText, kind: .hardBreak, start: sStart, width: 0, lineEndFitAdvance: 0, lineEndPaintAdvance: 0)
        case .tab:
            pushItem(text: sText, kind: .tab, start: sStart, width: 0, lineEndFitAdvance: 0, lineEndPaintAdvance: 0)
        case .glue:
            let w = measureWidth(sText)
            pushItem(
                text: sText,
                kind: .glue,
                start: sStart,
                width: w,
                lineEndFitAdvance: w,
                lineEndPaintAdvance: w
            )
        case .zeroWidthBreak:
            pushItem(text: sText, kind: .zeroWidthBreak, start: sStart, width: 0, lineEndFitAdvance: 0, lineEndPaintAdvance: 0)
        case .text:
            let width = measureWidth(sText)
            let containsCJK = sText.contains { isCJK($0) }

            if containsCJK {
                let gs = graphemes(of: sText)
                var unitText = ""
                var unitStart = 0

                for (gi, g) in gs.enumerated() {
                    if unitText.isEmpty {
                        unitText = g
                        unitStart = gi
                        continue
                    }

                    if cjkKinsokuEnd.contains(unitText) ||
                        cjkKinsokuStart.contains(g) ||
                        leftStickyPunctuation.contains(g) ||
                        (profile.carryCJKAfterClosingQuote && isGraphemeAt(g, isCJK) && endsWithClosingQuote(unitText)) {
                        unitText.append(g)
                        continue
                    }

                    let w = measureWidth(unitText)
                    pushItem(
                        text: unitText,
                        kind: .text,
                        start: sStart + unitStart,
                        width: w,
                        lineEndFitAdvance: w,
                        lineEndPaintAdvance: w
                    )

                    unitText = g
                    unitStart = gi
                }

                if !unitText.isEmpty {
                    let w = measureWidth(unitText)
                    pushItem(
                        text: unitText,
                        kind: .text,
                        start: sStart + unitStart,
                        width: w,
                        lineEndFitAdvance: w,
                        lineEndPaintAdvance: w
                    )
                }
            } else {
                let w = width
                let gs = graphemes(of: sText)
                if sWL, gs.count > 1 {
                    let gw = ContiguousArray<Double>(gs.map(measureWidth))
                    let px: ContiguousArray<Double>? = profile.preferPrefixWidthsForBreakableRuns ? cumSum(gw) : nil
                    pushItem(
                        text: sText,
                        kind: .text,
                        start: sStart,
                        width: w,
                        lineEndFitAdvance: w,
                        lineEndPaintAdvance: w,
                        breakableWidths: gw,
                        breakablePrefixWidths: px
                    )
                } else {
                    pushItem(
                        text: sText,
                        kind: .text,
                        start: sStart,
                        width: w,
                        lineEndFitAdvance: w,
                        lineEndPaintAdvance: w
                    )
                }
            }
        case .space, .preservedSpace:
            let w = measureWidth(sText)
            pushItem(
                text: sText,
                kind: sKind,
                start: sStart,
                width: w,
                lineEndFitAdvance: lineEndFitAdvance(for: sKind, width: w),
                lineEndPaintAdvance: lineEndPaintAdvance(for: sKind, width: w)
            )
        }

        preparedEndByAnalysisIndex[mi] = items.count
    }

    let chunks = mapAnalysisChunksToPreparedChunks(
        analysis.chunks,
        preparedStartByAnalysisIndex: preparedStartByAnalysisIndex,
        preparedEndByAnalysisIndex: preparedEndByAnalysisIndex
    )

    for it in items {
        if it.kind != .text, it.kind != .space, it.kind != .zeroWidthBreak {
            simpleLineWalkFastPath = false
        }
    }

    return PreparedBuildResult(
        core: PreparedTextCore(
            kinds: items.map(\.kind),
            widths: items.map(\.width),
            lineEndFitAdvances: items.map(\.lineEndFitAdvance),
            lineEndPaintAdvances: items.map(\.lineEndPaintAdvance),
            breakableWidths: items.map(\.breakableWidths),
            breakablePrefixWidths: items.map(\.breakablePrefixWidths),
            discretionaryHyphenWidth: hyphenW,
            tabStopAdvance: tabStop,
            chunks: chunks,
            simpleLineWalkFastPath: simpleLineWalkFastPath,
            segmentLevels: includeSegments
                ? computeSegmentLevels(normalized: analysis.normalized, segmentStarts: preparedStarts)
                : nil,
            profile: profile
        ),
        segments: includeSegments ? items.map(\.text) : []
    )
}

private func cumSum(_ a: ContiguousArray<Double>) -> ContiguousArray<Double> {
    var out = ContiguousArray<Double>(); var s: Double = 0
    out.reserveCapacity(a.count)
    for v in a { s += v; out.append(s) }
    return out
}

private let cjkKinsokuStart: Set<String> = [
    "\u{FF0C}", "\u{FF0E}", "\u{FF01}", "\u{FF1A}", "\u{FF1B}", "\u{FF1F}",
    "\u{3001}", "\u{3002}", "\u{30FB}", "\u{FF09}", "\u{3015}", "\u{3009}",
    "\u{300B}", "\u{300D}", "\u{300F}", "\u{3011}", "\u{3017}", "\u{3019}",
    "\u{301B}", "\u{30FC}", "\u{3005}", "\u{303B}", "\u{309D}", "\u{309E}",
    "\u{30FD}", "\u{30FE}",
]

private let cjkKinsokuEnd: Set<String> = [
    "\"", "(", "[", "{", "“", "‘", "«", "‹",
    "\u{FF08}", "\u{3014}", "\u{3008}", "\u{300A}", "\u{300C}", "\u{300E}",
    "\u{3010}", "\u{3016}", "\u{3018}", "\u{301A}",
]

private let leftStickyPunctuation: Set<String> = [
    ".", ",", "!", "?", ":", ";",
    "\u{060C}", "\u{061B}", "\u{061F}",
    "\u{0964}", "\u{0965}",
    "\u{104A}", "\u{104B}", "\u{104C}", "\u{104D}", "\u{104F}",
    ")", "]", "}", "%",
    "\"", "”", "’", "»", "›", "…",
]

private let closingQuoteGraphemes: Set<String> = [
    "”", "’", "»", "›",
    "\u{300D}", "\u{300F}", "\u{3011}", "\u{300B}", "\u{3009}", "\u{3015}", "\u{FF09}",
]

private func endsWithClosingQuote(_ text: String) -> Bool {
    for char in text.reversed() {
        let g = String(char)
        if closingQuoteGraphemes.contains(g) { return true }
        if !leftStickyPunctuation.contains(g) { return false }
    }
    return false
}

private func mapAnalysisChunksToPreparedChunks(
    _ chunks: [AnalysisChunk],
    preparedStartByAnalysisIndex: [Int],
    preparedEndByAnalysisIndex: [Int]
) -> [AnalysisChunk] {
    guard !chunks.isEmpty else { return [] }

    func resolvedPreparedIndex(_ index: Int) -> Int {
        if index < preparedStartByAnalysisIndex.count {
            return preparedStartByAnalysisIndex[index]
        }
        return preparedEndByAnalysisIndex.last ?? 0
    }

    return chunks.map { chunk in
        AnalysisChunk(
            startSegmentIndex: resolvedPreparedIndex(chunk.startSegmentIndex),
            endSegmentIndex: resolvedPreparedIndex(chunk.endSegmentIndex),
            consumedEndSegmentIndex: resolvedPreparedIndex(chunk.consumedEndSegmentIndex)
        )
    }
}

// MARK: - Public Layout

/// Line count and total height. Cheapest layout call — no string materialization.
public func layout(_ prepared: PreparedText, maxWidth: Double, lineHeight: Double) -> LayoutResult {
    let nc = walkPreparedLineCount(prepared.core, maxWidth: maxWidth)
    return LayoutResult(lineCount: nc, height: Double(nc) * lineHeight)
}

/// Line count and total height. Cheapest layout call — no string materialization.
public func layout(_ prepared: PreparedTextWithSegments, maxWidth: Double, lineHeight: Double) -> LayoutResult {
    let nc = walkPreparedLineCount(prepared.core, maxWidth: maxWidth)
    return LayoutResult(lineCount: nc, height: Double(nc) * lineHeight)
}

/// Full layout with materialized line text. Use when you need to render or inspect line content.
public func layoutWithLines(_ prepared: PreparedTextWithSegments, maxWidth: Double, lineHeight: Double) -> LayoutWithLinesResult {
    var lines: [LayoutLine] = []
    _ = walkLines(prepared, maxWidth: maxWidth) { lines.append($0) }
    return LayoutWithLinesResult(lineCount: lines.count, height: Double(lines.count) * lineHeight, lines: lines)
}

package func layoutNextLineRange(_ prepared: PreparedTextWithSegments, start: LayoutCursor, maxWidth: Double) -> LayoutLineRange? {
    walkNextLineRange(prepared.core, start: start, maxWidth: maxWidth).map(makeLayoutLineRange)
}

/// Returns `nil` when done. Pass ``LayoutLine/end`` back as `start` to iterate.
public func layoutNextLine(_ prepared: PreparedTextWithSegments, start: LayoutCursor, maxWidth: Double) -> LayoutLine? {
    layoutNextLineRange(prepared, start: start, maxWidth: maxWidth).map { materializeLine($0, prepared: prepared) }
}

/// Like ``layoutWithLines(_:maxWidth:lineHeight:)`` but skips string materialization.
public func walkLineRanges(_ prepared: PreparedTextWithSegments, maxWidth: Double, onLine: @escaping (LayoutLineRange) -> Void) -> Int {
    walkPreparedLines(prepared.core, maxW: maxWidth) { onLine(makeLayoutLineRange($0)) }
}

package func walkLineCursorRanges(_ prepared: PreparedTextWithSegments, maxWidth: Double, onLine: @escaping (LayoutLineRange) -> Void) -> Int {
    walkLineRanges(prepared, maxWidth: maxWidth, onLine: onLine)
}

package func walkLines(_ prepared: PreparedTextWithSegments, maxWidth: Double, onLine: @escaping (LayoutLine) -> Void) -> Int {
    walkLineRanges(prepared, maxWidth: maxWidth) { onLine(materializeLine($0, prepared: prepared)) }
}

/// Single-line unwrapped width.
public func measureNaturalWidth(_ prepared: PreparedTextWithSegments) -> Double {
    var maxLineW: Double = 0
    _ = walkPreparedLines(prepared.core, maxW: .infinity) { il in
        maxLineW = max(maxLineW, il.width)
    }
    return maxLineW
}

package func lineText(for range: LayoutLineRange, in prepared: PreparedTextWithSegments) -> String {
    buildLineText(for: range, in: prepared)
}

// MARK: - Internal line info

private struct InternalLayoutLine {
    var startSegmentIndex: Int, startGraphemeIndex: Int
    var endSegmentIndex: Int, endGraphemeIndex: Int
    var width: Double
}

private struct NormalizedLineStart {
    let cursor: LayoutCursor
    let chunkIndex: Int
}

// MARK: - Shared line walk state

private struct LineWalkState {
    var lineW: Double = 0
    var hasContent = false
    var lineStartSeg = 0
    var lineStartGraph = 0
    var lineEndSeg = 0
    var lineEndGraph = 0
    var pendingBreakSeg = -1
    var pendingBreakFitW: Double = 0
    var pendingBreakPaintW: Double = 0
    var pendingBreakKind: SegmentBreakKind?

    mutating func clearPendingBreak() {
        pendingBreakSeg = -1
        pendingBreakFitW = 0
        pendingBreakPaintW = 0
        pendingBreakKind = nil
    }

    mutating func resetLine() {
        lineW = 0
        hasContent = false
        clearPendingBreak()
    }

    mutating func startLineAtSegment(_ segmentIndex: Int, width: Double) {
        hasContent = true
        lineStartSeg = segmentIndex
        lineStartGraph = 0
        lineEndSeg = segmentIndex + 1
        lineEndGraph = 0
        lineW = width
    }

    mutating func startLineAtGrapheme(_ segmentIndex: Int, graphemeIndex: Int, width: Double) {
        hasContent = true
        lineStartSeg = segmentIndex
        lineStartGraph = graphemeIndex
        lineEndSeg = segmentIndex
        lineEndGraph = graphemeIndex + 1
        lineW = width
    }

    mutating func appendWholeSegment(_ segmentIndex: Int, width: Double) {
        if !hasContent {
            startLineAtSegment(segmentIndex, width: width)
            return
        }
        lineW += width
        lineEndSeg = segmentIndex + 1
        lineEndGraph = 0
    }

    mutating func updatePendingBreak(_ p: PreparedTextCore, segmentIndex: Int, segmentWidth: Double) {
        guard canBreakAfter(p.kinds[segmentIndex]) else { return }
        let fitAdvance = p.kinds[segmentIndex] == .tab ? 0 : p.lineEndFitAdvances[segmentIndex]
        let paintAdvance = p.kinds[segmentIndex] == .tab ? segmentWidth : p.lineEndPaintAdvances[segmentIndex]
        pendingBreakSeg = segmentIndex + 1
        pendingBreakFitW = lineW - segmentWidth + fitAdvance
        pendingBreakPaintW = lineW - segmentWidth + paintAdvance
        pendingBreakKind = p.kinds[segmentIndex]
    }

    mutating func finalizeSegmentEnd(_ segmentIndex: Int, graphemeCount: Int) {
        if hasContent, lineEndSeg == segmentIndex, lineEndGraph == graphemeCount {
            lineEndSeg = segmentIndex + 1
            lineEndGraph = 0
        }
    }

    func makeLine(endSeg: Int? = nil, endGraph: Int? = nil, width: Double? = nil) -> InternalLayoutLine {
        InternalLayoutLine(
            startSegmentIndex: lineStartSeg,
            startGraphemeIndex: lineStartGraph,
            endSegmentIndex: endSeg ?? lineEndSeg,
            endGraphemeIndex: endGraph ?? lineEndGraph,
            width: width ?? lineW
        )
    }

    mutating func emitLine(endSeg: Int? = nil, endGraph: Int? = nil, width: Double? = nil) -> InternalLayoutLine {
        let line = makeLine(endSeg: endSeg, endGraph: endGraph, width: width)
        resetLine()
        return line
    }
}

private func makeLayoutLineRange(_ line: InternalLayoutLine) -> LayoutLineRange {
    LayoutLineRange(
        width: line.width,
        start: LayoutCursor(segmentIndex: line.startSegmentIndex, graphemeIndex: line.startGraphemeIndex),
        end: LayoutCursor(segmentIndex: line.endSegmentIndex, graphemeIndex: line.endGraphemeIndex)
    )
}

private func materializeLine(_ range: LayoutLineRange, prepared: PreparedTextWithSegments) -> LayoutLine {
    LayoutLine(
        text: buildLineText(for: range, in: prepared),
        width: range.width,
        start: range.start,
        end: range.end
    )
}

// MARK: - Core walk engine (walkPreparedLines / walkNextLineRange)

private func walkPreparedLines(_ p: PreparedTextCore, maxW: Double,
                               onLine: ((InternalLayoutLine) -> Void)? = nil) -> Int {
    if p.simpleLineWalkFastPath {
        return walkPreparedLinesSimple(p, maxW: maxW, onLine: onLine)
    }

    guard !p.widths.isEmpty, !p.chunks.isEmpty else { return 0 }

    let eps = p.profile.lineFitEpsilon
    var lineCount = 0
    var s = LineWalkState()

    func emit(endSeg: Int? = nil, endGraph: Int? = nil, width: Double? = nil) {
        let line = s.emitLine(endSeg: endSeg, endGraph: endGraph, width: width)
        lineCount += 1
        onLine?(line)
    }

    func appendBreakableSegmentFrom(_ segmentIndex: Int, startGraphemeIndex: Int) {
        guard let gWidths = p.breakableWidths[segmentIndex] else { return }
        let gPrefixWidths = p.breakablePrefixWidths[segmentIndex]
        for g in startGraphemeIndex ..< gWidths.count {
            let gw = getBreakAdv(gWidths, gPrefixWidths, g, p.profile.preferPrefixWidthsForBreakableRuns)
            if !s.hasContent {
                s.startLineAtGrapheme(segmentIndex, graphemeIndex: g, width: gw)
                continue
            }
            if s.lineW + gw > maxW + eps {
                emit()
                s.startLineAtGrapheme(segmentIndex, graphemeIndex: g, width: gw)
            } else {
                s.lineW += gw
                s.lineEndSeg = segmentIndex
                s.lineEndGraph = g + 1
            }
        }
        s.finalizeSegmentEnd(segmentIndex, graphemeCount: gWidths.count)
    }

    func continueSoftHyphenBreakableSegment(_ segmentIndex: Int) -> Bool {
        guard s.pendingBreakKind == .softHyphen, let gWidths = p.breakableWidths[segmentIndex] else { return false }
        let fitWidths = p.profile.preferPrefixWidthsForBreakableRuns ? (p.breakablePrefixWidths[segmentIndex] ?? gWidths) : gWidths
        let usesPrefixWidths = p.profile.preferPrefixWidthsForBreakableRuns && p.breakablePrefixWidths[segmentIndex] != nil
        let fit = fitSoftHyphen(
            gw: fitWidths, initialW: s.lineW, maxW: maxW, eps: eps,
            hyphenW: p.discretionaryHyphenWidth, cumulative: usesPrefixWidths
        )
        guard fit.fitCount > 0 else { return false }

        s.lineW = fit.fittedW
        s.lineEndSeg = segmentIndex
        s.lineEndGraph = fit.fitCount
        s.clearPendingBreak()

        if fit.fitCount == gWidths.count {
            s.lineEndSeg = segmentIndex + 1
            s.lineEndGraph = 0
            return true
        }

        emit(endSeg: segmentIndex, endGraph: fit.fitCount, width: fit.fittedW + p.discretionaryHyphenWidth)
        appendBreakableSegmentFrom(segmentIndex, startGraphemeIndex: fit.fitCount)
        return true
    }

    for chunk in p.chunks {
        if chunk.startSegmentIndex == chunk.endSegmentIndex {
            lineCount += 1
            onLine?(InternalLayoutLine(
                startSegmentIndex: chunk.startSegmentIndex, startGraphemeIndex: 0,
                endSegmentIndex: chunk.consumedEndSegmentIndex, endGraphemeIndex: 0, width: 0
            ))
            continue
        }

        s.resetLine()
        s.lineStartSeg = chunk.startSegmentIndex
        s.lineEndSeg = chunk.startSegmentIndex

        var i = chunk.startSegmentIndex
        while i < chunk.endSegmentIndex {
            let kind = p.kinds[i]
            let w = kind == .tab ? getTabAdvance(s.lineW, p.tabStopAdvance) : p.widths[i]

            if kind == .softHyphen {
                if s.hasContent {
                    s.lineEndSeg = i + 1
                    s.lineEndGraph = 0
                    s.pendingBreakSeg = i + 1
                    s.pendingBreakFitW = s.lineW + p.discretionaryHyphenWidth
                    s.pendingBreakPaintW = s.lineW + p.discretionaryHyphenWidth
                    s.pendingBreakKind = kind
                }
                i += 1
                continue
            }

            if !s.hasContent {
                if w > maxW, p.breakableWidths[i] != nil {
                    appendBreakableSegmentFrom(i, startGraphemeIndex: 0)
                } else {
                    s.startLineAtSegment(i, width: w)
                }
                s.updatePendingBreak(p, segmentIndex: i, segmentWidth: w)
                i += 1
                continue
            }

            let newW = s.lineW + w
            if newW > maxW + eps {
                let currentBreakFitW = s.lineW + (kind == .tab ? 0 : p.lineEndFitAdvances[i])
                let currentBreakPaintW = s.lineW + (kind == .tab ? w : p.lineEndPaintAdvances[i])

                if s.pendingBreakKind == .softHyphen,
                   p.profile.preferEarlySoftHyphenBreak,
                   s.pendingBreakFitW <= maxW + eps {
                    emit(endSeg: s.pendingBreakSeg, endGraph: 0, width: s.pendingBreakPaintW)
                    continue
                }

                if s.pendingBreakKind == .softHyphen, continueSoftHyphenBreakableSegment(i) {
                    i += 1
                    continue
                }

                if canBreakAfter(kind), currentBreakFitW <= maxW + eps {
                    s.appendWholeSegment(i, width: w)
                    emit(endSeg: i + 1, endGraph: 0, width: currentBreakPaintW)
                    i += 1
                    continue
                }

                if s.pendingBreakSeg >= 0, s.pendingBreakFitW <= maxW + eps {
                    if s.lineEndSeg > s.pendingBreakSeg || (s.lineEndSeg == s.pendingBreakSeg && s.lineEndGraph > 0) {
                        emit()
                        continue
                    }
                    let nextSegmentIndex = s.pendingBreakSeg
                    emit(endSeg: nextSegmentIndex, endGraph: 0, width: s.pendingBreakPaintW)
                    i = nextSegmentIndex
                    continue
                }

                if w > maxW, p.breakableWidths[i] != nil {
                    emit()
                    appendBreakableSegmentFrom(i, startGraphemeIndex: 0)
                    i += 1
                    continue
                }

                emit()
                continue
            }

            s.appendWholeSegment(i, width: w)
            s.updatePendingBreak(p, segmentIndex: i, segmentWidth: w)
            i += 1
        }

        if s.hasContent {
            let finalPaintW = s.pendingBreakSeg == chunk.consumedEndSegmentIndex ? s.pendingBreakPaintW : s.lineW
            emit(endSeg: chunk.consumedEndSegmentIndex, endGraph: 0, width: finalPaintW)
        }
    }

    return lineCount
}

private func walkPreparedLineCount(_ p: PreparedTextCore, maxWidth: Double) -> Int {
    walkPreparedLines(p, maxW: maxWidth)
}

private func walkNextLineRange(_ p: PreparedTextCore, start: LayoutCursor, maxWidth: Double) -> InternalLayoutLine? {
    guard let normalized = normalizeLineStartWithChunk(p, start) else { return nil }
    if p.simpleLineWalkFastPath {
        return walkNextLineRangeSimple(p, start: normalized.cursor, maxW: maxWidth)
    }

    let chunk = p.chunks[normalized.chunkIndex]
    if chunk.startSegmentIndex == chunk.endSegmentIndex {
        return InternalLayoutLine(
            startSegmentIndex: chunk.startSegmentIndex, startGraphemeIndex: 0,
            endSegmentIndex: chunk.consumedEndSegmentIndex, endGraphemeIndex: 0, width: 0
        )
    }

    let eps = p.profile.lineFitEpsilon
    var s = LineWalkState()
    s.lineStartSeg = normalized.cursor.segmentIndex
    s.lineStartGraph = normalized.cursor.graphemeIndex
    s.lineEndSeg = s.lineStartSeg
    s.lineEndGraph = s.lineStartGraph

    func appendBreakableSegmentFrom(_ segmentIndex: Int, startGraphemeIndex: Int) -> InternalLayoutLine? {
        guard let gWidths = p.breakableWidths[segmentIndex] else { return nil }
        let gPrefixWidths = p.breakablePrefixWidths[segmentIndex]
        for g in startGraphemeIndex ..< gWidths.count {
            let gw = getBreakAdv(gWidths, gPrefixWidths, g, p.profile.preferPrefixWidthsForBreakableRuns)
            if !s.hasContent {
                s.startLineAtGrapheme(segmentIndex, graphemeIndex: g, width: gw)
                continue
            }
            if s.lineW + gw > maxWidth + eps {
                return s.hasContent ? s.makeLine() : nil
            }
            s.lineW += gw
            s.lineEndSeg = segmentIndex
            s.lineEndGraph = g + 1
        }
        s.finalizeSegmentEnd(segmentIndex, graphemeCount: gWidths.count)
        return nil
    }

    func maybeFinishAtSoftHyphen(_ segmentIndex: Int) -> InternalLayoutLine? {
        guard s.pendingBreakKind == .softHyphen, s.pendingBreakSeg >= 0 else { return nil }

        if let gWidths = p.breakableWidths[segmentIndex] {
            let fitWidths = p.profile.preferPrefixWidthsForBreakableRuns ? (p.breakablePrefixWidths[segmentIndex] ?? gWidths) : gWidths
            let usesPrefixWidths = p.profile.preferPrefixWidthsForBreakableRuns && p.breakablePrefixWidths[segmentIndex] != nil
            let fit = fitSoftHyphen(
                gw: fitWidths, initialW: s.lineW, maxW: maxWidth, eps: eps,
                hyphenW: p.discretionaryHyphenWidth, cumulative: usesPrefixWidths
            )

            if fit.fitCount == gWidths.count {
                s.lineW = fit.fittedW
                s.lineEndSeg = segmentIndex + 1
                s.lineEndGraph = 0
                s.clearPendingBreak()
                return nil
            }

            if fit.fitCount > 0 {
                return s.makeLine(endSeg: segmentIndex, endGraph: fit.fitCount,
                                  width: fit.fittedW + p.discretionaryHyphenWidth)
            }
        }

        if s.pendingBreakFitW <= maxWidth + eps {
            return s.makeLine(endSeg: s.pendingBreakSeg, endGraph: 0, width: s.pendingBreakPaintW)
        }

        return nil
    }

    for i in normalized.cursor.segmentIndex ..< chunk.endSegmentIndex {
        let kind = p.kinds[i]
        let startGraphemeIndex = i == normalized.cursor.segmentIndex ? normalized.cursor.graphemeIndex : 0
        let w = kind == .tab ? getTabAdvance(s.lineW, p.tabStopAdvance) : p.widths[i]

        if kind == .softHyphen, startGraphemeIndex == 0 {
            if s.hasContent {
                s.lineEndSeg = i + 1
                s.lineEndGraph = 0
                s.pendingBreakSeg = i + 1
                s.pendingBreakFitW = s.lineW + p.discretionaryHyphenWidth
                s.pendingBreakPaintW = s.lineW + p.discretionaryHyphenWidth
                s.pendingBreakKind = kind
            }
            continue
        }

        if !s.hasContent {
            if startGraphemeIndex > 0 {
                if let line = appendBreakableSegmentFrom(i, startGraphemeIndex: startGraphemeIndex) {
                    return line
                }
            } else if w > maxWidth, p.breakableWidths[i] != nil {
                if let line = appendBreakableSegmentFrom(i, startGraphemeIndex: 0) {
                    return line
                }
            } else {
                s.startLineAtSegment(i, width: w)
            }
            s.updatePendingBreak(p, segmentIndex: i, segmentWidth: w)
            continue
        }

        let newW = s.lineW + w
        if newW > maxWidth + eps {
            let currentBreakFitW = s.lineW + (kind == .tab ? 0 : p.lineEndFitAdvances[i])
            let currentBreakPaintW = s.lineW + (kind == .tab ? w : p.lineEndPaintAdvances[i])

            if s.pendingBreakKind == .softHyphen,
               p.profile.preferEarlySoftHyphenBreak,
               s.pendingBreakFitW <= maxWidth + eps {
                return s.makeLine(endSeg: s.pendingBreakSeg, endGraph: 0, width: s.pendingBreakPaintW)
            }

            if let softBreakLine = maybeFinishAtSoftHyphen(i) {
                return softBreakLine
            }

            if canBreakAfter(kind), currentBreakFitW <= maxWidth + eps {
                s.appendWholeSegment(i, width: w)
                return s.makeLine(endSeg: i + 1, endGraph: 0, width: currentBreakPaintW)
            }

            if s.pendingBreakSeg >= 0, s.pendingBreakFitW <= maxWidth + eps {
                if s.lineEndSeg > s.pendingBreakSeg || (s.lineEndSeg == s.pendingBreakSeg && s.lineEndGraph > 0) {
                    return s.hasContent ? s.makeLine() : nil
                }
                return s.makeLine(endSeg: s.pendingBreakSeg, endGraph: 0, width: s.pendingBreakPaintW)
            }

            if w > maxWidth, p.breakableWidths[i] != nil {
                if s.hasContent {
                    let currentLine = s.makeLine()
                    return currentLine
                }
                if let line = appendBreakableSegmentFrom(i, startGraphemeIndex: 0) {
                    return line
                }
            }

            return s.hasContent ? s.makeLine() : nil
        }

        s.appendWholeSegment(i, width: w)
        s.updatePendingBreak(p, segmentIndex: i, segmentWidth: w)
    }

    if s.pendingBreakSeg == chunk.consumedEndSegmentIndex, s.lineEndGraph == 0 {
        return s.hasContent ? s.makeLine(endSeg: chunk.consumedEndSegmentIndex, endGraph: 0, width: s.pendingBreakPaintW) : nil
    }

    return s.hasContent ? s.makeLine(endSeg: chunk.consumedEndSegmentIndex, endGraph: 0, width: s.lineW) : nil
}

private func walkPreparedLinesSimple(_ p: PreparedTextCore, maxW: Double,
                                     onLine: ((InternalLayoutLine) -> Void)? = nil) -> Int {
    guard !p.widths.isEmpty else { return 0 }

    let eps = p.profile.lineFitEpsilon
    let prefPrefixWidths = p.profile.preferPrefixWidthsForBreakableRuns
    var lineCount = 0
    var s = LineWalkState()

    func emit(endSeg: Int? = nil, endGraph: Int? = nil, width: Double? = nil) {
        let line = s.emitLine(endSeg: endSeg, endGraph: endGraph, width: width)
        lineCount += 1
        onLine?(line)
    }

    func appendBreakableSegmentFrom(_ segmentIndex: Int, startGraphemeIndex: Int) {
        guard let gWidths = p.breakableWidths[segmentIndex] else { return }
        let gPrefixWidths = p.breakablePrefixWidths[segmentIndex]
        for g in startGraphemeIndex ..< gWidths.count {
            let gw = getBreakAdv(gWidths, gPrefixWidths, g, prefPrefixWidths)
            if !s.hasContent {
                s.startLineAtGrapheme(segmentIndex, graphemeIndex: g, width: gw)
                continue
            }
            if s.lineW + gw > maxW + eps {
                emit()
                s.startLineAtGrapheme(segmentIndex, graphemeIndex: g, width: gw)
            } else {
                s.lineW += gw
                s.lineEndSeg = segmentIndex
                s.lineEndGraph = g + 1
            }
        }
        s.finalizeSegmentEnd(segmentIndex, graphemeCount: gWidths.count)
    }

    var i = 0
    while i < p.widths.count {
        if !s.hasContent {
            while i < p.widths.count {
                let kind = p.kinds[i]
                if kind != .space, kind != .zeroWidthBreak, kind != .softHyphen { break }
                i += 1
            }
            if i >= p.widths.count { break }
        }

        let w = p.widths[i]
        let kind = p.kinds[i]

        if !s.hasContent {
            if w > maxW, p.breakableWidths[i] != nil {
                appendBreakableSegmentFrom(i, startGraphemeIndex: 0)
            } else {
                s.startLineAtSegment(i, width: w)
            }
            s.updatePendingBreak(p, segmentIndex: i, segmentWidth: w)
            i += 1
            continue
        }

        let newW = s.lineW + w
        if newW > maxW + eps {
            if canBreakAfter(kind) {
                s.appendWholeSegment(i, width: w)
                emit(endSeg: i + 1, endGraph: 0, width: s.lineW - w)
                i += 1
                continue
            }

            if s.pendingBreakSeg >= 0 {
                if s.lineEndSeg > s.pendingBreakSeg || (s.lineEndSeg == s.pendingBreakSeg && s.lineEndGraph > 0) {
                    emit()
                    continue
                }
                emit(endSeg: s.pendingBreakSeg, endGraph: 0, width: s.pendingBreakPaintW)
                continue
            }

            if w > maxW, p.breakableWidths[i] != nil {
                emit()
                appendBreakableSegmentFrom(i, startGraphemeIndex: 0)
                i += 1
                continue
            }

            emit()
            continue
        }

        s.appendWholeSegment(i, width: w)
        s.updatePendingBreak(p, segmentIndex: i, segmentWidth: w)
        i += 1
    }

    if s.hasContent {
        emit()
    }

    return lineCount
}

// MARK: - Helpers

private func normalizeSimpleLineStartSegmentIndex(_ p: PreparedTextCore, segmentIndex: Int) -> Int {
    var segmentIndex = segmentIndex
    while segmentIndex < p.widths.count {
        let kind = p.kinds[segmentIndex]
        if kind != .space, kind != .zeroWidthBreak, kind != .softHyphen {
            break
        }
        segmentIndex += 1
    }
    return segmentIndex
}

private func findChunkIndexForStart(_ p: PreparedTextCore, segmentIndex: Int) -> Int {
    var lo = 0
    var hi = p.chunks.count
    while lo < hi {
        let mid = (lo + hi) / 2
        if segmentIndex < p.chunks[mid].consumedEndSegmentIndex {
            hi = mid
        } else {
            lo = mid + 1
        }
    }
    return lo < p.chunks.count ? lo : -1
}

private func normalizeLineStartWithChunk(_ p: PreparedTextCore, _ start: LayoutCursor) -> NormalizedLineStart? {
    var segmentIndex = start.segmentIndex
    let graphemeIndex = start.graphemeIndex

    guard segmentIndex < p.widths.count else { return nil }
    let chunkIndex = findChunkIndexForStart(p, segmentIndex: segmentIndex)
    guard chunkIndex >= 0 else { return nil }

    if graphemeIndex > 0 {
        return NormalizedLineStart(cursor: start, chunkIndex: chunkIndex)
    }

    let chunk = p.chunks[chunkIndex]
    if chunk.startSegmentIndex == chunk.endSegmentIndex, segmentIndex == chunk.startSegmentIndex {
        return NormalizedLineStart(cursor: LayoutCursor(segmentIndex: segmentIndex, graphemeIndex: 0), chunkIndex: chunkIndex)
    }

    if segmentIndex < chunk.startSegmentIndex {
        segmentIndex = chunk.startSegmentIndex
    }

    while segmentIndex < chunk.endSegmentIndex {
        let kind = p.kinds[segmentIndex]
        if kind != .space, kind != .zeroWidthBreak, kind != .softHyphen {
            return NormalizedLineStart(cursor: LayoutCursor(segmentIndex: segmentIndex, graphemeIndex: 0), chunkIndex: chunkIndex)
        }
        segmentIndex += 1
    }

    guard chunk.consumedEndSegmentIndex < p.widths.count else { return nil }
    return NormalizedLineStart(
        cursor: LayoutCursor(segmentIndex: chunk.consumedEndSegmentIndex, graphemeIndex: 0),
        chunkIndex: chunkIndex + 1
    )
}

private func walkNextLineRangeSimple(_ p: PreparedTextCore, start: LayoutCursor, maxW: Double) -> InternalLayoutLine? {
    let eps = p.profile.lineFitEpsilon
    var s = LineWalkState()
    s.lineStartSeg = start.segmentIndex
    s.lineStartGraph = start.graphemeIndex
    s.lineEndSeg = s.lineStartSeg
    s.lineEndGraph = s.lineStartGraph

    func appendBreakableSegmentFrom(_ segmentIndex: Int, startGraphemeIndex: Int) -> InternalLayoutLine? {
        guard let gWidths = p.breakableWidths[segmentIndex] else { return nil }
        let gPrefixWidths = p.breakablePrefixWidths[segmentIndex]
        for g in startGraphemeIndex ..< gWidths.count {
            let gw = getBreakAdv(gWidths, gPrefixWidths, g, p.profile.preferPrefixWidthsForBreakableRuns)
            if !s.hasContent {
                s.startLineAtGrapheme(segmentIndex, graphemeIndex: g, width: gw)
                continue
            }
            if s.lineW + gw > maxW + eps {
                return s.hasContent ? s.makeLine() : nil
            }
            s.lineW += gw
            s.lineEndSeg = segmentIndex
            s.lineEndGraph = g + 1
        }
        s.finalizeSegmentEnd(segmentIndex, graphemeCount: gWidths.count)
        return nil
    }

    for i in start.segmentIndex ..< p.widths.count {
        let w = p.widths[i]
        let kind = p.kinds[i]
        let startGraphemeIndex = i == start.segmentIndex ? start.graphemeIndex : 0

        if !s.hasContent {
            if startGraphemeIndex > 0 {
                if let line = appendBreakableSegmentFrom(i, startGraphemeIndex: startGraphemeIndex) {
                    return line
                }
            } else if w > maxW, p.breakableWidths[i] != nil {
                if let line = appendBreakableSegmentFrom(i, startGraphemeIndex: 0) {
                    return line
                }
            } else {
                s.startLineAtSegment(i, width: w)
            }
            s.updatePendingBreak(p, segmentIndex: i, segmentWidth: w)
            continue
        }

        let newW = s.lineW + w
        if newW > maxW + eps {
            if canBreakAfter(kind) {
                s.appendWholeSegment(i, width: w)
                return s.makeLine(endSeg: i + 1, endGraph: 0, width: s.lineW - w)
            }

            if s.pendingBreakSeg >= 0 {
                if s.lineEndSeg > s.pendingBreakSeg || (s.lineEndSeg == s.pendingBreakSeg && s.lineEndGraph > 0) {
                    return s.hasContent ? s.makeLine() : nil
                }
                return s.makeLine(endSeg: s.pendingBreakSeg, endGraph: 0, width: s.pendingBreakPaintW)
            }

            if w > maxW, p.breakableWidths[i] != nil {
                if s.hasContent {
                    return s.makeLine()
                }
                if let line = appendBreakableSegmentFrom(i, startGraphemeIndex: 0) {
                    return line
                }
            }

            return s.hasContent ? s.makeLine() : nil
        }

        s.appendWholeSegment(i, width: w)
        s.updatePendingBreak(p, segmentIndex: i, segmentWidth: w)
    }

    return s.hasContent ? s.makeLine() : nil
}

// MARK: - Text reconstruction

private func lineHasDiscretionaryHyphen(_ prepared: PreparedTextWithSegments, range: LayoutLineRange) -> Bool {
    range.end.segmentIndex > 0 &&
    range.end.graphemeIndex == 0 &&
    prepared.kinds[range.end.segmentIndex - 1] == .softHyphen &&
    !(range.start.segmentIndex == range.end.segmentIndex && range.start.graphemeIndex > 0)
}

private func buildLineText(for range: LayoutLineRange, in prepared: PreparedTextWithSegments) -> String {
    let endsWithDiscretionaryHyphen = lineHasDiscretionaryHyphen(prepared, range: range)
    var text = ""

    var si = range.start.segmentIndex
    while si < range.end.segmentIndex, si < prepared.segments.count {
        let kind = prepared.kinds[si]
        if kind == .softHyphen || kind == .hardBreak {
            si += 1
            continue
        }
        if si == range.start.segmentIndex, range.start.graphemeIndex > 0 {
            let gs = graphemes(of: prepared.segments[si])
            text += gs.dropFirst(range.start.graphemeIndex).joined()
        } else {
            text += prepared.segments[si]
        }
        si += 1
    }

    if range.end.graphemeIndex > 0, range.end.segmentIndex < prepared.segments.count {
        let kind = prepared.kinds[si]
        if kind != .softHyphen, kind != .hardBreak {
            if endsWithDiscretionaryHyphen {
                text.append("\u{2010}")
            }
            let gs = graphemes(of: prepared.segments[si])
            let lowerBound = range.start.segmentIndex == range.end.segmentIndex ? range.start.graphemeIndex : 0
            text += gs[lowerBound ..< range.end.graphemeIndex].joined()
        }
    } else if endsWithDiscretionaryHyphen {
        text.append("\u{2010}")
    }

    return text
}

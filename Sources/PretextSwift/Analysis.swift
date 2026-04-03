import Foundation
import NaturalLanguage

// MARK: - Public Types

package enum SegmentBreakKind: String, Codable, Sendable, CaseIterable {
    case text
    case space
    case preservedSpace = "preserved-space"
    case tab
    case glue
    case zeroWidthBreak = "zero-width-break"
    case softHyphen = "soft-hyphen"
    case hardBreak = "hard-break"
}

package struct AnalysisChunk: Codable, Sendable, Equatable {
    package let startSegmentIndex: Int
    package let endSegmentIndex: Int
    package let consumedEndSegmentIndex: Int
}

package struct TextAnalysis: Sendable, Equatable {
    package let normalized: String
    package let chunks: [AnalysisChunk]
    package let len: Int
    package let texts: [String]
    package let isWordLike: [Bool]
    package let kinds: [SegmentBreakKind]
    package let starts: [Int]
}

/// Controls whitespace normalization during text analysis.
public enum WhiteSpaceMode: Sendable {
    /// Collapse runs of whitespace into single spaces (CSS `normal`).
    case normal
    /// Preserve whitespace and wrap at container width (CSS `pre-wrap`).
    case preWrap
}

private enum AnalysisLocale {
    static let lock = NSLock()
    nonisolated(unsafe) static var identifier: String?
}

private func configuredTokenizerLanguage() -> NLLanguage? {
    let id = AnalysisLocale.lock.withLock { AnalysisLocale.identifier }
    guard let id, !id.isEmpty else { return nil }
    let languageCode = Locale(identifier: id).language.languageCode?.identifier ?? id
    return NLLanguage(rawValue: languageCode)
}

/// Pass `nil` to reset to auto-detection. Also clears the measurement cache.
public func setLocale(_ locale: String?) {
    let trimmed = locale?.trimmingCharacters(in: .whitespacesAndNewlines)
    AnalysisLocale.lock.withLock {
        AnalysisLocale.identifier = (trimmed?.isEmpty == false) ? trimmed : nil
    }
    clearCache()
}

// MARK: - Special Character Constants

private let nonBreakingSpace: Character = "\u{00A0}"
private let softHyphenChar: Character = "\u{00AD}"
private let zeroWidthSpaceChar: Character = "\u{200B}"
private let wordJoinerChar: Character = "\u{2060}"
private let narrowNoBreakSpaceChar: Character = "\u{202F}"
private let zeroWidthNoBreakSpaceChar: Character = "\u{FEFF}"

// MARK: - Unicode Helpers

package func isCJK(_ ch: Character) -> Bool {
    guard let scalar = ch.unicodeScalars.first else { return false }
    let v = scalar.value
    return (v >= 0x4E00 && v <= 0x9FFF) ||
           (v >= 0x3400 && v <= 0x4DBF) ||
           (v >= 0x3000 && v <= 0x30FF) ||
           (v >= 0xFF00 && v <= 0xFFEF) ||
           (v >= 0xAC00 && v <= 0xD7AF) ||
           (v >= 0x1100 && v <= 0x11FF) ||
           (v >= 0x3130 && v <= 0x318F) ||
           (v >= 0x31C0 && v <= 0x31EF) ||
           (v >= 0x3200 && v <= 0x32FF) ||
           (v >= 0xF900 && v <= 0xFAFF) ||
           (v >= 0x20000 && v <= 0x2EBEF) ||
           (v >= 0x2F800 && v <= 0x2FA1F) ||
           (v >= 0x30000 && v <= 0x3134F)
}

package func isOpeningQuote(_ ch: Character) -> Bool {
    ch == "\u{201C}" || ch == "\u{2018}" || ch == "\u{00AB}" || ch == "\u{2039}"
}

package func isClosingQuote(_ ch: Character) -> Bool {
    ch == "\u{201D}" || ch == "\u{2019}" || ch == "\u{00BB}" || ch == "\u{203A}"
}

package func isClosingPunctuation(_ ch: Character) -> Bool {
    ch == "." || ch == "," || ch == "!" || ch == "?" || ch == ";" || ch == ":"
}

package func isOpeningPunctuation(_ ch: Character) -> Bool {
    ch == "(" || ch == "[" || ch == "{" || ch == "\u{201C}" || ch == "\u{2018}"
}

// MARK: - URL Detection

private func findURLRanges(in text: String) -> [(start: Int, end: Int)] {
    // Simple scan-based URL detection: find positions where text starts with
    // http://, https://, or www. and extend to the next whitespace or punctuation.
    let gs = graphemes(of: text)
    let n = gs.count
    var ranges: [(Int, Int)] = []

    var i = 0
    while i < n {
        if hasURLPrefix(at: i, in: gs, n) {
            let start = i
            let protoEnd: Int = {
                if i + 7 < n && (gs[i...min(i+7, n-1)].joined() == "https://") { return i + 8 }
                if i + 6 < n && (gs[i...min(i+6, n-1)].joined() == "http://") { return i + 7 }
                if i + 3 < n && (gs[i...min(i+3, n-1)].joined() == "www.") { return i + 4 }
                return i
            }()
            var j = protoEnd
            while j < n {
                guard let ch = gs[j].first else { break }
                if ch.isNewline || ch == " " || ch == "\t" || ch == "<" || ch == ">" { break }
                j += 1
            }
            if j > start { ranges.append((start, j)) }
            i = j
        } else {
            i += 1
        }
    }
    return ranges
}

private func hasURLPrefix(at offset: Int, in gs: [String], _ n: Int) -> Bool {
    // Check for https://
    if offset + 8 <= n, gs[offset...offset+7].joined() == "https://" { return true }
    if offset + 7 <= n, gs[offset...offset+6].joined() == "http://" { return true }
    if offset + 4 <= n, gs[offset...offset+3].joined() == "www." { return true }
    return false
}

private func isInURLRange(at offset: Int, in ranges: [(start: Int, end: Int)]) -> Bool {
    var lo = 0, hi = ranges.count - 1
    while lo <= hi {
        let mid = (lo + hi) / 2
        if offset < ranges[mid].start {
            hi = mid - 1
        } else if offset >= ranges[mid].end {
            lo = mid + 1
        } else {
            return true
        }
    }
    return false
}

// MARK: - Grapheme helpers

package func graphemes(of string: String) -> [String] {
    string.map { String($0) }
}

package func isGraphemeAt(_ s: String, _ condition: (Character) -> Bool) -> Bool {
    guard let ch = s.first else { return false }
    return condition(ch)
}

// MARK: - Normalization

private func normalizeNormalMode(_ text: String) -> String {
    // Replace \r\n with \n, standalone \r with \n, then collapse whitespace
    let step1 = text.replacingOccurrences(of: "\r\n", with: "\n")
    let step2 = step1.replacingOccurrences(of: "\r", with: "\n")
    var result = ""
    result.reserveCapacity(step2.count)
    var inWhitespace = false
    for ch in step2 {
        if ch.isNewline || ch == " " || ch == "\t" {
            if !inWhitespace {
                result.append(" ")
                inWhitespace = true
            }
        } else {
            inWhitespace = false
            result.append(ch)
        }
    }
    return result.trimmingCharacters(in: .whitespacesAndNewlines)
}

private func normalizePreWrap(_ text: String) -> String {
    text.replacingOccurrences(of: "\r\n", with: "\n")
        .replacingOccurrences(of: "\r", with: "\n")
}

// MARK: - Internal Segment

private struct Seg {
    var text: String
    var isWordLike: Bool
    var kind: SegmentBreakKind
}

// MARK: - Public Analysis

package func analyzeText(_ text: String, whiteSpaceMode: WhiteSpaceMode = .normal) -> TextAnalysis {
    let normalized: String
    switch whiteSpaceMode {
    case .normal: normalized = normalizeNormalMode(text)
    case .preWrap: normalized = normalizePreWrap(text)
    }

    if text.isEmpty || normalized.isEmpty {
        return TextAnalysis(normalized: normalized, chunks: [], len: 0, texts: [], isWordLike: [], kinds: [], starts: [])
    }

    if whiteSpaceMode == .preWrap {
        return applyCompiledChunks(to: analyzePreWrap(normalized), whiteSpaceMode: whiteSpaceMode)
    }
    return applyCompiledChunks(to: analyzeNormal(normalized), whiteSpaceMode: whiteSpaceMode)
}

// MARK: - Pre-Wrap

private func analyzePreWrap(_ normalized: String) -> TextAnalysis {
    let urlRanges = findURLRanges(in: normalized)
    var segs: [Seg] = []
    let gs = graphemes(of: normalized)

    func flush(_ run: inout String, _ runKind: inout SegmentBreakKind) {
        if !run.isEmpty {
            segs.append(Seg(text: run, isWordLike: runKind == .text, kind: runKind))
            run = ""
        }
    }

    var run = ""
    var runKind: SegmentBreakKind = .text

    for (i, g) in gs.enumerated() {
        guard let ch = g.first else { continue }

        if ch == softHyphenChar {
            flush(&run, &runKind); segs.append(Seg(text: g, isWordLike: false, kind: .softHyphen)); continue
        }
        if ch == zeroWidthSpaceChar {
            flush(&run, &runKind); segs.append(Seg(text: g, isWordLike: false, kind: .zeroWidthBreak)); continue
        }
        if ch == nonBreakingSpace || ch == wordJoinerChar || ch == narrowNoBreakSpaceChar || ch == zeroWidthNoBreakSpaceChar {
            flush(&run, &runKind); segs.append(Seg(text: g, isWordLike: false, kind: .glue)); continue
        }
        if ch.isNewline {
            flush(&run, &runKind); segs.append(Seg(text: g, isWordLike: false, kind: .hardBreak)); continue
        }
        if ch == "\t" {
            flush(&run, &runKind); segs.append(Seg(text: g, isWordLike: false, kind: .tab)); continue
        }
        if ch == " " {
            flush(&run, &runKind); segs.append(Seg(text: g, isWordLike: false, kind: .preservedSpace)); continue
        }

        if isInURLRange(at: i, in: urlRanges) {
            run.append(g); runKind = .text; continue
        }

        run.append(g); runKind = .text
    }
    flush(&run, &runKind)
    return buildAnalysis(normalized: normalized, segments: segs)
}

// MARK: - Normal Mode

private func analyzeNormal(_ normalized: String) -> TextAnalysis {
    let urlRanges = findURLRanges(in: normalized)
    var segs: [Seg] = []
    let gs = graphemes(of: normalized)
    let graphemeCount = gs.count

    var i = 0
    while i < graphemeCount {
        let g = gs[i]; guard let ch = g.first else { i += 1; continue }

        if ch == nonBreakingSpace || ch == wordJoinerChar || ch == narrowNoBreakSpaceChar || ch == zeroWidthNoBreakSpaceChar {
            segs.append(Seg(text: g, isWordLike: false, kind: .glue)); i += 1; continue
        }
        if ch == softHyphenChar {
            segs.append(Seg(text: g, isWordLike: false, kind: .softHyphen)); i += 1; continue
        }
        if ch == zeroWidthSpaceChar {
            segs.append(Seg(text: g, isWordLike: false, kind: .zeroWidthBreak)); i += 1; continue
        }
        if ch.isNewline {
            segs.append(Seg(text: g, isWordLike: false, kind: .hardBreak)); i += 1; continue
        }
        if ch == "\t" {
            segs.append(Seg(text: g, isWordLike: false, kind: .tab)); i += 1; continue
        }
        if ch == " " {
            segs.append(Seg(text: g, isWordLike: false, kind: .space)); i += 1; continue
        }
        if isInURLRange(at: i, in: urlRanges) {
            var urlText = ""
            while i < graphemeCount && isInURLRange(at: i, in: urlRanges) {
                urlText.append(gs[i]); i += 1
            }
            if !urlText.isEmpty {
                // URLs are atomic - don't tokenize them
                segs.append(Seg(text: urlText, isWordLike: true, kind: .text))
            }
            continue
        }
        var wordText = ""
        while i < graphemeCount {
            let ich = gs[i]
            guard let c2 = ich.first else { break }
            if c2 == softHyphenChar { break }
            if c2 == zeroWidthSpaceChar { break }
            if c2 == nonBreakingSpace || c2 == wordJoinerChar || c2 == narrowNoBreakSpaceChar || c2 == zeroWidthNoBreakSpaceChar { break }
            if c2.isNewline { break }
            if c2 == "\t" || c2 == " " { break }
            if isInURLRange(at: i, in: urlRanges) { break }
            wordText.append(gs[i]); i += 1
        }
        if !wordText.isEmpty { processWord(wordText, &segs) }
    }

    // Language-aware punctuation attachment pass
    var out: [Seg] = []
    for seg in segs { attachLanguagePunctuation(&out, seg: seg) }

    // Myanmar medial glue: if segment ends with ၏ (U+104F), next text merges forward
    let glued = mergeMyanmarMedialGlue(out)

    // Merge numeric runs (e.g. "123,456.78" stays atomic), then re-split at hyphens
    let merged = splitHyphenatedNumericRuns(mergeNumericRuns(glued))
    return buildAnalysis(normalized: normalized, segments: merged)
}

// MARK: - Word Processing

private func processWord(_ word: String, _ segs: inout [Seg]) {
    let gs = graphemes(of: word)
    let hasCJK = gs.contains { isGraphemeAt($0, isCJK) }

    if hasCJK {
        let parts = splitCJKRun(gs)
        for token in parts {
            if isGraphemeAt(token, isCJK) {
                segs.append(Seg(text: token, isWordLike: true, kind: .text))
            } else if !token.isEmpty {
                processPunctuationAttachment(token, &segs)
            }
        }
    } else {
        let tokens = tokenizeWords(word)
        let merged = mergeTokens(tokens)
        for t in merged {
            if !t.isEmpty { processPunctuationAttachment(t, &segs) }
        }
    }
}

private func isClosingChar(_ ch: Character) -> Bool {
    isClosingPunctuation(ch) || isClosingQuote(ch)
}

private func isOpeningChar(_ ch: Character) -> Bool {
    isOpeningQuote(ch) || isOpeningPunctuation(ch)
}

private func splitCJKRun(_ gs: [String]) -> [String] {
    // CJK chars and adjacent punctuation stay in one group;
    // the prepare function handles per-grapheme kinsoku splitting.
    var parts: [String] = []
    var buf = ""
    var inCJK = false

    for g in gs {
        if isGraphemeAt(g, isCJK) {
            if !inCJK && !buf.isEmpty { parts.append(buf); buf = "" }
            buf.append(g)
            inCJK = true
        } else if inCJK, let ch = g.first, isClosingChar(ch) || isOpeningChar(ch) || ch == "\"" {
            buf.append(g)
        } else {
            if inCJK && !buf.isEmpty { parts.append(buf); buf = "" }
            buf.append(g)
            inCJK = false
        }
    }
    if !buf.isEmpty { parts.append(buf) }
    return parts
}

private func tokenizeWords(_ text: String) -> [String] {
    let tokenizer = NLTokenizer(unit: .word)
    tokenizer.string = text
    if let language = configuredTokenizerLanguage() {
        tokenizer.setLanguage(language)
    }
    var tokens: [String] = []
    var lastEnd = text.startIndex
    tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
        if lastEnd < range.lowerBound {
            let gap = String(text[lastEnd..<range.lowerBound])
            if !gap.isEmpty { tokens.append(gap) }
        }
        let t = String(text[range])
        if !t.isEmpty { tokens.append(t) }
        lastEnd = range.upperBound
        return true
    }
    if lastEnd < text.endIndex {
        let trailing = String(text[lastEnd..<text.endIndex])
        if !trailing.isEmpty { tokens.append(trailing) }
    }
    if tokens.isEmpty { return text.map { String($0) } }
    return tokens
}

private func mergeTokens(_ tokens: [String]) -> [String] {
    var merged: [String] = []
    var pendingOpen = ""

    for token in tokens {
        let gs = graphemes(of: token)
        if gs.count == 1, let ch = gs.first?.first {
            if ch == "\"" {
                // Dual-role: backward-sticky (closing) when after text, forward-sticky (opening) otherwise
                if !merged.isEmpty {
                    merged[merged.count - 1].append(token)
                } else {
                    pendingOpen.append(token)
                }
            } else if isClosingChar(ch) {
                if !merged.isEmpty { merged[merged.count - 1].append(token) }
                else { merged.append(pendingOpen + token) }
                pendingOpen = ""
            } else if isOpeningChar(ch) {
                pendingOpen.append(token)
            } else {
                merged.append(pendingOpen + token)
                pendingOpen = ""
            }
        } else {
            let allOpen = gs.allSatisfy { isGraphemeAt($0, { isOpeningChar($0) || $0 == "\"" }) }
            let hasClose = gs.contains { isGraphemeAt($0, { isClosingChar($0) || $0 == "\"" }) }
            if allOpen { pendingOpen.append(token) }
            else if hasClose {
                if !merged.isEmpty { merged[merged.count - 1].append(token) }
                else { merged.append(pendingOpen + token) }
                pendingOpen = ""
            } else { merged.append(pendingOpen + token); pendingOpen = "" }
        }
    }
    if !pendingOpen.isEmpty { merged.append(pendingOpen) }
    return merged
}

private func processPunctuationAttachment(_ token: String, _ segs: inout [Seg]) {
    let gs = graphemes(of: token)
    if gs.count == 1 {
        segs.append(Seg(text: token, isWordLike: true, kind: .text)); return
    }
    if gs.allSatisfy({ isGraphemeAt($0, { isOpeningChar($0) }) }) {
        segs.append(Seg(text: token, isWordLike: true, kind: .text)); return
    }
    if let last = segs.last, last.isWordLike, !last.text.isEmpty {
        segs[segs.count - 1].text.append(token)
    } else {
        segs.append(Seg(text: token, isWordLike: true, kind: .text))
    }
}

// MARK: - Numeric Run Merging

private let numericJoinerChars: Set<Character> = [
    ":", "-", "/", ",", ".", "+",
    "\u{00D7}", // multiplication sign
    "\u{2013}", // en dash
    "\u{2014}", // em dash
]

private func isNumericRunSegment(_ text: String) -> Bool {
    guard !text.isEmpty else { return false }
    for ch in text {
        if ch.isNumber || numericJoinerChars.contains(ch) { continue }
        return false
    }
    return true
}

private func segmentContainsDigit(_ text: String) -> Bool {
    text.contains { $0.isNumber }
}

private func mergeNumericRuns(_ segs: [Seg]) -> [Seg] {
    var result: [Seg] = []
    var i = 0
    while i < segs.count {
        let seg = segs[i]
        if seg.kind == .text, isNumericRunSegment(seg.text), segmentContainsDigit(seg.text) {
            var merged = seg.text
            var j = i + 1
            while j < segs.count, segs[j].kind == .text, isNumericRunSegment(segs[j].text) {
                merged += segs[j].text
                j += 1
            }
            result.append(Seg(text: merged, isWordLike: true, kind: .text))
            i = j
            continue
        }
        result.append(seg)
        i += 1
    }
    return result
}

// MARK: - Hyphenated Numeric Run Splitting

private func splitHyphenatedNumericRuns(_ segs: [Seg]) -> [Seg] {
    var result: [Seg] = []
    for seg in segs {
        guard seg.kind == .text, seg.text.contains("-") else {
            result.append(seg); continue
        }
        let parts = seg.text.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
        let allValid = parts.count >= 3 && parts.allSatisfy { part in
            !part.isEmpty && segmentContainsDigit(part) && isNumericRunSegment(part)
        }
        guard allValid else {
            result.append(seg); continue
        }
        for (i, part) in parts.enumerated() {
            let text = i < parts.count - 1 ? part + "-" : part
            result.append(Seg(text: text, isWordLike: true, kind: .text))
        }
    }
    return result
}

// MARK: - Language-Specific Attachment

// Scalar-based sets: grapheme clusters with trailing combining marks still match on first scalar
private let arabicPunctScalars: Set<UInt32> = [0x060C, 0x061B, 0x061F, 0x066A, 0x066B, 0x066C, 0x06D4]
private let devanagariPunctScalars: Set<UInt32> = [0x0964, 0x0965]
private let myanmarPunctScalars: Set<UInt32> = [0x104A, 0x104B, 0x104C, 0x104D, 0x104F]

private func isArabicScript(_ ch: Character) -> Bool {
    guard let s = ch.unicodeScalars.first else { return false }
    let v = s.value
    return (v >= 0x0600 && v <= 0x06FF) || (v >= 0x0750 && v <= 0x077F) ||
           (v >= 0x08A0 && v <= 0x08FF) || (v >= 0xFB50 && v <= 0xFDFF) ||
           (v >= 0xFE70 && v <= 0xFEFF)
}

private func isDevanagari(_ ch: Character) -> Bool {
    guard let s = ch.unicodeScalars.first else { return false }
    return s.value >= 0x0900 && s.value <= 0x097F
}

private func isMyanmarScript(_ ch: Character) -> Bool {
    guard let s = ch.unicodeScalars.first else { return false }
    return s.value >= 0x1000 && s.value <= 0x109F
}

private func firstScalarValue(_ ch: Character) -> UInt32? {
    ch.unicodeScalars.first?.value
}

private func attachLanguagePunctuation(_ out: inout [Seg], seg: Seg) {
    guard let first = seg.text.first else { out.append(seg); return }
    guard let last = out.last, last.isWordLike, let lastFirst = last.text.first else { out.append(seg); return }
    guard let sv = firstScalarValue(first) else { out.append(seg); return }

    if isArabicScript(lastFirst) && arabicPunctScalars.contains(sv) {
        out[out.count - 1].text.append(seg.text); return
    }
    if isDevanagari(lastFirst) && devanagariPunctScalars.contains(sv) {
        out[out.count - 1].text.append(seg.text); return
    }
    if isMyanmarScript(lastFirst) && myanmarPunctScalars.contains(sv) {
        out[out.count - 1].text.append(seg.text); return
    }
    out.append(seg)
}

// MARK: - Myanmar Medial Glue

private func mergeMyanmarMedialGlue(_ segs: [Seg]) -> [Seg] {
    var result: [Seg] = []
    for seg in segs {
        if seg.isWordLike, seg.kind == .text,
           let prev = result.last, prev.isWordLike, prev.kind == .text,
           let lastChar = prev.text.last,
           firstScalarValue(lastChar) == 0x104F {
            result[result.count - 1].text.append(seg.text)
        } else {
            result.append(seg)
        }
    }
    return result
}

// MARK: - Build

private func buildAnalysis(normalized: String, segments: [Seg]) -> TextAnalysis {
    var texts: [String] = []
    var isWL: [Bool] = []
    var kinds: [SegmentBreakKind] = []
    var starts: [Int] = []
    var charOff = 0
    for s in segments {
        texts.append(s.text); isWL.append(s.isWordLike); kinds.append(s.kind); starts.append(charOff)
        charOff += s.text.count
    }
    return TextAnalysis(normalized: normalized, chunks: [], len: segments.count, texts: texts, isWordLike: isWL, kinds: kinds, starts: starts)
}

private func compileAnalysisChunks(_ analysis: TextAnalysis, whiteSpaceMode: WhiteSpaceMode) -> [AnalysisChunk] {
    guard analysis.len > 0 else { return [] }
    guard whiteSpaceMode == .preWrap else {
        return [AnalysisChunk(startSegmentIndex: 0, endSegmentIndex: analysis.len, consumedEndSegmentIndex: analysis.len)]
    }

    var chunks: [AnalysisChunk] = []
    var startSegmentIndex = 0

    for i in 0 ..< analysis.len {
        guard analysis.kinds[i] == .hardBreak else { continue }
        chunks.append(
            AnalysisChunk(
                startSegmentIndex: startSegmentIndex,
                endSegmentIndex: i,
                consumedEndSegmentIndex: i + 1
            )
        )
        startSegmentIndex = i + 1
    }

    if startSegmentIndex < analysis.len {
        chunks.append(
            AnalysisChunk(
                startSegmentIndex: startSegmentIndex,
                endSegmentIndex: analysis.len,
                consumedEndSegmentIndex: analysis.len
            )
        )
    }

    return chunks
}

private func applyCompiledChunks(to analysis: TextAnalysis, whiteSpaceMode: WhiteSpaceMode) -> TextAnalysis {
    TextAnalysis(
        normalized: analysis.normalized,
        chunks: compileAnalysisChunks(analysis, whiteSpaceMode: whiteSpaceMode),
        len: analysis.len,
        texts: analysis.texts,
        isWordLike: analysis.isWordLike,
        kinds: analysis.kinds,
        starts: analysis.starts
    )
}

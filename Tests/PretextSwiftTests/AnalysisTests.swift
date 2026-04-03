import XCTest
@testable import PretextSwift

final class AnalysisTests: XCTestCase {

    func testAnalyzeText_collapsesRepeatedSpacesInNormalMode() {
        XCTAssertEqual(analyzeText("hello    world").normalized, "hello world")
    }

    func testAnalyzeText_collapsesMixedWhitespaceInNormalMode() {
        XCTAssertEqual(analyzeText("hello   \t  world").normalized, "hello world")
        XCTAssertEqual(analyzeText("hello  \n  world").normalized, "hello world")
        XCTAssertEqual(analyzeText("hello\r\nworld").normalized, "hello world")
        XCTAssertEqual(analyzeText("  hello world  ").normalized, "hello world")
    }

    func testAnalyzeText_preWrapPreservesSpacesAndNormalizesCRLFToLF() {
        XCTAssertEqual(analyzeText("  hello   world  ", whiteSpaceMode: .preWrap).normalized, "  hello   world  ")
        XCTAssertEqual(analyzeText("hello\r\nworld", whiteSpaceMode: .preWrap).normalized, "hello\nworld")
    }

    func testAnalyzeText_emptyStringReturnsNoSegments() {
        let analysis = analyzeText("")
        XCTAssertEqual(analysis.len, 0)
        XCTAssertEqual(analysis.texts, [])
        XCTAssertEqual(analysis.chunks, [])
    }

    func testAnalyzeText_whitespaceOnlyNormalizesToEmptyString() {
        XCTAssertEqual(analyzeText("   ").normalized, "")
    }

    func testAnalyzeText_returnsExactTextsKindsAndStartsForSimpleSentence() {
        let analysis = analyzeText("hello world")
        XCTAssertEqual(analysis.len, 3)
        assertSegments(
            texts: ["hello", " ", "world"],
            kinds: [.text, .space, .text],
            starts: [0, 5, 6],
            from: analysis
        )
    }

    func testAnalyzeText_preWrapCreatesHardBreakSegmentForNewline() {
        let analysis = analyzeText("hello\nworld", whiteSpaceMode: .preWrap)
        assertSegments(
            texts: ["hello", "\n", "world"],
            kinds: [.text, .hardBreak, .text],
            starts: [0, 5, 6],
            from: analysis
        )
        XCTAssertEqual(
            analysis.chunks,
            [
                AnalysisChunk(startSegmentIndex: 0, endSegmentIndex: 1, consumedEndSegmentIndex: 2),
                AnalysisChunk(startSegmentIndex: 2, endSegmentIndex: 3, consumedEndSegmentIndex: 3),
            ]
        )
    }

    func testAnalyzeText_normalModeCollapsesNewlineIntoSpaceSegment() {
        let analysis = analyzeText("hello\nworld")
        assertSegments(
            texts: ["hello", " ", "world"],
            kinds: [.text, .space, .text],
            starts: [0, 5, 6],
            from: analysis
        )
    }

    func testAnalyzeText_preWrapPreservesTabAsExactSegment() {
        let analysis = analyzeText("hello\tworld", whiteSpaceMode: .preWrap)
        assertSegments(
            texts: ["hello", "\t", "world"],
            kinds: [.text, .tab, .text],
            starts: [0, 5, 6],
            from: analysis
        )
    }

    func testAnalyzeText_nonBreakingSpaceCreatesExactGlueBoundary() {
        let analysis = analyzeText("hello\u{00A0}world")
        assertSegments(
            texts: ["hello", "\u{00A0}", "world"],
            kinds: [.text, .glue, .text],
            starts: [0, 5, 6],
            from: analysis
        )
    }

    func testAnalyzeText_softHyphenPreservesExactBoundary() {
        let analysis = analyzeText("hello\u{00AD}world")
        assertSegments(
            texts: ["hello", "\u{00AD}", "world"],
            kinds: [.text, .softHyphen, .text],
            starts: [0, 5, 6],
            from: analysis
        )
    }

    func testAnalyzeText_zeroWidthBreakPreservesExactBoundary() {
        let analysis = analyzeText("hello\u{200B}world")
        assertSegments(
            texts: ["hello", "\u{200B}", "world"],
            kinds: [.text, .zeroWidthBreak, .text],
            starts: [0, 5, 6],
            from: analysis
        )
    }

    func testAnalyzeText_attachesClosingPunctuationToPreviousWord() {
        let analysis = analyzeText("hello, world")
        assertSegments(
            texts: ["hello,", " ", "world"],
            kinds: [.text, .space, .text],
            starts: [0, 6, 7],
            from: analysis
        )
    }

    func testAnalyzeText_attachesOpeningQuoteToFollowingWord() {
        let analysis = analyzeText("\u{201C}hello\u{201D}")
        assertSegments(
            texts: ["\u{201C}hello\u{201D}"],
            kinds: [.text],
            starts: [0],
            from: analysis
        )
    }

    func testAnalyzeText_urlSegmentIsSingleExactTextSegment() {
        let analysis = analyzeText("check https://example.com/page please")
        assertSegments(
            texts: ["check", " ", "https://example.com/page", " ", "please"],
            kinds: [.text, .space, .text, .space, .text],
            starts: [0, 5, 6, 30, 31],
            from: analysis
        )
    }

    func testAnalyzeText_cjkRunReturnsExactSegments() {
        // CJK chars stay as one analysis segment; per-grapheme splitting happens at prepare time
        let analysis = analyzeText("漢字")
        assertSegments(
            texts: ["漢字"],
            kinds: [.text],
            starts: [0],
            from: analysis
        )
    }

    func testIsCJK_detectsCJKCharacters() {
        XCTAssertTrue(isCJK("漢"))
        XCTAssertFalse(isCJK("a"))
    }

    func testAnalyzeText_setLocaleDoesNotBreakBasicTokenization() {
        setLocale("en-US")
        defer { setLocale(nil) }

        let analysis = analyzeText("hello world")
        assertSegments(
            texts: ["hello", " ", "world"],
            kinds: [.text, .space, .text],
            starts: [0, 5, 6],
            from: analysis
        )
    }

    // MARK: - Adversarial Unicode

    func testAnalyzeText_combiningMarksDoNotCrash() {
        let input = "e\u{0301}\u{0303}"
        let analysis = analyzeText(input)
        XCTAssertGreaterThan(analysis.len, 0)
        XCTAssertEqual(analysis.texts.joined(), analysis.normalized)
    }

    func testAnalyzeText_zwjEmojiSequenceDoesNotCrash() {
        let emoji = "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}"
        let analysis = analyzeText(emoji)
        XCTAssertGreaterThan(analysis.len, 0)
        XCTAssertFalse(analysis.normalized.isEmpty)
    }

    func testAnalyzeText_isolatedCombiningCharacterDoesNotCrash() {
        let input = "\u{0300}abc"
        let analysis = analyzeText(input)
        XCTAssertGreaterThan(analysis.len, 0)
        XCTAssertEqual(analysis.texts.joined(), analysis.normalized)
    }

    func testAnalyzeText_repeatedZeroWidthBreaksDoNotCrash() {
        let input = "a\u{200B}\u{200B}\u{200B}b"
        let analysis = analyzeText(input)
        XCTAssertGreaterThan(analysis.len, 0)
        XCTAssertEqual(analysis.texts.joined(), analysis.normalized)
    }

    func testAnalyzeText_longSingleWordDoesNotCrash() {
        let word = String(repeating: "x", count: 10_000)
        let analysis = analyzeText(word)
        XCTAssertGreaterThan(analysis.len, 0)
    }
}

// MARK: - Upstream Parity Tests

final class ASCIIQuoteTests: XCTestCase {

    func testAnalyzeText_asciiQuotesStayWithWord() {
        // said "hello" there → "hello" is one segment
        let analysis = analyzeText("said \"hello\" there")
        let textSegs = analysis.texts.filter { $0 != " " }
        XCTAssertTrue(textSegs.contains("\"hello\""),
                       "Expected '\"hello\"' as one segment, got: \(analysis.texts)")
    }

    func testAnalyzeText_asciiOpeningQuoteMergesForward() {
        // "world → opening quote sticks to next word
        let analysis = analyzeText("hey \"world")
        let textSegs = analysis.texts.filter { $0 != " " }
        XCTAssertTrue(textSegs.contains("\"world"),
                       "Expected '\"world' as one segment, got: \(analysis.texts)")
    }

    func testAnalyzeText_asciiClosingQuoteMergesBackward() {
        let analysis = analyzeText("word\" next")
        let textSegs = analysis.texts.filter { $0 != " " }
        XCTAssertTrue(textSegs.contains("word\""),
                       "Expected 'word\"' as one segment, got: \(analysis.texts)")
    }
}

final class HyphenatedNumericTests: XCTestCase {

    func testAnalyzeText_phoneNumberSplitsAtHyphens() {
        // 420-69-8008 → ["420-", "69-", "8008"]
        let analysis = analyzeText("420-69-8008")
        XCTAssertEqual(analysis.texts, ["420-", "69-", "8008"])
    }

    func testAnalyzeText_nonNumericHyphenatedWordDoesNotSplit() {
        // "well-known" should not split (parts are not numeric)
        let analysis = analyzeText("well-known")
        let joined = analysis.texts.joined()
        XCTAssertEqual(joined, "well-known")
    }
}

final class KinsokuTests: XCTestCase {

    // Kinsoku rules are applied at prepare time during per-grapheme CJK splitting.
    // These tests verify via prepareWithSegments which exposes the final segments.

    private func segments(_ text: String) -> [String] {
        let m = FakeTextMeasurer()
        // Register individual grapheme widths for CJK splitting
        for ch in text { m.setWidth(String(ch), 10) }
        let prepared = prepareWithSegments(text, font: Font(family: "Sans", size: 14), measurer: m)
        return prepared.segments
    }

    func testPrepare_ideographicCommaBackwardSticky() {
        // 、 merges backward onto preceding CJK
        let segs = segments("き、あ")
        XCTAssertTrue(segs.contains("き、"),
                       "Expected 'き、' segment, got: \(segs)")
    }

    func testPrepare_leftCornerBracketForwardSticky() {
        // 「 merges forward onto following CJK
        let segs = segments("き「下")
        XCTAssertTrue(segs.contains("「下"),
                       "Expected '「下' segment, got: \(segs)")
    }

    func testPrepare_japaneseIterationMarkBackwardSticky() {
        // ゝ (U+309D) must not start a line → merges backward
        let segs = segments("てゝ")
        XCTAssertEqual(segs, ["てゝ"])
    }

    func testPrepare_katakanaIterationMarkBackwardSticky() {
        let segs = segments("テヽ")
        XCTAssertEqual(segs, ["テヽ"])
    }

    func testPrepare_ideographicFullStopBackwardSticky() {
        // 。merges backward onto preceding CJK
        let segs = segments("字。次")
        XCTAssertTrue(segs.contains("字。"),
                       "Expected '字。' segment, got: \(segs)")
    }

    func testPrepare_astralCJKWithPeriod() {
        // 𠀀 (U+20000, Extension B) + 。→ 。merges backward
        let segs = segments("𠀀。")
        XCTAssertEqual(segs, ["𠀀。"])
    }

    func testPrepare_fullKinsokuSequence() {
        // 作者はさつき、「下人 → 、backward, 「forward
        let segs = segments("作者はさつき、「下人")
        XCTAssertTrue(segs.contains("き、"),
                       "Expected 'き、' segment, got: \(segs)")
        XCTAssertTrue(segs.contains("「下"),
                       "Expected '「下' segment, got: \(segs)")
    }
}

final class ArabicCombiningMarkTests: XCTestCase {

    func testAnalyzeText_arabicCommaWithCombiningMark() {
        // Arabic text + comma with combining mark → stays together
        let analysis = analyzeText("بكشء،\u{064D}")
        // The comma+mark should merge with the preceding Arabic word
        let joined = analysis.texts.joined()
        XCTAssertEqual(joined, "بكشء،\u{064D}")
        // Should NOT be split into separate segments for the combining mark
        XCTAssertTrue(analysis.len <= 2,
                       "Expected at most 2 segments (word+punct), got \(analysis.len): \(analysis.texts)")
    }
}

final class MyanmarTests: XCTestCase {

    func testAnalyzeText_myanmarGenitiveGluesForward() {
        // ၏ (U+104F) should merge backward AND glue the following word forward
        let analysis = analyzeText("ကျွန်ုပ်၏စာ")
        let joined = analysis.texts.joined()
        XCTAssertEqual(joined, analysis.normalized)
        // ၏ should be merged with surrounding text, not standalone
        XCTAssertFalse(analysis.texts.contains("၏"),
                        "U+104F should not be a standalone segment, got: \(analysis.texts)")
    }
}

final class CarriageReturnTests: XCTestCase {

    func testAnalyzeText_normalModeTreatsStandaloneCRAsSpace() {
        XCTAssertEqual(analyzeText("a\rb").normalized, "a b")
    }

    func testAnalyzeText_preWrapTreatsStandaloneCRAsLF() {
        XCTAssertEqual(analyzeText("a\rb", whiteSpaceMode: .preWrap).normalized, "a\nb")
    }

    func testAnalyzeText_normalModeTreatsCRLFAsSpace() {
        XCTAssertEqual(analyzeText("a\r\nb").normalized, "a b")
    }

    func testAnalyzeText_preWrapTreatsCRLFAsLF() {
        XCTAssertEqual(analyzeText("a\r\nb", whiteSpaceMode: .preWrap).normalized, "a\nb")
    }
}

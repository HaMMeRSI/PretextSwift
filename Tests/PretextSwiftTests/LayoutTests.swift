import XCTest
@testable import PretextSwift

final class LayoutTests: XCTestCase {

    var measurer: FakeTextMeasurer!
    let font = Font(family: "TestSans", size: 16)
    let lineHeight: Double = 20

    override func setUp() {
        measurer = FakeTextMeasurer()
    }

    func testLayout_singleLineFitsWithinMaxWidth() {
        measurer.setWidth("hello", 40)
        measurer.setWidth("world", 40)
        measurer.setWidth(" ", 8)

        let prepared = prepare("hello world", font: font, measurer: measurer)
        let result = layout(prepared, maxWidth: 200, lineHeight: lineHeight)
        XCTAssertEqual(result.lineCount, 1)
        XCTAssertEqual(result.height, lineHeight)
    }

    func testLayout_wrapsSecondWordWhenCombinedWidthExceedsMaxWidth() {
        measurer.setWidth("hello", 50)
        measurer.setWidth("world", 50)
        measurer.setWidth(" ", 8)

        let prepared = prepareWithSegments("hello world", font: font, measurer: measurer)
        let result = layoutWithLines(prepared, maxWidth: 60, lineHeight: lineHeight)

        XCTAssertEqual(result.lineCount, 2)
        assertLineTexts(["hello ", "world"], from: result)
        XCTAssertEqual(result.lines.map(\.width), [50, 50])
    }

    func testLayoutWithLines_returnsExactTextsForWrappedInput() {
        measurer.setWidth("hello", 50)
        measurer.setWidth("world", 50)
        measurer.setWidth(" ", 8)

        let prepared = prepareWithSegments("hello world", font: font, measurer: measurer)
        let result = layoutWithLines(prepared, maxWidth: 60, lineHeight: lineHeight)

        XCTAssertEqual(result.lineCount, 2)
        XCTAssertEqual(result.lines.count, 2)
        XCTAssertEqual(result.lines[0].text, "hello ")
        XCTAssertEqual(result.lines[1].text, "world")
    }

    func testLayoutWithLines_lastLineOmitsTrailingSpacePaint() {
        measurer.setWidth("a", 10)
        measurer.setWidth("b", 10)
        measurer.setWidth(" ", 8)

        let prepared = prepareWithSegments("a b", font: font, measurer: measurer)
        let result = layoutWithLines(prepared, maxWidth: 20, lineHeight: lineHeight)

        assertLineTexts(["a ", "b"], from: result)
        XCTAssertEqual(result.lines.map(\.width), [10, 10])
    }

    func testLayout_breakableWordWrapsIntoExpectedLineCount() {
        registerCharacterWidths("abcdefghij", width: 10, in: measurer)
        measurer.setWidth("abcdefghij", 100)

        let prepared = prepare("abcdefghij", font: font, measurer: measurer)
        let result = layout(prepared, maxWidth: 30, lineHeight: lineHeight)
        XCTAssertEqual(result.lineCount, 4)
    }

    func testLayout_oversizedAtomicTextRemainsSingleLine() {
        measurer.setWidth("X", 50)

        let prepared = prepareWithSegments("X", font: font, measurer: measurer)
        XCTAssertEqual(prepared.breakableWidths.count, 1)
        XCTAssertNil(prepared.breakableWidths[0])

        let result = layout(prepared, maxWidth: 20, lineHeight: lineHeight)
        XCTAssertEqual(result.lineCount, 1)
    }

    func testLayout_breakableWordSplitsWhenOversized() {
        registerCharacterWidths("hello", width: 10, in: measurer)
        measurer.setWidth("hello", 50)

        let prepared = prepare("hello", font: font, measurer: measurer)
        let result = layout(prepared, maxWidth: 20, lineHeight: lineHeight)
        XCTAssertEqual(result.lineCount, 3)
    }

    func testLayout_exactFitDoesNotWrap() {
        measurer.setWidth("fit", 100)

        let prepared = prepare("fit", font: font, measurer: measurer)
        XCTAssertEqual(layout(prepared, maxWidth: 100, lineHeight: lineHeight).lineCount, 1)
        XCTAssertEqual(layout(prepared, maxWidth: 99.5, lineHeight: lineHeight).lineCount, 1)
    }

    func testPrepareWithSegments_returnsExactSegmentsKindsAndWidths() {
        measurer.setWidth("hello", 50)
        measurer.setWidth("world", 50)
        measurer.setWidth(" ", 8)

        let prepared = prepareWithSegments("hello world", font: font, measurer: measurer)

        XCTAssertEqual(prepared.segments, ["hello", " ", "world"])
        XCTAssertEqual(prepared.kinds, [.text, .space, .text])
        XCTAssertEqual(prepared.widths, [50, 8, 50])
    }

    func testLayoutWithLines_reportsExactLineWidth() {
        measurer.setWidth("hi", 20)
        measurer.setWidth("there", 50)
        measurer.setWidth(" ", 10)

        let prepared = prepareWithSegments("hi there", font: font, measurer: measurer)
        let result = layoutWithLines(prepared, maxWidth: 100, lineHeight: lineHeight)

        XCTAssertEqual(result.lineCount, 1)
        XCTAssertEqual(result.lines[0].width, 80)
    }

    func testLayout_emptyPreparedTextProducesZeroHeight() {
        let prepared = prepare("", font: font, measurer: measurer)
        let result = layout(prepared, maxWidth: 100, lineHeight: lineHeight)
        XCTAssertEqual(result.lineCount, 0)
        XCTAssertEqual(result.height, 0)
    }

    func testLayoutWithLines_emptyPreparedTextProducesZeroLinesAndHeight() {
        let prepared = prepareWithSegments("", font: font, measurer: measurer)
        let result = layoutWithLines(prepared, maxWidth: 100, lineHeight: lineHeight)
        XCTAssertEqual(result.lineCount, 0)
        XCTAssertEqual(result.height, 0)
    }

    func testWalkLineRanges_emptyPreparedTextReturnsZero() {
        let prepared = prepareWithSegments("", font: font, measurer: measurer)
        let count = walkLineRanges(prepared, maxWidth: 100) { _ in
            XCTFail("Callback should not be invoked for empty text")
        }
        XCTAssertEqual(count, 0)
    }

    func testLayout_normalModeCollapsesNewlineIntoSingleRenderedLine() {
        measurer.setWidth("hello", 50)
        measurer.setWidth("world", 50)
        measurer.setWidth(" ", 8)

        let prepared = prepareWithSegments("hello\nworld", font: font, measurer: measurer)
        let result = layoutWithLines(prepared, maxWidth: 200, lineHeight: lineHeight)

        assertLineTexts(["hello world"], from: result)
        XCTAssertEqual(result.lines[0].width, 108)
    }

    func testLayout_tabAtLineStartUsesTabStopWidth() {
        measurer.setWidth("a", 10)
        measurer.setWidth(" ", 8)

        let prepared = prepareWithSegments("\ta", font: font, measurer: measurer, whiteSpaceMode: .preWrap)
        let result = layoutWithLines(prepared, maxWidth: 100, lineHeight: lineHeight)

        assertLineTexts(["\ta"], from: result)
        XCTAssertEqual(result.lines[0].width, 74)
    }

    func testLayout_tabAfterPartialLineAdvancesToNextStop() {
        measurer.setWidth("hi", 20)
        measurer.setWidth("a", 10)
        measurer.setWidth(" ", 8)

        let prepared = prepareWithSegments("hi\ta", font: font, measurer: measurer, whiteSpaceMode: .preWrap)
        let result = layoutWithLines(prepared, maxWidth: 100, lineHeight: lineHeight)

        assertLineTexts(["hi\ta"], from: result)
        XCTAssertEqual(result.lines[0].width, 74)
    }

    func testLayout_tabCanForceWrapWhenAdvanceExceedsRemainingWidth() {
        measurer.setWidth("hi", 20)
        measurer.setWidth("a", 10)
        measurer.setWidth(" ", 8)

        let prepared = prepareWithSegments("hi\ta", font: font, measurer: measurer, whiteSpaceMode: .preWrap)
        let result = layoutWithLines(prepared, maxWidth: 60, lineHeight: lineHeight)

        assertLineTexts(["hi\t", "a"], from: result)
        XCTAssertEqual(result.lines.map(\.width), [64, 10])
    }

    func testGetTabAdvance_zeroTabStopReturnsZero() {
        XCTAssertEqual(getTabAdvance(0, 0), 0)
        XCTAssertEqual(getTabAdvance(25, 0), 0)
    }
}

final class PreWrapLayoutTests: XCTestCase {

    var measurer: FakeTextMeasurer!
    let font = Font(family: "Sans", size: 14)

    override func setUp() {
        measurer = FakeTextMeasurer()
    }

    func testLayout_preWrapLeadingMiddleAndTrailingHardBreaksProduceExactLineTexts() {
        measurer.setWidth("a", 10)
        measurer.setWidth("b", 10)

        let prepared = prepareWithSegments("\na\n\nb\n", font: font, measurer: measurer, whiteSpaceMode: .preWrap)
        let result = layoutWithLines(prepared, maxWidth: 200, lineHeight: 18)

        assertLineTexts(["", "a", "", "b"], from: result)
        XCTAssertEqual(result.lineCount, 4)
    }

    func testLayout_preWrapPreservesSpacesAsPreservedSpaceSegments() {
        measurer.setWidth("a", 10)
        measurer.setWidth(" ", 8)
        measurer.setWidth("b", 10)

        let prepared = prepareWithSegments("a  b", font: font, measurer: measurer, whiteSpaceMode: .preWrap)
        XCTAssertEqual(prepared.kinds, [.text, .preservedSpace, .preservedSpace, .text])
    }
}

final class CJKLayoutTests: XCTestCase {

    var measurer: FakeTextMeasurer!
    let font = Font(family: "Sans", size: 14)

    override func setUp() {
        measurer = FakeTextMeasurer()
    }

    func testPrepareWithSegments_cjkCharactersBecomeIndividualPreparedSegments() {
        measurer.setWidth("漢", 16)
        measurer.setWidth("字", 16)

        let prepared = prepareWithSegments("漢字", font: font, measurer: measurer)
        XCTAssertEqual(prepared.segments, ["漢", "字"])
    }

    func testLayout_cjkCharactersWrapAtCharacterBoundary() {
        measurer.setWidth("漢", 16)
        measurer.setWidth("字", 16)
        measurer.setWidth("好", 16)

        let prepared = prepareWithSegments("漢字好", font: font, measurer: measurer)
        let result = layoutWithLines(prepared, maxWidth: 35, lineHeight: 18)

        assertLineTexts(["漢字", "好"], from: result)
    }

    func testPrepareWithSegments_cjkChunksMapToPreparedSegments() {
        measurer.setWidth("漢", 16)
        measurer.setWidth("字", 16)

        let prepared = prepareWithSegments("漢字", font: font, measurer: measurer)
        XCTAssertEqual(
            prepared.chunks,
            [AnalysisChunk(startSegmentIndex: 0, endSegmentIndex: 2, consumedEndSegmentIndex: 2)]
        )
    }
}

final class NaturalWidthTests: XCTestCase {

    func testMeasureNaturalWidth_singleLineEqualsCombinedWidths() {
        let measurer = FakeTextMeasurer()
        let font = Font(family: "Sans", size: 14)
        measurer.setWidth("hello", 50)
        measurer.setWidth("world", 50)
        measurer.setWidth(" ", 8)

        let prepared = prepareWithSegments("hello world", font: font, measurer: measurer)
        XCTAssertEqual(measureNaturalWidth(prepared), 108)
    }

    func testMeasureNaturalWidth_preWrapReturnsWidestForcedLine() {
        let measurer = FakeTextMeasurer()
        let font = Font(family: "Sans", size: 14)
        measurer.setWidth("short", 40)
        measurer.setWidth("muchlonger", 100)

        let prepared = prepareWithSegments("short\nmuchlonger", font: font, measurer: measurer, whiteSpaceMode: .preWrap)
        XCTAssertEqual(measureNaturalWidth(prepared), 100)
    }

    func testMeasureNaturalWidth_emptyPreparedTextIsZero() {
        let measurer = FakeTextMeasurer()
        let font = Font(family: "Sans", size: 14)
        let prepared = prepareWithSegments("", font: font, measurer: measurer)
        XCTAssertEqual(measureNaturalWidth(prepared), 0)
    }
}

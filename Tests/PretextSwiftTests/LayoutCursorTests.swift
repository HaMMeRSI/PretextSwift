import XCTest
@testable import PretextSwift

final class LayoutCursorTests: XCTestCase {

    var measurer: FakeTextMeasurer!
    let font = Font(family: "TestSans", size: 16)
    let lineHeight: Double = 20

    override func setUp() {
        measurer = FakeTextMeasurer()
    }

    func testLayoutNextLine_returnsExpectedFirstLineTextWidthAndCursor() throws {
        measurer.setWidth("hello", 50)
        measurer.setWidth("world", 50)
        measurer.setWidth(" ", 8)

        let prepared = prepareWithSegments("hello world", font: font, measurer: measurer)
        let line = try XCTUnwrap(layoutNextLine(prepared, start: LayoutCursor(), maxWidth: 60))

        XCTAssertEqual(line.text, "hello ")
        XCTAssertEqual(line.width, 50)
        assertCursor(segmentIndex: 2, graphemeIndex: 0, equals: line.end)
    }

    func testWalkLineRanges_returnsExpectedTextsAndWidths() {
        measurer.setWidth("a", 10)
        measurer.setWidth("b", 10)
        measurer.setWidth("c", 10)
        measurer.setWidth(" ", 8)

        let prepared = prepareWithSegments("a b c", font: font, measurer: measurer)
        var ranges: [LayoutLineRange] = []

        let count = walkLineRanges(prepared, maxWidth: 20) { ranges.append($0) }

        XCTAssertEqual(count, 3)
        XCTAssertEqual(ranges.map(\.width), [10, 10, 10])
        XCTAssertEqual(ranges.map { lineText(for: $0, in: prepared) }, ["a ", "b ", "c"])
    }

    func testLayoutNextLineRange_matchesLayoutNextLineAcrossFullWalk() {
        measurer.setWidth("a", 10)
        measurer.setWidth("b", 10)
        measurer.setWidth("c", 10)
        measurer.setWidth(" ", 8)

        let prepared = prepareWithSegments("a b c", font: font, measurer: measurer)
        var lineCursor = LayoutCursor()
        var rangeCursor = LayoutCursor()
        var lineTexts: [String] = []
        var rangeTexts: [String] = []

        while let line = layoutNextLine(prepared, start: lineCursor, maxWidth: 20),
              let range = layoutNextLineRange(prepared, start: rangeCursor, maxWidth: 20) {
            lineTexts.append(line.text)
            rangeTexts.append(lineText(for: range, in: prepared))
            XCTAssertEqual(line.width, range.width)
            XCTAssertEqual(line.start, range.start)
            XCTAssertEqual(line.end, range.end)
            lineCursor = line.end
            rangeCursor = range.end
        }

        XCTAssertEqual(lineTexts, ["a ", "b ", "c"])
        XCTAssertEqual(rangeTexts, ["a ", "b ", "c"])
    }

    func testLayoutNextLine_iteratesExpectedLineSequence() {
        measurer.setWidth("a", 10)
        measurer.setWidth("b", 10)
        measurer.setWidth("c", 10)
        measurer.setWidth(" ", 8)

        let prepared = prepareWithSegments("a b c", font: font, measurer: measurer)
        var cursor = LayoutCursor()
        var lines: [String] = []

        while let line = layoutNextLine(prepared, start: cursor, maxWidth: 20) {
            lines.append(line.text)
            cursor = line.end
        }

        XCTAssertEqual(lines, ["a ", "b ", "c"])
    }

    func testLayoutNextLine_resumesFromMidWordCursor() throws {
        registerCharacterWidths("hello", width: 10, in: measurer)
        measurer.setWidth("hello", 50)

        let prepared = prepareWithSegments("hello", font: font, measurer: measurer)
        let line = try XCTUnwrap(
            layoutNextLine(
                prepared,
                start: LayoutCursor(segmentIndex: 0, graphemeIndex: 2),
                maxWidth: 20
            )
        )

        XCTAssertEqual(line.text, "ll")
        assertCursor(segmentIndex: 0, graphemeIndex: 4, equals: line.end)
    }

    func testLayout_breakableWordResumesFromMidWordAcrossSuccessiveLines() {
        registerCharacterWidths("hello", width: 10, in: measurer)
        measurer.setWidth("hello", 50)

        let prepared = prepareWithSegments("hello", font: font, measurer: measurer)
        var cursor = LayoutCursor(segmentIndex: 0, graphemeIndex: 1)
        var lines: [String] = []

        while let line = layoutNextLine(prepared, start: cursor, maxWidth: 20) {
            lines.append(line.text)
            cursor = line.end
        }

        XCTAssertEqual(lines, ["el", "lo"])
    }

    func testLayoutNextLineRange_preservesLeadingPreWrapSpaceAfterHardBreak() throws {
        measurer.setWidth("a", 10)
        measurer.setWidth("b", 10)
        measurer.setWidth(" ", 8)

        let prepared = prepareWithSegments("a\n b", font: font, measurer: measurer, whiteSpaceMode: .preWrap)
        let line = try XCTUnwrap(
            layoutNextLine(
                prepared,
                start: LayoutCursor(segmentIndex: 2, graphemeIndex: 0),
                maxWidth: 200
            )
        )

        XCTAssertEqual(line.text, " b")
        assertCursor(segmentIndex: 2, graphemeIndex: 0, equals: line.start)
        assertCursor(segmentIndex: 4, graphemeIndex: 0, equals: line.end)
    }

    func testLayoutWithLines_reportsExpectedEndCursorForWrappedLine() {
        measurer.setWidth("abc", 30)
        measurer.setWidth("def", 30)
        measurer.setWidth(" ", 10)

        let prepared = prepareWithSegments("abc def", font: font, measurer: measurer)
        let result = layoutWithLines(prepared, maxWidth: 35, lineHeight: lineHeight)

        assertLineTexts(["abc ", "def"], from: result)
        assertCursor(segmentIndex: 2, graphemeIndex: 0, equals: result.lines[0].end)
    }

    func testLayoutNextLine_returnsNilWhenCursorAtEnd() throws {
        measurer.setWidth("hi", 20)

        let prepared = prepareWithSegments("hi", font: font, measurer: measurer)
        let line = try XCTUnwrap(layoutNextLine(prepared, start: LayoutCursor(), maxWidth: 100))

        XCTAssertNil(layoutNextLine(prepared, start: line.end, maxWidth: 100))
    }

    func testLayoutNextLine_returnsNilWhenCursorPastEnd() {
        measurer.setWidth("hi", 20)

        let prepared = prepareWithSegments("hi", font: font, measurer: measurer)
        let past = layoutNextLine(prepared, start: LayoutCursor(segmentIndex: 99, graphemeIndex: 0), maxWidth: 100)
        XCTAssertNil(past)
    }

    func testLayoutNextLine_returnsNilForEmptyPreparedText() {
        let prepared = prepareWithSegments("", font: font, measurer: measurer)
        let line = layoutNextLine(prepared, start: LayoutCursor(), maxWidth: 100)
        XCTAssertNil(line)
    }
}

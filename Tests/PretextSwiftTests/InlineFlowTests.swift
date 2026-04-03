import XCTest
@testable import PretextSwift

final class InlineFlowTests: XCTestCase {

    var measurer: FakeTextMeasurer!
    let font = Font(family: "Sans", size: 16)

    override func setUp() {
        measurer = FakeTextMeasurer()
    }

    func testMeasureInlineFlow_singleItemFitsOnOneLine() {
        measurer.setWidth("hello", 50)

        let prepared = prepareInlineFlow(
            items: [InlineFlowItem(text: "hello", font: font)],
            measurer: measurer
        )

        XCTAssertEqual(measureInlineFlow(prepared, maxWidth: 100, lineHeight: 20).lineCount, 1)
    }

    func testMeasureInlineFlow_wrapsSecondItemWhenCombinedWidthExceedsMaxWidth() {
        measurer.setWidth("hello", 60)
        measurer.setWidth("world", 60)

        let prepared = prepareInlineFlow(
            items: [
                InlineFlowItem(text: "hello", font: font),
                InlineFlowItem(text: "world", font: font),
            ],
            measurer: measurer
        )

        XCTAssertEqual(measureInlineFlow(prepared, maxWidth: 50, lineHeight: 20).lineCount, 2)
    }

    func testPrepareInlineFlow_keepsAtomicItemPrepared() throws {
        measurer.setWidth("Pill", 40)
        measurer.setWidth("text after pill", 120)

        let prepared = prepareInlineFlow(
            items: [
                InlineFlowItem(text: "Pill", font: font, breakMode: .never),
                InlineFlowItem(text: "text after pill", font: font),
            ],
            measurer: measurer
        )

        let line = try XCTUnwrap(layoutNextInlineFlowLine(prepared, maxWidth: 120, start: InlineFlowCursor()))
        XCTAssertEqual(line.fragments.first?.text, "Pill")
        XCTAssertEqual(line.fragments.first?.occupiedWidth, 40)
    }

    func testPrepareInlineFlow_exposesTrimmedItemsAndPreparedItems() {
        measurer.setWidth("hello", 50)
        measurer.setWidth("world", 50)
        measurer.setWidth(" ", 8)

        let prepared = prepareInlineFlow(
            items: [
                InlineFlowItem(text: " hello ", font: font),
                InlineFlowItem(text: "world", font: font),
            ],
            measurer: measurer
        )

        XCTAssertEqual(prepared.items.map(\.text), ["hello", "world"])
        XCTAssertEqual(prepared.preparedItems.map(\.segments), [["hello"], ["world"]])
    }

    func testLayoutNextInlineFlowLine_reportsExtraWidthInOccupiedWidth() throws {
        measurer.setWidth("pill", 40)

        let prepared = prepareInlineFlow(
            items: [InlineFlowItem(text: "pill", font: font, extraWidth: 10)],
            measurer: measurer
        )

        let line = try XCTUnwrap(layoutNextInlineFlowLine(prepared, maxWidth: 100, start: InlineFlowCursor()))
        XCTAssertEqual(line.fragments[0].occupiedWidth, 50)
        XCTAssertEqual(line.width, 50)
    }

    func testPrepareInlineFlow_collapsesBoundaryWhitespaceAcrossThreeItems() throws {
        measurer.setWidth("hello", 50)
        measurer.setWidth("world", 50)
        measurer.setWidth("A", 10)
        measurer.setWidth("AA", 20)
        measurer.setWidth(" ", 8)

        let prepared = prepareInlineFlow(
            items: [
                InlineFlowItem(text: "hello ", font: font),
                InlineFlowItem(text: "   ", font: font),
                InlineFlowItem(text: " world", font: font),
            ],
            measurer: measurer
        )

        let line = try XCTUnwrap(layoutNextInlineFlowLine(prepared, maxWidth: 200, start: InlineFlowCursor()))
        XCTAssertEqual(line.fragments.map(\.text), ["hello", "world"])
        XCTAssertEqual(line.fragments[1].gapBefore, 8)
        XCTAssertEqual(line.width, 108)
    }

    func testLayoutNextInlineFlowLine_extraWidthChangesFitDecision() {
        measurer.setWidth("hi", 20)
        measurer.setWidth("pill", 40)
        registerCharacterWidths("pill", width: 10, in: measurer)

        let withoutExtra = prepareInlineFlow(
            items: [
                InlineFlowItem(text: "hi", font: font),
                InlineFlowItem(text: "pill", font: font),
            ],
            measurer: measurer
        )
        let withExtra = prepareInlineFlow(
            items: [
                InlineFlowItem(text: "hi", font: font),
                InlineFlowItem(text: "pill", font: font, extraWidth: 10),
            ],
            measurer: measurer
        )

        XCTAssertEqual(measureInlineFlow(withoutExtra, maxWidth: 65, lineHeight: 20).lineCount, 1)
        XCTAssertEqual(measureInlineFlow(withExtra, maxWidth: 65, lineHeight: 20).lineCount, 2)
    }

    func testLayoutNextInlineFlowLine_continuesWithinSingleItemAcrossLines() throws {
        registerCharacterWidths("hello", width: 10, in: measurer)
        measurer.setWidth("hello", 50)

        let prepared = prepareInlineFlow(
            items: [InlineFlowItem(text: "hello", font: font)],
            measurer: measurer
        )

        let line1 = try XCTUnwrap(layoutNextInlineFlowLine(prepared, maxWidth: 20, start: InlineFlowCursor()))
        let line2 = try XCTUnwrap(layoutNextInlineFlowLine(prepared, maxWidth: 20, start: line1.end))
        let line3 = try XCTUnwrap(layoutNextInlineFlowLine(prepared, maxWidth: 20, start: line2.end))

        XCTAssertEqual(line1.fragments.map(\.text), ["he"])
        XCTAssertEqual(line2.fragments.map(\.text), ["ll"])
        XCTAssertEqual(line3.fragments.map(\.text), ["o"])
        XCTAssertEqual(line1.end, InlineFlowCursor(itemIndex: 0, segmentIndex: 0, graphemeIndex: 2))
        XCTAssertEqual(line2.end, InlineFlowCursor(itemIndex: 0, segmentIndex: 0, graphemeIndex: 4))
        XCTAssertEqual(line3.end, InlineFlowCursor(itemIndex: 1, segmentIndex: 0, graphemeIndex: 0))
    }

    func testLayoutNextInlineFlowLine_returnsExpectedCursorSequenceAcrossFullWalk() {
        measurer.setWidth("hi", 20)
        measurer.setWidth("pill", 40)
        measurer.setWidth("tail", 40)

        let prepared = prepareInlineFlow(
            items: [
                InlineFlowItem(text: "hi", font: font),
                InlineFlowItem(text: "pill", font: font, breakMode: .never),
                InlineFlowItem(text: "tail", font: font, breakMode: .never),
            ],
            measurer: measurer
        )

        var cursor = InlineFlowCursor()
        var endCursors: [InlineFlowCursor] = []

        while let line = layoutNextInlineFlowLine(prepared, maxWidth: 50, start: cursor) {
            endCursors.append(line.end)
            cursor = line.end
        }

        XCTAssertEqual(
            endCursors,
            [
                InlineFlowCursor(itemIndex: 1, segmentIndex: 0, graphemeIndex: 0),
                InlineFlowCursor(itemIndex: 2, segmentIndex: 0, graphemeIndex: 0),
                InlineFlowCursor(itemIndex: 3, segmentIndex: 0, graphemeIndex: 0),
            ]
        )
    }
}

final class BreakModeTests: XCTestCase {

    var measurer: FakeTextMeasurer!
    let font = Font(family: "Sans", size: 16)

    override func setUp() {
        measurer = FakeTextMeasurer()
    }

    func testLayoutNextInlineFlowLine_breakNeverKeepsOversizedItemAtomic() throws {
        registerCharacterWidths("longword", width: 10, in: measurer)
        measurer.setWidth("longword", 80)

        let prepared = prepareInlineFlow(
            items: [InlineFlowItem(text: "longword", font: font, breakMode: .never)],
            measurer: measurer
        )

        let line = try XCTUnwrap(layoutNextInlineFlowLine(prepared, maxWidth: 50, start: InlineFlowCursor()))
        XCTAssertEqual(line.fragments.count, 1)
        XCTAssertEqual(line.fragments[0].text, "longword")
    }

    func testLayoutNextInlineFlowLine_breakNeverMovesAtomicItemToNextLine() throws {
        measurer.setWidth("hi", 20)
        measurer.setWidth("pill", 40)

        let prepared = prepareInlineFlow(
            items: [
                InlineFlowItem(text: "hi", font: font),
                InlineFlowItem(text: "pill", font: font, breakMode: .never),
            ],
            measurer: measurer
        )

        let line1 = try XCTUnwrap(layoutNextInlineFlowLine(prepared, maxWidth: 50, start: InlineFlowCursor()))
        let line2 = try XCTUnwrap(layoutNextInlineFlowLine(prepared, maxWidth: 50, start: line1.end))

        XCTAssertEqual(line1.fragments.map(\.text), ["hi"])
        XCTAssertEqual(line2.fragments.map(\.text), ["pill"])
    }

    func testLayoutNextInlineFlowLine_breakNeverAfterPartialPreviousItem_staysAtomic() throws {
        registerCharacterWidths("hello", width: 10, in: measurer)
        measurer.setWidth("hello", 50)
        measurer.setWidth("pill", 40)

        let prepared = prepareInlineFlow(
            items: [
                InlineFlowItem(text: "hello", font: font),
                InlineFlowItem(text: "pill", font: font, breakMode: .never),
            ],
            measurer: measurer
        )

        let line1 = try XCTUnwrap(layoutNextInlineFlowLine(prepared, maxWidth: 40, start: InlineFlowCursor()))
        let line2 = try XCTUnwrap(layoutNextInlineFlowLine(prepared, maxWidth: 40, start: line1.end))
        let line3 = try XCTUnwrap(layoutNextInlineFlowLine(prepared, maxWidth: 40, start: line2.end))

        XCTAssertEqual(line1.fragments.map(\.text), ["hell"])
        XCTAssertEqual(line2.fragments.map(\.text), ["o"])
        XCTAssertEqual(line3.fragments.map(\.text), ["pill"])
    }
}

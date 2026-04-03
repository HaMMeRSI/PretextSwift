import XCTest
@testable import PretextSwift

final class BidiTests: XCTestCase {

    func testComputeBidi_allLatinReturnsLTRBaseLevelAndNilSegmentLevels() throws {
        let measurer = FakeTextMeasurer()
        measurer.setWidth("hello", 50)

        let prepared = prepareWithSegments("hello", font: Font(family: "Sans", size: 16), measurer: measurer)
        let bidi = try XCTUnwrap(computeBidiForPrepared(prepared))

        XCTAssertEqual(bidi.baseLevel, 0)
        XCTAssertEqual(bidi.types, [.L, .L, .L, .L, .L])
        XCTAssertNil(bidi.segmentLevels)
    }

    func testComputeBidi_allArabicReturnsRTLBaseLevel() throws {
        let measurer = FakeTextMeasurer()
        measurer.setWidth("مرحبا", 50)

        let prepared = prepareWithSegments("مرحبا", font: Font(family: "Sans", size: 16), measurer: measurer)
        let bidi = try XCTUnwrap(computeBidiForPrepared(prepared))

        XCTAssertEqual(bidi.baseLevel, 1)
        XCTAssertEqual(bidi.types, [.AL, .AL, .AL, .AL, .AL])
        XCTAssertEqual(bidi.segmentLevels, [1])
    }

    func testComputeBidi_latinThenArabic_returnsExpectedBaseLevelAndSegmentLevels() throws {
        let measurer = FakeTextMeasurer()
        measurer.setWidth("abc", 24)
        measurer.setWidth("مرحبا", 50)
        measurer.setWidth(" ", 8)

        let prepared = prepareWithSegments("abc مرحبا", font: Font(family: "Sans", size: 16), measurer: measurer)
        let bidi = try XCTUnwrap(computeBidiForPrepared(prepared))

        XCTAssertEqual(prepared.segments, ["abc", " ", "مرحبا"])
        XCTAssertEqual(bidi.baseLevel, 0)
        XCTAssertEqual(bidi.types, [.L, .L, .L, .WS, .AL, .AL, .AL, .AL, .AL])
        XCTAssertEqual(bidi.segmentLevels, [0, 0, 1])
    }

    func testComputeBidi_hebrewWithDigits_returnsExpectedBaseLevelAndSegmentLevels() throws {
        let measurer = FakeTextMeasurer()
        measurer.setWidth("שלום", 40)
        measurer.setWidth("123", 30)
        measurer.setWidth(" ", 8)

        let prepared = prepareWithSegments("שלום 123", font: Font(family: "Sans", size: 16), measurer: measurer)
        let bidi = try XCTUnwrap(computeBidiForPrepared(prepared))

        XCTAssertEqual(prepared.segments, ["שלום", " ", "123"])
        XCTAssertEqual(bidi.baseLevel, 1)
        XCTAssertEqual(bidi.types, [.R, .R, .R, .R, .WS, .EN, .EN, .EN])
        XCTAssertEqual(bidi.segmentLevels, [1, 1, 2])
    }

    func testComputeBidi_mixedPunctuationResolvesNeutralTypesCorrectly() throws {
        let measurer = FakeTextMeasurer()
        measurer.setWidth("١-٢/٣", 50)

        let prepared = prepareWithSegments("١-٢/٣", font: Font(family: "Sans", size: 16), measurer: measurer)
        let bidi = try XCTUnwrap(computeBidiForPrepared(prepared))

        XCTAssertEqual(bidi.baseLevel, 1)
        XCTAssertEqual(bidi.types, [.AL, .ES, .AL, .CS, .AL])
        XCTAssertEqual(bidi.segmentLevels, [1])
    }

    func testComputeBidi_whitespaceBetweenDirectionalRuns_resolvesExpectedSegmentLevels() throws {
        let measurer = FakeTextMeasurer()
        measurer.setWidth("A", 10)
        measurer.setWidth("א", 10)
        measurer.setWidth(" ", 8)

        let prepared = prepareWithSegments("A א", font: Font(family: "Sans", size: 16), measurer: measurer)
        let bidi = try XCTUnwrap(computeBidiForPrepared(prepared))

        XCTAssertEqual(prepared.segments, ["A", " ", "א"])
        XCTAssertEqual(bidi.baseLevel, 0)
        XCTAssertEqual(bidi.types, [.L, .WS, .R])
        XCTAssertEqual(bidi.segmentLevels, [0, 0, 1])
    }

    // MARK: - Bidi → Layout integration

    func testLayout_arabicTextProducesCorrectLineCountAndWidth() {
        let measurer = FakeTextMeasurer()
        let font = Font(family: "Sans", size: 16)
        measurer.setWidth("مرحبا", 50)
        measurer.setWidth("عالم", 40)
        measurer.setWidth(" ", 8)

        let prepared = prepareWithSegments("مرحبا عالم", font: font, measurer: measurer)
        let result = layoutWithLines(prepared, maxWidth: 200, lineHeight: 20)

        XCTAssertEqual(result.lineCount, 1)
        XCTAssertEqual(result.lines[0].width, 98)
    }

    func testLayout_arabicTextWrapsAtWordBoundary() {
        let measurer = FakeTextMeasurer()
        let font = Font(family: "Sans", size: 16)
        measurer.setWidth("مرحبا", 50)
        measurer.setWidth("عالم", 40)
        measurer.setWidth(" ", 8)

        let prepared = prepareWithSegments("مرحبا عالم", font: font, measurer: measurer)
        let result = layoutWithLines(prepared, maxWidth: 60, lineHeight: 20)

        XCTAssertEqual(result.lineCount, 2)
        assertLineTexts(["مرحبا ", "عالم"], from: result)
        XCTAssertEqual(result.lines.map(\.width), [50, 40])
    }

    func testLayout_mixedLTRAndRTLTextLayoutsWithCorrectTotalWidth() {
        let measurer = FakeTextMeasurer()
        let font = Font(family: "Sans", size: 16)
        measurer.setWidth("abc", 24)
        measurer.setWidth("מילה", 40)
        measurer.setWidth(" ", 8)

        let prepared = prepareWithSegments("abc מילה", font: font, measurer: measurer)
        let result = layoutWithLines(prepared, maxWidth: 200, lineHeight: 20)

        XCTAssertEqual(result.lineCount, 1)
        XCTAssertEqual(result.lines[0].width, 72)
    }
}

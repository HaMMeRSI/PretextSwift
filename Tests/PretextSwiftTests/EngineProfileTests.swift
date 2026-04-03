import XCTest
@testable import PretextSwift

final class EngineProfileTests: XCTestCase {

    func testPrepareWithSegments_carryCJKAfterClosingQuoteFalse_splitsAfterQuote() {
        let measurer = FakeTextMeasurer()
        let font = Font(family: "Sans", size: 14)
        let closingQuote = "\u{201D}"

        measurer.setWidth("漢", 16)
        measurer.setWidth("字", 16)
        measurer.setWidth(closingQuote, 8)
        measurer.setWidth("漢\(closingQuote)", 24)

        let prepared = prepareWithSegments(
            "漢\(closingQuote)字",
            font: font,
            measurer: measurer,
            profile: EngineProfile(carryCJKAfterClosingQuote: false)
        )

        XCTAssertEqual(prepared.segments, ["漢\(closingQuote)", "字"])
    }

    func testPrepareWithSegments_carryCJKAfterClosingQuoteTrue_keepsQuoteWithFollowingCJK() {
        let measurer = FakeTextMeasurer()
        let font = Font(family: "Sans", size: 14)
        let closingQuote = "\u{201D}"

        measurer.setWidth("漢", 16)
        measurer.setWidth("字", 16)
        measurer.setWidth(closingQuote, 8)
        measurer.setWidth("漢\(closingQuote)字", 40)

        let prepared = prepareWithSegments(
            "漢\(closingQuote)字",
            font: font,
            measurer: measurer,
            profile: EngineProfile(carryCJKAfterClosingQuote: true)
        )

        XCTAssertEqual(prepared.segments, ["漢\(closingQuote)字"])
    }

    func testLayout_preferEarlySoftHyphenBreakTrue_choosesSoftHyphenBreak() {
        let measurer = FakeTextMeasurer()
        let font = Font(family: "Sans", size: 14)
        registerCharacterWidths("butter", width: 10, in: measurer)
        registerCharacterWidths("fly", width: 10, in: measurer)
        measurer.setWidth("butter", 60)
        measurer.setWidth("fly", 30)
        measurer.setWidth("\u{2010}", 8)

        let prepared = prepareWithSegments(
            "butter\u{00AD}fly",
            font: font,
            measurer: measurer,
            profile: EngineProfile(preferEarlySoftHyphenBreak: true)
        )
        let result = layoutWithLines(prepared, maxWidth: 85, lineHeight: 18)

        assertLineTexts(["butter\u{2010}", "fly"], from: result)
    }

    func testLayout_preferEarlySoftHyphenBreakFalse_choosesLaterBreak() {
        let measurer = FakeTextMeasurer()
        let font = Font(family: "Sans", size: 14)
        registerCharacterWidths("butter", width: 10, in: measurer)
        registerCharacterWidths("fly", width: 10, in: measurer)
        measurer.setWidth("butter", 60)
        measurer.setWidth("fly", 30)
        measurer.setWidth("\u{2010}", 8)

        let prepared = prepareWithSegments(
            "butter\u{00AD}fly",
            font: font,
            measurer: measurer,
            profile: EngineProfile(preferEarlySoftHyphenBreak: false)
        )
        let result = layoutWithLines(prepared, maxWidth: 85, lineHeight: 18)

        assertLineTexts(["butterf", "ly"], from: result)
    }
}

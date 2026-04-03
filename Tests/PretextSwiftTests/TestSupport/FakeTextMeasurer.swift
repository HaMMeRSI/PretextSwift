import XCTest
@testable import PretextSwift

final class FakeTextMeasurer: TextMeasurer, @unchecked Sendable {
    var widths: [String: Double] = [:]
    var defaultWidth: Double = 8.0
    var fallback: ((String, Font) -> Double)?

    func measure(_ text: String, font: Font) -> Double {
        if let width = widths[text] { return width }
        if let fallback { return fallback(text, font) }
        return Double(text.count) * defaultWidth
    }

    func setWidth(_ ch: Character, _ width: Double) {
        widths[String(ch)] = width
    }

    func setWidth(_ text: String, _ width: Double) {
        widths[text] = width
    }
}

func registerCharacterWidths(_ text: String, width: Double, in measurer: FakeTextMeasurer) {
    for character in text {
        measurer.setWidth(character, width)
    }
}

func assertLineTexts(
    _ expected: [String],
    from result: LayoutWithLinesResult,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    XCTAssertEqual(result.lines.map(\.text), expected, file: file, line: line)
}

func assertSegments(
    texts expectedTexts: [String],
    kinds expectedKinds: [SegmentBreakKind],
    starts expectedStarts: [Int],
    from analysis: TextAnalysis,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    XCTAssertEqual(analysis.texts, expectedTexts, file: file, line: line)
    XCTAssertEqual(analysis.kinds, expectedKinds, file: file, line: line)
    XCTAssertEqual(analysis.starts, expectedStarts, file: file, line: line)
}

func assertCursor(
    segmentIndex: Int,
    graphemeIndex: Int,
    equals cursor: LayoutCursor,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    XCTAssertEqual(cursor.segmentIndex, segmentIndex, file: file, line: line)
    XCTAssertEqual(cursor.graphemeIndex, graphemeIndex, file: file, line: line)
}

import XCTest
@testable import PretextSwift

final class MeasurementCacheTests: XCTestCase {

    override func setUp() {
        clearCache()
    }

    func testCachedMeasurement_reusesValueForSameTextAndFont() {
        let font = Font(family: "Sans", size: 14)
        var callCount = 0

        let first = cachedMeasurement("hello", font: font) {
            callCount += 1
            return 40
        }
        let second = cachedMeasurement("hello", font: font) {
            callCount += 1
            return 99
        }

        XCTAssertEqual(first, 40)
        XCTAssertEqual(second, 40)
        XCTAssertEqual(callCount, 1)
        XCTAssertEqual(measurementCacheEntryCount(), 1)
    }

    func testMeasurementCache_separatesEntriesByFontFamilyAndSize() {
        let fontA = Font(family: "Sans", size: 14)
        let fontB = Font(family: "Serif", size: 14)
        let fontC = Font(family: "Sans", size: 18)

        _ = cachedMeasurement("hello", font: fontA) { 40 }
        _ = cachedMeasurement("hello", font: fontB) { 41 }
        _ = cachedMeasurement("hello", font: fontC) { 42 }

        XCTAssertEqual(measurementCacheEntryCount(), 3)
    }

    func testClearCache_removesEntriesCreatedByMultipleFonts() {
        _ = cachedMeasurement("hello", font: Font(family: "Sans", size: 14)) { 40 }
        _ = cachedMeasurement("world", font: Font(family: "Serif", size: 18)) { 55 }
        XCTAssertEqual(measurementCacheEntryCount(), 2)

        clearCache()

        XCTAssertEqual(measurementCacheEntryCount(), 0)
    }

    func testCachedMeasurement_concurrentAccessDoesNotCorrupt() {
        let font = Font(family: "Sans", size: 14)
        let iterations = 200

        DispatchQueue.concurrentPerform(iterations: iterations) { i in
            let text = "word\(i)"
            let width = cachedMeasurement(text, font: font) { Double(i) }
            XCTAssertEqual(width, Double(i))
        }

        // Each unique key should appear exactly once
        XCTAssertEqual(measurementCacheEntryCount(), iterations)

        // Re-read every entry — must return the original value, not a torn write
        DispatchQueue.concurrentPerform(iterations: iterations) { i in
            let text = "word\(i)"
            let width = cachedMeasurement(text, font: font) { -1 }
            XCTAssertEqual(width, Double(i))
        }
    }
}

#if canImport(CoreText)
import CoreText

private func systemHasFont(named name: String) -> Bool {
    let ctFont = CTFontCreateWithName(name as CFString, 16, nil)
    let actualName = CTFontCopyPostScriptName(ctFont) as String
    return actualName.localizedCaseInsensitiveCompare(name) == .orderedSame
}

final class CoreTextMeasurerTests: XCTestCase {

    let font = Font(family: "HelveticaNeue", size: 16)

    override func setUp() {
        clearCache()
    }

    private func skipUnlessFontAvailable() throws {
        try XCTSkipUnless(systemHasFont(named: "HelveticaNeue"), "HelveticaNeue not available on this system")
    }

    func testMeasurementCache_isSharedAcrossCoreTextMeasurerInstances() throws {
        try skipUnlessFontAvailable()
        let measurerA = CoreTextMeasurer()
        let measurerB = CoreTextMeasurer()

        XCTAssertEqual(measurementCacheEntryCount(), 0)

        let widthA = measurerA.measure("hello", font: font)
        let widthB = measurerB.measure("hello", font: font)

        XCTAssertGreaterThan(widthA, 0)
        XCTAssertEqual(widthA, widthB, accuracy: 0.0001)
        XCTAssertEqual(measurementCacheEntryCount(), 1)
    }

    func testClearCache_removesSharedCoreTextEntries() throws {
        try skipUnlessFontAvailable()
        let measurer = CoreTextMeasurer()

        _ = measurer.measure("hello", font: font)
        _ = measurer.measure("world", font: font)
        XCTAssertEqual(measurementCacheEntryCount(), 2)

        clearCache()

        XCTAssertEqual(measurementCacheEntryCount(), 0)
    }
}
#endif

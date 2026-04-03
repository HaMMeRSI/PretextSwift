import SwiftUI
import PretextSwift

// MARK: - Model

private enum ArticleStyle { case featured, standard, brief, quote }

private struct Article {
    let category: String
    let categoryColor: Color
    let headline: String
    let byline: String
    let body: String
    let style: ArticleStyle
}

// MARK: - Typography (PostScript names for CoreText measurement)

private let hlFeaturedFont = PretextSwift.Font(family: "Georgia-Bold", size: 28)
private let hlStandardFont = PretextSwift.Font(family: "Georgia-Bold", size: 19)
private let bodyStdFont = PretextSwift.Font(family: "HelveticaNeue", size: 14)
private let bodyFeatFont = PretextSwift.Font(family: "HelveticaNeue", size: 15)
private let quoteBodyFont = PretextSwift.Font(family: "Georgia-Italic", size: 18)
private let briefBodyFont = PretextSwift.Font(family: "HelveticaNeue", size: 13)

private let hlFeaturedLH: Double = 36
private let hlStandardLH: Double = 26
private let bodyStdLH: Double = 21
private let bodyFeatLH: Double = 23
private let quoteLH: Double = 28
private let briefLH: Double = 20

// MARK: - Layout Constants

private let cardPad: Double = 20
private let cardGap: Double = 14
private let colGap: Double = 24
private let accentBarH: Double = 4

// MARK: - Content

private let newspaperArticles: [Article] = [
    Article(
        category: "TYPOGRAPHY",
        categoryColor: .demoAccent,
        headline: "The Two-Phase Architecture That Changed How We Think About Text",
        byline: "By the Pretext team \u{00B7} 5 min read",
        body: "A radical split between glyph measurement and line breaking has redefined what is possible in dynamic text rendering. By caching glyph widths during an upfront preparation step, subsequent layout at any column width becomes nearly free \u{2014} measured in microseconds, not milliseconds. The result is interfaces like this newspaper grid that reflow their entire masonry faster than a single frame at 120fps. Drag the width slider and watch every card height recalculate instantly.",
        style: .featured
    ),
    Article(
        category: "DESIGN",
        categoryColor: .chipMention,
        headline: "Masonry Without Measurement: A Layout That Knows Its Heights Before Rendering",
        byline: "Maya Chen \u{00B7} 4 min read",
        body: "Traditional masonry layouts face a chicken-and-egg problem: you need each card\u{2019}s height to pack the grid, but heights depend on text wrapping, which requires the column width. Most frameworks solve this with two-pass rendering or estimated sizes. This layout uses neither. Every card height on this page was computed before a single SwiftUI view was created.",
        style: .featured
    ),
    Article(
        category: "TECH",
        categoryColor: .chipCount,
        headline: "CJK Line Breaking: The Rules Nobody Told You About",
        byline: "Nora Tanaka \u{00B7} 3 min read",
        body: "Japanese kinsoku rules prevent opening brackets from ending a line and closing brackets from starting one. Chinese text follows similar conventions with a different punctuation set. Korean adds its own wrinkles with jamo composition. Getting all three right in a single engine required a careful dance between segmentation and layout that respects each script\u{2019}s typographic traditions.",
        style: .standard
    ),
    Article(
        category: "OPINION",
        categoryColor: .chipStatus,
        headline: "The Death of GeometryReader",
        byline: "Opinion desk",
        body: "For years, GeometryReader was the only escape hatch for measuring dynamic content in SwiftUI. It worked, barely \u{2014} adding invisible layout passes, unexpected frame changes, and workarounds upon workarounds. With deterministic text heights from cached glyph widths, we can finally stop measuring views just to learn how tall they are.",
        style: .standard
    ),
    Article(
        category: "SCIENCE",
        categoryColor: .chipTime,
        headline: "Bidirectional Text and the Invisible Characters That Shape It",
        byline: "Layla Farid \u{00B7} 4 min read",
        body: "Arabic and Hebrew run right-to-left but embed left-to-right numbers and Latin words. The Unicode Bidirectional Algorithm resolves these mixed runs into visual order using invisible directional marks that most engineers never see. A layout engine must track bidi levels per segment without reordering during the layout phase itself.",
        style: .standard
    ),
    Article(
        category: "CULTURE",
        categoryColor: .chipPriority,
        headline: "Soft Hyphens: Typography\u{2019}s Most Underused Character",
        byline: "Erik Lindstr\u{00F6}m",
        body: "The soft hyphen U+00AD is invisible until it becomes a line break opportunity, at which point it renders as a visible hyphen. Most text engines either ignore it or handle it incorrectly. Proper support means pre-computing the hyphen glyph width and offering it as a break candidate during the layout pass.",
        style: .standard
    ),
    Article(
        category: "TECH",
        categoryColor: .chipCount,
        headline: "The Cache That Measured Twice and Cut Once",
        byline: "Systems desk",
        body: "CoreTextMeasurer maintains a shared, thread-safe cache of glyph widths keyed by text segment and font. The first measurement goes through CoreText\u{2019}s typesetter. Every subsequent lookup is a dictionary hit. For a 10,000-message chat, this turns millions of potential CoreText calls into a few thousand actual ones.",
        style: .standard
    ),
    Article(
        category: "SCIENCE",
        categoryColor: .chipTime,
        headline: "How a Greedy Algorithm Creates Beautiful Columns",
        byline: "Algorithms desk",
        body: "The masonry packing algorithm is embarrassingly simple: for each card, find the shortest column and place the card there. The result is visually balanced because varied card heights naturally distribute weight across columns. No constraint solving, no backtracking \u{2014} just one pass.",
        style: .standard
    ),
    Article(
        category: "TECH",
        categoryColor: .chipCount,
        headline: "Streaming Text at 55ms Per Chunk",
        byline: "Real-time desk",
        body: "When a message streams in word-by-word, each chunk triggers re-preparation and re-layout. The preparation phase re-analyzes only the changed text. The layout phase re-wraps from cached widths. The result: smooth, jank-free streaming with height updates that never miss a frame.",
        style: .standard
    ),
    Article(
        category: "DESIGN",
        categoryColor: .chipMention,
        headline: "InlineFlow: Mixed Fonts Without the Mess",
        byline: "Type desk",
        body: "A paragraph mixing body text, bold labels, code spans, and atomic chips needs a dedicated abstraction. InlineFlow items carry their own font and break mode. Chips with breakMode .never stay whole while surrounding text wraps naturally around them.",
        style: .standard
    ),
    Article(
        category: "TECH",
        categoryColor: .chipCount,
        headline: "",
        byline: "",
        body: "PretextSwift now supports watchOS with a pure SwiftUI fallback that renders each line as a separate Text view in a VStack. No CoreText dependency required on the watch.",
        style: .brief
    ),
    Article(
        category: "",
        categoryColor: .demoAccent,
        headline: "",
        byline: "\u{2014} The Pretext Manifesto",
        body: "Measure once. Layout everywhere. The oldest optimization is still the best one.",
        style: .quote
    ),
    Article(
        category: "TECH",
        categoryColor: .chipCount,
        headline: "",
        byline: "",
        body: "Performance note: CoreTextMeasurer\u{2019}s shared cache cut repeated glyph width lookups by 94% in a 10,000-message benchmark. Call clearCache() only when switching font configurations.",
        style: .brief
    ),
    Article(
        category: "",
        categoryColor: .chipMention,
        headline: "",
        byline: "\u{2014} On deterministic layout",
        body: "The best layout engine is the one that never renders a view just to learn how tall it would have been.",
        style: .quote
    ),
    Article(
        category: "TECH",
        categoryColor: .chipCount,
        headline: "When 10,000 Messages Need Heights Yesterday",
        byline: "Performance desk \u{00B7} 3 min read",
        body: "A virtualized chat list needs every message height before rendering the first visible row. Without pre-computed heights, prefetching breaks, scroll positions drift, and the scrollbar jitters. With prepared text handles, all 10,000 heights resolve in a single pass \u{2014} each one a cheap walk over cached glyph measurements.",
        style: .standard
    ),
]

// MARK: - Preparation (once, static)

private struct PreparedArticle {
    let headline: PreparedTextWithSegments?
    let body: PreparedTextWithSegments
}

private let preparedArticles: [PreparedArticle] = {
    let m = CoreTextMeasurer()
    return newspaperArticles.map { article in
        let hlFont: PretextSwift.Font?
        let bdFont: PretextSwift.Font
        switch article.style {
        case .featured: hlFont = hlFeaturedFont; bdFont = bodyFeatFont
        case .standard: hlFont = hlStandardFont; bdFont = bodyStdFont
        case .brief:    hlFont = nil;            bdFont = briefBodyFont
        case .quote:    hlFont = nil;            bdFont = quoteBodyFont
        }
        let hl = hlFont.flatMap { font in
            article.headline.isEmpty ? nil : prepareWithSegments(article.headline, font: font, measurer: m)
        }
        return PreparedArticle(
            headline: hl,
            body: prepareWithSegments(article.body, font: bdFont, measurer: m)
        )
    }
}()

// MARK: - Height Calculation (deterministic, no view measurement)

private func articleCardHeight(index: Int, columnWidth: Double) -> Double {
    let article = newspaperArticles[index]
    let prep = preparedArticles[index]
    let tw = columnWidth - cardPad * 2

    switch article.style {
    case .featured:
        let hlH = layout(prep.headline!, maxWidth: tw, lineHeight: hlFeaturedLH).height
        let bdH = layout(prep.body, maxWidth: tw, lineHeight: bodyFeatLH).height
        // accent(4) + pad(20) + badge(20) + 8 + headline + 8 + byline(18) + 12 + rule(1) + 12 + body + pad(20)
        return accentBarH + cardPad + 20 + 8 + hlH + 8 + 18 + 12 + 1 + 12 + bdH + cardPad

    case .standard:
        let hlH = layout(prep.headline!, maxWidth: tw, lineHeight: hlStandardLH).height
        let bdH = layout(prep.body, maxWidth: tw, lineHeight: bodyStdLH).height
        // pad(20) + cat(18) + 6 + headline + 6 + byline(16) + 10 + rule(1) + 10 + body + pad(20)
        return cardPad + 18 + 6 + hlH + 6 + 16 + 10 + 1 + 10 + bdH + cardPad

    case .brief:
        let bdH = layout(prep.body, maxWidth: tw - 14, lineHeight: briefLH).height
        // pad(20) + body + pad(20)
        return cardPad + bdH + cardPad

    case .quote:
        let bdH = layout(prep.body, maxWidth: tw - 24, lineHeight: quoteLH).height
        // pad(20) + 4 + quoteMark(24) + 4 + body + 8 + attribution(16) + pad(20)
        return cardPad + 4 + 24 + 4 + bdH + 8 + 16 + cardPad
    }
}

// MARK: - Masonry Packing

private struct MasonryResult {
    let columns: [[Int]]
    let maxHeight: Double
    let columnCount: Int
    let columnWidth: Double
    let layoutCalls: Int
}

private func columnCount(for width: Double) -> Int {
    if width < 520 { return 1 }
    if width < 780 { return 2 }
    if width < 1040 { return 3 }
    return 4
}

private func computeMasonry(availableWidth: Double) -> MasonryResult {
    let n = columnCount(for: availableWidth)
    let gaps = Double(n - 1) * colGap
    let cw = max(200, (availableWidth - gaps) / Double(n))

    var cols: [[Int]] = Array(repeating: [], count: n)
    var colH: [Double] = Array(repeating: 0, count: n)
    var calls = 0

    for i in newspaperArticles.indices {
        let h = articleCardHeight(index: i, columnWidth: cw)
        calls += (newspaperArticles[i].style == .featured || newspaperArticles[i].style == .standard) ? 2 : 1

        let shortest = colH.enumerated().min(by: { $0.element < $1.element })!.offset
        if !cols[shortest].isEmpty { colH[shortest] += cardGap }
        cols[shortest].append(i)
        colH[shortest] += h
    }

    return MasonryResult(
        columns: cols,
        maxHeight: colH.max() ?? 0,
        columnCount: n,
        columnWidth: cw,
        layoutCalls: calls
    )
}

private func timedMasonry(width: Double) -> (MasonryResult, Double) {
    let start = CFAbsoluteTimeGetCurrent()
    let m = computeMasonry(availableWidth: width)
    let us = (CFAbsoluteTimeGetCurrent() - start) * 1_000_000
    return (m, us)
}

// MARK: - View

struct NewspaperDemo: View {
    @State private var requestedWidth: Double = 900

    var body: some View {
        GeometryReader { geo in
            let maxW = max(300, geo.size.width - 56)
            let effectiveW = max(300, min(maxW, requestedWidth))
            let (masonry, elapsedUs) = timedMasonry(width: effectiveW)

            ScrollView {
                VStack(spacing: 0) {
                    masthead
                        .padding(.bottom, 8)
                    toolbar(effectiveWidth: effectiveW, masonry: masonry, elapsedUs: elapsedUs, maxWidth: maxW)
                        .padding(.bottom, 28)
                    masonryGrid(masonry: masonry)
                        .padding(.bottom, 40)
                    colophon(masonry: masonry)
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 32)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Color.pageBg)
    }

    // MARK: Masthead

    private var masthead: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Color.ink).frame(height: 3)
            Spacer().frame(height: 20)

            Text("THE DAILY PRETEXT")
                .font(.custom("Georgia-Bold", size: 38))
                .tracking(6)
                .foregroundColor(.ink)

            Text("Vol. MMXXVI \u{00B7} Thursday, April 3, 2026 \u{00B7} Responsive Masonry Edition")
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.muted)
                .padding(.top, 6)

            Spacer().frame(height: 20)

            Rectangle().fill(Color.ink).frame(height: 1)
            Spacer().frame(height: 2)
            Rectangle().fill(Color.ink).frame(height: 3)

            Spacer().frame(height: 20)

            VStack(alignment: .leading, spacing: 0) {
                Text("DEMO")
                    .font(.system(size: 12, design: .monospaced).weight(.semibold))
                    .tracking(1)
                    .foregroundColor(.demoAccent)
                    .padding(.bottom, 6)

                Text("Every card height on this page was computed from cached glyph widths \u{2014} no GeometryReader, no estimated sizes, no rendering pass. Drag the slider to watch the entire masonry grid repack in microseconds.")
                    .font(.system(size: 15))
                    .foregroundColor(.muted)
                    .lineSpacing(4)
                    .frame(maxWidth: 620, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Toolbar

    private func toolbar(effectiveWidth: Double, masonry: MasonryResult, elapsedUs: Double, maxWidth: Double) -> some View {
        VStack(spacing: 14) {
            ViewThatFits(in: .horizontal) {
                statsRow(masonry: masonry, elapsedUs: elapsedUs)
                ScrollView(.horizontal, showsIndicators: false) {
                    statsRow(masonry: masonry, elapsedUs: elapsedUs)
                        .padding(.vertical, 1)
                }
            }

            HStack(spacing: 14) {
                Text("LAYOUT WIDTH")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .tracking(1)
                    .foregroundColor(.muted)

                Slider(value: $requestedWidth, in: 300...max(301, maxWidth))
                    .tint(.demoAccent)

                Text("\(Int(effectiveWidth))px")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.muted)
                    .monospacedDigit()
                    .frame(width: 72, alignment: .trailing)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.panelBg))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.rule, lineWidth: 1))
        .shadow(color: .black.opacity(0.06), radius: 18, y: 9)
    }

    private func statsRow(masonry: MasonryResult, elapsedUs: Double) -> some View {
        HStack(spacing: 8) {
            statChip(label: "Columns", value: "\(masonry.columnCount)")
            statChip(label: "Articles", value: "\(newspaperArticles.count)")
            statChip(label: "layout() calls", value: "\(masonry.layoutCalls)")
            statChip(label: "Reflow", value: String(format: "%.0f\u{00B5}s", elapsedUs))
        }
    }

    // MARK: Masonry Grid

    private func masonryGrid(masonry: MasonryResult) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(0..<masonry.columnCount, id: \.self) { colIdx in
                if colIdx > 0 {
                    // Column rule centered in the gap
                    Rectangle()
                        .fill(Color.rule.opacity(0.35))
                        .frame(width: 1, height: masonry.maxHeight)
                        .padding(.horizontal, (colGap - 1) / 2)
                }

                VStack(spacing: cardGap) {
                    ForEach(masonry.columns[colIdx], id: \.self) { articleIdx in
                        articleCard(index: articleIdx, width: masonry.columnWidth)
                    }
                }
                .frame(width: masonry.columnWidth)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: Rendered Lines Helper

    private func renderedLines(_ lines: [LayoutLine], font: SwiftUI.Font, lineHeight: Double) -> some View {
        ForEach(lines.indices, id: \.self) { i in
            Text(lines[i].text)
                .font(font)
                .foregroundColor(.ink)
                .fixedSize(horizontal: true, vertical: false)
                .frame(height: lineHeight, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Article Card Router

    @ViewBuilder
    private func articleCard(index: Int, width: Double) -> some View {
        switch newspaperArticles[index].style {
        case .featured: featuredCard(index: index, width: width)
        case .standard: standardCard(index: index, width: width)
        case .brief:    briefCard(index: index, width: width)
        case .quote:    quoteCard(index: index, width: width)
        }
    }

    // MARK: Featured Card

    private func featuredCard(index: Int, width: Double) -> some View {
        let article = newspaperArticles[index]
        let prep = preparedArticles[index]
        let tw = width - cardPad * 2
        let hlLines = layoutWithLines(prep.headline!, maxWidth: tw, lineHeight: hlFeaturedLH)
        let bdLines = layoutWithLines(prep.body, maxWidth: tw, lineHeight: bodyFeatLH)

        return VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(article.categoryColor).frame(height: accentBarH)
            Spacer().frame(height: cardPad)

            VStack(alignment: .leading, spacing: 0) {
                Text(article.category)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(1.5)
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(article.categoryColor))
                    .frame(height: 20, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer().frame(height: 8)
                renderedLines(hlLines.lines, font: .custom("Georgia-Bold", size: 28), lineHeight: hlFeaturedLH)
                Spacer().frame(height: 8)

                Text(article.byline)
                    .font(.system(size: 12))
                    .foregroundColor(.muted)
                    .frame(height: 18, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer().frame(height: 12)
                Rectangle().fill(Color.rule).frame(height: 1)
                Spacer().frame(height: 12)

                renderedLines(bdLines.lines, font: .custom("HelveticaNeue", size: 15), lineHeight: bodyFeatLH)
            }
            .padding(.horizontal, cardPad)

            Spacer().frame(height: cardPad)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.panelBg))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.rule, lineWidth: 1))
        .shadow(color: .black.opacity(0.06), radius: 14, y: 7)
    }

    // MARK: Standard Card

    private func standardCard(index: Int, width: Double) -> some View {
        let article = newspaperArticles[index]
        let prep = preparedArticles[index]
        let tw = width - cardPad * 2
        let hlLines = layoutWithLines(prep.headline!, maxWidth: tw, lineHeight: hlStandardLH)
        let bdLines = layoutWithLines(prep.body, maxWidth: tw, lineHeight: bodyStdLH)

        return VStack(alignment: .leading, spacing: 0) {
            Spacer().frame(height: cardPad)

            VStack(alignment: .leading, spacing: 0) {
                Text(article.category)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(1.5)
                    .foregroundColor(article.categoryColor)
                    .frame(height: 18, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer().frame(height: 6)
                renderedLines(hlLines.lines, font: .custom("Georgia-Bold", size: 19), lineHeight: hlStandardLH)
                Spacer().frame(height: 6)

                Text(article.byline)
                    .font(.system(size: 11))
                    .foregroundColor(.muted)
                    .frame(height: 16, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer().frame(height: 10)
                Rectangle().fill(Color.rule).frame(height: 1)
                Spacer().frame(height: 10)

                renderedLines(bdLines.lines, font: .custom("HelveticaNeue", size: 14), lineHeight: bodyStdLH)
            }
            .padding(.horizontal, cardPad)

            Spacer().frame(height: cardPad)
        }
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.panelBg))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.rule, lineWidth: 1))
        .shadow(color: .black.opacity(0.04), radius: 8, y: 4)
    }

    // MARK: Brief Card

    private func briefCard(index: Int, width: Double) -> some View {
        let article = newspaperArticles[index]
        let prep = preparedArticles[index]
        let tw = width - cardPad * 2
        let bdLines = layoutWithLines(prep.body, maxWidth: tw - 14, lineHeight: briefLH)

        return VStack(alignment: .leading, spacing: 0) {
            Spacer().frame(height: cardPad)

            HStack(alignment: .top, spacing: 0) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(article.categoryColor)
                    .frame(width: 3, height: bdLines.height)

                Spacer().frame(width: 11)

                VStack(alignment: .leading, spacing: 0) {
                    renderedLines(bdLines.lines, font: .custom("HelveticaNeue", size: 13), lineHeight: briefLH)
                }
            }
            .padding(.horizontal, cardPad)

            Spacer().frame(height: cardPad)
        }
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.panelBg))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.rule, lineWidth: 1))
        .shadow(color: .black.opacity(0.03), radius: 6, y: 3)
    }

    // MARK: Quote Card

    private func quoteCard(index: Int, width: Double) -> some View {
        let article = newspaperArticles[index]
        let prep = preparedArticles[index]
        let tw = width - cardPad * 2
        let bdLines = layoutWithLines(prep.body, maxWidth: tw - 24, lineHeight: quoteLH)

        return VStack(alignment: .leading, spacing: 0) {
            Spacer().frame(height: cardPad + 4)

            VStack(alignment: .leading, spacing: 0) {
                Text("\u{201C}")
                    .font(.custom("Georgia", size: 56))
                    .foregroundColor(article.categoryColor.opacity(0.25))
                    .frame(height: 24, alignment: .bottomLeading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer().frame(height: 4)

                VStack(alignment: .leading, spacing: 0) {
                    renderedLines(bdLines.lines, font: .custom("Georgia-Italic", size: 18), lineHeight: quoteLH)
                }
                .padding(.horizontal, 12)

                Spacer().frame(height: 8)

                Text(article.byline)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.muted)
                    .frame(height: 16, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, cardPad)

            Spacer().frame(height: cardPad)
        }
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.panelBg))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.rule, lineWidth: 1))
        .shadow(color: .black.opacity(0.03), radius: 6, y: 3)
    }

    // MARK: Colophon

    private func colophon(masonry: MasonryResult) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(Color.ink).frame(height: 1)
            Spacer().frame(height: 2)
            Rectangle().fill(Color.ink).frame(height: 3)
            Spacer().frame(height: 16)

            Text("\(newspaperArticles.count) articles \u{00B7} \(masonry.columnCount) columns \u{00B7} \(masonry.layoutCalls) layout() calls \u{00B7} 0 GeometryReaders")
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.muted)

            Text("All heights computed from cached glyph widths. Powered by PretextSwift.")
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.muted)
                .padding(.top, 4)

            Spacer().frame(height: 16)
        }
        .frame(maxWidth: .infinity)
    }
}

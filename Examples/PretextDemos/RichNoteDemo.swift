import SwiftUI
import PretextSwift

// MARK: - Model Types

private enum TextStyleName { case body, link, code }
private enum ChipTone { case mention, status, priority, time, count }

private enum RichInlineSpec {
    case text(String, TextStyleName)
    case chip(String, ChipTone)
}

// MARK: - Measurement Fonts (PostScript names for CoreText)

private let bodyPTFont   = PretextSwift.Font(family: "HelveticaNeue-Medium", size: 17)
private let linkPTFont   = PretextSwift.Font(family: "HelveticaNeue-Bold", size: 17)
private let codePTFont   = PretextSwift.Font(family: "Menlo-Bold", size: 14)
private let chipPTFont   = PretextSwift.Font(family: "HelveticaNeue-Bold", size: 12)

private let richLineHeight: Double = 34
private let chipChromeWidth: Double = 22   // padding(10*2) + border(1*2)
private let codeChromeWidth: Double = 14   // padding(7*2)
private let noteShellChrome: Double = 40   // card padding (20*2)

// MARK: - Demo Content

private let defaultSpecs: [RichInlineSpec] = [
    .text("Ship ", .body),
    .chip("@maya", .mention),
    .text("\u{2019}s ", .body),
    .text("rich-note", .code),
    .text(" card once ", .body),
    .text("pre-wrap", .code),
    .text(" lands. Status ", .body),
    .chip("blocked", .status),
    .text(" by ", .body),
    .text("vertical text", .link),
    .text(" research, but \u{5317}\u{4EAC} copy and Arabic QA are both green \u{2705}. Keep ", .body),
    .chip("\u{062C}\u{0627}\u{0647}\u{0632}", .status),
    .text(" for ", .body),
    .text("Cmd+K", .code),
    .text(" docs; the review bundle now includes \u{4E2D}\u{6587} labels, \u{0639}\u{0631}\u{0628}\u{064A} fallback, and one more launch pass \u{1F680} for ", .body),
    .chip("Fri 2:30 PM", .time),
    .text(". Keep ", .body),
    .text("layoutNextLine()", .code),
    .text(" public, tag this ", .body),
    .chip("P1", .priority),
    .text(", keep ", .body),
    .chip("3 reviewers", .count),
    .text(", and route feedback to ", .body),
    .text("design sync", .link),
    .text(".", .body),
]

// MARK: - Prepare (once)

private let preparedFlow: PreparedInlineFlow = {
    let measurer = CoreTextMeasurer()
    let items = defaultSpecs.map { spec -> InlineFlowItem in
        switch spec {
        case .text(let text, let style):
            let (font, extra) = ptFontAndExtra(for: style)
            return InlineFlowItem(text: text, font: font, extraWidth: extra)
        case .chip(let label, _):
            return InlineFlowItem(text: label, font: chipPTFont, breakMode: .never, extraWidth: chipChromeWidth)
        }
    }
    return prepareInlineFlow(items: items, measurer: measurer)
}()

private func ptFontAndExtra(for style: TextStyleName) -> (PretextSwift.Font, Double) {
    switch style {
    case .body: return (bodyPTFont, 0)
    case .link: return (linkPTFont, 0)
    case .code: return (codePTFont, codeChromeWidth)
    }
}

// MARK: - Layout (per-width)

private struct RichFragment: Identifiable {
    let id: Int
    let specIndex: Int
    let text: String
    let leadingGap: Double
}

private struct RichLine: Identifiable {
    let id: Int
    let fragments: [RichFragment]
}

private func layoutRichLines(maxWidth: Double) -> [RichLine] {
    var lines: [RichLine] = []
    _ = walkInlineFlowLines(preparedFlow, maxWidth: maxWidth) { line in
        if !line.fragments.isEmpty {
            let frags = line.fragments.enumerated().map { i, f in
                RichFragment(id: i, specIndex: f.itemIndex, text: f.text, leadingGap: f.gapBefore)
            }
            lines.append(RichLine(id: lines.count, fragments: frags))
        }
    }
    return lines
}

// MARK: - View

struct RichNoteDemo: View {
    @State private var requestedWidth: Double = 400

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    header.padding(.bottom, 20)
                    toolbar(viewportWidth: geo.size.width).padding(.bottom, 24)
                    noteCard(viewportWidth: geo.size.width)
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 32)
                .frame(maxWidth: 940)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Color.pageBg)
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("DEMO")
                .font(.system(size: 12, design: .monospaced).weight(.semibold))
                .tracking(1)
                .foregroundColor(.demoAccent)
                .padding(.bottom, 8)

            Text("Rich Text")
                .font(.custom("Georgia", size: 34).weight(.bold))
                .foregroundColor(.ink)

            Text("Rich text rendered as text runs, links, code spans, and atomic chips. Adjust the width to watch the chips stay whole while surrounding text wraps naturally.")
                .font(.system(size: 15))
                .foregroundColor(.muted)
                .lineSpacing(4)
                .padding(.top, 10)
                .frame(maxWidth: 500, alignment: .leading)
        }
        .frame(maxWidth: 720, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: Toolbar

    private func toolbar(viewportWidth: Double) -> some View {
        let maxW = maxBodyWidth(for: viewportWidth)
        return HStack(spacing: 14) {
            Text("TEXT WIDTH")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .tracking(1)
                .foregroundColor(.muted)

            Slider(value: $requestedWidth, in: 260...maxW)
                .tint(.demoAccent)

            Text("\(Int(clampedWidth(maxBodyWidth: maxW)))px")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.muted)
                .monospacedDigit()
                .frame(width: 52, alignment: .trailing)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.panelBg))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.rule, lineWidth: 1))
        .shadow(color: .black.opacity(0.06), radius: 18, y: 9)
        .frame(maxWidth: 720)
        .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: Note Card

    private func noteCard(viewportWidth: Double) -> some View {
        let maxW = maxBodyWidth(for: viewportWidth)
        let bodyW = clampedWidth(maxBodyWidth: maxW)
        let lines = layoutRichLines(maxWidth: bodyW)
        let bodyHeight = max(24, Double(lines.count) * richLineHeight)
        let noteWidth = bodyW + noteShellChrome

        return VStack(alignment: .leading, spacing: 0) {
            ForEach(lines) { line in
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    ForEach(line.fragments) { frag in
                        fragmentView(frag)
                    }
                    Spacer(minLength: 0)
                }
                .frame(height: richLineHeight)
            }
        }
        .frame(width: bodyW, height: bodyHeight, alignment: .topLeading)
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 20).fill(Color.panelBg))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.rule, lineWidth: 1))
        .shadow(color: .black.opacity(0.06), radius: 18, y: 9)
        .frame(width: noteWidth)
        .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: Fragment Rendering

    @ViewBuilder
    private func fragmentView(_ frag: RichFragment) -> some View {
        let spec = defaultSpecs[frag.specIndex]
        Group {
            switch spec {
            case .text(_, let style): styledText(frag.text, style: style)
            case .chip(_, let tone): chipView(frag.text, tone: tone)
            }
        }
        .padding(.leading, frag.leadingGap)
    }

    @ViewBuilder
    private func styledText(_ text: String, style: TextStyleName) -> some View {
        switch style {
        case .body:
            Text(text)
                .font(.custom("HelveticaNeue-Medium", size: 17))
                .foregroundColor(.ink)
        case .link:
            Text(text)
                .font(.custom("HelveticaNeue-Bold", size: 17))
                .foregroundColor(.demoAccent)
                .underline(true, color: .demoAccent.opacity(0.5))
        case .code:
            Text(text)
                .font(.custom("Menlo-Bold", size: 14))
                .foregroundColor(.ink)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 9).fill(Color.ink.opacity(0.08)))
        }
    }

    private func chipView(_ text: String, tone: ChipTone) -> some View {
        let (fg, bg, border) = chipColors(for: tone)
        return Text(text)
            .font(.custom("HelveticaNeue-Bold", size: 12))
            .foregroundColor(fg)
            .padding(.horizontal, 10)
            .frame(minHeight: 24)
            .background(Capsule().fill(bg))
            .overlay(Capsule().stroke(border, lineWidth: 1))
    }

    // MARK: Helpers

    private func maxBodyWidth(for viewportWidth: Double) -> Double {
        max(260, min(760, viewportWidth - 56 - noteShellChrome))
    }

    private func clampedWidth(maxBodyWidth: Double) -> Double {
        max(260, min(maxBodyWidth, requestedWidth))
    }

    private func chipColors(for tone: ChipTone) -> (Color, Color, Color) {
        switch tone {
        case .mention:  return (.chipMention,  .chipMention.opacity(0.12),  .chipMention.opacity(0.12))
        case .status:   return (.chipStatus,   .chipStatus.opacity(0.12),   .chipStatus.opacity(0.14))
        case .priority: return (.chipPriority, .chipPriority.opacity(0.10), .chipPriority.opacity(0.14))
        case .time:     return (.chipTime,     .chipTime.opacity(0.11),     .chipTime.opacity(0.14))
        case .count:    return (.chipCount,    .chipCount.opacity(0.10),    .chipCount.opacity(0.13))
        }
    }
}

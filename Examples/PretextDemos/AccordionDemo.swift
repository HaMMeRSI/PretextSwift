import SwiftUI
import PretextSwift

// MARK: - Model

private struct AccordionItem: Identifiable {
    let id: String
    let title: String
    let text: String
}

private let accordionItems: [AccordionItem] = [
    AccordionItem(
        id: "shipping",
        title: "Section 1",
        text: "Mina cut the release note to three crisp lines, then realized the support caveat still needed one more sentence before it could ship without surprises."
    ),
    AccordionItem(
        id: "ops",
        title: "Section 2",
        text: "The handoff doc now reads like a proper morning checklist instead of a diary entry. Restart the worker, verify the queue drains, and only then mark the incident quiet. If the backlog grows again, page the same owner instead of opening a new thread."
    ),
    AccordionItem(
        id: "research",
        title: "Section 3",
        text: "We learned the hard way that a giant native scroll range can dominate everything else. The bug looked like DOM churn, then like pooling, then like rendering pressure, until the repros were stripped down enough to show the real limit. That changed the fix completely: simplify the DOM, keep virtualization honest, and stop hiding the worst-case path behind caches that only make the common frame look cheaper."
    ),
    AccordionItem(
        id: "mixed",
        title: "Section 4",
        text: "AGI \u{6625}\u{5929}\u{5230}\u{4E86}. \u{0628}\u{062F}\u{0623}\u{062A} \u{0627}\u{0644}\u{0631}\u{062D}\u{0644}\u{0629} \u{1F680} and the long URL is https://example.com/reports/q3?lang=ar&mode=full. Nora wrote \u{201C}please keep 10\u{202F}000 rows visible,\u{201D} Mina replied \u{201C}trans\u{00AD}atlantic labels are still weird.\u{201D}"
    ),
]

private let accordionPTFont = PretextSwift.Font(family: "HelveticaNeue", size: 16)
private let accordionLineHeight: Double = 26

// MARK: - Precomputed prepared texts (measure once, re-layout on width change)

private let preparedItems: [PreparedTextWithSegments] = {
    let m = CoreTextMeasurer()
    return accordionItems.map { item in
        prepareWithSegments(item.text, font: accordionPTFont, measurer: m)
    }
}()

// MARK: - View

struct AccordionDemo: View {
    @State private var openItemId: String? = "shipping"

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    header.padding(.bottom, 20)
                    accordionStack(viewportWidth: geo.size.width)
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 32)
                .frame(maxWidth: 780)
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

            Text("Finally sane accordion")
                .font(.custom("Georgia", size: 30).weight(.bold))
                .foregroundColor(.ink)

            Text("The section heights have been calculated without measuring the view and without layout hacks.")
                .font(.system(size: 15))
                .foregroundColor(.muted)
                .lineSpacing(4)
                .padding(.top, 10)
                .frame(maxWidth: 450, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Accordion Stack

    private func accordionStack(viewportWidth: Double) -> some View {
        let cardWidth = min(780.0, viewportWidth - 56)
        let textWidth = cardWidth - 40 // 20px inner padding each side

        return VStack(spacing: 0) {
            ForEach(Array(accordionItems.enumerated()), id: \.element.id) { index, item in
                if index > 0 {
                    Rectangle()
                        .fill(Color.rule)
                        .frame(height: 1)
                }
                let metrics = layout(preparedItems[index], maxWidth: textWidth, lineHeight: accordionLineHeight)
                accordionRow(
                    item: item,
                    index: index,
                    metrics: metrics,
                    textWidth: textWidth
                )
            }
        }
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.panelBg))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.rule, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    // MARK: Row

    private func accordionRow(item: AccordionItem, index: Int, metrics: LayoutResult, textWidth: Double) -> some View {
        let isExpanded = openItemId == item.id
        let panelHeight = metrics.height + 18

        return VStack(spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    openItemId = openItemId == item.id ? nil : item.id
                }
            } label: {
                HStack(spacing: 14) {
                    Text(item.title)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.ink)

                    Spacer()

                    Text("Measurement: \(metrics.lineCount) lines \u{00B7} \(Int(metrics.height))px")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(.muted)

                    Triangle()
                        .fill(Color.demoAccent)
                        .frame(width: 7, height: 10)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 18)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            pretextRenderedBody(itemIndex: index, textWidth: textWidth)
                .padding(.horizontal, 20)
                .padding(.bottom, 18)
                .frame(height: isExpanded ? panelHeight : 0, alignment: .top)
                .clipped()
        }
    }

    // MARK: Text Body (rendered line-by-line from Pretext layout)

    @ViewBuilder
    private func pretextRenderedBody(itemIndex: Int, textWidth: Double) -> some View {
        let result = layoutWithLines(preparedItems[itemIndex], maxWidth: textWidth, lineHeight: accordionLineHeight)

        VStack(alignment: .leading, spacing: 0) {
            ForEach(result.lines.indices, id: \.self) { i in
                Text(result.lines[i].text)
                    .font(.custom("HelveticaNeue", size: 16))
                    .foregroundColor(.ink)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(height: accordionLineHeight, alignment: .leading)
            }
        }
    }
}

// MARK: - Triangle Shape (play-button chevron)

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.closeSubpath()
        }
    }
}

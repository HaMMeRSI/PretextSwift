import SwiftUI
import PretextSwift

// MARK: - Word Particle

private struct WordParticle: Identifiable {
    let id: Int
    let text: String
    let homeX: Double
    let homeY: Double
    let burstX: Double
    let burstY: Double
    let burstRotation: Double
}

private struct ParticleFragment {
    let text: String
    let x: Double
    let width: Double
}

// MARK: - Constants

private let explosionPTFont = PretextSwift.Font(family: "Georgia-Bold", size: 22)
private let explosionLineHeight: Double = 34
private let explosionMeasurer = CoreTextMeasurer()

private let sampleTexts: [String] = [
    "The text you are reading was measured once, segmented into words, and positioned by a deterministic layout engine. Every word knows its exact home. Tap to shatter them into particles \u{2014} then watch the same cached measurements guide each fragment back to its rightful place. No view measurement. No geometry reader. Just math.",
    "\u{6625}\u{5929}\u{5230}\u{4E86}\u{3002}\u{5317}\u{4EAC}\u{7684}\u{6A31}\u{82B1}\u{5F00}\u{5F97}\u{5F88}\u{7F8E}\u{3002}This sentence mixes English with \u{4E2D}\u{6587} and keeps every glyph precisely placed. \u{062C}\u{0627}\u{0647}\u{0632} for the explosion? Each script \u{2014} Latin, CJK, Arabic \u{2014} lands back in its measured position because the layout engine already knew the width of every segment.",
    "Pretext splits text into two phases: prepare is expensive but happens once; layout is near-free and repeats at any width. This lets you animate hundreds of words without a single re-measurement. The particles you see flying are not SwiftUI Text views re-measuring \u{2014} they are positioned purely from cached glyph widths.",
]

private let preparedSampleTexts: [PreparedTextWithSegments] = sampleTexts.map {
    prepareWithSegments($0, font: explosionPTFont, measurer: explosionMeasurer)
}

// MARK: - Build particles from layout

private func buildParticles(prepared: PreparedTextWithSegments, width: Double) -> [WordParticle] {
    let result = layoutWithLines(prepared, maxWidth: width, lineHeight: explosionLineHeight)
    var words: [WordParticle] = []
    let centerY = result.height / 2.0

    for (lineIdx, line) in result.lines.enumerated() {
        let y = Double(lineIdx) * explosionLineHeight
        for fragment in particleFragments(for: line, in: prepared) {
            let cx = fragment.x + fragment.width / 2.0 - width / 2.0
            let cy = y + explosionLineHeight / 2.0 - centerY
            let dist = max(1, sqrt(cx * cx + cy * cy))
            let spread = Double.random(in: 180...420)

            words.append(WordParticle(
                id: words.count,
                text: fragment.text,
                homeX: fragment.x,
                homeY: y,
                burstX: (cx / dist) * spread + .random(in: -80...80),
                burstY: (cy / dist) * spread + .random(in: -80...80),
                burstRotation: .random(in: -240...240)
            ))
        }
    }

    return words
}

private func particleFragments(for line: LayoutLine, in prepared: PreparedTextWithSegments) -> [ParticleFragment] {
    let upperBound = min(
        prepared.segments.count,
        line.end.graphemeIndex > 0 ? line.end.segmentIndex + 1 : line.end.segmentIndex
    )

    guard line.start.segmentIndex < upperBound else { return [] }

    var fragments: [ParticleFragment] = []
    var x: Double = 0

    for segmentIndex in line.start.segmentIndex ..< upperBound {
        let graphemeRange = visibleGraphemeRange(for: segmentIndex, in: line, prepared: prepared)
        let slice = segmentSlice(segmentIndex: segmentIndex, graphemeRange: graphemeRange, in: prepared)
        let trimmed = slice.text.trimmingCharacters(in: .whitespaces)

        if !trimmed.isEmpty {
            fragments.append(ParticleFragment(text: trimmed, x: x, width: slice.width))
        }

        x += slice.width
    }

    return fragments
}

private func visibleGraphemeRange(for segmentIndex: Int, in line: LayoutLine, prepared: PreparedTextWithSegments) -> Range<Int> {
    let lowerBound = segmentIndex == line.start.segmentIndex ? line.start.graphemeIndex : 0
    let upperBound: Int
    if segmentIndex == line.end.segmentIndex, line.end.graphemeIndex > 0 {
        upperBound = line.end.graphemeIndex
    } else {
        upperBound = graphemeCount(for: segmentIndex, in: prepared)
    }
    return lowerBound ..< upperBound
}

private func segmentSlice(segmentIndex: Int, graphemeRange: Range<Int>, in prepared: PreparedTextWithSegments) -> (text: String, width: Double) {
    let segment = prepared.segments[segmentIndex]
    let graphemeCount = graphemeCount(for: segmentIndex, in: prepared)
    guard graphemeRange.lowerBound > 0 || graphemeRange.upperBound < graphemeCount else {
        return (segment, prepared.widths[segmentIndex])
    }

    let gs = graphemes(of: segment)
    let width = partialSegmentWidth(segmentIndex: segmentIndex, graphemeRange: graphemeRange, in: prepared)
    return (gs[graphemeRange].joined(), width)
}

private func partialSegmentWidth(segmentIndex: Int, graphemeRange: Range<Int>, in prepared: PreparedTextWithSegments) -> Double {
    if let prefixWidths = prepared.breakablePrefixWidths[segmentIndex] {
        let endWidth = prefixWidths[graphemeRange.upperBound - 1]
        let startWidth = graphemeRange.lowerBound > 0 ? prefixWidths[graphemeRange.lowerBound - 1] : 0
        return endWidth - startWidth
    }

    if let graphemeWidths = prepared.breakableWidths[segmentIndex] {
        return graphemeWidths[graphemeRange].reduce(0, +)
    }

    return prepared.widths[segmentIndex]
}

private func graphemeCount(for segmentIndex: Int, in prepared: PreparedTextWithSegments) -> Int {
    prepared.breakableWidths[segmentIndex]?.count ?? graphemes(of: prepared.segments[segmentIndex]).count
}

// MARK: - View

struct TextExplosionDemo: View {
    @State private var textIndex = 0
    @State private var particles: [WordParticle] = []
    @State private var exploded = false
    @State private var requestedWidth: Double = 480

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    header.padding(.bottom, 20)
                    toolbar(viewportWidth: geo.size.width).padding(.bottom, 24)
                    explosionCanvas(viewportWidth: geo.size.width)
                        .padding(.bottom, 24)
                    controls(viewportWidth: geo.size.width)
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 32)
            .frame(maxWidth: 940)
            .frame(maxWidth: .infinity)
        }
        .onChange(of: geo.size.width) { newWidth in
            rebuildParticles(for: newWidth)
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

            Text("Text Particle Explosion")
                .font(.custom("Georgia", size: 30).weight(.bold))
                .foregroundColor(.ink)

            Text("Every word knows its exact pixel position from cached measurements. Tap to shatter the paragraph into particles, then watch them reassemble \u{2014} no re-measurement needed.")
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
        .onChange(of: requestedWidth) { _ in
            rebuildParticles(for: viewportWidth)
        }
    }

    // MARK: Canvas

    private func explosionCanvas(viewportWidth: Double) -> some View {
        let maxW = maxBodyWidth(for: viewportWidth)
        let bodyW = clampedWidth(maxBodyWidth: maxW)
        let lineCount = particles.isEmpty ? 8 : Int((particles.last?.homeY ?? 0) / explosionLineHeight) + 1
        let canvasHeight = Double(lineCount) * explosionLineHeight + 120

        return ZStack(alignment: .topLeading) {
            ForEach(particles) { p in
                Text(p.text)
                    .font(.custom("Georgia-Bold", size: 22))
                    .foregroundColor(particleColor(for: p))
                    .fixedSize()
                    .offset(
                        x: exploded ? p.homeX + p.burstX : p.homeX,
                        y: (exploded ? p.homeY + p.burstY : p.homeY) + 60
                    )
                    .rotationEffect(.degrees(exploded ? p.burstRotation : 0))
                    .opacity(exploded ? 0.85 : 1.0)
                    .scaleEffect(exploded ? 0.7 : 1.0)
            }

            if !exploded {
                VStack(spacing: 6) {
                    Image(systemName: "hand.tap")
                        .font(.system(size: 20))
                    Text("Tap to explode")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundColor(.muted.opacity(0.5))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 8)
            }
        }
        .frame(width: bodyW, height: canvasHeight)
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 20).fill(Color.panelBg))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.rule, lineWidth: 1))
        .shadow(color: .black.opacity(0.06), radius: 18, y: 9)
        .contentShape(Rectangle())
        .onTapGesture {
            if exploded {
                withAnimation(.spring(response: 0.7, dampingFraction: 0.65)) {
                    exploded = false
                }
            } else {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) {
                    exploded = true
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .onAppear {
            rebuildParticles(for: viewportWidth)
        }
    }

    // MARK: Controls

    private func controls(viewportWidth: Double) -> some View {
        return HStack(spacing: 16) {
            Button {
                textIndex += 1
                rebuildParticles(for: viewportWidth)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                    Text("Next paragraph")
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.panelBg)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(Capsule().fill(Color.demoAccent))
            }
            .buttonStyle(.plain)

            Text("\(particles.count) particles")
                .font(.system(size: 13, design: .monospaced))
                .foregroundColor(.muted)
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: Helpers

    private var currentPreparedText: PreparedTextWithSegments {
        preparedSampleTexts[textIndex % preparedSampleTexts.count]
    }

    private func rebuildParticles(for viewportWidth: Double) {
        rebuildParticles(width: clampedWidth(maxBodyWidth: maxBodyWidth(for: viewportWidth)))
    }

    private func rebuildParticles(width: Double) {
        particles = buildParticles(prepared: currentPreparedText, width: width)
        exploded = false
    }

    private func maxBodyWidth(for viewportWidth: Double) -> Double {
        max(260, min(760, viewportWidth - 96))
    }

    private func clampedWidth(maxBodyWidth: Double) -> Double {
        max(260, min(maxBodyWidth, requestedWidth))
    }

    private func particleColor(for p: WordParticle) -> Color {
        if exploded {
            return Color(hue: Double(p.id % 12) / 12.0, saturation: 0.7, brightness: 0.7)
        }
        return .ink
    }
}

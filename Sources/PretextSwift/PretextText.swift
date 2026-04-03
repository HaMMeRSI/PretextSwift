#if canImport(SwiftUI) && canImport(CoreText)
import SwiftUI

/// A SwiftUI text view powered by PretextSwift.
///
///     PretextText("Hello, world",
///                 font: .init(family: "Helvetica", size: 16),
///                 lineHeight: 24)
///
///     // Pre-prepared (for lists / collection views):
///     PretextText(prepared: cached,
///                 font: .init(family: "Helvetica", size: 16),
///                 lineHeight: 24)
///
public struct PretextText {
    let prepared: PreparedTextWithSegments
    let pretextFont: PretextSwift.Font
    let lineHeight: Double
    let textColor: Color

    private static let sharedMeasurer = CoreTextMeasurer()

    public init(
        _ text: String,
        font: PretextSwift.Font,
        lineHeight: Double,
        color: Color = .primary
    ) {
        self.prepared = prepareWithSegments(text, font: font, measurer: Self.sharedMeasurer)
        self.pretextFont = font
        self.lineHeight = lineHeight
        self.textColor = color
    }

    public init(
        prepared: PreparedTextWithSegments,
        font: PretextSwift.Font,
        lineHeight: Double,
        color: Color = .primary
    ) {
        self.prepared = prepared
        self.pretextFont = font
        self.lineHeight = lineHeight
        self.textColor = color
    }
}

// MARK: - UIKit path (iOS, tvOS, macCatalyst)

#if canImport(UIKit) && !os(watchOS)
import UIKit

extension PretextText: UIViewRepresentable {

    public func makeUIView(context: Context) -> PretextLabel {
        let label = PretextLabel()
        label.setContentHuggingPriority(.required, for: .vertical)
        label.setContentCompressionResistancePriority(.required, for: .vertical)
        return label
    }

    public func updateUIView(_ label: PretextLabel, context: Context) {
        label.setPrepared(prepared, font: pretextFont)
        label.lineHeight = lineHeight
        label.textColor = UIColor(textColor)
    }

    public func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView label: PretextLabel,
        context: Context
    ) -> CGSize? {
        label.sizeThatFits(CGSize(width: proposal.width ?? .greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
    }
}

// MARK: - AppKit path (macOS native)

#elseif canImport(AppKit)
import AppKit

extension PretextText: NSViewRepresentable {

    public func makeNSView(context: Context) -> PretextLabel {
        PretextLabel()
    }

    public func updateNSView(_ label: PretextLabel, context: Context) {
        label.setPrepared(prepared, font: pretextFont)
        label.lineHeight = lineHeight
        label.textColor = NSColor(textColor)
    }

    public func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView label: PretextLabel,
        context: Context
    ) -> CGSize? {
        label.sizeThatFits(NSSize(width: proposal.width ?? .greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
    }
}

// MARK: - Pure SwiftUI fallback (watchOS)

#else

extension PretextText: View {

    public var body: some View {
        _PretextTextBody(prepared: prepared, pretextFont: pretextFont, lineHeight: lineHeight, textColor: textColor)
    }
}

private struct _PretextTextBody: View {
    let prepared: PreparedTextWithSegments
    let pretextFont: PretextSwift.Font
    let lineHeight: Double
    let textColor: Color

    @State private var width: CGFloat = 0

    var body: some View {
        let height = width > 0
            ? layout(prepared, maxWidth: Double(width), lineHeight: lineHeight).height
            : lineHeight

        Color.clear
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .topLeading) {
                if width > 0 {
                    let result = layoutWithLines(prepared, maxWidth: Double(width), lineHeight: lineHeight)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(result.lines.indices, id: \.self) { i in
                            Text(result.lines[i].text)
                                .font(.custom(pretextFont.family, size: pretextFont.size))
                                .foregroundColor(textColor)
                                .fixedSize(horizontal: true, vertical: false)
                                .frame(height: lineHeight, alignment: .leading)
                        }
                    }
                }
            }
            .background(GeometryReader { geo in
                Color.clear.preference(key: WidthKey.self, value: geo.size.width)
            })
            .onPreferenceChange(WidthKey.self) { width = $0 }
    }
}

private struct WidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

#endif
#endif

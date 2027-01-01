import SwiftUI
import WurdaDesign

/// Text that may quote runes inside a sentence. The runes use the rune font (with its
/// fallback); everything else keeps the font set on the view.
public struct RuneAwareText: View {
    private let text: AttributedString
    private let size: CGFloat
    private let textStyle: Font.TextStyle
    /// Read so that the rune font follows a change of the text size.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(_ text: String, size: CGFloat, relativeTo textStyle: Font.TextStyle) {
        self.init(AttributedString(text), size: size, relativeTo: textStyle)
    }

    public init(_ text: AttributedString, size: CGFloat, relativeTo textStyle: Font.TextStyle) {
        self.text = text
        self.size = size
        self.textStyle = textStyle
    }

    public var body: some View {
        _ = dynamicTypeSize
        return Text(Self.styled(text, runicFont: WurdaTypography.runicFont(size: size, relativeTo: textStyle)))
    }

    /// Small text (13 pt, footnote).
    public static func smallText(_ text: String) -> RuneAwareText {
        RuneAwareText(text, size: WurdaFontMetrics.smallSize, relativeTo: .footnote)
    }

    /// Body text (16 pt).
    public static func bodyText(_ text: String) -> RuneAwareText {
        RuneAwareText(text, size: WurdaFontMetrics.bodySize, relativeTo: .body)
    }

    static func styled(_ text: AttributedString, runicFont: Font) -> AttributedString {
        var result = AttributedString()
        for run in text.runs {
            for part in BindruneHelper.scriptRuns(String(text[run.range].characters)) {
                var piece = AttributedString(part.text, attributes: run.attributes)
                if part.isRunic {
                    piece.font = runicFont
                }
                result.append(piece)
            }
        }
        return result
    }
}

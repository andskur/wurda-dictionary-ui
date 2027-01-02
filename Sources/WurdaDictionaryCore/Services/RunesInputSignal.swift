import Foundation

/// Signals to the Runatal custom keyboard extension that the focused field renders
/// runic text with the bundled Wurda Runes font and can display joined bindrunes.
public enum WurdaRunesInputSignal {
    public static let contentTypeRawValue = "net.wurda.runes"

    /// Returns the signal value when the field renders with the bundled Wurda Runes font
    /// (`customRunicFontName == nil`), and `nil` for scripts that use a separate font.
    public static func contentTypeRawValue(forCustomRunicFontName customRunicFontName: String?) -> String? {
        customRunicFontName == nil ? contentTypeRawValue : nil
    }
}

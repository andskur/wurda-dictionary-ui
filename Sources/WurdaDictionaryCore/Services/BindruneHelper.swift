import Foundation
import Wurda

/// Helpers for parsing, formatting, and filtering bindrunes joined with U+200D.
public enum BindruneHelper {
    public static let zwjScalar = UnicodeScalar(0x200D)!
    public static let zwjString = "\u{200D}"

    public struct TextRun: Equatable, Sendable {
        public enum Kind: Equatable, Sendable {
            case text
            case bindrune
        }

        public let kind: Kind
        public let text: String

        public init(kind: Kind, text: String) {
            self.kind = kind
            self.text = text
        }
    }

    public struct Note: Equatable, Sendable {
        public let drawn: Bool
        public let sign: String
        public let heading: String
        public let body: String

        public init(drawn: Bool, sign: String, heading: String, body: String) {
            self.drawn = drawn
            self.sign = sign
            self.heading = heading
            self.body = body
        }
    }

    private static let supportedScripts: Set<String> = [
        "elder-futhark",
        "younger-futhark.long-branch",
        "younger-futhark.short-twig",
        "medieval-runes",
    ]

    /// Matches the Runic letter ranges accepted by the Wurda engine.
    public static func isRuneScalar(_ scalar: UnicodeScalar) -> Bool {
        (0x16A0...0x16EA).contains(scalar.value) || (0x16EE...0x16F8).contains(scalar.value)
    }

    /// A stretch of text that is either all runic signs or has none.
    public struct ScriptRun: Equatable, Sendable {
        public let text: String
        public let isRunic: Bool

        public init(text: String, isRunic: Bool) {
            self.text = text
            self.isRunic = isRunic
        }
    }

    /// Splits a sentence into runic and other stretches, so that runes quoted inside
    /// it can use the rune font. A joiner stays with the runes around it.
    public static func scriptRuns(_ text: String) -> [ScriptRun] {
        var runs: [ScriptRun] = []
        var buffer = String.UnicodeScalarView()
        var bufferIsRunic = false
        for scalar in text.unicodeScalars {
            let isRunic = (0x16A0...0x16FF).contains(scalar.value)
                || (scalar == zwjScalar && bufferIsRunic)
            if isRunic != bufferIsRunic && !buffer.isEmpty {
                runs.append(ScriptRun(text: String(buffer), isRunic: bufferIsRunic))
                buffer = String.UnicodeScalarView()
            }
            bufferIsRunic = isRunic
            buffer.append(scalar)
        }
        if !buffer.isEmpty {
            runs.append(ScriptRun(text: String(buffer), isRunic: bufferIsRunic))
        }
        return runs
    }

    /// Splits rune text into plain text runs and maximal contiguous bindrune sequences
    /// (two or more Runic letters joined by U+200D). Never splits a bindrune across runs.
    public static func splitRuns(_ text: String) -> [TextRun] {
        guard text.unicodeScalars.contains(zwjScalar) else {
            return [TextRun(kind: .text, text: text)]
        }

        let scalars = Array(text.unicodeScalars)
        var runs: [TextRun] = []
        var plainBuffer = String.UnicodeScalarView()
        var i = 0

        func flushPlain() {
            if !plainBuffer.isEmpty {
                runs.append(TextRun(kind: .text, text: String(plainBuffer)))
                plainBuffer.removeAll(keepingCapacity: true)
            }
        }

        while i < scalars.count {
            if isRuneScalar(scalars[i]),
               i + 2 < scalars.count,
               scalars[i + 1] == zwjScalar,
               isRuneScalar(scalars[i + 2]) {
                flushPlain()
                var bindBuffer = String.UnicodeScalarView()
                bindBuffer.append(scalars[i])
                var j = i + 1
                while j + 1 < scalars.count, scalars[j] == zwjScalar, isRuneScalar(scalars[j + 1]) {
                    bindBuffer.append(scalars[j])
                    bindBuffer.append(scalars[j + 1])
                    j += 2
                }
                runs.append(TextRun(kind: .bindrune, text: String(bindBuffer)))
                i = j
            } else {
                plainBuffer.append(scalars[i])
                i += 1
            }
        }
        flushPlain()
        return runs.isEmpty ? [TextRun(kind: .text, text: text)] : runs
    }

    /// Returns true if the string contains at least one rune-ZWJ-rune bindrune sequence.
    public static func hasBindrune(_ text: String?) -> Bool {
        guard let text, text.unicodeScalars.contains(zwjScalar) else {
            return false
        }
        return splitRuns(text).contains { $0.kind == .bindrune }
    }

    /// Removes all U+200D joiners from a string.
    public static func stripZWJ(_ text: String) -> String {
        guard text.unicodeScalars.contains(zwjScalar) else {
            return text
        }
        return String(text.unicodeScalars.filter { $0 != zwjScalar })
    }

    /// Whether automatic bindrune joining is offered for the given pairing ID.
    public static func supportsBindrunes(pairingId: String?) -> Bool {
        guard let pairingId, let dotIndex = pairingId.firstIndex(of: ".") else {
            return false
        }
        let scriptPart = String(pairingId[pairingId.index(after: dotIndex)...])
        return supportedScripts.contains(scriptPart)
    }

    /// Script key for looking up Rundata bindrune combinations for an inscription find,
    /// or `nil` for scripts without bindrune data (including staveless finds).
    public static func scriptId(for inscription: InscriptionResult) -> String? {
        if inscription.runeVariant?.contains("staveless") == true {
            return nil
        }
        switch inscription.corpus {
        case "scandinavia", "continental":
            return "elder-futhark"
        case "viking-age":
            return "younger-futhark"
        case "medieval", "gotland-medieval":
            return "medieval-runes"
        default:
            return nil
        }
    }

    /// Formats the accessible note displayed when a user selects a bindrune on a find.
    public static func formatNote(raw: String, combinations: [BindruneCombination]?) -> Note {
        let parts = raw.unicodeScalars
            .split(separator: zwjScalar)
            .map(String.init)
            .filter { !$0.isEmpty }
        let plainKey = parts.joined()

        if let combo = combinations?.first(where: { $0.runes == plainKey }), combo.drawn {
            let runesJoined = parts.joined(separator: " + ")
            let letters = combo.letters.map { String($0) }
            let lettersJoined = englishList(letters)
            return Note(
                drawn: true,
                sign: raw,
                heading: "Bindrune",
                body: "\(runesJoined), \(lettersJoined) on one stave"
            )
        }

        return Note(
            drawn: false,
            sign: raw,
            heading: "Bindrune",
            body: "The carver joined these runes. Our font has no shape for them yet."
        )
    }

    private static func englishList(_ items: [String]) -> String {
        switch items.count {
        case 0: return ""
        case 1: return items[0]
        case 2: return "\(items[0]) and \(items[1])"
        default:
            let head = items.dropLast().joined(separator: ", ")
            return "\(head) and \(items[items.count - 1])"
        }
    }
}

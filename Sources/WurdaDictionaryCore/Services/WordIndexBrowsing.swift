import Foundation

/// Grouping, letter-bucket ordering, and part-of-speech filtering for the
/// A-to-Z browse list over the bundled `WordIndex`.
public enum WordIndexBrowsing {
    public struct LetterSection: Identifiable, Sendable, Equatable {
        public var id: String { letter }
        public let letter: String
        public let displayTitle: String
        public let entries: [WordIndex.Entry]

        public init(letter: String, displayTitle: String, entries: [WordIndex.Entry]) {
            self.letter = letter
            self.displayTitle = displayTitle
            self.entries = entries
        }
    }

    public enum KindFilter: String, CaseIterable, Identifiable, Sendable {
        case all = "All kinds"
        case noun = "Nouns"
        case verb = "Verbs"
        case adj = "Adjectives"
        case carved = "Carved"
        case pron = "Pronouns"
        case adv = "Adverbs"
        case prep = "Prepositions"
        case conj = "Conjunctions"
        case num = "Numerals"
        case propn = "Proper nouns"
        case other = "Other"

        public var id: String { rawValue }

        /// Default filter list matching Proto-Germanic 2.1.0 (excludes `carved`).
        public static let allCases: [KindFilter] = [
            .all, .noun, .verb, .adj, .pron, .adv, .prep, .conj, .num, .propn, .other,
        ]

        public static func availableFilters(includeCarved: Bool) -> [KindFilter] {
            if includeCarved {
                return [.all, .noun, .verb, .adj, .carved, .pron, .adv, .prep, .conj, .num, .propn, .other]
            }
            return allCases
        }

        public func matches(pos: String, carved: Bool = false) -> Bool {
            if self == .carved {
                return carved
            }
            let normalized = pos.lowercased()
            switch self {
            case .all: return true
            case .carved: return carved
            case .noun: return normalized == "noun"
            case .verb: return normalized == "verb"
            case .adj: return normalized == "adj" || normalized == "adjective"
            case .pron: return normalized == "pron" || normalized == "pronoun"
            case .adv: return normalized == "adv" || normalized == "adverb"
            case .prep: return normalized == "adp" || normalized == "prep" || normalized == "preposition"
            case .conj: return normalized == "cconj" || normalized == "conj" || normalized == "conjunction"
            case .num: return normalized == "num" || normalized == "numeral"
            case .propn: return normalized == "propn"
            case .other:
                let primary: Set<String> = [
                    "noun", "verb", "adj", "adjective", "pron", "pronoun",
                    "adv", "adverb", "adp", "prep", "preposition",
                    "cconj", "conj", "conjunction", "num", "numeral", "propn",
                ]
                return !primary.contains(normalized)
            }
        }
    }

    public static func indexLetter(
        for lemma: String,
        alphabet: AlphabetConfig
    ) -> String {
        var cleaned = lemma.trimmingCharacters(in: .whitespacesAndNewlines)
        while cleaned.hasPrefix("*") { cleaned.removeFirst() }
        guard !cleaned.isEmpty, !cleaned.hasPrefix("-") else {
            return "-"
        }
        let first = String(cleaned.prefix(1)).lowercased()
        switch alphabet.mode {
        case .dataDriven:
            let precomposed = first.precomposedStringWithCanonicalMapping
            if let mapped = alphabet.foldMap[precomposed] {
                return mapped
            }
            if let scalar = precomposed.unicodeScalars.first, scalar.value >= 0x16A0 && scalar.value <= 0x16FF {
                return "-"
            }
            return precomposed.isEmpty ? "-" : precomposed
        case .folded:
            if let mapped = alphabet.foldMap[first] {
                return mapped
            }
            if alphabet.letterOrder.contains(first) {
                return first
            }
            let decomposed = String(first.decomposedStringWithCanonicalMapping.unicodeScalars.filter {
                !$0.properties.generalCategory.isCombiningMark
            })
            let base = decomposed.isEmpty ? first : String(decomposed.prefix(1))
            if let mapped = alphabet.foldMap[base] {
                return mapped
            }
            return base.isEmpty ? "-" : base
        }
    }

    public static func displayLetter(
        _ letter: String,
        alphabet: AlphabetConfig
    ) -> String {
        if let override = alphabet.displayOverrides[letter] {
            return override
        }
        return letter.uppercased()
    }

    public static func sections(
        from entries: [WordIndex.Entry],
        filter: KindFilter,
        alphabet: AlphabetConfig
    ) -> [LetterSection] {
        let rankMap = Dictionary(
            uniqueKeysWithValues: alphabet.letterOrder.enumerated().map { ($1, $0) }
        )
        var buckets: [String: [WordIndex.Entry]] = [:]
        for entry in entries where filter.matches(pos: entry.pos, carved: entry.carved) {
            let letter = indexLetter(for: entry.lemma, alphabet: alphabet)
            buckets[letter, default: []].append(entry)
        }
        return buckets.keys
            .sorted { a, b in
                let ra = rankMap[a] ?? (alphabet.letterOrder.count + 1)
                let rb = rankMap[b] ?? (alphabet.letterOrder.count + 1)
                if ra != rb { return ra < rb }
                return a < b
            }
            .map { key in
                LetterSection(
                    letter: key,
                    displayTitle: displayLetter(key, alphabet: alphabet),
                    entries: buckets[key] ?? []
                )
            }
    }
}

private extension Unicode.GeneralCategory {
    var isCombiningMark: Bool {
        switch self {
        case .nonspacingMark, .spacingMark, .enclosingMark:
            return true
        default:
            return false
        }
    }
}

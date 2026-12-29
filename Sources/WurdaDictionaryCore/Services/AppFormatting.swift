import Foundation
import Wurda
import WurdaDesign
import WurdaDesignUI

/// Pure display and formatting helpers matching the web reference behaviour.
/// Contains no linguistic rules; every label, lemma, form, rune, and tree
/// node comes straight from the Wurda engine and signed data packs.
public enum AppFormatting {
    public static let englishLocale = Locale(identifier: "en_US")
    public static let defaultRundataCredit = "Based on the Scandinavian Runic-text Database, Uppsala University (ODbL)"

    public static func formatCount(_ count: Int) -> String {
        count.formatted(.number.locale(englishLocale))
    }

    public static func attestationStatus(for label: Label) -> WurdaAttestationStatus {
        label.kind == .attested ? .attested : .reconstructed
    }

    public static func attestationStatus(attested: Bool) -> WurdaAttestationStatus {
        attested ? .attested : .reconstructed
    }

    public static func displayLemma(_ lemma: String, attested: Bool) -> String {
        let stripped = lemma.hasPrefix("*") ? String(lemma.dropFirst()) : lemma
        return attested ? stripped : "*\(stripped)"
    }

    public static func displayLemma(_ lemma: String, label: Label) -> String {
        displayLemma(lemma, attested: label.kind == .attested)
    }

    public static func humanClassLine(
        pos: String,
        gender: String?,
        wordClass: String?,
        lemma: String? = nil,
        treatUnknownPOSAsAffixOnlyWithHyphen: Bool = false
    ) -> String {
        var parts: [String] = []
        let posLabel = humanPOS(
            pos,
            lemma: lemma,
            treatUnknownPOSAsAffixOnlyWithHyphen: treatUnknownPOSAsAffixOnlyWithHyphen
        )
        if !posLabel.isEmpty {
            parts.append(posLabel)
        }
        if let genderLabel = humanGender(gender) {
            parts.append(genderLabel)
        }
        if let classLabel = humanClass(wordClass) {
            parts.append(classLabel)
        }
        return parts.joined(separator: ", ")
    }

    public static func humanClassLine(
        pos: String,
        gender: String?,
        wordClass: String?,
        lemma: String? = nil,
        config: AppConfig
    ) -> String {
        humanClassLine(
            pos: pos,
            gender: gender,
            wordClass: wordClass,
            lemma: lemma,
            treatUnknownPOSAsAffixOnlyWithHyphen: config.treatUnknownPOSAsAffixOnlyWithHyphen
        )
    }

    public static func humanPOS(
        _ pos: String,
        lemma: String? = nil,
        treatUnknownPOSAsAffixOnlyWithHyphen: Bool = false
    ) -> String {
        switch pos.lowercased() {
        case "noun": return "noun"
        case "verb": return "verb"
        case "adj", "adjective": return "adjective"
        case "pron", "pronoun": return "pronoun"
        case "adv", "adverb": return "adverb"
        case "adp", "prep", "preposition": return "preposition"
        case "cconj", "conj", "conjunction": return "conjunction"
        case "num", "numeral": return "numeral"
        case "propn": return "proper noun"
        case "det", "determiner": return "determiner"
        case "intj", "interjection": return "interjection"
        case "part", "particle": return "particle"
        case "x":
            if treatUnknownPOSAsAffixOnlyWithHyphen {
                let trimmed = (lemma ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.hasPrefix("-") || trimmed.hasSuffix("-") {
                    return "affix"
                }
                return ""
            }
            return "affix"
        case "affix", "prefix", "suffix": return pos.lowercased()
        default: return pos
        }
    }

    public static func humanPOS(_ pos: String, lemma: String? = nil, config: AppConfig) -> String {
        humanPOS(
            pos,
            lemma: lemma,
            treatUnknownPOSAsAffixOnlyWithHyphen: config.treatUnknownPOSAsAffixOnlyWithHyphen
        )
    }

    /// Formats a human-readable description for how a search result matched.
    public static func searchMatchLabel(_ match: SearchMatchKind) -> String {
        switch match.kind {
        case .gloss:
            return "English meaning"
        case .form:
            if let slot = match.slot, !slot.isEmpty {
                return "Form (\(slot))"
            }
            return "Word form"
        case .headwordVariant:
            return "Spelling variant"
        case .headwordTypo:
            return "Similar spelling"
        case .headwordExact, .headword, .headwordPrefix:
            return "Headword"
        case .unknown(let raw):
            return raw
        }
    }

    public static func humanGender(_ gender: String?) -> String? {
        guard let gender else { return nil }
        switch gender.lowercased() {
        case "masc", "m": return "masculine"
        case "fem", "f": return "feminine"
        case "neut", "n": return "neuter"
        default: return gender
        }
    }

    public static func humanClass(_ cls: String?) -> String? {
        guard let cls, !cls.isEmpty else { return nil }
        if cls.hasPrefix("noun.") {
            let rest = String(cls.dropFirst("noun.".count))
            if rest.hasPrefix("root.") {
                return "root-\(rest.dropFirst("root.".count)) stem"
            }
            if rest == "root" { return "root stem" }
            let stem = rest
                .replacingOccurrences(of: #"\.(m|f|n)$"#, with: "", options: .regularExpression)
            return "\(stem)-stem"
        }
        if cls.hasPrefix("adj.") {
            return "\(cls.dropFirst("adj.".count))-stem"
        }
        if cls.hasPrefix("verb.") {
            let rest = String(cls.dropFirst("verb.".count))
            if rest.hasPrefix("st.") {
                return "strong class \(rest.dropFirst("st.".count))"
            }
            if rest.hasPrefix("st-j.") && rest.count > "st-j.".count {
                return "strong class \(rest.dropFirst("st-j.".count)), j-present"
            }
            if rest.hasPrefix("wk.") {
                return "weak class \(rest.dropFirst("wk.".count))"
            }
            if rest == "pp" { return "preterite-present" }
            if rest == "irreg" { return "irregular" }
            return rest
        }
        if cls == "pron" { return nil }
        if cls.hasPrefix("pron.") {
            return String(cls.dropFirst("pron.".count))
        }
        return cls
    }

    /// Groups an entry's English glosses by dictionary source, preserving first-seen order.
    public struct GlossSourceGroup: Identifiable, Sendable, Equatable {
        public var id: String { label }
        public let label: String
        public let source: SourceInfo
        public let glosses: [String]
    }

    public struct EntrySourceAttribution: Identifiable, Sendable, Equatable {
        public let id: String
        public let isWiktionary: Bool
        public let displayName: String
        public let lineText: String
        public let linkTitle: String?
        public let url: URL?
    }

    public static func englishGlosses(in glosses: [GlossItem]) -> [GlossItem] {
        glosses.filter { gloss in
            gloss.lang.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "en"
                && !gloss.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    public static func senseGlossText(from sense: SenseItem) -> String {
        englishGlosses(in: sense.glosses)
            .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
            .joined(separator: "; ")
    }

    public static func primaryGlossText(from senses: [SenseItem]) -> String {
        for sense in senses {
            if let first = englishGlosses(in: sense.glosses).first {
                return first.text.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return ""
    }

    public static func primarySenseGlossText(from senses: [SenseItem]) -> String {
        for sense in senses {
            let text = senseGlossText(from: sense)
            if !text.isEmpty {
                return text
            }
        }
        return ""
    }

    public static func compareMeaning(for detail: EntryDetail?, fallback: String) -> String {
        if let detail {
            let english = primarySenseGlossText(from: detail.senses)
            if !english.isEmpty {
                return english
            }
        }
        return fallback
    }

    public static func groupSensesBySource(_ senses: [SenseItem]) -> [GlossSourceGroup] {
        var order: [String] = []
        var byKey: [String: (source: SourceInfo, glosses: [String])] = [:]
        for sense in senses {
            for gloss in englishGlosses(in: sense.glosses) {
                let text = gloss.text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { continue }
                let label = sourceDisplayLabel(gloss.source)
                if var bucket = byKey[label] {
                    bucket.glosses.append(text)
                    byKey[label] = bucket
                } else {
                    order.append(label)
                    byKey[label] = (source: gloss.source, glosses: [text])
                }
            }
        }
        return order.compactMap { label in
            guard let bucket = byKey[label] else { return nil }
            return GlossSourceGroup(label: label, source: bucket.source, glosses: bucket.glosses)
        }
    }

    private static let knownWorkDisplayLabels: [String: String] = [
        "enwiktionary": "Wiktionary",
        "zoega-1910": "Zoëga (1910)",
        "zoega (1910)": "Zoëga (1910)",
        "zoëga (1910)": "Zoëga (1910)",
        "pipping-1905": "Pipping (1905-1907)",
        "pipping-1905-1907": "Pipping (1905-1907)",
        "pipping (1905-1907)": "Pipping (1905-1907)",
        "pipping (1905–1907)": "Pipping (1905-1907)",
        "clark-hall-1916": "Clark Hall (1916)",
        "clark hall (1916)": "Clark Hall (1916)",
        "pgd": "Proto-Germanic Dictionary (app data)",
    ]

    public static func sourceDisplayLabel(_ source: SourceInfo) -> String {
        if let rawWork = source.work?.trimmingCharacters(in: .whitespacesAndNewlines), !rawWork.isEmpty {
            if let mapped = knownWorkDisplayLabels[rawWork.lowercased()] {
                return mapped
            }
        }
        if let rawCitation = source.citation?.trimmingCharacters(in: .whitespacesAndNewlines), !rawCitation.isEmpty {
            if let mapped = knownWorkDisplayLabels[rawCitation.lowercased()] {
                return mapped
            }
            return rawCitation
        }
        if let rawWork = source.work?.trimmingCharacters(in: .whitespacesAndNewlines), !rawWork.isEmpty {
            return rawWork
        }
        switch source.kind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "wiktionary":
            return "Wiktionary"
        default:
            return source.kind.capitalized
        }
    }

    public static func entrySourceAttributions(
        for detail: EntryDetail,
        config: AppConfig
    ) -> [EntrySourceAttribution] {
        let rawSources = detail.sources.isEmpty
            ? detail.senses.flatMap(\.glosses).map(\.source)
            : detail.sources
        var order: [String] = []
        var byKey: [String: SourceInfo] = [:]

        for source in rawSources {
            let kind = source.kind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let work = source.work?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
            let isWiktionary = kind == "wiktionary" || work == "enwiktionary"
            let key: String
            if isWiktionary {
                key = "wiktionary"
            } else {
                let labelKey = sourceDisplayLabel(source).lowercased()
                key = "\(kind)::\(work.isEmpty ? labelKey : work)"
            }

            if let existing = byKey[key] {
                if isWiktionary {
                    let hasBetterURL = (existing.url?.isEmpty ?? true) && !(source.url?.isEmpty ?? true)
                    let hasBetterPage = (existing.page?.isEmpty ?? true) && !(source.page?.isEmpty ?? true)
                    if hasBetterURL || hasBetterPage {
                        byKey[key] = SourceInfo(
                            kind: existing.kind,
                            page: hasBetterPage ? source.page : existing.page,
                            url: hasBetterURL ? source.url : existing.url,
                            dumpDate: existing.dumpDate ?? source.dumpDate,
                            work: existing.work ?? source.work,
                            locator: existing.locator ?? source.locator,
                            citation: existing.citation ?? source.citation,
                            inscription: existing.inscription ?? source.inscription
                        )
                    }
                }
            } else {
                order.append(key)
                byKey[key] = source
            }
        }

        return order.compactMap { key -> EntrySourceAttribution? in
            guard let source = byKey[key] else { return nil }
            if key == "wiktionary" {
                let pageLabel = (source.page?.isEmpty == false ? source.page : nil) ?? detail.lemma
                let url = source.url.flatMap { URL(string: $0) }
                return EntrySourceAttribution(
                    id: key,
                    isWiktionary: true,
                    displayName: "Wiktionary",
                    lineText: "Source: Wiktionary, \(pageLabel), \(config.wiktionaryLicenseName).",
                    linkTitle: url != nil ? "View on Wiktionary" : nil,
                    url: url
                )
            } else {
                let label = sourceDisplayLabel(source)
                return EntrySourceAttribution(
                    id: key,
                    isWiktionary: false,
                    displayName: label,
                    lineText: "Source: \(label).",
                    linkTitle: nil,
                    url: nil
                )
            }
        }
    }

    /// Maps engine-merged descendants straight into `WurdaDesignUI` tree nodes.
    /// Does not transliterate or modify Wiktionary's verbatim `roman` field.
    public static func mapMergedDescendants(_ nodes: [MergedDescendant]) -> [WurdaDescendantNode] {
        nodes.enumerated().map { idx, node in
            let terms = node.terms.map { term in
                WurdaDescendantTerm(term: term.term, roman: term.roman)
            }
            return WurdaDescendantNode(
                id: "\(node.lang):\(idx):\(node.terms.map(\.term).joined(separator: ",")):\(node.uncertain ? "u" : "c")",
                languageCode: node.lang,
                languageName: node.langName,
                terms: terms,
                uncertain: node.uncertain,
                children: mapMergedDescendants(node.children)
            )
        }
    }

    // MARK: - Inscriptions formatting

    private static let countryNames: [String: String] = [
        "DK": "Denmark",
        "SE": "Sweden",
        "NO": "Norway",
        "DE": "Germany",
        "IS": "Iceland",
        "GB": "Great Britain",
        "IE": "Ireland",
        "IM": "Isle of Man",
        "FO": "Faroe Islands",
        "GL": "Greenland",
        "RU": "Russia",
        "UA": "Ukraine",
        "PL": "Poland",
        "NL": "Netherlands",
        "FR": "France",
    ]

    private static let swedishProvinces: [String: String] = [
        "Bo": "Bohuslän",
        "D": "Dalarna",
        "Ds": "Dalsland",
        "G": "Gotland",
        "Hr": "Härjedalen",
        "Hs": "Hälsingland",
        "J": "Jämtland",
        "Lp": "Lappland",
        "M": "Medelpad",
        "Nä": "Närke",
        "Sm": "Småland",
        "Sö": "Södermanland",
        "U": "Uppland",
        "Vg": "Västergötland",
        "Vr": "Värmland",
        "Ån": "Ångermanland",
        "Ög": "Östergötland",
        "Öl": "Öland",
    ]

    private static func isUnknownPlace(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed == "?" || trimmed == "?, Sverige"
    }

    public static func countryName(_ code: String) -> String {
        countryNames[code] ?? code
    }

    public static func swedishProvince(fromSignum signum: String) -> String? {
        guard let prefix = signum.trimmingCharacters(in: .whitespaces).split(whereSeparator: \.isWhitespace).first else {
            return nil
        }
        return swedishProvinces[String(prefix)]
    }

    public static func formatCompactAttestationPlace(signum: String, rawFindPlace: String?) -> String? {
        guard let rawFindPlace, !rawFindPlace.isEmpty else { return nil }
        var tokens = rawFindPlace
            .components(separatedBy: ", ")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !tokens.isEmpty else { return nil }

        var countryCode: String?
        if let last = tokens.last, countryNames[last] != nil {
            countryCode = tokens.removeLast()
        }

        let prov = swedishProvince(fromSignum: signum)
        var parts: [String] = []
        if let first = tokens.first {
            if let prov {
                if !isUnknownPlace(first) && first.range(of: #"\bhd\b"#, options: [.regularExpression, .caseInsensitive]) == nil {
                    parts.append(first)
                }
                parts.append(prov)
            } else {
                let joined = tokens.joined(separator: ", ")
                if tokens.count >= 2, let hdRange = joined.range(of: "hd, ", options: .backwards) {
                    let region = String(joined[hdRange.upperBound...]).trimmingCharacters(in: .whitespaces)
                    if !isUnknownPlace(first) && first.range(of: #"\bhd\b"#, options: [.regularExpression, .caseInsensitive]) == nil {
                        parts.append(first)
                    }
                    if !region.isEmpty && !isUnknownPlace(region) {
                        parts.append(region)
                    }
                } else {
                    for tok in tokens where !isUnknownPlace(tok) {
                        parts.append(tok)
                    }
                }
            }
        } else if let prov {
            parts.append(prov)
        }

        if let countryCode {
            parts.append(countryName(countryCode))
        }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    public static func formatDetailFindPlace(signum: String, findPlace fp: InscriptionFindPlace) -> [String] {
        var parts: [String] = []
        if let place = fp.place, !isUnknownPlace(place) { parts.append(place) }
        if let parish = fp.parish, !isUnknownPlace(parish) { parts.append(parish) }
        if let district = fp.district, !isUnknownPlace(district) { parts.append(district) }
        if let prov = swedishProvince(fromSignum: signum), !parts.contains(where: { $0.contains(prov) }) {
            parts.append(prov)
        }
        if let country = fp.country { parts.append(countryName(country)) }
        return parts
    }

    public static func formatSummaryFindPlace(signum: String, findPlace fp: InscriptionFindPlace) -> String {
        let detail = formatDetailFindPlace(signum: signum, findPlace: fp)
        var compact: [String] = []
        if let place = fp.place, !isUnknownPlace(place),
           place.range(of: #"\bhd\b"#, options: [.regularExpression, .caseInsensitive]) == nil {
            compact.append(place)
        }
        if let prov = swedishProvince(fromSignum: signum) {
            if !compact.contains(where: { $0.contains(prov) }) {
                compact.append(prov)
            }
        } else if let district = fp.district, !isUnknownPlace(district),
                  district.range(of: #"\bhd\b"#, options: [.regularExpression, .caseInsensitive]) == nil {
            if !compact.contains(district) {
                compact.append(district)
            }
        }
        if let country = fp.country {
            compact.append(countryName(country))
        }
        return compact.isEmpty ? detail.joined(separator: ", ") : compact.joined(separator: ", ")
    }

    public static func formatDatingEn(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains(" ; ") {
            return trimmed.components(separatedBy: " ; ").map(formatDatingClause).joined(separator: "; ")
        }
        if trimmed.hasPrefix("§") && trimmed.contains(", §") {
            return trimmed.components(separatedBy: ", ").map { part in
                if let eq = part.firstIndex(of: "=") {
                    let key = String(part[..<eq])
                    let val = String(part[part.index(after: eq)...])
                    return "\(key): \(formatDatingClause(val))"
                }
                return formatDatingClause(part)
            }.joined(separator: ", ")
        }
        return formatDatingClause(trimmed)
    }

    private static func formatDatingClause(_ clause: String) -> String {
        let s = clause.trimmingCharacters(in: .whitespacesAndNewlines)
        if s == "U eller sentida?" { return "Proto-Norse period or post-medieval?" }
        let periodLabel: String
        let rest: String
        if s.hasPrefix("U/V") {
            periodLabel = "Proto-Norse or Viking Age"
            rest = String(s.dropFirst(3))
        } else if s.hasPrefix("U?") {
            periodLabel = "Proto-Norse period?"
            rest = String(s.dropFirst(2))
        } else if s == "U" {
            return "Proto-Norse period"
        } else if s.hasPrefix("U ") {
            periodLabel = "Proto-Norse period"
            rest = String(s.dropFirst(2))
        } else if s == "V" {
            return "Viking Age"
        } else if s.hasPrefix("V ") {
            periodLabel = "Viking Age"
            rest = String(s.dropFirst(2))
        } else if s == "M" {
            return "Medieval period"
        } else if s.hasPrefix("M ") {
            periodLabel = "Medieval period"
            rest = String(s.dropFirst(2))
        } else {
            return formatDatingRemainder(s)
        }
        let trimmedRest = rest.trimmingCharacters(in: .whitespaces)
        if trimmedRest.isEmpty { return periodLabel }
        let formatted = formatDatingRemainder(trimmedRest)
        return formatted.hasPrefix("(") ? "\(periodLabel) \(formatted)" : "\(periodLabel), \(formatted)"
    }

    private static func formatDatingRemainder(_ rest: String) -> String {
        var s = rest
            .replacingOccurrences(
                of: "föremålet är från 600-t, inskriften kan vara urnordisk eller övergångsform",
                with: "object from 600s, inscription may be Proto-Norse or transitional"
            )
            .replacingOccurrences(of: "oviss datering", with: "uncertain dating")
            .replacingOccurrences(of: "osäker datering", with: "uncertain dating")
            .replacingOccurrences(of: "ej äldre än", with: "not older than")
            .replacingOccurrences(of: "något yngre än", with: "slightly younger than")
            .replacingOccurrences(of: "s 400-t - b 500-t", with: "late 400s-early 500s")
            .replacingOccurrences(of: "m 500-t", with: "mid-500s")
            .replacingOccurrences(of: " - ca ", with: "-ca ")
        s = s.replacingOccurrences(of: #"([0-9])-t\b"#, with: "$1s", options: .regularExpression)
        s = s.replacingOccurrences(of: #"([0-9])-([0-9])"#, with: "$1\u{2013}$2", options: .regularExpression)
        return s
    }

    public static func formatReadingLabel(_ kind: String) -> String {
        switch kind {
        case "fornspr": return "Normalisation (National Old Nordic)"
        case "fvn": return "Normalisation (Old West Norse)"
        case "english": return "Translation (English)"
        default: return kind
        }
    }

    /// Formats plain-English rune notes directly from the engine's `trace` and
    /// `glyphs` output, omitting segmentation and plain letter-table steps and
    /// never inventing linguistic rules in Swift.
    public static func formatRuneNotes(from writeResult: WriteResult) -> [String] {
        let origText = writeResult.trace.first { $0.stage == "segment" }?.before ?? ""
        let laterRuleSpans: [Span] = writeResult.trace
            .filter { $0.stage != "segment" && $0.stage != "phonology" && $0.stage != "separator" && !$0.rule.hasSuffix(".letters") }
            .map(\.span)

        var notes: [String] = []
        var seen = Set<String>()

        for step in writeResult.trace {
            if step.stage == "segment" || step.stage == "separator" || step.rule.hasSuffix(".letters") {
                continue
            }
            if step.stage == "phonology" && laterRuleSpans.contains(where: { spansOverlap($0, step.span) }) {
                continue
            }

            let rawNote = (step.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawNote.isEmpty else { continue }

            let cleanedNote = rawNote
                .replacingOccurrences(of: #"\s*\(matched as [^)]*\)"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "."))
            guard !cleanedNote.isEmpty else { continue }

            let inputSlice = sliceUTF8(origText, span: step.span) ?? step.before
            let runes = writeResult.glyphs
                .filter { spansOverlap($0.inputSpan, step.span) }
                .compactMap(\.char)
                .joined()

            let sentence: String
            if step.after.isEmpty {
                sentence = "\(inputSlice) is left out, because \(lowercaseLeadingWordIfCommon(cleanedNote))."
            } else if !runes.isEmpty && cleanedNote.lowercased().hasPrefix("\(inputSlice.lowercased()) is written \(runes.lowercased())") {
                sentence = "\(cleanedNote)."
            } else if !runes.isEmpty {
                sentence = "\(inputSlice) is written \(runes), because \(lowercaseLeadingWordIfCommon(cleanedNote))."
            } else {
                sentence = "\(cleanedNote)."
            }

            if seen.insert(sentence).inserted {
                notes.append(sentence)
            }
        }

        if notes.isEmpty {
            return ["Each sound has its usual rune."]
        }
        return notes
    }

    private static func spansOverlap(_ a: Span, _ b: Span) -> Bool {
        a.start < b.end && a.end > b.start
    }

    private static func sliceUTF8(_ text: String, span: Span) -> String? {
        guard span.start >= 0, span.end >= span.start else { return nil }
        let bytes = Array(text.utf8)
        guard span.end <= bytes.count else { return nil }
        let slice = String(decoding: bytes[span.start..<span.end], as: UTF8.self)
        return slice.isEmpty ? nil : slice
    }

    private static func lowercaseLeadingWordIfCommon(_ note: String) -> String {
        guard let first = note.first, first.isUppercase else { return note }
        let firstWord = note.prefix { $0.isLetter || $0 == "-" }
        let keepCaseWords: Set<String> = ["Proto-Germanic", "Northwest", "Elder", "Younger", "Gothic", "Norse", "Old", "PGmc"]
        if keepCaseWords.contains(String(firstWord)) {
            return note
        }
        return first.lowercased() + note.dropFirst()
    }

    // MARK: - Rundata editorial mark cleanup

    private static let rundataStripMarks: Set<Character> = Set("()[]<>^|¶{}°¬")
    private static let rundataSeparators: Set<Character> = Set("·:×¤'+÷")

    /// Strips only documented Rundata 3.1 editorial marks and dividers while
    /// leaving every letter, lacuna marker, uncertainty marker, and slash intact.
    public static func cleanRundataText(_ raw: String) -> String {
        let withoutSections = raw.replacingOccurrences(of: #"§[A-Z]+"#, with: " ", options: .regularExpression)
        var out = String()
        out.reserveCapacity(withoutSections.count)
        for ch in withoutSections {
            if rundataStripMarks.contains(ch) {
                continue
            }
            if rundataSeparators.contains(ch) {
                out.append(" ")
            } else {
                out.append(ch)
            }
        }
        return out
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Returns the clean carved form for an attestation, preferring the pack's
    /// normalised token when available.
    public static func cleanAttestationForm(_ att: Attestation) -> String {
        if att.kind == .compound {
            return cleanRundataText(att.matchedForm)
        }
        if let norm = att.tokenNormalised, !norm.isEmpty {
            return norm
        }
        return cleanRundataText(att.tokenRaw)
    }

    /// Returns the clean token form for an inscription word list row,
    /// preferring the pack's normalised value when available.
    public static func cleanInscriptionToken(_ token: InscriptionTokenInfo) -> String {
        if let norm = token.normalised, !norm.isEmpty {
            return norm
        }
        return cleanRundataText(token.raw)
    }

    private static let noRunesReasons: [String: String] = [
        "contains_latin_letters": "Carved in Latin letters.",
        "frisian_or_non_elder_futhark_runes": "Uses runes outside the Elder Futhark.",
        "letter_without_rune": "The reading has a letter with no known rune.",
        "no_certain_runes": "No rune is read with certainty.",
        "rune_shapes_disputed": "The rune shapes are disputed.",
    ]

    /// Formats an engine `runes_reason` code as a plain-English explanation.
    public static func formatNoRunesReason(_ reason: String?) -> String {
        guard let trimmed = reason?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return "No readable runes."
        }
        return noRunesReasons[trimmed] ?? trimmed
    }
}

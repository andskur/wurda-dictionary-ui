import CryptoKit
import Foundation
import Wurda

// Generates word-index.json from one or more signed lexicon packs and one or
// more signed inscriptions packs. Emits 7-element tuples including `carved` so
// apps can badge carved words without loading the full entry detail.

private let asciiLetters: [String] = Array("abcdefghijklmnopqrstuvwxyz").map(String.init)
private let extraInitialPrefixes: [String] = [
    "þ", "ø", "œ", "-",
    "ʀ", "ꝥ", "ꝧ", "'",
    "ᚠ", "ᚢ", "ᚦ", "ᚬ", "ᚭ", "ᚱ", "ᚴ", "ᛁ",
    "ᛅ", "ᛆ", "ᛋ", "ᛏ", "ᛐ", "ᛒ", "ᛘ", "ᛚ", "ᛦ",
]
// Base ASCII letters, un-folded Nordic letters (ø, œ), and space.
// Accented letters fold to base letters in the lexicon engine, so splitting on
// them would never terminate.
private let initialPrefixes: [String] = asciiLetters + ["þ", "ø", "œ", "-"]
private let dataDrivenInitialPrefixes: [String] = asciiLetters + extraInitialPrefixes
private let childChars: [String] = asciiLetters + ["ø", "œ", " "]

private let pgmcLetterOrder: [String] =
    Array("abcdefghijklmnopqrst").map(String.init) + ["þ"] + Array("uvwxyz").map(String.init) + ["-"]
private let dataDrivenLetterOrder: [String] = [
    "a", "á", "b", "c", "d", "ð", "e", "é", "f", "g", "h", "i", "í", "j", "k",
    "l", "m", "n", "o", "ó", "p", "q", "r", "s", "t", "u", "ú", "v", "w", "x",
    "y", "ý", "z", "þ", "æ", "ø", "ǫ", "ǫ\u{0301}", "-",
]
// Kept identical to AlphabetConfig.oldNorse.foldMap so generator sort order and
// WordIndexBrowsing.indexLetter(for:alphabet:) always agree.
private let dataDrivenFoldMap: [String: String] = [
    "ö": "ǫ", "ǭ": "ǫ", "ǽ": "æ", "ǣ": "æ", "ǿ": "ø", "œ": "ø",
    "ę": "e", "ī": "i", "ꝥ": "-", "ꝧ": "-",
    "ᚠ": "-", "ᚢ": "-", "ᚦ": "-", "ᚬ": "-", "ᚭ": "-", "ᚱ": "-", "ᚴ": "-",
    "ᛁ": "-", "ᛅ": "-", "ᛆ": "-", "ᛋ": "-", "ᛏ": "-", "ᛐ": "-", "ᛒ": "-",
    "ᛘ": "-", "ᛚ": "-", "ᛦ": "-",
]
private let dataDrivenRankMap: [String: Int] = Dictionary(
    uniqueKeysWithValues: dataDrivenLetterOrder.enumerated().map { ($1, $0) }
)

struct CollectedEntry {
    let id: String
    let lemma: String
    let pos: String
    let wordClass: String?
    let gloss: String
    let attested: Bool
    let carved: Bool
}

enum RawJSON: Encodable {
    case string(String)
    case bool(Bool)
    case null

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .bool(let b): try c.encode(b)
        case .null: try c.encodeNil()
        }
    }
}

struct IndexPayload: Encodable {
    let format: Int = 1
    let lexiconRelease: String?
    let inscriptionsRelease: String?
    let packSha256: String
    let count: Int
    let fields: [String]
    let entries: [[RawJSON]]
}

enum AlphabetMode: String {
    case pgmc
    case dataDriven = "data-driven"
}

private func stripLeadingAsterisks(_ s: String) -> String {
    var result = s.trimmingCharacters(in: .whitespacesAndNewlines)
    while result.hasPrefix("*") {
        result.removeFirst()
    }
    return result
}

private func stripLeadingHyphens(_ s: String) -> String {
    var result = s
    while result.hasPrefix("-") {
        result.removeFirst()
    }
    return result
}

private func stripCombiningMarks(_ s: String) -> String {
    String(s.unicodeScalars.filter { !$0.properties.generalCategory.isCombining })
}

private extension Unicode.GeneralCategory {
    var isCombining: Bool {
        switch self {
        case .nonspacingMark, .spacingMark, .enclosingMark:
            return true
        default:
            return false
        }
    }
}

private func isRuneOrSignLemma(_ lemma: String) -> Bool {
    let trimmed = stripLeadingAsterisks(lemma)
    guard let first = trimmed.unicodeScalars.first else { return false }
    if first == "ꝥ" || first == "ꝧ" { return true }
    return trimmed.unicodeScalars.contains { $0.value >= 0x16A0 && $0.value <= 0x16FF }
}

private func indexLetter(for lemma: String, mode: AlphabetMode) -> String {
    let cleaned = stripLeadingAsterisks(lemma)
    guard !cleaned.isEmpty, !cleaned.hasPrefix("-") else {
        return "-"
    }
    let first = String(cleaned.prefix(1)).lowercased()
    switch mode {
    case .dataDriven:
        let precomposed = first.precomposedStringWithCanonicalMapping
        if let mapped = dataDrivenFoldMap[precomposed] {
            return mapped
        }
        if isRuneOrSignLemma(precomposed) {
            return "-"
        }
        return precomposed.isEmpty ? "-" : precomposed
    case .pgmc:
        if first == "þ" { return "þ" }
        if first == "ƕ" { return "h" }
        if first == "æ" { return "a" }
        let decomposed = stripCombiningMarks(first.decomposedStringWithCanonicalMapping)
        let base = decomposed.isEmpty ? first : String(decomposed.prefix(1))
        if base == "æ" { return "a" }
        if base == "ǫ" { return "o" }
        return base.isEmpty ? "-" : base
    }
}

private func sortKey(for lemma: String, mode: AlphabetMode) -> String {
    let cleaned = stripLeadingHyphens(stripLeadingAsterisks(lemma))
    var out = ""
    switch mode {
    case .dataDriven:
        for ch in cleaned.lowercased() {
            let s = String(ch).precomposedStringWithCanonicalMapping
            if let r = dataDrivenRankMap[s] {
                out += String(format: "%03d", r)
            } else {
                out += s
            }
        }
    case .pgmc:
        for scalar in cleaned.decomposedStringWithCanonicalMapping.unicodeScalars {
            if scalar.properties.generalCategory.isCombining { continue }
            let lower = String(scalar).lowercased()
            switch lower {
            case "þ": out += "t\u{FFFF}"
            case "ƕ": out += "hw"
            case "æ": out += "ae"
            case "ǫ": out += "o"
            default: out += lower
            }
        }
    }
    return out
}

struct CLIArgs {
    let lexicons: [URL]
    let inscriptions: [URL]
    let primaryLanguage: String?
    let alphabetMode: AlphabetMode
    let includeCarvedField: Bool
    let listInscriptionsOnly: Bool
    let inscriptionMetadataOut: URL?
    let extraInitials: [String]
    let out: URL
}

private func parseArgs() -> CLIArgs {
    var lexicons: [URL] = []
    var inscriptions: [URL] = []
    var primaryLanguage: String?
    var alphabetMode: AlphabetMode = .pgmc
    var includeCarvedField = true
    var listInscriptionsOnly = false
    var inscriptionMetadataOut: URL?
    var extraInitials: [String] = []
    var out: String?

    var i = 1
    let args = CommandLine.arguments
    while i < args.count {
        switch args[i] {
        case "--lexicon":
            i += 1
            lexicons.append(URL(fileURLWithPath: args[i]))
        case "--inscriptions":
            i += 1
            inscriptions.append(URL(fileURLWithPath: args[i]))
        case "--primary-language":
            i += 1
            primaryLanguage = args[i]
        case "--alphabet-mode":
            i += 1
            guard let mode = AlphabetMode(rawValue: args[i]) else {
                fputs("Invalid --alphabet-mode: \(args[i]) (expected pgmc or data-driven)\n", stderr)
                exit(2)
            }
            alphabetMode = mode
        case "--legacy-6-fields":
            includeCarvedField = false
        case "--list-inscriptions-only":
            listInscriptionsOnly = true
        case "--inscription-metadata-out":
            i += 1
            inscriptionMetadataOut = URL(fileURLWithPath: args[i])
        case "--extra-initial":
            i += 1
            for ch in args[i] {
                extraInitials.append(String(ch))
            }
        case "--out":
            i += 1
            out = args[i]
        default:
            fputs("Unknown argument: \(args[i])\n", stderr)
            exit(2)
        }
        i += 1
    }

    guard !lexicons.isEmpty, let out else {
        fputs("Usage: WordIndexGenerator --lexicon <wpk> [--lexicon <wpk>...] [--inscriptions <wpk>...] [--primary-language <code>] [--alphabet-mode pgmc|data-driven] [--legacy-6-fields] [--list-inscriptions-only] --out <path|->\n", stderr)
        exit(2)
    }
    if listInscriptionsOnly && inscriptions.isEmpty {
        fputs("Usage: WordIndexGenerator --list-inscriptions-only --lexicon <wpk> [--lexicon <wpk>...] --inscriptions <wpk> [--inscriptions <wpk>...] --out <path|->\n", stderr)
        exit(2)
    }

    return CLIArgs(
        lexicons: lexicons,
        inscriptions: inscriptions,
        primaryLanguage: primaryLanguage,
        alphabetMode: alphabetMode,
        includeCarvedField: includeCarvedField,
        listInscriptionsOnly: listInscriptionsOnly,
        inscriptionMetadataOut: inscriptionMetadataOut,
        extraInitials: extraInitials,
        out: URL(fileURLWithPath: out)
    )
}

private struct InscriptionThumbMetadata: Encodable {
    let material_type_en: String?
    let object_type_en: String?
}

private func writeInscriptionMetadata(engine: Wurda, summaries: [InscriptionSummary], to outURL: URL) throws {
    var byID: [String: InscriptionThumbMetadata] = [:]
    byID.reserveCapacity(summaries.count)
    for summary in summaries {
        if let detail = try? engine.inscription(summary.id) {
            byID[summary.id] = InscriptionThumbMetadata(
                material_type_en: detail.object.materialTypeEn,
                object_type_en: detail.object.objectTypeEn
            )
        } else {
            byID[summary.id] = InscriptionThumbMetadata(
                material_type_en: nil,
                object_type_en: summary.objectTypeEn
            )
        }
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    let data = try encoder.encode(byID)
    let tmpURL = outURL.appendingPathExtension("tmp.\(ProcessInfo.processInfo.processIdentifier)")
    try data.write(to: tmpURL, options: .atomic)
    if FileManager.default.fileExists(atPath: outURL.path) {
        try FileManager.default.removeItem(at: outURL)
    }
    try FileManager.default.moveItem(at: tmpURL, to: outURL)
    print("Wrote \(outURL.path): \(byID.count) inscription metadata records")
}

private func sha256Hex(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

let cli = parseArgs()

let engine = try Wurda(lexicons: cli.lexicons, inscriptions: cli.inscriptions, verify: .signed)
if cli.listInscriptionsOnly {
    let insList = try engine.inscriptions()
    if let metaOut = cli.inscriptionMetadataOut {
        try writeInscriptionMetadata(engine: engine, summaries: insList.inscriptions, to: metaOut)
    }
    let ids = Set(insList.inscriptions.map(\.id)).sorted()
    let content = ids.joined(separator: "\n") + (ids.isEmpty ? "" : "\n")
    if cli.out.path == "-" || cli.out.lastPathComponent == "-" {
        FileHandle.standardOutput.write(Data(content.utf8))
    } else {
        let tmpURL = cli.out.appendingPathExtension("tmp.\(ProcessInfo.processInfo.processIdentifier)")
        try Data(content.utf8).write(to: tmpURL, options: .atomic)
        if FileManager.default.fileExists(atPath: cli.out.path) {
            try FileManager.default.removeItem(at: cli.out)
        }
        try FileManager.default.moveItem(at: tmpURL, to: cli.out)
        print("Wrote \(cli.out.path): \(ids.count) inscription IDs")
    }
    exit(0)
}
let info = try engine.info()

let targetPackSummary: PackSummary?
let indexedLexiconURL: URL
if let lang = cli.primaryLanguage {
    if let matchIdx = info.packs.firstIndex(where: { $0.languages.contains(lang) }) {
        targetPackSummary = info.packs[matchIdx]
        if matchIdx < cli.lexicons.count {
            indexedLexiconURL = cli.lexicons[matchIdx]
        } else {
            // Fall back to probing individual pack metadata if pack ordering differs.
            var foundURL: URL?
            for url in cli.lexicons {
                if let single = try? Wurda(lexicons: [url], inscriptions: [], verify: .signed),
                   let singleInfo = try? single.info(),
                   singleInfo.packs.contains(where: { $0.languages.contains(lang) }) {
                    foundURL = url
                    break
                }
            }
            indexedLexiconURL = foundURL ?? cli.lexicons[0]
        }
    } else {
        targetPackSummary = info.packs.first
        indexedLexiconURL = cli.lexicons[0]
    }
} else {
    targetPackSummary = info.packs.first
    indexedLexiconURL = cli.lexicons[0]
}
let indexedLexiconData = try Data(contentsOf: indexedLexiconURL)
let packSHA = sha256Hex(indexedLexiconData)
let expectedCount = targetPackSummary.map { Int($0.counts.entries) }
    ?? info.packs.reduce(0) { $0 + Int($1.counts.entries) }
let effectiveLanguage = cli.primaryLanguage
let lexiconRelease = targetPackSummary?.dataVersion
let inscriptionsRelease = info.inscriptionsPacks?.first?.dataVersion ?? info.inscriptionsPack?.dataVersion

let limit: Int = 100
let maxDepth = 24
var visited = Set<String>()
var queue = (cli.alphabetMode == .dataDriven ? dataDrivenInitialPrefixes : initialPrefixes) + cli.extraInitials
var queueIndex = 0
var entriesById: [String: CollectedEntry] = [:]
var queries = 0

// Build exact carved entry set from all loaded inscription packs because
// `search()` may omit `label.inscriptions` for large multi-pack corpora.
var carvedEntryIDs = Set<String>()
if cli.includeCarvedField && !cli.inscriptions.isEmpty {
    let insList = try engine.inscriptions()
    for summary in insList.inscriptions {
        guard summary.attestsCount > 0 else { continue }
        if let detail = try? engine.inscription(summary.id) {
            for token in detail.tokens {
                for link in token.links {
                    carvedEntryIDs.insert(link.entry)
                }
            }
        }
    }
}

while queueIndex < queue.count {
    let prefix = queue[queueIndex]
    queueIndex += 1
    if visited.contains(prefix) { continue }
    visited.insert(prefix)

    let res = try engine.search(SearchRequest(
        query: prefix,
        language: effectiveLanguage,
        mode: .headword,
        limit: limit,
        typos: false,
        attestedOnly: false
    ))
    queries += 1

    for hit in res.hits {
        if let effectiveLanguage, hit.language != effectiveLanguage {
            continue
        }
        if entriesById[hit.entryId] == nil {
            entriesById[hit.entryId] = CollectedEntry(
                id: hit.entryId,
                lemma: hit.lemma,
                pos: hit.pos,
                wordClass: hit.class,
                gloss: hit.glossPreview,
                attested: hit.label.kind == .attested,
                carved: !hit.label.inscriptions.isEmpty || carvedEntryIDs.contains(hit.entryId)
            )
        }
    }

    if (res.truncated || res.hits.count >= limit) && prefix.count < maxDepth {
        for ch in childChars {
            let next = prefix + ch
            if !visited.contains(next) {
                queue.append(next)
            }
        }
    }
}

guard entriesById.count == expectedCount else {
    fputs("error: collected \(entriesById.count) unique entries, expected \(expectedCount) after \(queries) queries\n", stderr)
    exit(1)
}

let activeLetterOrder = cli.alphabetMode == .dataDriven ? dataDrivenLetterOrder : pgmcLetterOrder
let activeLetterRank = Dictionary(uniqueKeysWithValues: activeLetterOrder.enumerated().map { ($1, $0) })

let sorted = entriesById.values.sorted { a, b in
    let la = indexLetter(for: a.lemma, mode: cli.alphabetMode)
    let lb = indexLetter(for: b.lemma, mode: cli.alphabetMode)
    let ra = activeLetterRank[la] ?? (activeLetterOrder.count - 1)
    let rb = activeLetterRank[lb] ?? (activeLetterOrder.count - 1)
    if ra != rb { return ra < rb }
    if la != lb { return la < lb }
    let ka = sortKey(for: a.lemma, mode: cli.alphabetMode)
    let kb = sortKey(for: b.lemma, mode: cli.alphabetMode)
    if ka != kb { return ka < kb }
    if a.lemma != b.lemma { return a.lemma < b.lemma }
    return a.id < b.id
}

let fields = cli.includeCarvedField
    ? ["id", "lemma", "pos", "class", "gloss", "attested", "carved"]
    : ["id", "lemma", "pos", "class", "gloss", "attested"]

let payload = IndexPayload(
    lexiconRelease: lexiconRelease,
    inscriptionsRelease: inscriptionsRelease,
    packSha256: packSHA,
    count: sorted.count,
    fields: fields,
    entries: sorted.map { entry in
        var row: [RawJSON] = [
            .string(entry.id),
            .string(entry.lemma),
            .string(entry.pos),
            entry.wordClass.map(RawJSON.string) ?? .null,
            .string(entry.gloss),
            .bool(entry.attested),
        ]
        if cli.includeCarvedField {
            row.append(.bool(entry.carved))
        }
        return row
    }
)

let encoder = JSONEncoder()
encoder.outputFormatting = [.withoutEscapingSlashes]
let json = try encoder.encode(payload)
let tmpURL = cli.out.appendingPathExtension("tmp.\(ProcessInfo.processInfo.processIdentifier)")
try json.write(to: tmpURL, options: .atomic)
if FileManager.default.fileExists(atPath: cli.out.path) {
    try FileManager.default.removeItem(at: cli.out)
}
try FileManager.default.moveItem(at: tmpURL, to: cli.out)

print("Wrote \(cli.out.path): \(sorted.count) entries (\(queries) queries, \(json.count) bytes, packSha256=\(packSHA))")

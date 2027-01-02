import Foundation
import SwiftUI
import Testing
import Wurda
@testable import WurdaDictionaryCore

@Suite("BindruneHelper")
struct BindruneHelperTests {
    private let combos: [BindruneCombination] = [
        BindruneCombination(runes: "ᛆᚱ", letters: "ar", finds: 265, drawn: true),
        BindruneCombination(runes: "ᛅᚢᚴ", letters: "auk", finds: 1, drawn: true),
        BindruneCombination(runes: "ᛖᚱ", letters: "er", finds: 1, drawn: false),
    ]

    @Test("splits a sentence so that quoted runes can use the rune font")
    func scriptRuns() {
        #expect(BindruneHelper.scriptRuns("").isEmpty)
        #expect(BindruneHelper.scriptRuns("plain") == [.init(text: "plain", isRunic: false)])
        #expect(BindruneHelper.scriptRuns("ᛆ + ᚱ, a and r") == [
            .init(text: "ᛆ", isRunic: true),
            .init(text: " + ", isRunic: false),
            .init(text: "ᚱ", isRunic: true),
            .init(text: ", a and r", isRunic: false),
        ])
        #expect(BindruneHelper.scriptRuns("ᚺ\u{200D}ᛚ is") == [
            .init(text: "ᚺ\u{200D}ᛚ", isRunic: true),
            .init(text: " is", isRunic: false),
        ])
    }

    @Test("rune-aware text sets the rune font on runes only and keeps other attributes")
    @MainActor
    func runeAwareTextStyling() {
        var source = AttributedString("see ᛆ")
        source.foregroundColor = .red
        let styled = RuneAwareText.styled(source, runicFont: .title)
        #expect(String(styled.characters) == "see ᛆ")
        let runs = styled.runs.map { (String(styled[$0.range].characters), $0.font, $0.foregroundColor) }
        #expect(runs.count == 2)
        #expect(runs.first?.0 == "see " && runs.first?.1 == nil && runs.first?.2 == .red)
        #expect(runs.last?.0 == "ᛆ" && runs.last?.1 == .title && runs.last?.2 == .red)
    }

    @Test("splits plain text and contiguous bindrune sequences without cutting bindrunes")
    func splitRuns() {
        #expect(BindruneHelper.splitRuns("ᚺᛁᛏᛖ") == [.init(kind: .text, text: "ᚺᛁᛏᛖ")])
        #expect(BindruneHelper.splitRuns("ᚺ\u{200D}ᚨᚱᚨᛒᚨᚾᚨ\u{200D}ᛉ") == [
            .init(kind: .bindrune, text: "ᚺ\u{200D}ᚨ"),
            .init(kind: .text, text: "ᚱᚨᛒᚨᚾ"),
            .init(kind: .bindrune, text: "ᚨ\u{200D}ᛉ"),
        ])
        #expect(BindruneHelper.splitRuns("ᚠ\u{200D}ᛅ\u{200D}ᚢ ᚱ") == [
            .init(kind: .bindrune, text: "ᚠ\u{200D}ᛅ\u{200D}ᚢ"),
            .init(kind: .text, text: " ᚱ"),
        ])
        #expect(BindruneHelper.splitRuns("a\u{200D}b ᛆ\u{200D} ᚱ") == [
            .init(kind: .text, text: "a\u{200D}b ᛆ\u{200D} ᚱ"),
        ])
    }

    @Test("detects bindrunes and strips ZWJ")
    func detectAndStrip() {
        #expect(BindruneHelper.hasBindrune("ᛆ\u{200D}ᚱ") == true)
        #expect(BindruneHelper.hasBindrune("ᛆᚱ") == false)
        #expect(BindruneHelper.hasBindrune("a\u{200D}b") == false)
        #expect(BindruneHelper.hasBindrune(nil) == false)
        #expect(BindruneHelper.stripZWJ("ᛌᛁᚵᚢᚱᚦᚱ ᚮ\u{200D}ᚴ ᛆ\u{200D}ᚱᚿᛆ\u{200D}ᚱ") == "ᛌᛁᚵᚢᚱᚦᚱ ᚮᚴ ᛆᚱᚿᛆᚱ")
    }

    @Test("formats drawn 2-rune, drawn 3-rune, undrawn, and missing notes")
    func formatNotes() {
        #expect(BindruneHelper.formatNote(raw: "ᛆ\u{200D}ᚱ", combinations: combos) == .init(
            drawn: true,
            sign: "ᛆ\u{200D}ᚱ",
            heading: "Bindrune",
            body: "ᛆ + ᚱ, a and r on one stave"
        ))
        #expect(BindruneHelper.formatNote(raw: "ᛅ\u{200D}ᚢ\u{200D}ᚴ", combinations: combos) == .init(
            drawn: true,
            sign: "ᛅ\u{200D}ᚢ\u{200D}ᚴ",
            heading: "Bindrune",
            body: "ᛅ + ᚢ + ᚴ, a, u and k on one stave"
        ))
        #expect(BindruneHelper.formatNote(raw: "ᛖ\u{200D}ᚱ", combinations: combos) == .init(
            drawn: false,
            sign: "ᛖ\u{200D}ᚱ",
            heading: "Bindrune",
            body: "The carver joined these runes. Our font has no shape for them yet."
        ))
        #expect(BindruneHelper.formatNote(raw: "ᛏ\u{200D}ᚴ", combinations: combos) == .init(
            drawn: false,
            sign: "ᛏ\u{200D}ᚴ",
            heading: "Bindrune",
            body: "The carver joined these runes. Our font has no shape for them yet."
        ))
    }

    @Test("identifies supported pairings and inscription script keys")
    func pairingAndScriptSupport() {
        #expect(BindruneHelper.supportsBindrunes(pairingId: "gem-pro.elder-futhark") == true)
        #expect(BindruneHelper.supportsBindrunes(pairingId: "non.younger-futhark.long-branch") == true)
        #expect(BindruneHelper.supportsBindrunes(pairingId: "non.younger-futhark.short-twig") == true)
        #expect(BindruneHelper.supportsBindrunes(pairingId: "non.medieval-runes") == true)
        #expect(BindruneHelper.supportsBindrunes(pairingId: "non.younger-futhark.staveless") == false)
        #expect(BindruneHelper.supportsBindrunes(pairingId: "ang.futhorc") == false)
        #expect(BindruneHelper.supportsBindrunes(pairingId: "ofs.anglo-frisian-futhorc") == false)
        #expect(BindruneHelper.supportsBindrunes(pairingId: "got.gothic") == false)
        #expect(BindruneHelper.supportsBindrunes(pairingId: nil) == false)
    }

    @Test("filteredInscriptions ignores U+200D in queries and runes")
    func filterIgnoresZWJ() {
        let cfg = AppConfig(
            appDisplayName: "Test",
            languageName: "Test",
            languageCode: "non",
            defaultPairingId: "non.medieval-runes",
            scriptName: "Medieval",
            orthographyNote: "",
            lexiconPackPrefixes: ["lex"],
            inscriptionsPackPrefixes: ["ins"],
            macSidebarGroups: [],
            alphabetConfig: .protoGermanic,
            wordOfTheDayStrategy: .fixedList([]),
            carvedInRunes: [],
            settingsKeyPrefix: "test",
            licencesSubtitle: "",
            appLicenseSummary: "",
            fontCredits: [],
            appSourceURL: URL(string: "https://example.com")!
        )
        let summary = InscriptionSummary(
            id: "g-100",
            signum: "G 100",
            findPlace: InscriptionFindPlace(place: "Lye", parish: nil, district: nil, municipality: nil, country: "SE"),
            objectTypeSv: nil,
            objectTypeEn: "grave slab",
            dating: InscriptionDatingInfo(text: "1449", period: "medieval", yearFrom: 1449, yearTo: 1449),
            transliteration: "a^r",
            runes: "ᛆ\u{200D}ᚱ",
            runesReason: nil,
            attestsCount: 1,
            corpus: "medieval",
            corpusLabel: "Medieval"
        )
        let plainMatch = InscriptionFilterHelper.filteredInscriptions(
            [summary],
            query: "ᛆᚱ",
            selectedChipKey: nil,
            selectedCountry: nil,
            config: cfg
        )
        let joinedMatch = InscriptionFilterHelper.filteredInscriptions(
            [summary],
            query: "ᛆ\u{200D}ᚱ",
            selectedChipKey: nil,
            selectedCountry: nil,
            config: cfg
        )
        #expect(plainMatch.map(\.id) == ["g-100"])
        #expect(joinedMatch.map(\.id) == ["g-100"])
    }

    @Test("signals Wurda Runes font only when no custom runic font overrides it")
    func runesInputSignal() {
        #expect(WurdaRunesInputSignal.contentTypeRawValue == "net.wurda.runes")
        #expect(WurdaRunesInputSignal.contentTypeRawValue(forCustomRunicFontName: nil) == "net.wurda.runes")
        #expect(WurdaRunesInputSignal.contentTypeRawValue(forCustomRunicFontName: "BabelStoneRunicStaveless") == nil)
    }
}

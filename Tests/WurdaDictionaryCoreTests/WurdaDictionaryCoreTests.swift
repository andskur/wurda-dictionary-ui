import Foundation
import Testing
import Wurda
import WurdaDesign
@testable import WurdaDictionaryCore

@Suite("WurdaDictionaryCore")
struct WurdaDictionaryCoreTests {
    private static func makeSampleConfig(
        languageCode: String = "gem-pro",
        treatXAsAffixOnlyWithHyphen: Bool = false,
        alphabet: AlphabetConfig = .protoGermanic,
        wotdStrategy: WordOfTheDayStrategy = .attestedPool(allowedPOS: ["noun"], excludedIDs: [])
    ) -> AppConfig {
        AppConfig(
            appDisplayName: "Test Dictionary",
            languageName: "Test",
            languageCode: languageCode,
            defaultPairingId: "gem-pro.elder-futhark",
            scriptName: "Elder Futhark",
            orthographyNote: "Test note.",
            lexiconPackPrefixes: ["wurda-lexicon-test-"],
            inscriptionsPackPrefixes: ["wurda-inscriptions-test-"],
            accent: treatXAsAffixOnlyWithHyphen ? .blue : .red,
            alphabetConfig: alphabet,
            treatUnknownPOSAsAffixOnlyWithHyphen: treatXAsAffixOnlyWithHyphen,
            wordOfTheDayStrategy: wotdStrategy,
            carvedInRunes: [],
            licencesSubtitle: "Test",
            appLicenseSummary: "MIT",
            fontCredits: [],
            appSourceURL: URL(string: "https://example.com")!
        )
    }

    @Test("InscriptionRuneCompleteness detects complete DR 42 and incomplete IR 1")
    func runeCompletenessChecks() {
        // IR 1 example from engine fault specification
        let ir1Translit = "tomnal selshofoþ a soerþ þeta"
        let ir1Runes = "ᛏᚬᛘᚾᛅᛚ ᛅ"
        #expect(InscriptionRuneCompleteness.wordCount(in: ir1Translit) == 5)
        #expect(InscriptionRuneCompleteness.wordCount(in: ir1Runes) == 2)
        #expect(!InscriptionRuneCompleteness.isComplete(transliteration: ir1Translit, runes: ir1Runes))

        let fallback = InscriptionRuneCompleteness.displayLine(transliteration: ir1Translit, runes: ir1Runes)
        #expect(!fallback.isRunes)
        #expect(fallback.text == ir1Translit)
        #expect(fallback.notice == "Some runes of this inscription can't be shown yet.")

        // Side marks, paragraph marks, bars, and dividers are stripped before counting
        let marked = "§A haraltr:kunukR ¶ §B baþ | kaurua"
        #expect(InscriptionRuneCompleteness.wordCount(in: marked) == 4)
        let matchingRunes = "ᚼᛅᚱᛅᛚᛏᚱ᛬ᚴᚢᚾᚢᚴᛦ ᛒᛅᚦ ᚴᛅᚢᚱᚢᛅ"
        #expect(InscriptionRuneCompleteness.wordCount(in: matchingRunes) == 4)
        #expect(InscriptionRuneCompleteness.isComplete(transliteration: marked, runes: matchingRunes))

        let ok = InscriptionRuneCompleteness.displayLine(transliteration: marked, runes: matchingRunes)
        #expect(ok.isRunes)
        #expect(ok.text == matchingRunes)
        #expect(ok.notice == nil)
    }

    @Test("AppFormatting respects treatUnknownPOSAsAffixOnlyWithHyphen setting")
    func unknownPOSAffixRule() {
        let pgmc = Self.makeSampleConfig(treatXAsAffixOnlyWithHyphen: false)
        let non = Self.makeSampleConfig(languageCode: "non", treatXAsAffixOnlyWithHyphen: true)

        #expect(AppFormatting.humanPOS("x", lemma: "-an", config: pgmc) == "affix")
        #expect(AppFormatting.humanPOS("x", lemma: "foo", config: pgmc) == "affix")

        #expect(AppFormatting.humanPOS("x", lemma: "-an", config: non) == "affix")
        #expect(AppFormatting.humanPOS("x", lemma: "un-", config: non) == "affix")
        #expect(AppFormatting.humanPOS("x", lemma: "foo", config: non) == "")
        #expect(AppFormatting.humanClassLine(pos: "x", gender: nil, wordClass: nil, lemma: "foo", config: non) == "")
    }

    @Test("SearchMatchKind labels headword_variant explicitly")
    func searchMatchVariantLabel() {
        let match = SearchMatchKind(kind: .headwordVariant, edits: nil, sense: nil, slot: nil)
        #expect(AppFormatting.searchMatchLabel(match) == "Spelling variant")
        let formMatch = SearchMatchKind(kind: .form, edits: nil, sense: nil, slot: "Case=Nom|Number=Sing")
        #expect(AppFormatting.searchMatchLabel(formMatch) == "Form (Case=Nom|Number=Sing)")
    }

    @Test("WordIndex decodes both 6-field and 7-field formats and validates digest")
    func wordIndexDecodeFormats() throws {
        let digest = "abc123"
        let json6 = """
        {"format":1,"lexiconRelease":"1","inscriptionsRelease":"1","packSha256":"\(digest)","count":1,"fields":["id","lemma","pos","class","gloss","attested"],"entries":[["gem-pro/hurna-1","hurną","noun","noun.a.n","horn",true]]}
        """
        let index6 = try WordIndex.decode(data: Data(json6.utf8), expectedPackSHA256: digest)
        #expect(index6.count == 1)
        #expect(index6.entries[0].attested == true)
        #expect(index6.entries[0].carved == true)

        let json7 = """
        {"format":1,"lexiconRelease":"1","inscriptionsRelease":"1","packSha256":"\(digest)","count":1,"fields":["id","lemma","pos","class","gloss","attested","carved"],"entries":[["non/konungr-1","konungr","noun","noun.a.m","a king",true,false]]}
        """
        let index7 = try WordIndex.decode(data: Data(json7.utf8), expectedPackSHA256: digest)
        #expect(index7.count == 1)
        #expect(index7.entries[0].attested == true)
        #expect(index7.entries[0].carved == false)
    }

    @Test("WordIndexBrowsing supports PGmc folded order and Old Norse data-driven letters")
    func wordIndexAlphabetModes() {
        let entries = [
            WordIndex.Entry(id: "1", lemma: "akr", pos: "noun", wordClass: nil, gloss: "field", attested: true, carved: false),
            WordIndex.Entry(id: "2", lemma: "ár", pos: "noun", wordClass: nil, gloss: "year", attested: true, carved: true),
            WordIndex.Entry(id: "3", lemma: "þing", pos: "noun", wordClass: nil, gloss: "assembly", attested: true, carved: true),
            WordIndex.Entry(id: "4", lemma: "ǫnd", pos: "noun", wordClass: nil, gloss: "breath", attested: true, carved: false),
        ]

        let folded = WordIndexBrowsing.sections(from: entries, filter: .all, alphabet: .protoGermanic)
        #expect(folded.map(\.displayTitle) == ["A", "O", "Þ"])

        let dataDriven = WordIndexBrowsing.sections(from: entries, filter: .all, alphabet: .oldNorse)
        #expect(dataDriven.map(\.displayTitle) == ["A", "Á", "Þ", "Ǫ"])

        let carvedOnly = WordIndexBrowsing.sections(from: entries, filter: .carved, alphabet: .oldNorse)
        #expect(carvedOnly.flatMap(\.entries).map(\.id) == ["2", "3"])
    }

    @Test("FeaturedContent picks from attested pool or fixed list deterministically")
    func featuredWordOfTheDayStrategies() {
        let index = WordIndex(
            lexiconRelease: "1",
            inscriptionsRelease: "1",
            packSha256: "deadbeef",
            count: 3,
            entries: [
                WordIndex.Entry(id: "a", lemma: "alfa", pos: "noun", wordClass: nil, gloss: "a", attested: true, carved: false),
                WordIndex.Entry(id: "b", lemma: "beta", pos: "noun", wordClass: nil, gloss: "b", attested: true, carved: true),
                WordIndex.Entry(id: "c", lemma: "gamma", pos: "verb", wordClass: nil, gloss: "c", attested: true, carved: false),
            ]
        )
        let poolConfig = Self.makeSampleConfig(wotdStrategy: .attestedPool(allowedPOS: ["noun"], excludedIDs: ["a"]))
        #expect(FeaturedContent.wordOfTheDayPool(from: index, config: poolConfig).map(\.id) == ["b"])
        #expect(FeaturedContent.pickWordOfTheDay(from: index, config: poolConfig)?.id == "b")

        let fixedConfig = Self.makeSampleConfig(wotdStrategy: .fixedList([
            AppConfig.FeaturedCarvedItem(entryId: "c", signum: "DR 1")
        ]))
        #expect(FeaturedContent.wordOfTheDayPool(from: index, config: fixedConfig).map(\.id) == ["c"])
        #expect(FeaturedContent.pickWordOfTheDay(from: index, config: fixedConfig)?.id == "c")
    }

    @Test("ParadigmGridBuilder formats Definite/Indefinite tables with No article and With article")
    func definiteNominalTable() {
        let reconstructed = Label(kind: .reconstructed, inscriptions: [], checkedAgainst: nil)
        let rows = [
            ParadigmRow(slot: "Case=Nom|Definite=Ind|Number=Sing", forms: [ParadigmForm(form: "konungr", origin: "generated", runeKeys: [], label: reconstructed)]),
            ParadigmRow(slot: "Case=Nom|Definite=Def|Number=Sing", forms: [ParadigmForm(form: "konungrinn", origin: "generated", runeKeys: [], label: reconstructed)]),
            ParadigmRow(slot: "Case=Nom|Definite=Ind|Number=Plur", forms: [ParadigmForm(form: "konungar", origin: "generated", runeKeys: [], label: reconstructed)]),
            ParadigmRow(slot: "Case=Nom|Definite=Def|Number=Plur", forms: [ParadigmForm(form: "konungarnir", origin: "generated", runeKeys: [], label: reconstructed)]),
        ]
        let view = ParadigmGridBuilder.build(rows: rows)
        #expect(view.kind == .nominal)
        #expect(view.tables.count == 2)
        #expect(view.tables[0].cornerHeader == "Singular")
        #expect(view.tables[0].columns == ["No article", "With article"])
        #expect(view.tables[0].rows[0].cells[0][0].form == "konungr")
        #expect(view.tables[0].rows[0].cells[1][0].form == "konungrinn")
        #expect(view.tables[1].cornerHeader == "Plural")
        #expect(view.tables[1].rows[0].cells[1][0].form == "konungarnir")
    }

    @Test("SavedWordsSyncEngine preserves saved words across offline edits and removals")
    func savedWordsSyncMerge() {
        var phone = SavedWordsSyncState()
        var watch = SavedWordsSyncState()
        SavedWordsSyncEngine.recordSave(entryId: "a", savedAt: "2026-12-27T01:00:00Z", in: &phone, nowMs: 100)
        SavedWordsSyncEngine.recordSave(entryId: "b", savedAt: "2026-12-27T01:00:01Z", in: &watch, nowMs: 200)
        let merged = SavedWordsSyncEngine.merge(local: phone, remote: watch)
        let words = SavedWordsSyncEngine.materializeSavedWords(from: merged, existingOrder: [])
        #expect(words.map(\.entryId) == ["a", "b"])

        var watchRemove = merged
        SavedWordsSyncEngine.recordRemove(entryId: "a", in: &watchRemove, nowMs: 300)
        let afterRemove = SavedWordsSyncEngine.merge(local: phone, remote: watchRemove)
        #expect(SavedWordsSyncEngine.materializeSavedWords(from: afterRemove, existingOrder: words).map(\.entryId) == ["b"])
    }
}

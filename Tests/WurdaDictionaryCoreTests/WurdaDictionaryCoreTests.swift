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

        #expect(WordIndexBrowsing.indexLetter(for: "ǿx", alphabet: .oldNorse) == "ø")
        #expect(WordIndexBrowsing.indexLetter(for: "œx", alphabet: .oldNorse) == "ø")
        #expect(WordIndexBrowsing.indexLetter(for: "öl", alphabet: .oldNorse) == "ǫ")
        #expect(WordIndexBrowsing.indexLetter(for: "ǽvi", alphabet: .oldNorse) == "æ")
        #expect(WordIndexBrowsing.indexLetter(for: "ár", alphabet: .oldNorse) == "á")
        #expect(WordIndexBrowsing.indexLetter(for: "þing", alphabet: .oldNorse) == "þ")
        #expect(WordIndexBrowsing.indexLetter(for: "ęr", alphabet: .oldNorse) == "e")
        #expect(WordIndexBrowsing.indexLetter(for: "īss", alphabet: .oldNorse) == "i")
        #expect(WordIndexBrowsing.indexLetter(for: "ᚠ", alphabet: .oldNorse) == "-")
        #expect(WordIndexBrowsing.indexLetter(for: "ꝥ", alphabet: .oldNorse) == "-")
        #expect(WordIndexBrowsing.indexLetter(for: "ꝧ", alphabet: .oldNorse) == "-")
        #expect(!AlphabetConfig.oldNorse.letterOrder.contains("œ"))
        #expect(!AlphabetConfig.oldNorse.letterOrder.contains("ǿ"))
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

    @Test("webEntryURL percent-encodes non-ASCII entry IDs exactly once")
    func webEntryURLEncoding() {
        let config = Self.makeSampleConfig()
        let url = config.webEntryURL(for: "non/þórr-1")
        #expect(url != nil)
        #expect(url?.absoluteString == "https://app.wurda.net/entry/non/%C3%BE%C3%B3rr-1")
        #expect(url?.absoluteString.contains("%25") == false)
    }

    @Test("KindFilter preserves PGD defaults and gates Carved behind includeCarved")
    func kindFilterDefaults() {
        #expect(WordIndexBrowsing.KindFilter.all.rawValue == "All kinds")
        #expect(!WordIndexBrowsing.KindFilter.allCases.contains(.carved))
        #expect(!WordIndexBrowsing.KindFilter.availableFilters(includeCarved: false).contains(.carved))
        #expect(WordIndexBrowsing.KindFilter.availableFilters(includeCarved: true).contains(.carved))
    }

    @Test("ParadigmGridBuilder humanSlot formats Definite=Ind and Definite=Def")
    func humanSlotDefinite() {
        #expect(ParadigmGridBuilder.humanSlot("Case=Nom|Definite=Ind|Number=Sing") == "nominative indefinite singular")
        #expect(ParadigmGridBuilder.humanSlot("Case=Nom|Definite=Def|Number=Sing") == "nominative definite singular")
    }

    @Test("AppConfig default texts and feature flags preserve Proto-Germanic 2.1.0 defaults")
    func appConfigDefaultsMatchPGD() {
        let config = Self.makeSampleConfig()
        #expect(config.wordPageSectionOrder == .descendantsBeforeEtymology)
        #expect(!config.showExternalWebLinks)
        #expect(!config.checkInscriptionRuneCompleteness)
        #expect(!config.showTranslationCard)
        #expect(!config.showNormalizedReadingCard)
        #expect(!config.showWordVariantRunes)
        #expect(!config.showGroupedMeaningsCard)
        #expect(config.attestedLabelExplanation.contains("early runic carving"))
        #expect(config.reconstructedLabelExplanation.contains("later Germanic languages"))
        #expect(config.reconstructedLabelExplanation.contains("*wulfaz or *stainaz"))
        #expect(SavedDataStore.fileName == "wurda-saved-v1.json")
        #expect(SavedWordsSyncStore.fileName == "wurda-saved-sync-v1.json")
    }

    @Test("SavedDataStore round-trips and AppState with nil URLs does not write to disk")
    @MainActor
    func savedDataStoreAndInMemoryAppState() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("wurda-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent(SavedDataStore.fileName)
        let original = SavedDataStore.PersistedState(
            savedWords: [SavedWordRecord(entryId: "gem-pro/hurna-1", savedAt: "2026-12-27T01:00:00.000Z")],
            drafts: [DraftRecord(id: "d1", name: "Test", separator: .space, items: [], createdAt: "2026-12-27T01:00:00.000Z", updatedAt: "2026-12-27T01:00:00.000Z")]
        )
        SavedDataStore.save(original, to: fileURL)
        let reloaded = SavedDataStore.load(from: fileURL)
        #expect(reloaded == original)

        let state = AppState(config: Self.makeSampleConfig(), savedDataURL: nil, syncStateURL: nil)
        #expect(state.catalog == nil)
        #expect(state.config.runesReadExample == "ᚺᛁᛚᛞᛁᛉ")
        #expect(state.config.showInscriptionCountryFilter == false)
        #expect(state.config.nameBuilderFallbackSignum == "DR 12")
        #expect(state.config.nameBuilderFallbackText.contains("Hlewagastiz"))
        #expect(state.savedWords.isEmpty)
        state.toggleSaved("gem-pro/wulfaz-1")
        #expect(state.isSaved("gem-pro/wulfaz-1"))
    }

    @Test("EngineService reports missing pack, missing signature, and digest mismatch errors")
    func engineServiceErrorPaths() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("wurda-err-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // Missing pack via bundle lookup
        let emptyBundle = try #require(Bundle(url: tempDir))
        do {
            _ = try EngineService.loadFromBundle(config: Self.makeSampleConfig(), bundle: emptyBundle)
            Issue.record("Expected missingLexiconPack error")
        } catch let error as PackStartupError {
            if case .missingLexiconPack = error {
                // expected
            } else {
                Issue.record("Unexpected PackStartupError: \(error)")
            }
        }

        // Empty pack URL list
        do {
            _ = try EngineService.loadFromFiles(lexiconURLs: [], inscriptionsURLs: [], wordIndexURL: nil)
            Issue.record("Expected missingLexiconPack error")
        } catch let error as PackStartupError {
            #expect(error == .missingLexiconPack("primary"))
        }

        // WordIndex digest mismatch
        let badJSON = """
        {"format":1,"lexiconRelease":"1","inscriptionsRelease":"1","packSha256":"aaaa","count":0,"fields":["id","lemma","pos","class","gloss","attested"],"entries":[]}
        """
        do {
            _ = try WordIndex.decode(data: Data(badJSON.utf8), expectedPackSHA256: "bbbb")
            Issue.record("Expected packDigestMismatch")
        } catch let error as WordIndex.LoadError {
            #expect(error == .packDigestMismatch(expected: "bbbb", actual: "aaaa"))
        }
    }

    @Test("AppConfig iOS defaults preserve Proto-Germanic 2.1.0 values")
    func appConfigIOSDefaultsMatchPGD() {
        let cfg = Self.makeSampleConfig()
        #expect(cfg.runesReadExample == "ᚺᛁᛚᛞᛁᛉ")
        #expect(cfg.runesWriteExample == "hurną")
        #expect(cfg.verseExample == "hurną")
        #expect(cfg.verseEasyToRhymeLemmas == ["hurną", "stainaz", "dagaz", "landą", "handuz", "harjaz"])
        #expect(cfg.inscriptionsSearchPlaceholder == "Search signum, place, object or runes")
        #expect(cfg.labelsGuideMenuSubtitle == "Attested, reconstructed, and what the asterisk means")
        #expect(cfg.nameBuilderDefaultFirst == "wulfa")
        #expect(cfg.nameBuilderDefaultSecond == "harjaz")
        #expect(cfg.showHeadwordVariantMatchNote == false)
        #expect(cfg.runeKeyboardOverrideKeys.count == 24)
        #expect(cfg.runeKeyboardOverrideKeys[12].rune == "ᛇ")
        #expect(cfg.runeKeyboardOverrideKeys[13].rune == "ᛈ")
        #expect(cfg.runeKeyboardOverrideKeys.suffix(3).map(\.letter) == ["ŋ", "d", "o"])
    }

    @Test("RunicCatalogHelper respects PGD override, prefers standard over kylver, and falls back safely")
    func runicCatalogHelperKeyboardAndChips() {
        let letters = [
            ScriptLetter(id: "i2", char: "ᛇ", translit: "ï", aett: 2, sounds: [], disputed: false),
            ScriptLetter(id: "p", char: "ᛈ", translit: "p", aett: 2, sounds: [], disputed: false),
            ScriptLetter(id: "f", char: "ᚠ", translit: "f", aett: 1, sounds: [], disputed: false),
        ]
        let script = ScriptSummary(
            id: "elder-futhark",
            name: "Elder Futhark",
            rulePackVersion: "1",
            letters: letters,
            rowOrders: [
                "kylver": ["p", "i2", "f"],
                "standard": ["f", "i2", "p"],
            ]
        )
        let variant = RuneVariantInfo(
            pairingId: "gem-pro.elder-futhark",
            scriptId: "elder-futhark",
            scriptName: "Elder Futhark",
            orthographyId: "ef",
            keyFamily: nil,
            fontNote: nil,
            basis: BasisRef(kind: "attested", textId: "test", text: "test")
        )
        let altVariant = RuneVariantInfo(
            pairingId: "non.younger-futhark-long",
            scriptId: "elder-futhark",
            scriptName: "Younger Futhark",
            orthographyId: "yf-long",
            keyFamily: "long-branch",
            fontNote: nil,
            basis: BasisRef(kind: "attested", textId: "test", text: "test")
        )
        let catalog = Catalog(
            languages: [LanguageInfo(code: "gem-pro", name: "Proto-Germanic", hasLoadedPack: true, variants: [variant, altVariant])],
            scripts: [script],
            variants: [variant, altVariant]
        )

        // Default PGD config uses override keys (ï before p, ending ŋ d o)
        let pgdCfg = Self.makeSampleConfig()
        let pgdKeys = RunicCatalogHelper.keyboardKeys(for: "gem-pro.elder-futhark", in: catalog, config: pgdCfg)
        #expect(pgdKeys.count == 24)
        #expect(pgdKeys[12].letter == "ï")
        #expect(pgdKeys[13].letter == "p")

        // Without override keys, prefers "standard" over alphabetically earlier "kylver"
        let catalogCfg = AppConfig(
            appDisplayName: "Test",
            languageName: "Test",
            languageCode: "gem-pro",
            defaultPairingId: "missing.pairing",
            scriptName: "Elder Futhark",
            orthographyNote: "",
            lexiconPackPrefixes: ["lex"],
            inscriptionsPackPrefixes: ["ins"],
            alphabetConfig: .protoGermanic,
            wordOfTheDayStrategy: .fixedList([]),
            carvedInRunes: [],
            runeKeyboardOverrideKeys: [],
            licencesSubtitle: "",
            appLicenseSummary: "",
            fontCredits: [],
            appSourceURL: URL(string: "https://example.com")!
        )
        let stdKeys = RunicCatalogHelper.keyboardKeys(for: "gem-pro.elder-futhark", in: catalog, config: catalogCfg)
        #expect(stdKeys.map(\.letter) == ["f", "ï", "p"])
        #expect(RunicCatalogHelper.defaultPairingId(from: catalog, config: catalogCfg) == "gem-pro.elder-futhark")
        #expect(RunicCatalogHelper.chipTitle(for: altVariant) == "Younger Futhark (Long Branch)")
        #expect(RunicCatalogHelper.chipTitle(for: variant) == "Elder Futhark")

        // Explicit row order wins when configured
        let kylverCfg = AppConfig(
            appDisplayName: "Test",
            languageName: "Test",
            languageCode: "gem-pro",
            defaultPairingId: "gem-pro.elder-futhark",
            scriptName: "Elder Futhark",
            orthographyNote: "",
            lexiconPackPrefixes: ["lex"],
            inscriptionsPackPrefixes: ["ins"],
            alphabetConfig: .protoGermanic,
            wordOfTheDayStrategy: .fixedList([]),
            carvedInRunes: [],
            runeKeyboardRowOrder: "kylver",
            runeKeyboardOverrideKeys: [],
            licencesSubtitle: "",
            appLicenseSummary: "",
            fontCredits: [],
            appSourceURL: URL(string: "https://example.com")!
        )
        let kylverKeys = RunicCatalogHelper.keyboardKeys(for: "gem-pro.elder-futhark", in: catalog, config: kylverCfg)
        #expect(kylverKeys.map(\.letter) == ["p", "ï", "f"])
    }

    @Test("DictionarySearchHelper splits primary, secondary, and typo hits and deduplicates merges")
    func dictionarySearchHelperSplitAndMerge() {
        let cfg = AppConfig(
            appDisplayName: "Old Norse Dictionary",
            languageName: "Old Norse",
            languageCode: "non",
            secondaryLanguageCodes: ["gmq-ogt"],
            secondaryLanguageSectionTitles: ["gmq-ogt": "Old Gutnish"],
            defaultPairingId: "non.younger-futhark-long",
            scriptName: "Younger Futhark",
            orthographyNote: "",
            lexiconPackPrefixes: ["lex"],
            inscriptionsPackPrefixes: ["ins"],
            alphabetConfig: .oldNorse,
            wordOfTheDayStrategy: .fixedList([]),
            carvedInRunes: [],
            licencesSubtitle: "",
            appLicenseSummary: "",
            fontCredits: [],
            appSourceURL: URL(string: "https://example.com")!
        )
        let primaryHit = SearchHit(
            entryId: "non/konungr-1",
            language: "non",
            lemma: "konungr",
            pos: "noun",
            gender: "m",
            class: nil,
            glossPreview: "king",
            matched: SearchMatchKind(kind: .gloss, edits: nil, sense: nil, slot: nil),
            score: 100,
            label: Label(kind: .attested, inscriptions: [], checkedAgainst: nil)
        )
        let secondaryHit = SearchHit(
            entryId: "gmq-ogt/cunungr-1",
            language: "gmq-ogt",
            lemma: "cunungr",
            pos: "noun",
            gender: "m",
            class: nil,
            glossPreview: "king",
            matched: SearchMatchKind(kind: .gloss, edits: nil, sense: nil, slot: nil),
            score: 90,
            label: Label(kind: .attested, inscriptions: [], checkedAgainst: nil)
        )
        let typoHit = SearchHit(
            entryId: "non/konr-1",
            language: "non",
            lemma: "konr",
            pos: "noun",
            gender: "m",
            class: nil,
            glossPreview: "noble",
            matched: SearchMatchKind(kind: .headwordTypo, edits: 1, sense: nil, slot: nil),
            score: 50,
            label: Label(kind: .attested, inscriptions: [], checkedAgainst: nil)
        )
        let merged = DictionarySearchHelper.mergeHits([[primaryHit], [secondaryHit, primaryHit, typoHit]])
        #expect(merged.count == 3)

        let split = DictionarySearchHelper.splitSearchHits(merged, config: cfg)
        #expect(split.primaryHits.map(\.entryId) == ["non/konungr-1"])
        #expect(split.secondarySections.count == 1)
        #expect(split.secondarySections[0].title == "Old Gutnish")
        #expect(split.secondarySections[0].hits.map(\.entryId) == ["gmq-ogt/cunungr-1"])
        #expect(split.typoHits.map(\.entryId) == ["non/konr-1"])
        #expect(split.orderedEntryIDs == ["non/konungr-1", "gmq-ogt/cunungr-1", "non/konr-1"])
    }

    @Test("InscriptionFilterHelper filters by chip prefix and country and formats empty state")
    func inscriptionFilterHelperChipCountryAndEmptyState() {
        let cfg = AppConfig(
            appDisplayName: "Test",
            languageName: "Old Norse",
            languageCode: "non",
            defaultPairingId: "non.younger-futhark-long",
            scriptName: "Younger Futhark",
            orthographyNote: "",
            lexiconPackPrefixes: ["lex"],
            inscriptionsPackPrefixes: ["ins"],
            alphabetConfig: .oldNorse,
            inscriptionFilterChips: [
                .init(key: "all", title: "All", corpusPrefix: nil),
                .init(key: "dr", title: "DR", corpusPrefix: "DR "),
            ],
            wordOfTheDayStrategy: .fixedList([]),
            carvedInRunes: [],
            licencesSubtitle: "",
            appLicenseSummary: "",
            fontCredits: [],
            appSourceURL: URL(string: "https://example.com")!
        )
        let dr = InscriptionSummary(
            id: "DR 42",
            signum: "DR 42",
            findPlace: InscriptionFindPlace(place: "Jelling", parish: nil, district: nil, municipality: nil, country: "DK"),
            objectTypeSv: nil,
            objectTypeEn: "runestone",
            dating: InscriptionDatingInfo(text: "965", period: "viking-age", yearFrom: 965, yearTo: 965),
            transliteration: "haraltr",
            runes: "ᚼᛅᚱᛅᛚᛏᚱ",
            attestsCount: 0
        )
        let ir = InscriptionSummary(
            id: "IR 1",
            signum: "IR 1",
            findPlace: InscriptionFindPlace(place: "Dublin", parish: nil, district: nil, municipality: nil, country: "IE"),
            objectTypeSv: nil,
            objectTypeEn: "runestone",
            dating: InscriptionDatingInfo(text: "1000", period: "viking-age", yearFrom: 1000, yearTo: 1000),
            transliteration: "kuni",
            runes: nil,
            attestsCount: 0
        )
        #expect(InscriptionFilterHelper.availableCountries(in: [dr, ir]).count == 2)
        #expect(InscriptionFilterHelper.filteredInscriptions([dr, ir], query: "", selectedChipKey: "dr", selectedCountry: nil, config: cfg).map(\.id) == ["DR 42"])
        #expect(InscriptionFilterHelper.filteredInscriptions([dr, ir], query: "", selectedChipKey: "all", selectedCountry: "IE", config: cfg).map(\.id) == ["IR 1"])

        let viking = InscriptionSummary(
            id: "u-316",
            signum: "U 316",
            findPlace: InscriptionFindPlace(place: nil, parish: nil, district: nil, municipality: nil, country: "SE"),
            objectTypeSv: nil,
            objectTypeEn: nil,
            dating: InscriptionDatingInfo(text: "", period: "viking", yearFrom: nil, yearTo: nil),
            transliteration: "test",
            runes: nil,
            attestsCount: 0,
            corpus: "viking-age"
        )
        let gotland = InscriptionSummary(
            id: "g-1",
            signum: "G 1",
            findPlace: InscriptionFindPlace(place: nil, parish: nil, district: nil, municipality: nil, country: "SE"),
            objectTypeSv: nil,
            objectTypeEn: nil,
            dating: InscriptionDatingInfo(text: "", period: "medieval", yearFrom: nil, yearTo: nil),
            transliteration: "test",
            runes: nil,
            attestsCount: 0,
            corpus: "gotland-medieval"
        )
        let corpusCfg = AppConfig(
            appDisplayName: "Test",
            languageName: "Test",
            languageCode: "tst",
            defaultPairingId: "tst.runes",
            scriptName: "Test",
            orthographyNote: "",
            lexiconPackPrefixes: ["lex"],
            inscriptionsPackPrefixes: ["ins"],
            alphabetConfig: .oldNorse,
            inscriptionFilterChips: [
                AppConfig.InscriptionFilterChip(key: "viking-age", title: "Viking Age", corpusPrefix: "viking-age"),
                AppConfig.InscriptionFilterChip(key: "gotland-medieval", title: "Gotland", corpusPrefix: "gotland-medieval"),
            ],
            wordOfTheDayStrategy: .fixedList([]),
            carvedInRunes: [],
            licencesSubtitle: "",
            appLicenseSummary: "",
            fontCredits: [],
            appSourceURL: URL(string: "https://example.com")!
        )
        #expect(InscriptionFilterHelper.filteredInscriptions([viking, gotland], query: "", selectedChipKey: "viking-age", selectedCountry: nil, config: corpusCfg).map(\.signum) == ["U 316"])
        #expect(InscriptionFilterHelper.filteredInscriptions([viking, gotland], query: "", selectedChipKey: "gotland-medieval", selectedCountry: nil, config: corpusCfg).map(\.signum) == ["G 1"])
        #expect(InscriptionFilterHelper.emptyStateMessage(query: "", hasActiveFilter: true) == "No inscriptions matched these filters.")
        #expect(InscriptionFilterHelper.emptyStateMessage(query: "xyz", hasActiveFilter: false) == "No inscriptions matched \u{201C}xyz\u{201D}.")
    }

    @Test("MoreMenuVisibility follows configured iosTabs")
    func moreMenuVisibilityMatchesTabs() {
        let pgdCfg = Self.makeSampleConfig()
        #expect(MoreMenuVisibility.showInscriptions(config: pgdCfg) == true)
        #expect(MoreMenuVisibility.showVerse(config: pgdCfg) == false)

        let onCfg = AppConfig(
            appDisplayName: "Old Norse Dictionary",
            languageName: "Old Norse",
            languageCode: "non",
            defaultPairingId: "non.younger-futhark-long",
            scriptName: "Younger Futhark",
            orthographyNote: "",
            lexiconPackPrefixes: ["lex"],
            inscriptionsPackPrefixes: ["ins"],
            iosTabs: [.words, .runes, .inscriptions, .saved, .more],
            alphabetConfig: .oldNorse,
            wordOfTheDayStrategy: .fixedList([]),
            carvedInRunes: [],
            licencesSubtitle: "",
            appLicenseSummary: "",
            fontCredits: [],
            appSourceURL: URL(string: "https://example.com")!
        )
        #expect(MoreMenuVisibility.showInscriptions(config: onCfg) == false)
        #expect(MoreMenuVisibility.showVerse(config: onCfg) == true)
    }

    @Test("AppConfig macOS defaults preserve Proto-Germanic 2.1.0 values")
    func appConfigMacDefaultsMatchPGD() {
        let cfg = Self.makeSampleConfig()
        #expect(cfg.macWordsSearchPlaceholder == "Search words")
        #expect(cfg.macInscriptionsSearchPlaceholder == "Search inscriptions")
        #expect(cfg.macWindowAutosaveName == "ProtoGermanicDictionaryMainWindow")
        #expect(cfg.macPreferredInscriptionSignum == "DR 12")
    }
}

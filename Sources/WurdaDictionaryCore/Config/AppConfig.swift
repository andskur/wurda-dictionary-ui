import Foundation
import SwiftUI
import WurdaDesign

/// Supported tabs for iOS and iPadOS dictionary apps.
public enum DictionaryTab: String, CaseIterable, Identifiable, Sendable {
    case words
    case runes
    case verse
    case inscriptions
    case saved
    case more

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .words: return "Words"
        case .runes: return "Runes"
        case .verse: return "Verse"
        case .inscriptions: return "Inscriptions"
        case .saved: return "Saved"
        case .more: return "More"
        }
    }

    public var systemImage: String {
        switch self {
        case .words: return "book"
        case .runes: return "character.textbox"
        case .verse: return "text.alignleft"
        case .inscriptions: return "scroll"
        case .saved: return "bookmark"
        case .more: return "ellipsis.circle"
        }
    }
}

/// Supported sidebar destinations for macOS dictionary apps.
public enum DictionaryMacItem: String, CaseIterable, Identifiable, Sendable {
    case words
    case inscriptions
    case wordOfTheDay
    case carvedInRunes
    case runes
    case names
    case verse
    case savedWords
    case compare
    case drafts

    public var id: String { rawValue }

    public var defaultTitle: String {
        switch self {
        case .words: return "Words"
        case .inscriptions: return "Inscriptions"
        case .wordOfTheDay: return "Word of the day"
        case .carvedInRunes: return "Carved in runes"
        case .runes: return "Runes"
        case .names: return "Names"
        case .verse: return "Verse"
        case .savedWords: return "Saved words"
        case .compare: return "Compare"
        case .drafts: return "Drafts"
        }
    }

    public var defaultSystemImage: String {
        switch self {
        case .words: return "book"
        case .inscriptions: return "scroll"
        case .wordOfTheDay: return "sun.max"
        case .carvedInRunes: return "oval.portrait"
        case .runes: return "character.textbox"
        case .names: return "person.text.rectangle"
        case .verse: return "text.alignleft"
        case .savedWords: return "bookmark"
        case .compare: return "rectangle.split.2x1"
        case .drafts: return "square.and.pencil"
        }
    }
}

/// One labelled group in the macOS sidebar.
public struct MacSidebarGroupConfig: Identifiable, Sendable, Equatable {
    public var id: String { title }
    public let title: String
    public let items: [DictionaryMacItem]

    public init(title: String, items: [DictionaryMacItem]) {
        self.title = title
        self.items = items
    }
}

/// Controls section order on compact (iPhone) word pages.
public enum WordPageSectionOrder: Sendable, Equatable {
    /// Descendants before Etymology (Proto-Germanic 2.1.0 layout).
    case descendantsBeforeEtymology
    /// Etymology before Descendants.
    case etymologyBeforeDescendants
}

/// Controls how word list rows display attestation / carving pills.
public enum WordRowBadgeMode: Sendable, Equatable {
    /// Show "attested" or "reconstructed" badge on every row.
    case attestationStatus
    /// Show only "carved" on words that appear in an inscription; no "attested" pill.
    case carvedOnly
}

/// Controls how the A-to-Z word index groups initial letters.
public struct AlphabetConfig: Sendable, Equatable {
    public enum Mode: Sendable, Equatable {
        /// Strip diacritics and fold characters using `foldMap` into `letterOrder`.
        case folded
        /// Preserve distinct accented/special initial letters listed in `letterOrder`
        /// and append any additional initial letters discovered in the data.
        case dataDriven
    }

    public let mode: Mode
    public let letterOrder: [String]
    public let foldMap: [String: String]
    public let displayOverrides: [String: String]

    public init(
        mode: Mode,
        letterOrder: [String],
        foldMap: [String: String] = [:],
        displayOverrides: [String: String] = ["þ": "Þ", "ð": "Ð", "-": "-"]
    ) {
        self.mode = mode
        self.letterOrder = letterOrder
        self.foldMap = foldMap
        self.displayOverrides = displayOverrides
    }

    public static let protoGermanic = AlphabetConfig(
        mode: .folded,
        letterOrder: Array("abcdefghijklmnopqrst").map(String.init) + ["þ"] + Array("uvwxyz").map(String.init) + ["-"],
        foldMap: ["ƕ": "h", "æ": "a", "ǫ": "o"],
        displayOverrides: ["þ": "Þ", "-": "-"]
    )

    public static let oldNorse = AlphabetConfig(
        mode: .dataDriven,
        letterOrder: [
            "a", "á", "b", "c", "d", "ð", "e", "é", "f", "g", "h", "i", "í", "j", "k",
            "l", "m", "n", "o", "ó", "p", "q", "r", "s", "t", "u", "ú", "v", "w", "x",
            "y", "ý", "z", "þ", "æ", "ø", "ǫ", "ǫ\u{0301}", "-",
        ],
        foldMap: [
            "ö": "ǫ", "ǭ": "ǫ", "ǽ": "æ", "ǣ": "æ", "ǿ": "ø", "œ": "ø",
            "ę": "e", "ī": "i", "ꝥ": "-", "ꝧ": "-",
            "ᚠ": "-", "ᚢ": "-", "ᚦ": "-", "ᚬ": "-", "ᚭ": "-", "ᚱ": "-", "ᚴ": "-",
            "ᛁ": "-", "ᛅ": "-", "ᛆ": "-", "ᛋ": "-", "ᛏ": "-", "ᛐ": "-", "ᛒ": "-",
            "ᛘ": "-", "ᛚ": "-", "ᛦ": "-",
        ],
        displayOverrides: [
            "ð": "Ð", "þ": "Þ", "æ": "Æ", "ø": "Ø", "ǫ": "Ǫ", "ǫ\u{0301}": "Ǫ\u{0301}", "-": "-",
        ]
    )
}

/// Controls how Word of the Day chooses its daily entry.
public enum WordOfTheDayStrategy: Sendable, Equatable {
    case attestedPool(allowedPOS: Set<String>, excludedIDs: Set<String>)
    case fixedList([AppConfig.FeaturedCarvedItem])
}

/// Single configuration value passed once at app launch to configure the shared
/// dictionary screens and services without language-specific conditionals.
public struct AppConfig: Sendable, Equatable {
    public struct FontCredit: Sendable, Equatable, Identifiable {
        public var id: String { name }
        public let name: String
        public let copyright: String
        public let licenseName: String

        public init(name: String, copyright: String, licenseName: String = "SIL OFL 1.1") {
            self.name = name
            self.copyright = copyright
            self.licenseName = licenseName
        }
    }

    public struct DictionaryCredit: Sendable, Equatable, Identifiable {
        public var id: String { title }
        public let title: String
        public let body: String
        public let licenseName: String?
        public let licenseURL: URL?

        public init(title: String, body: String, licenseName: String? = nil, licenseURL: URL? = nil) {
            self.title = title
            self.body = body
            self.licenseName = licenseName
            self.licenseURL = licenseURL
        }
    }

    public struct PhotosCredit: Sendable, Equatable {
        public struct SourceLink: Sendable, Equatable, Identifiable {
            public var id: String { url.absoluteString }
            public let name: String
            public let url: URL

            public init(name: String, url: URL) {
                self.name = name
                self.url = url
            }
        }

        public let summary: String
        public let collectionTitle: String
        public let collectionURL: URL
        public let sources: [SourceLink]

        public init(
            summary: String,
            collectionTitle: String = "Inscription photo collection",
            collectionURL: URL,
            sources: [SourceLink]
        ) {
            self.summary = summary
            self.collectionTitle = collectionTitle
            self.collectionURL = collectionURL
            self.sources = sources
        }
    }

    public struct FeaturedCarvedItem: Identifiable, Sendable, Equatable {
        public var id: String { entryId }
        public let entryId: String
        public let signum: String

        public init(entryId: String, signum: String) {
            self.entryId = entryId
            self.signum = signum
        }
    }

    public struct ExampleSearchItem: Identifiable, Sendable, Equatable {
        public var id: String { query }
        public let query: String
        public let label: String
        public let hint: String

        public init(query: String, label: String, hint: String) {
            self.query = query
            self.label = label
            self.hint = hint
        }
    }

    public struct RuneKeyboardKeyConfig: Sendable, Equatable {
        public let rune: String
        public let letter: String

        public init(rune: String, letter: String) {
            self.rune = rune
            self.letter = letter
        }

        /// Default 24-key sequence preserving Proto-Germanic 2.1.0 Read keyboard layout.
        public static let protoGermanicDefault: [RuneKeyboardKeyConfig] = [
            RuneKeyboardKeyConfig(rune: "ᚠ", letter: "f"),
            RuneKeyboardKeyConfig(rune: "ᚢ", letter: "u"),
            RuneKeyboardKeyConfig(rune: "ᚦ", letter: "þ"),
            RuneKeyboardKeyConfig(rune: "ᚨ", letter: "a"),
            RuneKeyboardKeyConfig(rune: "ᚱ", letter: "r"),
            RuneKeyboardKeyConfig(rune: "ᚲ", letter: "k"),
            RuneKeyboardKeyConfig(rune: "ᚷ", letter: "g"),
            RuneKeyboardKeyConfig(rune: "ᚹ", letter: "w"),
            RuneKeyboardKeyConfig(rune: "ᚺ", letter: "h"),
            RuneKeyboardKeyConfig(rune: "ᚾ", letter: "n"),
            RuneKeyboardKeyConfig(rune: "ᛁ", letter: "i"),
            RuneKeyboardKeyConfig(rune: "ᛃ", letter: "j"),
            RuneKeyboardKeyConfig(rune: "ᛇ", letter: "ï"),
            RuneKeyboardKeyConfig(rune: "ᛈ", letter: "p"),
            RuneKeyboardKeyConfig(rune: "ᛉ", letter: "z"),
            RuneKeyboardKeyConfig(rune: "ᛊ", letter: "s"),
            RuneKeyboardKeyConfig(rune: "ᛏ", letter: "t"),
            RuneKeyboardKeyConfig(rune: "ᛒ", letter: "b"),
            RuneKeyboardKeyConfig(rune: "ᛖ", letter: "e"),
            RuneKeyboardKeyConfig(rune: "ᛗ", letter: "m"),
            RuneKeyboardKeyConfig(rune: "ᛚ", letter: "l"),
            RuneKeyboardKeyConfig(rune: "ᛜ", letter: "ŋ"),
            RuneKeyboardKeyConfig(rune: "ᛞ", letter: "d"),
            RuneKeyboardKeyConfig(rune: "ᛟ", letter: "o"),
        ]
    }

    public struct InscriptionFilterChip: Identifiable, Sendable, Equatable {
        public var id: String { key }
        public let key: String
        public let title: String
        public let corpusPrefix: String?

        public init(key: String, title: String, corpusPrefix: String?) {
            self.key = key
            self.title = title
            self.corpusPrefix = corpusPrefix
        }
    }

    // Identity and language
    public let appDisplayName: String
    public let languageName: String
    public let languageCode: String
    public let secondaryLanguageCodes: [String]
    public let secondaryLanguageSectionTitles: [String: String]
    public let defaultPairingId: String
    public let scriptName: String
    public let orthographyNote: String
    public let customRunicFontByScriptId: [String: String]

    // Packs and index
    public let packsSubdirectory: String
    public let photosSubdirectory: String?
    public let mapSubdirectory: String?
    public let lexiconPackPrefixes: [String]
    public let inscriptionsPackPrefixes: [String]
    public let wordIndexResourceName: String
    public let wordIndexExtension: String

    // Visual theme
    public let accent: WurdaAccent

    // Navigation and features
    public let iosTabs: [DictionaryTab]
    public let macSidebarGroups: [MacSidebarGroupConfig]
    public let showNameBuilder: Bool

    // Alphabet, word list, and POS display
    public let alphabetConfig: AlphabetConfig
    public let wordRowBadgeMode: WordRowBadgeMode
    public let showCarvedFilter: Bool
    public let treatUnknownPOSAsAffixOnlyWithHyphen: Bool

    // Inscription filters
    public let inscriptionFilterChips: [InscriptionFilterChip]

    // Featured content and examples
    public let wordOfTheDayStrategy: WordOfTheDayStrategy
    public let carvedInRunes: [FeaturedCarvedItem]
    public let exampleSearches: [ExampleSearchItem]
    public let runesWriteExample: String
    public let verseExample: String
    public let verseEasyToRhymeLemmas: [String]
    public let runeKeyboardRowOrder: String?
    public let runeKeyboardOverrideKeys: [RuneKeyboardKeyConfig]

    // Persistence compatibility
    public let savedDataFileName: String
    public let syncStateFileName: String
    public let settingsKeyPrefix: String

    // Credits and licences
    public let inscriptionsCredit: String
    public let mapOutlineCredit: String
    public let mapPlacesCredit: String
    public let mapFacetsCredit: String
    public let licencesSubtitle: String
    public let wiktionaryCreditShort: String
    public let wiktionaryCreditFull: String
    public let wiktionaryLicenseName: String
    public let inscriptionsLicenseName: String
    public let additionalDictionaryCredits: [DictionaryCredit]
    public let photosCredit: PhotosCredit?
    public let appLicenseSummary: String
    public let fontCredits: [FontCredit]

    // Links
    public let externalWebBaseURL: URL
    public let issueReportBaseURLString: String
    public let dataReleasesURL: URL
    public let wiktionaryLicenseURL: URL
    public let inscriptionsLicenseURL: URL
    public let inscriptionsSourceURL: URL
    public let silOFLLicenseURL: URL
    public let appSourceURL: URL

    // Feature toggles (default to Proto-Germanic 2.1.0 behaviour)
    public let wordPageSectionOrder: WordPageSectionOrder
    public let showExternalWebLinks: Bool
    public let showTranslationCard: Bool
    public let showNormalizedReadingCard: Bool
    public let showWordVariantRunes: Bool
    public let showGroupedMeaningsCard: Bool
    public let showHeadwordVariantMatchNote: Bool
    public let inscriptionsSourceLinkTitle: String
    public let labelsGuideMenuSubtitle: String

    // Configurable interface text
    public let wordSearchPlaceholder: String
    public let macWordsSearchPlaceholder: String
    public let inscriptionsSearchPlaceholder: String
    public let macInscriptionsSearchPlaceholder: String
    public let macWindowAutosaveName: String
    public let macPreferredInscriptionSignum: String?
    public let runesWriteHintText: String
    public let runesReadExample: String
    public let showInscriptionCountryFilter: Bool
    public let nameBuilderDefaultFirst: String
    public let nameBuilderDefaultSecond: String
    public let nameBuilderFallbackSignum: String
    public let nameBuilderFallbackText: String
    public let savedWordsPrivacyNotePhone: String
    public let savedWordsPrivacyNoteOther: String
    public let attestedLabelExplanation: String
    public let reconstructedLabelExplanation: String
    public let generatedFormsExplanation: String
    public let showNameBuilderLabelsGuide: Bool

    public init(
        appDisplayName: String,
        languageName: String,
        languageCode: String,
        secondaryLanguageCodes: [String] = [],
        secondaryLanguageSectionTitles: [String: String] = [:],
        defaultPairingId: String,
        scriptName: String,
        orthographyNote: String,
        customRunicFontByScriptId: [String: String] = [:],
        packsSubdirectory: String = "Packs",
        photosSubdirectory: String? = nil,
        mapSubdirectory: String? = nil,
        lexiconPackPrefixes: [String],
        inscriptionsPackPrefixes: [String],
        wordIndexResourceName: String = "word-index",
        wordIndexExtension: String = "json",
        accent: WurdaAccent = .red,
        iosTabs: [DictionaryTab] = [.words, .runes, .verse, .saved, .more],
        macSidebarGroups: [MacSidebarGroupConfig] = [
            MacSidebarGroupConfig(title: "Dictionary", items: [.words, .wordOfTheDay, .carvedInRunes]),
            MacSidebarGroupConfig(title: "Tools", items: [.runes, .names, .verse]),
            MacSidebarGroupConfig(title: "Library", items: [.savedWords, .compare, .drafts]),
        ],
        showNameBuilder: Bool = true,
        alphabetConfig: AlphabetConfig,
        wordRowBadgeMode: WordRowBadgeMode = .attestationStatus,
        showCarvedFilter: Bool = false,
        treatUnknownPOSAsAffixOnlyWithHyphen: Bool = false,
        inscriptionFilterChips: [InscriptionFilterChip] = [],
        wordOfTheDayStrategy: WordOfTheDayStrategy,
        carvedInRunes: [FeaturedCarvedItem],
        exampleSearches: [ExampleSearchItem] = [],
        runesWriteExample: String = "hurną",
        verseExample: String = "hurną",
        verseEasyToRhymeLemmas: [String] = ["hurną", "stainaz", "dagaz", "landą", "handuz", "harjaz"],
        runeKeyboardRowOrder: String? = nil,
        runeKeyboardOverrideKeys: [RuneKeyboardKeyConfig] = RuneKeyboardKeyConfig.protoGermanicDefault,
        savedDataFileName: String = "wurda-saved-v1.json",
        syncStateFileName: String = "wurda-saved-sync-v1.json",
        settingsKeyPrefix: String = "",
        inscriptionsCredit: String = "Based on the Scandinavian Runic-text Database, Uppsala University (ODbL)",
        mapOutlineCredit: String = "Map outline: Natural Earth (public domain)",
        mapPlacesCredit: String = "Find places: Rundata (ODbL 1.0 / DbCL 1.0); towns and sites: Wikidata (CC0)",
        mapFacetsCredit: String = "Filter data: derived from Rundata (ODbL 1.0 / DbCL 1.0) and RuneS (CC BY-SA 4.0)",
        licencesSubtitle: String,
        wiktionaryCreditShort: String = "Dictionary data: Wiktionary via kaikki.org (CC BY-SA 4.0).",
        wiktionaryCreditFull: String = "Dictionary data: English Wiktionary contributors via kaikki.org (wiktextract; Tatu Ylonen, LREC 2022) and Wurda contributors, licensed under CC BY-SA 4.0.",
        wiktionaryLicenseName: String = "CC BY-SA 4.0",
        inscriptionsLicenseName: String = "ODbL 1.0",
        additionalDictionaryCredits: [DictionaryCredit] = [],
        photosCredit: PhotosCredit? = nil,
        appLicenseSummary: String,
        fontCredits: [FontCredit],
        externalWebBaseURL: URL = URL(string: "https://app.wurda.net")!,
        issueReportBaseURLString: String = "https://github.com/andskur/wurda-lexicon-data/issues/new",
        dataReleasesURL: URL = URL(string: "https://github.com/andskur/wurda-lexicon-data/releases")!,
        wiktionaryLicenseURL: URL = URL(string: "https://creativecommons.org/licenses/by-sa/4.0/")!,
        inscriptionsLicenseURL: URL = URL(string: "https://opendatacommons.org/licenses/odbl/1-0/")!,
        inscriptionsSourceURL: URL = URL(string: "https://www.nordiska.uu.se/forskn/samnord.htm")!,
        silOFLLicenseURL: URL = URL(string: "https://scripts.sil.org/OFL")!,
        appSourceURL: URL,
        wordPageSectionOrder: WordPageSectionOrder = .descendantsBeforeEtymology,
        showExternalWebLinks: Bool = false,
        showTranslationCard: Bool = false,
        showNormalizedReadingCard: Bool = false,
        showWordVariantRunes: Bool = false,
        showGroupedMeaningsCard: Bool = false,
        showHeadwordVariantMatchNote: Bool = false,
        inscriptionsSourceLinkTitle: String = "Rundata source",
        labelsGuideMenuSubtitle: String = "Attested, reconstructed, and what the asterisk means",
        wordSearchPlaceholder: String = "English, a word or one of its forms",
        macWordsSearchPlaceholder: String = "Search words",
        inscriptionsSearchPlaceholder: String = "Search signum, place, object or runes",
        macInscriptionsSearchPlaceholder: String = "Search inscriptions",
        macWindowAutosaveName: String = "ProtoGermanicDictionaryMainWindow",
        macPreferredInscriptionSignum: String? = "DR 12",
        runesWriteHintText: String? = nil,
        runesReadExample: String = "ᚺᛁᛚᛞᛁᛉ",
        showInscriptionCountryFilter: Bool = false,
        nameBuilderDefaultFirst: String = "wulfa",
        nameBuilderDefaultSecond: String = "harjaz",
        nameBuilderFallbackSignum: String = "DR 12",
        nameBuilderFallbackText: String = "hlewa- \u{201C}fame\u{201D} + -gastiz \u{201C}stranger, guest\u{201D} gives Hlewagastiz, on the Gallehus horn (DR 12).",
        savedWordsPrivacyNotePhone: String = "Saved words stay on your iPhone and Apple Watch. There is no account.",
        savedWordsPrivacyNoteOther: String = "Saved words stay on this device. There is no account.",
        attestedLabelExplanation: String? = nil,
        reconstructedLabelExplanation: String? = nil,
        generatedFormsExplanation: String = "Every generated table form and every draft inscription is always labelled reconstructed, even when its spelling happens to match a carved word.",
        showNameBuilderLabelsGuide: Bool? = nil
    ) {
        self.appDisplayName = appDisplayName
        self.languageName = languageName
        self.languageCode = languageCode
        self.secondaryLanguageCodes = secondaryLanguageCodes
        self.secondaryLanguageSectionTitles = secondaryLanguageSectionTitles
        self.defaultPairingId = defaultPairingId
        self.scriptName = scriptName
        self.orthographyNote = orthographyNote
        self.customRunicFontByScriptId = customRunicFontByScriptId
        self.packsSubdirectory = packsSubdirectory
        self.photosSubdirectory = photosSubdirectory
        self.mapSubdirectory = mapSubdirectory
        self.lexiconPackPrefixes = lexiconPackPrefixes
        self.inscriptionsPackPrefixes = inscriptionsPackPrefixes
        self.wordIndexResourceName = wordIndexResourceName
        self.wordIndexExtension = wordIndexExtension
        self.accent = accent
        self.iosTabs = iosTabs
        self.macSidebarGroups = macSidebarGroups
        self.showNameBuilder = showNameBuilder
        self.alphabetConfig = alphabetConfig
        self.wordRowBadgeMode = wordRowBadgeMode
        self.showCarvedFilter = showCarvedFilter
        self.treatUnknownPOSAsAffixOnlyWithHyphen = treatUnknownPOSAsAffixOnlyWithHyphen
        self.inscriptionFilterChips = inscriptionFilterChips
        self.wordOfTheDayStrategy = wordOfTheDayStrategy
        self.carvedInRunes = carvedInRunes
        self.exampleSearches = exampleSearches
        self.runesWriteExample = runesWriteExample
        self.verseExample = verseExample
        self.verseEasyToRhymeLemmas = verseEasyToRhymeLemmas
        self.runeKeyboardRowOrder = runeKeyboardRowOrder
        self.runeKeyboardOverrideKeys = runeKeyboardOverrideKeys
        self.savedDataFileName = savedDataFileName
        self.syncStateFileName = syncStateFileName
        self.settingsKeyPrefix = settingsKeyPrefix
        self.inscriptionsCredit = inscriptionsCredit
        self.mapOutlineCredit = mapOutlineCredit
        self.mapPlacesCredit = mapPlacesCredit
        self.mapFacetsCredit = mapFacetsCredit
        self.licencesSubtitle = licencesSubtitle
        self.wiktionaryCreditShort = wiktionaryCreditShort
        self.wiktionaryCreditFull = wiktionaryCreditFull
        self.wiktionaryLicenseName = wiktionaryLicenseName
        self.inscriptionsLicenseName = inscriptionsLicenseName
        self.additionalDictionaryCredits = additionalDictionaryCredits
        self.photosCredit = photosCredit
        self.appLicenseSummary = appLicenseSummary
        self.fontCredits = fontCredits
        self.externalWebBaseURL = externalWebBaseURL
        self.issueReportBaseURLString = issueReportBaseURLString
        self.dataReleasesURL = dataReleasesURL
        self.wiktionaryLicenseURL = wiktionaryLicenseURL
        self.inscriptionsLicenseURL = inscriptionsLicenseURL
        self.inscriptionsSourceURL = inscriptionsSourceURL
        self.silOFLLicenseURL = silOFLLicenseURL
        self.appSourceURL = appSourceURL
        self.wordPageSectionOrder = wordPageSectionOrder
        self.showExternalWebLinks = showExternalWebLinks
        self.showTranslationCard = showTranslationCard
        self.showNormalizedReadingCard = showNormalizedReadingCard
        self.showWordVariantRunes = showWordVariantRunes
        self.showGroupedMeaningsCard = showGroupedMeaningsCard
        self.showHeadwordVariantMatchNote = showHeadwordVariantMatchNote
        self.inscriptionsSourceLinkTitle = inscriptionsSourceLinkTitle
        self.labelsGuideMenuSubtitle = labelsGuideMenuSubtitle
        self.wordSearchPlaceholder = wordSearchPlaceholder
        self.macWordsSearchPlaceholder = macWordsSearchPlaceholder
        self.inscriptionsSearchPlaceholder = inscriptionsSearchPlaceholder
        self.macInscriptionsSearchPlaceholder = macInscriptionsSearchPlaceholder
        self.macWindowAutosaveName = macWindowAutosaveName
        self.macPreferredInscriptionSignum = macPreferredInscriptionSignum
        self.runesWriteHintText = runesWriteHintText ?? "Type a \(languageName) word or name. English is not turned into runes."
        self.runesReadExample = runesReadExample
        self.showInscriptionCountryFilter = showInscriptionCountryFilter
        self.nameBuilderDefaultFirst = nameBuilderDefaultFirst
        self.nameBuilderDefaultSecond = nameBuilderDefaultSecond
        self.nameBuilderFallbackSignum = nameBuilderFallbackSignum
        self.nameBuilderFallbackText = nameBuilderFallbackText
        self.savedWordsPrivacyNotePhone = savedWordsPrivacyNotePhone
        self.savedWordsPrivacyNoteOther = savedWordsPrivacyNoteOther
        self.attestedLabelExplanation = attestedLabelExplanation ?? "The word is matched to a real early runic carving in the bundled inscriptions pack. Only headword runes that match a carving of the whole word are marked attested."
        self.reconstructedLabelExplanation = reconstructedLabelExplanation ?? "The word or form is reconstructed from later Germanic languages using comparative linguistics. A leading asterisk (*) marks a reconstructed form, such as *wulfaz or *stainaz."
        self.generatedFormsExplanation = generatedFormsExplanation
        self.showNameBuilderLabelsGuide = showNameBuilderLabelsGuide ?? showNameBuilder
    }

    /// Returns the URL for an entry page on the companion web app.
    /// `URLComponents.path` performs percent-encoding once, so raw entry IDs are passed directly.
    public func webEntryURL(for entryID: String) -> URL? {
        var components = URLComponents(url: externalWebBaseURL, resolvingAgainstBaseURL: false)
        components?.path = "/entry/\(entryID)"
        return components?.url
    }

    /// Returns a custom PostScript font name for a runic script ID, if configured.
    public func customRunicFontName(forScriptId scriptId: String?) -> String? {
        guard let scriptId else { return nil }
        return customRunicFontByScriptId[scriptId]
    }

    /// Returns the custom runic font name for an inscription's `runeVariant`, falling back to `fallback`.
    public func inscriptionRunicFontName(runeVariant: [String]?, fallback: String? = nil) -> String? {
        if runeVariant?.contains("staveless") == true,
           let staveless = customRunicFontByScriptId["younger-futhark.staveless"] {
            return staveless
        }
        return fallback
    }
}

private struct WurdaAppConfigKey: EnvironmentKey {
    static let defaultValue: AppConfig? = nil
}

public extension EnvironmentValues {
    var wurdaAppConfig: AppConfig? {
        get { self[WurdaAppConfigKey.self] }
        set { self[WurdaAppConfigKey.self] = newValue }
    }
}

public extension View {
    /// Supplies the active `AppConfig` and applies its `WurdaAccent` to the view hierarchy.
    func wurdaAppConfig(_ config: AppConfig) -> some View {
        self
            .environment(\.wurdaAppConfig, config)
            .wurdaAccent(config.accent)
    }
}

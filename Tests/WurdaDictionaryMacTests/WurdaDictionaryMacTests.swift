#if os(macOS)
import CoreText
import Foundation
import SwiftUI
import Testing
import WurdaDesign
@testable import WurdaDictionaryCore
@testable import WurdaDictionaryMac

@Suite("WurdaDictionaryMac")
struct WurdaDictionaryMacTests {
    private static func makeConfig(prefix: String = "", groups: [MacSidebarGroupConfig]? = nil) -> AppConfig {
        AppConfig(
            appDisplayName: "Test Dictionary",
            languageName: "Test",
            languageCode: "tst",
            defaultPairingId: "tst.runes",
            scriptName: "Test Runes",
            orthographyNote: "",
            lexiconPackPrefixes: ["lex"],
            inscriptionsPackPrefixes: ["ins"],
            macSidebarGroups: groups ?? [
                MacSidebarGroupConfig(title: "Dictionary", items: [.words, .wordOfTheDay, .carvedInRunes]),
                MacSidebarGroupConfig(title: "Tools", items: [.runes, .names, .verse]),
                MacSidebarGroupConfig(title: "Library", items: [.savedWords, .compare, .drafts]),
            ],
            alphabetConfig: .protoGermanic,
            wordOfTheDayStrategy: .fixedList([]),
            carvedInRunes: [],
            settingsKeyPrefix: prefix,
            licencesSubtitle: "",
            appLicenseSummary: "",
            fontCredits: [],
            appSourceURL: URL(string: "https://example.com")!
        )
    }

    @Test("MacAppModel exposes 9 default sidebar items with shortcuts 1-9 and persists keys with prefix")
    @MainActor
    func sidebarAndPersistence() throws {
        let suiteName = "wurda-mac-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let pgdModel = MacAppModel(config: Self.makeConfig(prefix: ""), defaults: defaults)
        #expect(pgdModel.availableItems.count == 9)
        #expect(pgdModel.shortcutCharacter(for: .words) == "1")
        #expect(pgdModel.shortcutCharacter(for: .drafts) == "9")
        pgdModel.selectSection(.verse)
        pgdModel.columnVisibility = .doubleColumn
        #expect(defaults.string(forKey: "mac.selectedSection") == "verse")
        #expect(defaults.string(forKey: "mac.columnVisibility") == "doubleColumn")

        let reloadedPGD = MacAppModel(config: Self.makeConfig(prefix: ""), defaults: defaults)
        #expect(reloadedPGD.selectedSection == .verse)
        #expect(reloadedPGD.columnVisibility == .doubleColumn)

        let onModel = MacAppModel(config: Self.makeConfig(prefix: "non."), defaults: defaults)
        onModel.selectSection(.runes)
        #expect(defaults.string(forKey: "non.mac.selectedSection") == "runes")
        #expect(defaults.string(forKey: "mac.selectedSection") == "verse")
    }

    @Test("MacAppModel guards actions when items are omitted from sidebar config")
    @MainActor
    func guardsMissingSidebarItems() throws {
        let suiteName = "wurda-mac-guard-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let minimalGroups = [MacSidebarGroupConfig(title: "Dictionary", items: [.words, .inscriptions])]
        let model = MacAppModel(config: Self.makeConfig(prefix: "min.", groups: minimalGroups), defaults: defaults)
        #expect(model.selectedSection == .words)
        model.requestExportSavedData()
        model.requestImportSavedData()
        model.compareCurrentWord()
        #expect(model.selectedSection == .words)
        #expect(model.requestExportNonce == 0)
        #expect(model.requestImportNonce == 0)

        model.openInscriptionInCarved("DR 42")
        #expect(model.selectedSection == .inscriptions)
    }

    @Test("MacNavigationHistory deduplicates consecutive destinations and tracks back/forward")
    func navigationHistory() {
        var history = MacNavigationHistory()
        history.seedIfEmpty(.word("a"))
        history.open(.word("a"))
        #expect(!history.canGoBack)
        history.open(.word("b"))
        history.open(.inscription("DR 12"))
        #expect(history.canGoBack)
        #expect(history.goBack() == .word("b"))
        #expect(history.canGoForward)
        #expect(history.goForward() == .inscription("DR 12"))
    }

    @Test("MacNavigationHistory tracks independent scroll offsets per step across back/forward and duplicate destinations")
    func navigationHistoryScrollOffsets() {
        var history = MacNavigationHistory()
        history.seedIfEmpty(.word("a"))
        let stepA1 = history.currentEntryID!
        history.updateScrollOffset(420, forEntryID: stepA1)

        history.open(.word("b"))
        let stepB = history.currentEntryID!
        #expect(stepB != stepA1)
        #expect(history.currentScrollOffsetY == 0)
        history.updateScrollOffset(910, forEntryID: stepB)

        history.open(.word("a"))
        let stepA2 = history.currentEntryID!
        #expect(stepA2 != stepA1)
        #expect(history.currentScrollOffsetY == 0)
        history.updateScrollOffset(125, forEntryID: stepA2)

        #expect(history.goBack() == .word("b"))
        #expect(history.currentEntryID == stepB)
        #expect(history.currentScrollOffsetY == 910)

        #expect(history.goBack() == .word("a"))
        #expect(history.currentEntryID == stepA1)
        #expect(history.currentScrollOffsetY == 420)

        #expect(history.goForward() == .word("b"))
        #expect(history.currentScrollOffsetY == 910)

        #expect(history.goForward() == .word("a"))
        #expect(history.currentEntryID == stepA2)
        #expect(history.currentScrollOffsetY == 125)
    }

    @Test("MacAppModel syncs live scroll offsets into history and prunes discarded forward entries")
    @MainActor
    func liveScrollOffsetsSyncAndPrune() throws {
        let suiteName = "wurda-mac-scroll-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let model = MacAppModel(config: Self.makeConfig(prefix: "scr."), defaults: defaults)
        model.selectSection(.words)
        model.wordsHistory.seedIfEmpty(.word("a"))
        let idA = model.wordsHistory.currentEntryID!
        model.setLiveScrollOffset(320, for: "words:\(idA)")
        model.setLiveScrollOffset(500, for: "carved-list")

        model.openDestination(.word("b"), in: .words)
        let idB = model.wordsHistory.currentEntryID!
        #expect(model.wordsHistory.backEntries.first?.scrollOffsetY == 320)
        model.setLiveScrollOffset(640, for: "words:\(idB)")

        model.goBack()
        #expect(model.wordsHistory.currentEntryID == idA)
        #expect(model.wordsHistory.forwardEntries.first?.scrollOffsetY == 640)

        // Opening a new destination drops forward entry B and must prune its live offset.
        model.openDestination(.word("c"), in: .words)
        #expect(model.liveScrollOffset(for: "words:\(idB)", fallback: -1) == -1)
        #expect(model.liveScrollOffset(for: "words:\(idA)") == 320)
        #expect(model.liveScrollOffset(for: "carved-list") == 500)
    }

    @Test("WurdaDictionaryMacRootView exposes expected default window size")
    @MainActor
    func defaultWindowSize() {
        #expect(WurdaDictionaryMacRootView.defaultWindowSize == CGSize(width: 1320, height: 840))
    }

    @Test("MacRuneImageRenderer uses Wurda Runes with Noto fallback by default and preserves custom font names")
    @MainActor
    func runeShareImageRendersWithWurdaRunesAndFallback() throws {
        WurdaFonts.registerAll()
        let baseCT = WurdaTypography.runicCTFont(WurdaFonts.wurdaRunes, size: 24)
        #expect((CTFontCopyPostScriptName(baseCT) as String) == WurdaFonts.wurdaRunes.postScriptName)
        let fallbackCT = CTFontCreateForString(baseCT, "\u{16A5}" as CFString, CFRange(location: 0, length: 1))
        #expect((CTFontCopyPostScriptName(fallbackCT) as String) == WurdaFonts.notoSansRunic.postScriptName)

        let payload = MacRuneSharePayload(
            runes: "ᚺᛟᚱᚾᚨ \u{16A5}",
            transliteration: "horna w",
            labelKind: "reconstructed",
            scriptName: "Elder Futhark"
        )
        let image = try #require(MacRuneImageRenderer.renderImage(payload))
        #expect(image.size.width > 0)
        #expect(image.size.height > 0)

        let customPayload = MacRuneSharePayload(
            runes: "ᚢᚢᛚᚠ",
            transliteration: "uulf",
            labelKind: "reconstructed",
            scriptName: "Staveless runes",
            runicFontName: "BabelStoneRunicStaveless"
        )
        let customImage = try #require(MacRuneImageRenderer.renderImage(customPayload))
        #expect(customImage.size.width > 0)
        #expect(customImage.size.height > 0)
    }
}
#endif

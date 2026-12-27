#if os(macOS)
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

    @Test("WurdaDictionaryMacRootView exposes expected default window size")
    @MainActor
    func defaultWindowSize() {
        #expect(WurdaDictionaryMacRootView.defaultWindowSize == CGSize(width: 1320, height: 840))
    }
}
#endif

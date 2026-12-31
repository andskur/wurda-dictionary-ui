#if os(macOS)
import Foundation
import Testing
import Wurda
import WurdaMapUI
@testable import WurdaDictionaryCore
@testable import WurdaDictionaryMac

@Suite("MacMapState")
struct MacMapStateTests {
    private static func makeConfig() -> AppConfig {
        AppConfig(
            appDisplayName: "Test Dictionary",
            languageName: "Test",
            languageCode: "tst",
            defaultPairingId: "tst.runes",
            scriptName: "Test Runes",
            orthographyNote: "",
            mapSubdirectory: "Map",
            lexiconPackPrefixes: ["lex"],
            inscriptionsPackPrefixes: ["ins"],
            macSidebarGroups: [
                MacSidebarGroupConfig(title: "Dictionary", items: [.words, .inscriptions, .wordOfTheDay]),
                MacSidebarGroupConfig(title: "Tools", items: [.runes, .verse]),
            ],
            alphabetConfig: .oldNorse,
            wordOfTheDayStrategy: .fixedList([]),
            carvedInRunes: [],
            settingsKeyPrefix: "macmap.",
            licencesSubtitle: "",
            appLicenseSummary: "",
            fontCredits: [],
            appSourceURL: URL(string: "https://example.com")!
        )
    }

    @Test("Back to map and goBack clear detail overlay without resetting map camera or selection")
    @MainActor
    func backToMapPreservesCamera() throws {
        let suite = "wurda-mac-map-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let config = Self.makeConfig()
        let macModel = MacAppModel(config: config, defaults: defaults)
        let browser = InscriptionsBrowserState(config: config, defaults: defaults)

        macModel.selectSection(.inscriptions)
        browser.viewMode = .map
        browser.camera = MapCamera(cx: 120.5, cy: -80.25, zoom: 1.8)
        browser.selectedSpotKey = "59.8500,17.6400"

        macModel.openInscriptionInCarved("u-1", showBackToMap: true)
        #expect(macModel.carvedShowingDetailOverMap == true)
        #expect(macModel.canGoBack == true)

        macModel.goBack()
        #expect(macModel.carvedShowingDetailOverMap == false)
        #expect(browser.camera == MapCamera(cx: 120.5, cy: -80.25, zoom: 1.8))
        #expect(browser.selectedSpotKey == "59.8500,17.6400")

        // Opening without map mode does not enable Back to the map.
        macModel.openInscriptionInCarved("u-1")
        #expect(macModel.carvedShowingDetailOverMap == false)
    }

    @Test("Opening an inscription from another section while Inscriptions is in Map mode shows detail with Back to map")
    @MainActor
    func openFromOtherSectionInMapMode() throws {
        let suite = "wurda-mac-map-cross-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let config = Self.makeConfig()
        let macModel = MacAppModel(config: config, defaults: defaults)
        let browser = InscriptionsBrowserState(config: config, defaults: defaults)

        browser.viewMode = .map
        browser.camera = MapCamera(cx: 50, cy: 20, zoom: 2.0)
        macModel.selectSection(.runes)

        macModel.openInscriptionInCarved("u-42", showBackToMap: browser.viewMode == .map)
        #expect(macModel.selectedSection == .inscriptions)
        #expect(macModel.carvedHistory.current == .inscription("u-42"))
        #expect(macModel.carvedShowingDetailOverMap == true)

        macModel.backToCarvedMap()
        #expect(macModel.carvedShowingDetailOverMap == false)
        #expect(browser.camera == MapCamera(cx: 50, cy: 20, zoom: 2.0))
    }
}
#endif

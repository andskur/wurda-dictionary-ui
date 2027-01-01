#if os(iOS) || os(macOS)
import Foundation
import Testing
import Wurda
import WurdaMapUI
@testable import WurdaDictionaryCore

@Suite("InscriptionsMapState")
struct InscriptionsMapStateTests {
    private static func makeConfig(
        prefix: String = "test.",
        chips: [AppConfig.InscriptionFilterChip] = [],
        mapSubdirectory: String? = "Map"
    ) -> AppConfig {
        AppConfig(
            appDisplayName: "Test Dictionary",
            languageName: "Test",
            languageCode: "tst",
            defaultPairingId: "tst.runes",
            scriptName: "Test Runes",
            orthographyNote: "",
            mapSubdirectory: mapSubdirectory,
            lexiconPackPrefixes: ["lex"],
            inscriptionsPackPrefixes: ["ins"],
            alphabetConfig: .protoGermanic,
            inscriptionFilterChips: chips,
            wordOfTheDayStrategy: .fixedList([]),
            carvedInRunes: [],
            settingsKeyPrefix: prefix,
            licencesSubtitle: "",
            appLicenseSummary: "",
            fontCredits: [],
            appSourceURL: URL(string: "https://example.com")!
        )
    }

    private static func makeSummary(
        id: String,
        signum: String,
        corpus: String,
        place: String? = "Uppsala",
        country: String? = "SE",
        coordinates: Coordinates? = nil,
        unknownProvenance: Bool? = nil
    ) -> InscriptionSummary {
        InscriptionSummary(
            id: id,
            signum: signum,
            findPlace: InscriptionFindPlace(
                place: place,
                parish: nil,
                district: nil,
                municipality: nil,
                country: country,
                coordinates: coordinates,
                unknownProvenance: unknownProvenance
            ),
            objectTypeSv: "runsten",
            objectTypeEn: "runestone",
            dating: InscriptionDatingInfo(text: "Viking Age", period: "viking", yearFrom: nil, yearTo: nil),
            transliteration: "stain",
            runes: "ᛋᛏᛅᛁᚾ",
            attestsCount: 1,
            runeVariant: ["younger-futhark"],
            corpus: corpus
        )
    }

    private static func makePoints() -> MapPointsFile {
        MapPointsFile(
            formatVersion: 1,
            version: "test-1",
            points: [
                "u-1": (lat: 59.85, lon: 17.64, origin: .official),
                "dr-1": (lat: 55.67, lon: 12.56, origin: .townOrSite),
                "g-1": (lat: 57.64, lon: 18.29, origin: .official),
                "n-unknown": (lat: 60.0, lon: 10.0, origin: .official),
            ]
        )
    }

    @Test("MapInputMapper preserves RuneS embedded coordinates and unknownProvenance flag")
    func inputMapperCoordinatesAndUnknownFlag() {
        let embedded = Self.makeSummary(
            id: "runes-1",
            signum: "SG 1",
            corpus: "continental",
            coordinates: Coordinates(lat: 49.0, lon: 10.0),
            unknownProvenance: false
        )
        let mappedEmbedded = MapInputMapper.input(from: embedded)
        #expect(mappedEmbedded.findPlace.coordinates?.lat == 49.0)
        #expect(mappedEmbedded.findPlace.coordinates?.lon == 10.0)
        #expect(mappedEmbedded.findPlace.unknownProvenance == false)

        let unknown = Self.makeSummary(
            id: "n-unknown",
            signum: "N 999",
            corpus: "medieval",
            coordinates: Coordinates(lat: 60.0, lon: 10.0),
            unknownProvenance: true
        )
        let mappedUnknown = MapInputMapper.input(from: unknown)
        let resolved = MapDataLoader.resolveInscriptionPoint(
            id: mappedUnknown.id,
            findPlace: mappedUnknown.findPlace,
            pointsData: Self.makePoints()
        )
        #expect(resolved == nil)
    }

    @Test("View mode defaults to list and persists per app prefix")
    @MainActor
    func viewModePersistence() throws {
        let suite = "wurda-map-mode-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let config = Self.makeConfig(prefix: "on.")
        let state = InscriptionsBrowserState(config: config, defaults: defaults)
        #expect(state.viewMode == .list)

        state.viewMode = .map
        #expect(defaults.string(forKey: "on.inscriptions.viewMode") == "map")

        let reloaded = InscriptionsBrowserState(config: config, defaults: defaults)
        #expect(reloaded.viewMode == .map)

        let otherApp = InscriptionsBrowserState(config: Self.makeConfig(prefix: "pg."), defaults: defaults)
        #expect(otherApp.viewMode == .list)
    }

    @Test("Panel facet badge excludes With photo and Clear all preserves With photo")
    @MainActor
    func facetBadgeAndClearAll() throws {
        let suite = "wurda-map-facet-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let config = Self.makeConfig(prefix: "facet.")
        let state = InscriptionsBrowserState(config: config, defaults: defaults)
        let finds = [
            Self.makeSummary(id: "u-1", signum: "U 1", corpus: "viking-age"),
            Self.makeSummary(id: "dr-1", signum: "DR 1", corpus: "medieval"),
        ]
        state.configure(
            inscriptions: finds,
            packGeneration: 1,
            facets: nil,
            photoIDs: ["u-1"],
            points: Self.makePoints(),
            chips: []
        )

        state.toggleWithPhoto()
        #expect(state.isWithPhotoOn == true)
        #expect(state.activePanelFacetCount == 0)

        var draft = state.filterState
        draft.toggle(.object, value: "runestones")
        state.applyPanelFilters(draft)
        #expect(state.activePanelFacetCount == 1)

        // Panel Clear all keeps With photo enabled.
        var clearedPanel = state.filterState
        clearedPanel.clearFacets(keepingPhoto: true)
        state.applyPanelFilters(clearedPanel)
        #expect(state.activePanelFacetCount == 0)
        #expect(state.isWithPhotoOn == true)

        // Empty-state Clear all resets everything including With photo and search.
        state.query = "s\u{200D}tain"
        state.clearAllFiltersAndSearch()
        #expect(state.isWithPhotoOn == false)
        #expect(state.query.isEmpty)
        #expect(state.activePanelFacetCount == 0)
    }

    @Test("Typing in search strips ZWJ and does not bump fitTrigger, while filter changes do")
    @MainActor
    func fitTriggerAndZWJSearch() throws {
        let suite = "wurda-map-fit-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let chips = [
            AppConfig.InscriptionFilterChip(key: "viking-age", title: "Viking Age", corpusPrefix: "viking-age"),
            AppConfig.InscriptionFilterChip(key: "medieval", title: "Medieval", corpusPrefix: "medieval"),
        ]
        let state = InscriptionsBrowserState(config: Self.makeConfig(chips: chips), defaults: defaults)
        let finds = [
            Self.makeSummary(id: "u-1", signum: "U 1", corpus: "viking-age"),
            Self.makeSummary(id: "dr-1", signum: "DR 1", corpus: "medieval"),
            Self.makeSummary(id: "n-unknown", signum: "N 999", corpus: "viking-age", unknownProvenance: true),
        ]
        state.configure(
            inscriptions: finds,
            packGeneration: 1,
            facets: nil,
            photoIDs: [],
            points: Self.makePoints(),
            chips: chips
        )

        let baselineFit = state.fitTrigger
        state.query = "u\u{200D} 1"
        #expect(state.filterState.query == "u 1")
        #expect(state.fitTrigger == baselineFit)
        #expect(state.filteredInscriptions.map(\.id) == ["u-1"])

        state.query = ""
        #expect(state.fitTrigger == baselineFit)

        state.selectChip("medieval")
        #expect(state.fitTrigger == baselineFit + 1)
        #expect(state.filteredInscriptions.map(\.id) == ["dr-1"])
    }

    @Test("Unmapped list toggle switches to list mode with only unmapped finds and back")
    @MainActor
    func unmappedListToggle() throws {
        let suite = "wurda-map-unmapped-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let state = InscriptionsBrowserState(config: Self.makeConfig(), defaults: defaults)
        let finds = [
            Self.makeSummary(id: "u-1", signum: "U 1", corpus: "viking-age"),
            Self.makeSummary(id: "n-unknown", signum: "N 999", corpus: "viking-age", unknownProvenance: true),
        ]
        state.configure(
            inscriptions: finds,
            packGeneration: 1,
            facets: nil,
            photoIDs: [],
            points: Self.makePoints(),
            chips: []
        )

        state.viewMode = .map
        #expect(state.unmappedInscriptions.map(\.id) == ["n-unknown"])

        state.openUnmappedInList()
        #expect(state.viewMode == .list)
        #expect(state.showUnmappedOnly == true)
        #expect(state.listInscriptions.map(\.id) == ["n-unknown"])

        state.showAllFromUnmapped()
        #expect(state.showUnmappedOnly == false)
        #expect(state.listInscriptions.count == 2)
    }

    @Test("Word jump clears age chip so all ages show, and removing chip restores default chip")
    @MainActor
    func wordAndFindJumpRequests() throws {
        let suite = "wurda-map-jump-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let chips = [
            AppConfig.InscriptionFilterChip(key: "viking-age", title: "Viking Age", corpusPrefix: "viking-age"),
            AppConfig.InscriptionFilterChip(key: "medieval", title: "Medieval", corpusPrefix: "medieval"),
            AppConfig.InscriptionFilterChip(key: "gotland-medieval", title: "Gotland", corpusPrefix: "gotland-medieval"),
        ]
        let config = Self.makeConfig(chips: chips)
        let state = InscriptionsBrowserState(config: config, defaults: defaults)
        let finds = [
            Self.makeSummary(id: "u-1", signum: "U 1", corpus: "viking-age"),
            Self.makeSummary(id: "dr-1", signum: "DR 1", corpus: "medieval"),
            Self.makeSummary(id: "g-1", signum: "G 1", corpus: "gotland-medieval"),
        ]
        state.configure(
            inscriptions: finds,
            packGeneration: 1,
            facets: nil,
            photoIDs: [],
            points: Self.makePoints(),
            chips: chips
        )
        #expect(state.selectedChipKey == "viking-age")

        // Word jump shows ALL ages of that word (including Medieval and Gotland).
        let wordJump = InscriptionsMapJumpRequest(
            wordFilter: InscriptionsWordFilter(
                entryID: "non/steinn-1",
                displayLemma: "steinn",
                inscriptionIDs: ["u-1", "dr-1", "g-1"]
            )
        )
        state.applyJumpRequest(wordJump, config: config)
        #expect(state.viewMode == .map)
        // Jump must not overwrite the user's persisted List preference.
        #expect(defaults.string(forKey: "test.inscriptions.viewMode") == nil)
        #expect(state.selectedChipKey == nil)
        #expect(state.filteredInscriptions.count == 3)

        // Dismissing the word chip restores the first chip when no "All" chip exists.
        state.clearWordFilter(restoreDefaultChip: true)
        #expect(state.wordFilter == nil)
        #expect(state.selectedChipKey == "viking-age")

        // Find jump selects the find's matching corpus chip and focuses its spot.
        let beforeFindJumpFit = state.fitTrigger
        let findJump = InscriptionsMapJumpRequest(focusInscriptionID: "g-1")
        state.applyJumpRequest(findJump, config: config)
        #expect(state.viewMode == .map)
        #expect(state.selectedChipKey == "gotland-medieval")
        #expect(state.selectedSpotKey == MapClustering.spotKeyForCoords(lat: 57.64, lon: 18.29))
        #expect(state.fitTrigger > beforeFindJumpFit)
        #expect(abs(state.fitBounds.width - 320) < 0.001)
        #expect(abs(state.fitBounds.height - 240) < 0.001)

        // Changing a chip clears focused jump bounds back to corpus bounds.
        state.selectChip("viking-age")
        #expect(state.fitBounds != MapBounds(
            minX: state.fitBounds.centerX - 160,
            minY: state.fitBounds.centerY - 120,
            maxX: state.fitBounds.centerX + 160,
            maxY: state.fitBounds.centerY + 120
        ))
    }

    @Test("AppConfig exposes Natural Earth, Rundata/Wikidata, and RuneS map credits")
    func mapCreditsDefaults() {
        let config = Self.makeConfig()
        #expect(config.mapOutlineCredit == "Map outline: Natural Earth (public domain)")
        #expect(config.mapPlacesCredit == "Find places: Rundata (ODbL 1.0 / DbCL 1.0); towns and sites: Wikidata (CC0)")
        #expect(config.mapFacetsCredit == "Filter data: derived from Rundata (ODbL 1.0 / DbCL 1.0) and RuneS (CC BY-SA 4.0)")
    }

    @Test("Dismissing word chip restores first chip even when an All chip exists")
    @MainActor
    func wordDismissRestoresAllChip() throws {
        let suite = "wurda-map-allchip-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let chips = [
            AppConfig.InscriptionFilterChip(key: "all", title: "All", corpusPrefix: nil),
            AppConfig.InscriptionFilterChip(key: "viking-age", title: "Viking Age", corpusPrefix: "viking-age"),
        ]
        let config = Self.makeConfig(chips: chips)
        let state = InscriptionsBrowserState(config: config, defaults: defaults)
        state.selectedChipKey = nil
        state.clearWordFilter(restoreDefaultChip: true)
        #expect(state.selectedChipKey == "all")
    }

    @Test("selectCountry filters fallback list and markMapUnavailable clears pending focus")
    @MainActor
    func selectCountryAndMarkUnavailable() throws {
        let suite = "wurda-map-country-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let config = Self.makeConfig()
        let state = InscriptionsBrowserState(config: config, defaults: defaults)
        let items = [
            Self.makeSummary(id: "u-1", signum: "U 1", corpus: "viking-age", country: "SE"),
            Self.makeSummary(id: "dr-1", signum: "DR 1", corpus: "viking-age", country: "DK"),
        ]
        state.configure(
            inscriptions: items,
            packGeneration: 1,
            facets: nil,
            photoIDs: [],
            points: nil,
            chips: []
        )
        #expect(state.availableCountries == ["DK", "SE"])
        state.selectCountry("SE")
        #expect(state.filteredInscriptions.map(\.id) == ["u-1"])
        state.selectCountry(nil)
        #expect(state.filteredInscriptions.count == 2)

        state.applyJumpRequest(
            InscriptionsMapJumpRequest(focusInscriptionID: "u-1"),
            config: config
        )
        #expect(state.pendingFocusInscriptionID == "u-1")
        state.markMapUnavailable()
        #expect(state.pendingFocusInscriptionID == nil)
    }

    @Test("inViewInscriptions excludes finds positioned behind viewportBottomInset")
    @MainActor
    func inViewExcludesClosedSheetInset() throws {
        let suite = "wurda-map-inset-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let state = InscriptionsBrowserState(config: Self.makeConfig(), defaults: defaults)
        let finds = [
            Self.makeSummary(id: "u-1", signum: "U 1", corpus: "viking-age"),
            Self.makeSummary(id: "dr-1", signum: "DR 1", corpus: "viking-age"),
        ]
        state.configure(
            inscriptions: finds,
            packGeneration: 1,
            facets: nil,
            photoIDs: [],
            points: Self.makePoints(),
            chips: []
        )
        let ptU = try #require(state.pointsByID["u-1"])
        let ptDR = try #require(state.pointsByID["dr-1"])
        let topPt = ptU.y <= ptDR.y ? ptU : ptDR
        let bottomPt = ptU.y <= ptDR.y ? ptDR : ptU
        let topID = ptU.y <= ptDR.y ? "u-1" : "dr-1"
        let width = 390.0
        let height = 600.0
        let inset = 104.0
        let spanY = max(1.0, bottomPt.y - topPt.y)
        let zoom = (height - 140.0) / spanY
        let targetBottomScreenY = height - inset + 20.0
        let cy = bottomPt.y - (targetBottomScreenY - height / 2.0) / zoom

        state.camera = MapCamera(cx: (topPt.x + bottomPt.x) / 2.0, cy: cy, zoom: zoom)
        state.viewportSize = CGSize(width: width, height: height)

        state.viewportBottomInset = 0
        #expect(Set(state.inViewInscriptions.map(\.id)) == Set(["u-1", "dr-1"]))

        state.viewportBottomInset = inset
        #expect(state.inViewInscriptions.map(\.id) == [topID])
    }
}
#endif

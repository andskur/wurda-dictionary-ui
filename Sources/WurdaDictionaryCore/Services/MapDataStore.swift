#if os(iOS) || os(macOS)
import CoreGraphics
import Foundation
import Observation
import Wurda
import WurdaMapUI

/// Offline loader for bundled `outline.json`, `points.json`, and `facets.json`.
public enum MapDataStore {
    public struct GeometryAndPoints: @unchecked Sendable {
        public let geometry: MapOutlineGeometry
        public let points: MapPointsFile

        public init(geometry: MapOutlineGeometry, points: MapPointsFile) {
            self.geometry = geometry
            self.points = points
        }
    }

    public static func loadFacets(from bundle: Bundle = .main, subdirectory: String?) -> InscriptionsFacetsFile? {
        guard let url = resourceURL(named: "facets", ext: "json", subdirectory: subdirectory, in: bundle),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return try? MapDataLoader.loadFacets(from: data)
    }

    public static func loadGeometryAndPoints(
        from bundle: Bundle = .main,
        subdirectory: String?
    ) -> GeometryAndPoints? {
        guard let outlineURL = resourceURL(named: "outline", ext: "json", subdirectory: subdirectory, in: bundle),
              let pointsURL = resourceURL(named: "points", ext: "json", subdirectory: subdirectory, in: bundle),
              let outlineData = try? Data(contentsOf: outlineURL),
              let pointsData = try? Data(contentsOf: pointsURL),
              let geometry = try? MapDataLoader.loadOutlineGeometry(from: outlineData),
              let points = try? MapDataLoader.loadPoints(from: pointsData) else {
            return nil
        }
        return GeometryAndPoints(geometry: geometry, points: points)
    }

    private static func resourceURL(
        named name: String,
        ext: String,
        subdirectory: String?,
        in bundle: Bundle
    ) -> URL? {
        if let subdirectory,
           let url = bundle.url(forResource: name, withExtension: ext, subdirectory: subdirectory) {
            return url
        }
        return bundle.url(forResource: name, withExtension: ext)
    }
}

/// Maps `wurda-swift` inscription models into engine-agnostic `WurdaMapUI` inputs.
public enum MapInputMapper {
    public static func findPlace(from source: InscriptionFindPlace) -> MapFindPlace {
        let coords = source.coordinates.map { MapCoordinate(lat: $0.lat, lon: $0.lon) }
        return MapFindPlace(
            place: source.place,
            parish: source.parish,
            district: source.district,
            municipality: source.municipality,
            country: source.country,
            unknownProvenance: source.unknownProvenance ?? false,
            coordinates: coords
        )
    }

    public static func input(from summary: InscriptionSummary) -> MapInscriptionInput {
        MapInscriptionInput(
            id: summary.id,
            signum: summary.signum,
            corpus: summary.corpus ?? "",
            findPlace: findPlace(from: summary.findPlace),
            objectTypeEn: summary.objectTypeEn,
            titleEn: summary.titleEn,
            titleDe: summary.titleDe,
            regionLabel: summary.regionLabel,
            transliteration: summary.transliteration,
            runeVariant: summary.runeVariant ?? [],
            attestsCount: summary.attestsCount
        )
    }

    public static func input(from detail: InscriptionResult) -> MapInscriptionInput {
        MapInscriptionInput(
            id: detail.id,
            signum: detail.signum,
            corpus: detail.corpus ?? "",
            findPlace: findPlace(from: detail.object.findPlace),
            objectTypeEn: detail.object.objectTypeEn,
            titleEn: detail.titleEn,
            titleDe: detail.titleDe,
            regionLabel: nil,
            transliteration: detail.transliteration,
            runeVariant: detail.runeVariant ?? [],
            attestsCount: detail.tokens.filter { !$0.links.isEmpty }.count
        )
    }
}

/// Display mode for Inscriptions screens (persisted after first start).
public enum InscriptionsViewMode: String, CaseIterable, Identifiable, Sendable {
    case list
    case map

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .list: return "List"
        case .map: return "Map"
        }
    }
}

/// Active word filter passed from a Word page "Open the map" button.
public struct InscriptionsWordFilter: Equatable, Sendable {
    public let entryID: String
    public let displayLemma: String
    public let inscriptionIDs: Set<String>

    public init(entryID: String, displayLemma: String, inscriptionIDs: Set<String>) {
        self.entryID = entryID
        self.displayLemma = displayLemma
        self.inscriptionIDs = inscriptionIDs
    }
}

/// Cross-tab / cross-section request to open the full map focused on a word or find.
public struct InscriptionsMapJumpRequest: Equatable, Sendable {
    public let id: UUID
    public let wordFilter: InscriptionsWordFilter?
    public let focusInscriptionID: String?

    public init(
        id: UUID = UUID(),
        wordFilter: InscriptionsWordFilter? = nil,
        focusInscriptionID: String? = nil
    ) {
        self.id = id
        self.wordFilter = wordFilter
        self.focusInscriptionID = focusInscriptionID
    }
}

/// Shared observable state powering List and Map views across iPhone, iPad, and Mac.
/// Keeping this alive across navigation pushes guarantees that going back returns to
/// the exact camera, zoom, selected spot, sheet state, and filters.
@MainActor
@Observable
public final class InscriptionsBrowserState {
    private let defaults: UserDefaults
    private let viewModeKey: String

    public var viewMode: InscriptionsViewMode {
        didSet {
            if !suppressPersistViewMode {
                defaults.set(viewMode.rawValue, forKey: viewModeKey)
            }
        }
    }

    public var query: String = "" {
        didSet {
            let cleaned = Self.stripZWJ(query)
            if filterState.query != cleaned {
                filterState.query = cleaned
                // Never bump fitTrigger while typing.
                recomputeFiltered(bumpFit: false)
            }
        }
    }

    public var selectedChipKey: String?
    public var selectedCountry: String?
    public var filterState = InscriptionsFilterState()
    public var wordFilter: InscriptionsWordFilter?
    public var showUnmappedOnly: Bool = false

    public var camera: MapCamera?
    public var viewportSize: CGSize = .zero
    public var viewportBottomInset: CGFloat = 0
    public var selectedSpotKey: String?
    public var highlightedSpotKey: String?
    public var focusSpotKey: String?
    public var sheetExpanded: Bool = false
    public var fitTrigger: Int = 0
    public var lastSheetScrollID: String?
    public var pendingFocusInscriptionID: String?

    public private(set) var allInscriptions: [InscriptionSummary] = []
    public private(set) var availableCountries: [String] = []
    public private(set) var summariesByID: [String: InscriptionSummary] = [:]
    public private(set) var inputsByID: [String: MapInscriptionInput] = [:]
    public private(set) var preparedInscriptions: [PreparedMapInscription] = []
    public private(set) var filteredInscriptions: [InscriptionSummary] = []
    public private(set) var scopeTotalCount: Int = 0
    public private(set) var facetCounts = InscriptionsFacetCounts()
    public private(set) var pointsByID: [String: ResolvedInscriptionPoint] = [:]
    public private(set) var spots: [MapSpot] = []
    public private(set) var unmappedInscriptions: [InscriptionSummary] = []
    public private(set) var loadedPackGeneration: Int = -1
    public private(set) var hasFacets: Bool = false
    public private(set) var hasPoints: Bool = false

    private var activeFacets: InscriptionsFacetsFile?
    private var activePhotoIDs: Set<String> = []
    private var activePoints: MapPointsFile?
    private var activeChips: [AppConfig.InscriptionFilterChip] = []
    private var focusedJumpBounds: MapBounds?
    private var suppressPersistViewMode = false

    public init(config: AppConfig, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.viewModeKey = "\(config.settingsKeyPrefix)inscriptions.viewMode"
        if let raw = defaults.string(forKey: self.viewModeKey),
           let mode = InscriptionsViewMode(rawValue: raw) {
            self.viewMode = mode
        } else {
            self.viewMode = .list
        }
        self.activeChips = config.inscriptionFilterChips
        self.selectedChipKey = config.inscriptionFilterChips.first?.key
    }

    public static func stripZWJ(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{200D}", with: "")
    }

    public var isWithPhotoOn: Bool {
        filterState.more.contains("photo")
    }

    /// Count of active filters inside the Filters sheet/panel (excludes the standalone "With photo" chip).
    public var activePanelFacetCount: Int {
        filterState.regions.count
            + filterState.objects.count
            + filterState.materials.count
            + filterState.runes.count
            + filterState.more.filter { $0 != "photo" }.count
    }

    public var hasAnyFilter: Bool {
        !filterState.regions.isEmpty
            || !filterState.objects.isEmpty
            || !filterState.materials.isEmpty
            || !filterState.runes.isEmpty
            || !filterState.more.isEmpty
            || selectedCountry != nil
            || wordFilter != nil
            || !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var hasNonAgeFilter: Bool {
        if activePanelFacetCount > 0 || isWithPhotoOn || wordFilter != nil {
            return true
        }
        if let key = selectedChipKey,
           let chip = activeChips.first(where: { $0.key == key }),
           let prefix = chip.corpusPrefix, !prefix.isEmpty {
            return true
        }
        return false
    }

    public var selectedSpot: MapSpot? {
        guard let selectedSpotKey else { return nil }
        return spots.first(where: { $0.key == selectedSpotKey })
    }

    /// Inscriptions displayed in the List view (filtered, or only unmapped when toggled).
    public var listInscriptions: [InscriptionSummary] {
        showUnmappedOnly ? unmappedInscriptions : filteredInscriptions
    }

    /// Inscriptions currently visible inside the map camera viewport.
    public var inViewInscriptions: [InscriptionSummary] {
        guard hasPoints, let camera, viewportSize.width > 0, viewportSize.height > 0 else {
            return filteredInscriptions
        }
        let bounds = MapProjection.visibleMapBounds(
            camera: camera,
            width: Double(viewportSize.width),
            height: Double(viewportSize.height),
            bottomInset: Double(viewportBottomInset)
        )
        return filteredInscriptions.filter { ins in
            guard let pt = pointsByID[ins.id] else { return false }
            return pt.x >= bounds.minX && pt.x <= bounds.maxX && pt.y >= bounds.minY && pt.y <= bounds.maxY
        }
    }

    /// Rows displayed in the phone bottom sheet or iPad/Mac left map list.
    public var mapListInscriptions: [InscriptionSummary] {
        if let spot = selectedSpot {
            return spot.activeIds.compactMap { summariesByID[$0] }
        }
        return inViewInscriptions
    }

    /// Map bounds fitting currently filtered mapped inscriptions (or Nordic default when empty).
    public var fitBounds: MapBounds {
        if let focusedJumpBounds {
            return focusedJumpBounds
        }
        var pts: [MapPointXY] = []
        pts.reserveCapacity(filteredInscriptions.count)
        for ins in filteredInscriptions {
            if let pt = pointsByID[ins.id] {
                pts.append(MapPointXY(x: pt.x, y: pt.y))
            }
        }
        if pts.isEmpty {
            return selectedChipKey == nil ? MapProjection.wholeMapBounds : MapProjection.defaultNordicBounds
        }
        return MapProjection.computeBounds(pts) ?? MapProjection.defaultNordicBounds
    }

    public func configure(
        inscriptions: [InscriptionSummary],
        packGeneration: Int,
        facets: InscriptionsFacetsFile?,
        photoIDs: Set<String>,
        points: MapPointsFile?,
        chips: [AppConfig.InscriptionFilterChip]
    ) {
        let shouldRebuildInputs = loadedPackGeneration != packGeneration || allInscriptions.count != inscriptions.count
        activeChips = chips
        if shouldRebuildInputs {
            allInscriptions = inscriptions
            var byID: [String: InscriptionSummary] = [:]
            var mappedInputs: [String: MapInscriptionInput] = [:]
            byID.reserveCapacity(inscriptions.count)
            mappedInputs.reserveCapacity(inscriptions.count)
            for ins in inscriptions {
                byID[ins.id] = ins
                mappedInputs[ins.id] = MapInputMapper.input(from: ins)
            }
            summariesByID = byID
            inputsByID = mappedInputs
            availableCountries = InscriptionFilterHelper.availableCountries(in: inscriptions)
            loadedPackGeneration = packGeneration
            if let key = selectedChipKey, !chips.contains(where: { $0.key == key }) {
                selectedChipKey = chips.first?.key
            }
        }

        let facetsChanged = (facets != nil) != hasFacets || activeFacets?.entries.count != facets?.entries.count
        let photosChanged = activePhotoIDs != photoIDs
        if let facets {
            activeFacets = facets
            hasFacets = true
        }
        activePhotoIDs = photoIDs
        if shouldRebuildInputs || facetsChanged || photosChanged || preparedInscriptions.isEmpty {
            let orderedInputs = allInscriptions.compactMap { inputsByID[$0.id] }
            preparedInscriptions = InscriptionsFilterEngine.prepareInscriptions(
                orderedInputs,
                facets: activeFacets,
                photoIds: activePhotoIDs
            )
        }

        if let points, (!hasPoints || activePoints?.version != points.version || shouldRebuildInputs) {
            activePoints = points
            hasPoints = true
            resolveAllPoints()
        } else if shouldRebuildInputs, activePoints != nil {
            resolveAllPoints()
        }

        recomputeFiltered(bumpFit: false)
        applyPendingFocusIfPossible()
    }

    public func updatePhotoIDs(_ photoIDs: Set<String>) {
        guard activePhotoIDs != photoIDs else { return }
        activePhotoIDs = photoIDs
        guard !allInscriptions.isEmpty else { return }
        let orderedInputs = allInscriptions.compactMap { inputsByID[$0.id] }
        preparedInscriptions = InscriptionsFilterEngine.prepareInscriptions(
            orderedInputs,
            facets: activeFacets,
            photoIds: activePhotoIDs
        )
        recomputeFiltered(bumpFit: false)
    }

    public func updateFacets(_ facets: InscriptionsFacetsFile?) {
        guard let facets else { return }
        if hasFacets && activeFacets?.entries.count == facets.entries.count { return }
        activeFacets = facets
        hasFacets = true
        guard !allInscriptions.isEmpty else { return }
        let orderedInputs = allInscriptions.compactMap { inputsByID[$0.id] }
        preparedInscriptions = InscriptionsFilterEngine.prepareInscriptions(
            orderedInputs,
            facets: activeFacets,
            photoIds: activePhotoIDs
        )
        recomputeFiltered(bumpFit: false)
    }

    public func updatePoints(_ points: MapPointsFile?) {
        guard let points else { return }
        if hasPoints && activePoints?.version == points.version && !pointsByID.isEmpty { return }
        activePoints = points
        hasPoints = true
        resolveAllPoints()
        rebuildSpotsAndUnmapped()
        applyPendingFocusIfPossible()
    }

    public func selectChip(_ key: String?) {
        guard selectedChipKey != key else { return }
        selectedChipKey = key
        selectedSpotKey = nil
        focusSpotKey = nil
        focusedJumpBounds = nil
        showUnmappedOnly = false
        recomputeFiltered(bumpFit: true)
    }

    public func toggleWithPhoto() {
        filterState.toggle(.more, value: "photo")
        selectedSpotKey = nil
        focusSpotKey = nil
        focusedJumpBounds = nil
        recomputeFiltered(bumpFit: true)
    }

    public func turnOffWithPhoto() {
        filterState.more.removeAll { $0 == "photo" }
        selectedSpotKey = nil
        focusSpotKey = nil
        focusedJumpBounds = nil
        recomputeFiltered(bumpFit: true)
    }

    public func applyPanelFilters(_ next: InscriptionsFilterState) {
        var merged = next
        merged.query = Self.stripZWJ(query)
        merged.word = wordFilter?.entryID
        filterState = merged
        selectedSpotKey = nil
        focusSpotKey = nil
        focusedJumpBounds = nil
        showUnmappedOnly = false
        recomputeFiltered(bumpFit: true)
    }

    public func selectCountry(_ code: String?) {
        guard selectedCountry != code else { return }
        selectedCountry = code
        selectedSpotKey = nil
        focusSpotKey = nil
        focusedJumpBounds = nil
        recomputeFiltered(bumpFit: true)
    }

    public func markMapUnavailable() {
        pendingFocusInscriptionID = nil
    }

    public func setViewModeTransient(_ mode: InscriptionsViewMode) {
        suppressPersistViewMode = true
        viewMode = mode
        suppressPersistViewMode = false
    }

    public func clearAllFiltersAndSearch() {
        filterState.clearFacets(keepingPhoto: false)
        selectedCountry = nil
        query = ""
        filterState.query = ""
        focusedJumpBounds = nil
        clearWordFilter(restoreDefaultChip: true)
        showUnmappedOnly = false
        selectedSpotKey = nil
        focusSpotKey = nil
        recomputeFiltered(bumpFit: true)
    }

    public func clearWordFilter(restoreDefaultChip: Bool = true) {
        wordFilter = nil
        filterState.word = nil
        focusedJumpBounds = nil
        if restoreDefaultChip,
           selectedChipKey == nil,
           !activeChips.isEmpty {
            selectedChipKey = activeChips.first?.key
        }
        selectedSpotKey = nil
        focusSpotKey = nil
        recomputeFiltered(bumpFit: true)
    }

    public func selectSpot(_ spot: MapSpot?) {
        selectedSpotKey = spot?.key
        focusSpotKey = spot?.key
        if spot != nil {
            sheetExpanded = true
        }
    }

    public func clearSelectedSpot() {
        selectedSpotKey = nil
        focusSpotKey = nil
    }

    public func openUnmappedInList() {
        showUnmappedOnly = true
        viewMode = .list
        selectedSpotKey = nil
        focusSpotKey = nil
    }

    public func showAllFromUnmapped() {
        showUnmappedOnly = false
    }

    public func applyJumpRequest(_ request: InscriptionsMapJumpRequest, config: AppConfig) {
        activeChips = config.inscriptionFilterChips
        // Switch to Map for this visit without overwriting the user's persisted List/Map preference.
        setViewModeTransient(.map)
        showUnmappedOnly = false
        selectedSpotKey = nil
        focusSpotKey = nil
        selectedCountry = nil
        query = ""
        filterState.query = ""
        filterState.clearFacets(keepingPhoto: false)

        if let word = request.wordFilter {
            wordFilter = word
            filterState.word = word.entryID
            focusedJumpBounds = nil
            // Ensure no find of this word is hidden by whichever age chip happened to be active.
            selectedChipKey = nil
            pendingFocusInscriptionID = nil
            sheetExpanded = false
            recomputeFiltered(bumpFit: true)
        } else if let targetID = request.focusInscriptionID {
            wordFilter = nil
            filterState.word = nil
            focusedJumpBounds = nil
            if let ins = summariesByID[targetID] {
                if let match = activeChips.first(where: { chip in
                    guard let prefix = chip.corpusPrefix, !prefix.isEmpty else { return false }
                    return (ins.corpus ?? "").hasPrefix(prefix)
                }) {
                    selectedChipKey = match.key
                } else {
                    selectedChipKey = nil
                }
            } else {
                selectedChipKey = nil
            }
            pendingFocusInscriptionID = targetID
            recomputeFiltered(bumpFit: true)
            applyPendingFocusIfPossible()
        }
    }

    public func spotKey(forInscriptionID id: String) -> String? {
        guard let pt = pointsByID[id] else { return nil }
        return MapClustering.spotKeyForCoords(lat: pt.lat, lon: pt.lon)
    }

    private func resolveAllPoints() {
        guard let activePoints else { return }
        var resolved: [String: ResolvedInscriptionPoint] = [:]
        resolved.reserveCapacity(allInscriptions.count)
        for ins in allInscriptions {
            if let pt = MapDataLoader.resolveInscriptionPoint(
                id: ins.id,
                findPlace: MapInputMapper.findPlace(from: ins.findPlace),
                pointsData: activePoints
            ) {
                resolved[ins.id] = pt
            }
        }
        pointsByID = resolved
    }

    private func applyPendingFocusIfPossible() {
        guard let targetID = pendingFocusInscriptionID else { return }
        guard let pt = pointsByID[targetID] else {
            if hasPoints {
                pendingFocusInscriptionID = nil
            }
            return
        }
        let key = MapClustering.spotKeyForCoords(lat: pt.lat, lon: pt.lon)
        selectedSpotKey = key
        focusSpotKey = key
        sheetExpanded = true
        focusedJumpBounds = MapBounds(
            minX: pt.x - 160,
            minY: pt.y - 120,
            maxX: pt.x + 160,
            maxY: pt.y + 120
        )
        camera = MapCamera(cx: pt.x, cy: pt.y, zoom: max(camera?.zoom ?? 2.2, 2.2))
        fitTrigger += 1
        pendingFocusInscriptionID = nil
    }

    private func recomputeFiltered(bumpFit: Bool) {
        guard !preparedInscriptions.isEmpty else {
            filteredInscriptions = []
            scopeTotalCount = 0
            facetCounts = InscriptionsFacetCounts()
            spots = []
            unmappedInscriptions = []
            return
        }

        let activeChip = activeChips.first(where: { $0.key == selectedChipKey })
        let chipPrefix = activeChip?.corpusPrefix?.isEmpty == false ? activeChip?.corpusPrefix : nil
        let agePredicate: ((MapInscriptionInput) -> Bool)? = chipPrefix.map { prefix in
            { input in input.corpus.hasPrefix(prefix) }
        }

        var evalState = filterState
        evalState.age = .all
        evalState.query = Self.stripZWJ(query)
        evalState.word = wordFilter?.entryID

        let result = InscriptionsFilterEngine.evaluate(
            prepared: preparedInscriptions,
            state: evalState,
            wordIds: wordFilter?.inscriptionIDs,
            agePredicate: agePredicate
        )

        var scopedCount = 0
        if let chipPrefix {
            for ins in allInscriptions where (ins.corpus ?? "").hasPrefix(chipPrefix) {
                scopedCount += 1
            }
        } else {
            scopedCount = allInscriptions.count
        }
        scopeTotalCount = scopedCount
        facetCounts = result.counts
        var matched = result.filtered.compactMap { summariesByID[$0.id] }
        if let selectedCountry {
            matched = matched.filter {
                $0.findPlace.country?.uppercased() == selectedCountry.uppercased()
            }
        }
        filteredInscriptions = matched
        rebuildSpotsAndUnmapped()

        if let selectedSpotKey, !spots.contains(where: { $0.key == selectedSpotKey }) {
            self.selectedSpotKey = nil
            self.focusSpotKey = nil
        }

        if bumpFit {
            fitTrigger += 1
        }
    }

    private func rebuildSpotsAndUnmapped() {
        var missing: [InscriptionSummary] = []
        var activeInputs: [MapInscriptionInput] = []
        activeInputs.reserveCapacity(filteredInscriptions.count)

        for ins in filteredInscriptions {
            if let input = inputsByID[ins.id] {
                activeInputs.append(input)
            }
            if pointsByID[ins.id] == nil {
                missing.append(ins)
            }
        }
        unmappedInscriptions = missing
        if hasPoints {
            spots = MapClustering.groupIntoSpots(
                activeInscriptions: activeInputs,
                earlierInscriptions: [],
                pointsById: pointsByID
            )
        } else {
            spots = []
        }
    }
}
#endif

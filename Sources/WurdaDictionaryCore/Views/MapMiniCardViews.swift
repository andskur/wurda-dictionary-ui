#if os(iOS) || os(macOS)
import SwiftUI
import Wurda
import WurdaDesign
import WurdaDesignUI
import WurdaMapUI

/// Small non-interactive map and up to four nearby finds shown on an inscription page.
public struct WhereFoundMapCardView: View {
    @Environment(\.wurdaAccent) private var accent

    @Bindable var appState: AppState
    let inscription: InscriptionResult
    let onOpenInscription: ((String) -> Void)?

    @State private var geometryAndPoints: MapDataStore.GeometryAndPoints?
    @State private var selfPoint: ResolvedInscriptionPoint?
    @State private var spots: [MapSpot] = []
    @State private var fitBounds: MapBounds?
    @State private var nearby: [NearbyMapFind] = []
    @State private var summariesByID: [String: InscriptionSummary] = [:]
    @State private var loaded = false
    @State private var mapUnavailable = false

    public init(
        appState: AppState,
        inscription: InscriptionResult,
        onOpenInscription: ((String) -> Void)? = nil
    ) {
        self.appState = appState
        self.inscription = inscription
        self.onOpenInscription = onOpenInscription
    }

    private var defaultRunicFontName: String? {
        let variant = RunicCatalogHelper.variant(
            for: RunicCatalogHelper.defaultPairingId(from: appState.catalog, config: appState.config),
            in: appState.catalog
        )
        return appState.config.customRunicFontName(forScriptId: variant?.scriptId)
    }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)
            if appState.config.mapSubdirectory != nil && loaded {
                SectionCard(title: "Where it was found") {
                    if let geometryAndPoints, let selfPoint, let fitBounds {
                        VStack(alignment: .leading, spacing: WurdaSpace.s3) {
                            WurdaMiniMapView(
                                geometry: geometryAndPoints.geometry,
                                spots: spots,
                                fitBounds: fitBounds,
                                selectedSpotKey: MapClustering.spotKeyForCoords(lat: selfPoint.lat, lon: selfPoint.lon),
                                minSpan: 260,
                                paddingPx: 20,
                                accessibilityText: "Map showing where \(inscription.signum) was found.",
                                onTap: {
                                    appState.requestOpenMapForInscription(inscription.id)
                                }
                            )
                            .frame(height: 210)
                            .clipShape(RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                                    .stroke(WurdaColor.border, lineWidth: 1)
                            )
                            .accessibilityIdentifier("find-where-found-map")

                            if selfPoint.origin == .townOrSite {
                                Text(WurdaMapCopy.townOrSiteNote)
                                    .font(WurdaTypography.small)
                                    .foregroundStyle(WurdaColor.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            if !nearby.isEmpty {
                                Text("Found nearby")
                                    .font(WurdaTypography.small.weight(.semibold))
                                    .foregroundStyle(WurdaColor.textSecondary)
                                    .padding(.top, WurdaSpace.s1)
                                    .accessibilityAddTraits(.isHeader)

                                VStack(spacing: 0) {
                                    ForEach(Array(nearby.enumerated()), id: \.element.id) { idx, item in
                                        if let summary = summariesByID[item.inscription.id] {
                                            nearbyRow(summary, point: item.point)
                                            if idx < nearby.count - 1 {
                                                Divider().overlay(WurdaColor.border)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    } else if mapUnavailable {
                        Text("Map data unavailable.")
                            .font(WurdaTypography.body)
                            .foregroundStyle(WurdaColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(WurdaMapCopy.unknownSpotNote)
                            .font(WurdaTypography.body)
                            .foregroundStyle(WurdaColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .task(id: "\(inscription.id)#\(appState.packGeneration)") {
            await loadMapData()
        }
    }

    private func nearbyRow(_ item: InscriptionSummary, point: ResolvedInscriptionPoint) -> some View {
        let rowFontName = appState.config.inscriptionRunicFontName(runeVariant: item.runeVariant, fallback: defaultRunicFontName)
        let isTownOrSite = point.origin == .townOrSite
        return Button {
            onOpenInscription?(item.id)
        } label: {
            HStack(alignment: .center, spacing: WurdaSpace.s2) {
                if isTownOrSite {
                    Circle()
                        .stroke(accent.accent, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2.5]))
                        .frame(width: 10, height: 10)
                        .accessibilityLabel("Town or site location")
                }
                InscriptionListRowView(
                    item: item,
                    thumbnailURL: appState.inscriptionThumbnailURL(for: item.id),
                    defaultKind: appState.defaultThumbnailKind(for: item.id),
                    isPhotosIndexReady: appState.hasLoadedPhotos,
                    hasPhoto: appState.hasBundledPhoto(for: item.id),
                    runicFontName: rowFontName,
                    thumbnailSize: 52,
                    runesFontSize: WurdaFontMetrics.bodySize,
                    isCompactSidebar: true
                )
            }
            .padding(.vertical, WurdaSpace.s2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(onOpenInscription == nil)
        .wurdaPointerHover()
        .accessibilityIdentifier("find-nearby-row-\(item.id)")
    }

    private func loadMapData() async {
        guard appState.config.mapSubdirectory != nil else {
            loaded = false
            return
        }
        if appState.config.photosSubdirectory != nil {
            Task { await appState.ensurePhotosLoaded() }
        }
        async let gpTask = appState.ensureMapGeometryAndPointsLoaded()
        async let allTask = try? appState.ensureAllInscriptionsLoaded()
        let (gp, loadedAll) = await (gpTask, allTask)
        let all = loadedAll ?? []
        guard !Task.isCancelled else { return }

        geometryAndPoints = gp
        guard let gp else {
            selfPoint = nil
            spots = []
            nearby = []
            fitBounds = nil
            mapUnavailable = true
            loaded = true
            return
        }
        mapUnavailable = false

        let selfInput = MapInputMapper.input(from: inscription)
        guard let resolvedSelf = MapDataLoader.resolveInscriptionPoint(
            id: selfInput.id,
            findPlace: selfInput.findPlace,
            pointsData: gp.points
        ) else {
            selfPoint = nil
            spots = []
            nearby = []
            fitBounds = nil
            loaded = true
            return
        }

        let cachedPoints = appState.sharedInscriptionsBrowserState.pointsByID
        let targetID = inscription.id
        let computed = await Task.detached(priority: .userInitiated) { () -> (
            summaries: [String: InscriptionSummary],
            spots: [MapSpot],
            nearby: [NearbyMapFind]
        ) in
            var byID: [String: InscriptionSummary] = [:]
            var others: [MapInscriptionInput] = []
            var ptsByID: [String: ResolvedInscriptionPoint] = [:]
            byID.reserveCapacity(all.count)
            others.reserveCapacity(all.count)
            ptsByID.reserveCapacity(all.count)

            for ins in all {
                byID[ins.id] = ins
                if ins.id == targetID { continue }
                let mapped = MapInputMapper.input(from: ins)
                let pt: ResolvedInscriptionPoint?
                if let cached = cachedPoints[ins.id] {
                    pt = cached
                } else {
                    pt = MapDataLoader.resolveInscriptionPoint(
                        id: mapped.id,
                        findPlace: mapped.findPlace,
                        pointsData: gp.points
                    )
                }
                guard let pt else { continue }
                ptsByID[ins.id] = pt
                others.append(mapped)
            }

            let selfKey = MapClustering.spotKeyForCoords(lat: resolvedSelf.lat, lon: resolvedSelf.lon)
            let selfSpot = MapSpot(
                key: selfKey,
                lat: resolvedSelf.lat,
                lon: resolvedSelf.lon,
                x: resolvedSelf.x,
                y: resolvedSelf.y,
                placeLabel: MapDataLoader.formatPlaceLabel(findPlace: selfInput.findPlace),
                activeIds: [selfInput.id],
                earlierIds: [],
                hasPlacedByHand: resolvedSelf.origin == .villageOrParish,
                allPlacedByHand: resolvedSelf.origin == .villageOrParish,
                hasPlacedBySite: resolvedSelf.origin == .townOrSite,
                allPlacedBySite: resolvedSelf.origin == .townOrSite
            )
            let otherSpots = MapClustering.groupIntoSpots(
                activeInscriptions: [],
                earlierInscriptions: others,
                pointsById: ptsByID
            )
            let nearbyList = MapNearby.findNearby(
                selfId: targetID,
                selfPoint: resolvedSelf,
                candidates: others,
                pointsById: ptsByID,
                limit: 4
            )
            return (byID, otherSpots + [selfSpot], nearbyList)
        }.value
        guard !Task.isCancelled else { return }

        selfPoint = resolvedSelf
        summariesByID = computed.summaries
        spots = computed.spots
        nearby = computed.nearby
        fitBounds = MapBounds(
            minX: resolvedSelf.x - 160,
            minY: resolvedSelf.y - 120,
            maxX: resolvedSelf.x + 160,
            maxY: resolvedSelf.y + 120
        )
        loaded = true
    }
}

/// Small non-interactive map shown inside a Word page's "Carved on" card.
public struct WordCarvedOnMapView: View {
    @Environment(\.wurdaAccent) private var accent

    @Bindable var appState: AppState
    let entryID: String
    let displayLemma: String
    let sampleInscriptionIDs: [String]
    let totalInscriptionCount: Int

    @State private var geometryAndPoints: MapDataStore.GeometryAndPoints?
    @State private var spots: [MapSpot] = []
    @State private var fitBounds: MapBounds = MapProjection.defaultNordicBounds
    @State private var allWordInscriptionIDs: Set<String> = []
    @State private var mappedCount = 0
    @State private var totalCount = 0
    @State private var loaded = false

    public init(
        appState: AppState,
        entryID: String,
        displayLemma: String,
        sampleInscriptionIDs: [String],
        totalInscriptionCount: Int
    ) {
        self.appState = appState
        self.entryID = entryID
        self.displayLemma = displayLemma
        self.sampleInscriptionIDs = sampleInscriptionIDs
        self.totalInscriptionCount = totalInscriptionCount
    }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)
            if appState.config.mapSubdirectory != nil,
               loaded,
               let geometryAndPoints,
               mappedCount > 0 {
                VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                    WurdaMiniMapView(
                        geometry: geometryAndPoints.geometry,
                        spots: spots,
                        fitBounds: fitBounds,
                        minSpan: 380,
                        paddingPx: 24,
                        accessibilityText: "Map showing \(WurdaMapCopy.wordMapCaption(mapped: mappedCount, total: totalCount)).",
                        onTap: openFullMap
                    )
                    .frame(height: 210)
                    .clipShape(RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                            .stroke(WurdaColor.border, lineWidth: 1)
                    )
                    .accessibilityIdentifier("word-carved-on-map")

                    HStack(alignment: .center, spacing: WurdaSpace.s2) {
                        Text(WurdaMapCopy.wordMapCaption(mapped: mappedCount, total: totalCount))
                            .font(WurdaTypography.small)
                            .foregroundStyle(WurdaColor.textSecondary)
                        Spacer(minLength: WurdaSpace.s2)
                        Button(WurdaMapCopy.openTheMap, action: openFullMap)
                            .font(WurdaTypography.small.weight(.semibold))
                            .foregroundStyle(accent.accent)
                            .frame(minHeight: WurdaLayout.minTouchTarget)
                            .buttonStyle(.plain)
                            .wurdaPointerHover()
                            .accessibilityIdentifier("word-open-map-button")
                    }
                }
                .padding(.bottom, WurdaSpace.s3)
            }
        }
        .task(id: "\(entryID)#\(appState.packGeneration)") {
            await loadWordMap()
        }
    }

    private func openFullMap() {
        appState.requestOpenMapForWord(
            entryID: entryID,
            displayLemma: displayLemma,
            inscriptionIDs: allWordInscriptionIDs
        )
    }

    private func loadWordMap() async {
        guard appState.config.mapSubdirectory != nil else {
            loaded = false
            return
        }
        async let gpTask = appState.ensureMapGeometryAndPointsLoaded()
        async let allTask = try? appState.ensureAllInscriptionsLoaded()
        var uniqueIDs = Set(sampleInscriptionIDs)
        let shouldFetchFull = totalInscriptionCount > uniqueIDs.count
        var fetchedIDs: [String] = []
        if shouldFetchFull, let engine = appState.engine {
            if let result = try? await engine.attestations(entryID) {
                fetchedIDs = result.attestations.map(\.inscriptionId)
            }
        }
        let (gp, loadedAll) = await (gpTask, allTask)
        let all = loadedAll ?? []
        guard !Task.isCancelled else { return }

        if !fetchedIDs.isEmpty {
            uniqueIDs.formUnion(fetchedIDs)
        }
        allWordInscriptionIDs = uniqueIDs
        geometryAndPoints = gp

        guard let gp else {
            mappedCount = 0
            totalCount = 0
            spots = []
            loaded = true
            return
        }

        let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var matched: [MapInscriptionInput] = []
        var ptsByID: [String: ResolvedInscriptionPoint] = [:]
        var xyPoints: [MapPointXY] = []

        for id in uniqueIDs {
            guard let summary = byID[id] else { continue }
            let input = MapInputMapper.input(from: summary)
            matched.append(input)
            if let pt = MapDataLoader.resolveInscriptionPoint(
                id: input.id,
                findPlace: input.findPlace,
                pointsData: gp.points
            ) {
                ptsByID[id] = pt
                xyPoints.append(MapPointXY(x: pt.x, y: pt.y))
            }
        }

        spots = MapClustering.groupIntoSpots(
            activeInscriptions: matched,
            earlierInscriptions: [],
            pointsById: ptsByID
        )
        mappedCount = ptsByID.count
        totalCount = max(totalInscriptionCount, uniqueIDs.count)
        fitBounds = MapProjection.computeBounds(xyPoints) ?? MapProjection.defaultNordicBounds
        loaded = true
    }
}
#endif

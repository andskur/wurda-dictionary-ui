#if os(macOS)
import SwiftUI
import Wurda
import WurdaDesign
import WurdaDesignUI
import WurdaDictionaryCore
import WurdaMapUI

private struct MacInscriptionsViewModeSwitch: View {
    @Binding var mode: InscriptionsViewMode

    var body: some View {
        HStack(spacing: 2) {
            ForEach(InscriptionsViewMode.allCases) { option in
                let isSelected = mode == option
                Button {
                    mode = option
                } label: {
                    Text(option.title)
                        .font(WurdaTypography.small.weight(.semibold))
                        .foregroundStyle(isSelected ? WurdaColor.textPrimary : WurdaColor.textSecondary)
                        .padding(.horizontal, WurdaSpace.s2 + 2)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isSelected ? WurdaColor.bgCard : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("mac-inscriptions-view-mode-\(option.rawValue)")
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(WurdaColor.bgHover)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Show inscriptions as")
    }
}

public struct MacCarvedInRunesView: View {
    @Bindable var appState: AppState
    @Bindable var macModel: MacAppModel
    let metadata: LoadedPackMetadata
    let showsFeaturedWords: Bool

    @Environment(\.wurdaAccent) private var accent
    @State private var isLoading: Bool
    @State private var loadError: String?
    @State private var showFiltersPopover = false
    @State private var mapGeometryAndPoints: MapDataStore.GeometryAndPoints?
    @FocusState private var isSearchFocused: Bool

    public init(
        appState: AppState,
        macModel: MacAppModel,
        metadata: LoadedPackMetadata,
        showsFeaturedWords: Bool = true
    ) {
        self.appState = appState
        self.macModel = macModel
        self.metadata = metadata
        self.showsFeaturedWords = showsFeaturedWords
        let hasCache = (macModel.carvedLoadedPackGeneration == appState.packGeneration && !macModel.carvedAllInscriptions.isEmpty)
        self._isLoading = State(initialValue: !hasCache)
    }

    private var browser: InscriptionsBrowserState {
        appState.inscriptionsBrowserState()
    }

    private var hasMapSupport: Bool {
        appState.config.mapSubdirectory != nil
    }

    private var sectionTitle: String {
        showsFeaturedWords ? "Carved in runes" : "Inscriptions"
    }

    private var isMapMode: Bool {
        hasMapSupport && browser.viewMode == .map
    }

    private var defaultRunicFontName: String? {
        let variant = RunicCatalogHelper.variant(
            for: RunicCatalogHelper.defaultPairingId(from: appState.catalog, config: appState.config),
            in: appState.catalog
        )
        return appState.config.customRunicFontName(forScriptId: variant?.scriptId)
    }

    private var trimmedQuery: String {
        browser.query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var showsPhotoFilter: Bool {
        appState.config.photosSubdirectory != nil || !appState.inscriptionIDsWithBundledPhoto.isEmpty
    }

    private var featuredWords: [WordIndex.Entry] {
        guard showsFeaturedWords && !isMapMode else { return [] }
        let byID = appState.wordIndexByID
        return FeaturedContent.carvedInRunes(config: appState.config).compactMap { byID[$0.entryId] }
    }

    private var visibleRows: [InscriptionSummary] {
        isMapMode ? browser.mapListInscriptions : browser.listInscriptions
    }

    public var body: some View {
        HSplitView {
            leftListColumn
                .frame(minWidth: 280, idealWidth: 340, maxWidth: 420)
                .frame(maxHeight: .infinity)
                .background(WurdaColor.bgPage)

            detailPane
                .environment(\.macScrollRestoration, macModel.scrollRestorationContext(forSection: macModel.selectedSection))
                .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
                .background(WurdaColor.bgPage)
        }
        .task {
            await loadInscriptions()
            await consumePendingJumpIfNeeded()
        }
        .onChange(of: appState.pendingMapJump?.id) { _, newID in
            guard newID != nil else { return }
            Task { await consumePendingJumpIfNeeded() }
        }
        .onChange(of: browser.viewMode) { _, mode in
            if mode == .map && hasMapSupport {
                macModel.carvedShowingDetailOverMap = false
                Task { await ensureMapLoaded() }
            }
        }
        .onChange(of: appState.inscriptionIDsWithBundledPhoto) { _, newIDs in
            browser.updatePhotoIDs(newIDs)
        }
        .onChange(of: macModel.focusSearchNonce) { _, _ in
            isSearchFocused = true
        }
    }

    private var leftListColumn: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                HStack(alignment: .center, spacing: WurdaSpace.s2) {
                    Text(sectionTitle)
                        .font(WurdaTypography.heading)
                        .foregroundStyle(WurdaColor.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: WurdaSpace.s2)
                    if hasMapSupport {
                        MacInscriptionsViewModeSwitch(mode: Bindable(browser).viewMode)
                    }
                }

                FocusableSearchField(
                    text: Bindable(browser).query,
                    prompt: appState.config.macInscriptionsSearchPlaceholder,
                    isFocused: $isSearchFocused,
                    shortcutHint: "\u{2318}F"
                )
                .accessibilityIdentifier("mac-carved-search-field")

                if browser.wordFilter != nil
                    || hasMapSupport
                    || !appState.config.inscriptionFilterChips.isEmpty
                    || showsPhotoFilter
                    || (!hasMapSupport && appState.config.showInscriptionCountryFilter && browser.availableCountries.count > 1) {
                    filterControls
                }

                if browser.showUnmappedOnly {
                    HStack(spacing: WurdaSpace.s2) {
                        Text("Finds that are not on the map.")
                            .font(WurdaTypography.small)
                            .foregroundStyle(WurdaColor.textSecondary)
                        Spacer()
                        Button(WurdaMapCopy.showAllFinds) {
                            browser.showAllFromUnmapped()
                        }
                        .font(WurdaTypography.small.weight(.semibold))
                        .foregroundStyle(accent.accent)
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("mac-inscriptions-show-all-from-unmapped")
                    }
                } else if isMapMode {
                    HStack(spacing: WurdaSpace.s2) {
                        if let spot = browser.selectedSpot {
                            let label = MapClustering.spotDisplayName(spot: spot, inscriptionsById: browser.inputsByID)
                            Text("\(label): \(WurdaMapCopy.findsHere(spot.activeIds.count))")
                                .font(WurdaTypography.small.weight(.semibold))
                                .foregroundStyle(WurdaColor.textPrimary)
                                .lineLimit(1)
                            Spacer()
                            Button("Clear") {
                                browser.clearSelectedSpot()
                            }
                            .font(WurdaTypography.small.weight(.semibold))
                            .foregroundStyle(accent.accent)
                            .buttonStyle(.plain)
                        } else {
                            Text(WurdaMapCopy.findsInView(visibleRows.count))
                                .font(WurdaTypography.small.weight(.semibold))
                                .foregroundStyle(WurdaColor.textPrimary)
                        }
                    }
                } else {
                    Text(InscriptionFilterHelper.countSummary(
                        shown: visibleRows.count,
                        total: browser.allInscriptions.isEmpty ? metadata.inscriptionCount : browser.scopeTotalCount
                    ))
                    .font(WurdaTypography.small)
                    .foregroundStyle(WurdaColor.textSecondary)
                }
            }
            .padding(.horizontal, WurdaSpace.s3)
            .padding(.top, WurdaSpace.s3)
            .padding(.bottom, WurdaSpace.s2)
            .background(WurdaColor.bgPage)
            .overlay(alignment: .bottom) {
                Divider().overlay(WurdaColor.border)
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: WurdaSpace.s1) {
                    if trimmedQuery.isEmpty && !featuredWords.isEmpty {
                        Text("Featured words")
                            .wurdaSectionHeadingStyle()
                            .padding(.horizontal, WurdaSpace.s2)
                            .padding(.top, WurdaSpace.s2)

                        ForEach(featuredWords) { entry in
                            let isSelected = macModel.carvedHistory.current == .word(entry.id)
                            Button {
                                macModel.carvedHistory.open(.word(entry.id))
                            } label: {
                                HStack(alignment: .center) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(WurdaTypography.lemmaDisplayString(AppFormatting.displayLemma(entry.lemma, attested: entry.attested)))
                                            .font(WurdaTypography.lemmaList)
                                            .foregroundStyle(WurdaColor.textPrimary)
                                        Text(entry.gloss)
                                            .font(WurdaTypography.small)
                                            .foregroundStyle(WurdaColor.textSecondary)
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: WurdaSpace.s2)
                                    LabelPill(AppFormatting.attestationStatus(attested: entry.attested))
                                }
                                .padding(.horizontal, WurdaSpace.s2)
                                .padding(.vertical, WurdaSpace.s2)
                                .background {
                                    if isSelected {
                                        RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                                            .fill(WurdaColor.bgHover)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }

                        Divider()
                            .overlay(WurdaColor.border)
                            .padding(.vertical, WurdaSpace.s2)

                        Text("Inscriptions")
                            .wurdaSectionHeadingStyle()
                            .padding(.horizontal, WurdaSpace.s2)
                    }

                    if isLoading {
                        ProgressView("Loading inscriptions...")
                            .padding(.vertical, WurdaSpace.s5)
                            .frame(maxWidth: .infinity)
                    } else if let loadError {
                        Text(loadError)
                            .font(WurdaTypography.body)
                            .foregroundStyle(accent.accent)
                            .padding(WurdaSpace.s2)
                    } else if visibleRows.isEmpty {
                        VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                            Text(WurdaMapCopy.noInscriptionsMatch)
                                .font(WurdaTypography.body)
                                .foregroundStyle(WurdaColor.textSecondary)

                            if browser.isWithPhotoOn {
                                Button("Turn off With photo") {
                                    browser.turnOffWithPhoto()
                                }
                                .font(WurdaTypography.small.weight(.semibold))
                                .foregroundStyle(accent.accent)
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("inscriptions-turn-off-with-photo")
                            }

                            if browser.hasAnyFilter {
                                Button(WurdaMapCopy.clearAll) {
                                    browser.clearAllFiltersAndSearch()
                                }
                                .font(WurdaTypography.small.weight(.semibold))
                                .foregroundStyle(accent.accent)
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("mac-inscriptions-empty-clear-all")
                            }
                        }
                        .padding(WurdaSpace.s2)
                    } else {
                        ForEach(visibleRows, id: \.id) { item in
                            inscriptionRow(item)
                        }

                        if isMapMode && browser.selectedSpot == nil && !browser.unmappedInscriptions.isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(WurdaMapCopy.missingFromMap(browser.unmappedInscriptions.count))
                                    .font(WurdaTypography.small)
                                    .foregroundStyle(WurdaColor.textMuted)
                                    .fixedSize(horizontal: false, vertical: true)
                                Button(WurdaMapCopy.seeTheList) {
                                    browser.openUnmappedInList()
                                }
                                .font(WurdaTypography.small.weight(.semibold))
                                .foregroundStyle(accent.accent)
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("mac-map-see-unmapped-list")
                            }
                            .padding(.horizontal, WurdaSpace.s2)
                            .padding(.vertical, WurdaSpace.s2)
                        }
                    }

                    Text(appState.config.inscriptionsCredit)
                        .font(WurdaTypography.small)
                        .foregroundStyle(WurdaColor.textMuted)
                        .padding(.horizontal, WurdaSpace.s2)
                        .padding(.vertical, WurdaSpace.s3)
                }
                .padding(.horizontal, WurdaSpace.s2)
                .padding(.bottom, WurdaSpace.s4)
                .macScrollRestorationBridge(
                    context: MacScrollRestorationContext(
                        stepID: "carved-list",
                        initialOffsetY: macModel.liveScrollOffset(for: "carved-list"),
                        isContentReady: !isLoading && !browser.allInscriptions.isEmpty,
                        onOffsetChange: { _, y in
                            macModel.setLiveScrollOffset(y, for: "carved-list")
                        }
                    ),
                    localContentReady: !isLoading && !browser.allInscriptions.isEmpty
                )
            }
        }
    }

    private var filterControls: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: WurdaSpace.s1) {
                if let word = browser.wordFilter {
                    Button {
                        browser.clearWordFilter(restoreDefaultChip: true)
                    } label: {
                        HStack(spacing: 4) {
                            Text(word.displayLemma)
                            Image(systemName: "xmark")
                                .font(.caption2.weight(.semibold))
                        }
                        .font(WurdaTypography.small.weight(.semibold))
                        .foregroundStyle(accent.onAccent)
                        .padding(.horizontal, WurdaSpace.s2 + 2)
                        .padding(.vertical, 4)
                        .background(Capsule(style: .continuous).fill(accent.accent))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove \(word.displayLemma)")
                    .accessibilityIdentifier("mac-inscriptions-word-filter-chip")
                }

                if hasMapSupport {
                    let count = browser.activePanelFacetCount
                    Button {
                        showFiltersPopover.toggle()
                    } label: {
                        Text(count > 0 ? "Filters (\(count))" : "Filters")
                            .font(WurdaTypography.small.weight(.semibold))
                            .foregroundStyle(count > 0 ? accent.onAccent : WurdaColor.textPrimary)
                            .padding(.horizontal, WurdaSpace.s2 + 2)
                            .padding(.vertical, 4)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(count > 0 ? accent.accent : WurdaColor.bgCard)
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .stroke(count > 0 ? accent.accent : WurdaColor.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("mac-inscriptions-filters-button")
                    .popover(isPresented: $showFiltersPopover, arrowEdge: .bottom) {
                        WurdaMapFilterView(
                            filters: Binding(
                                get: { browser.filterState },
                                set: { browser.applyPanelFilters($0) }
                            ),
                            prepared: browser.preparedInscriptions,
                            counts: browser.facetCounts,
                            resultCount: browser.filteredInscriptions.count,
                            hidePhotoInMore: true,
                            showApplyButton: false
                        )
                        .frame(width: 380, height: 500)
                    }
                }

                ForEach(appState.config.inscriptionFilterChips) { chip in
                    let isSelected = browser.selectedChipKey == chip.key
                    Button {
                        browser.selectChip(chip.key)
                    } label: {
                        Text(chip.title)
                            .font(WurdaTypography.small.weight(.semibold))
                            .foregroundStyle(isSelected ? accent.onAccent : WurdaColor.textPrimary)
                            .padding(.horizontal, WurdaSpace.s2 + 2)
                            .padding(.vertical, 4)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(isSelected ? accent.accent : WurdaColor.bgCard)
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .stroke(isSelected ? accent.accent : WurdaColor.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }

                if showsPhotoFilter {
                    let on = browser.isWithPhotoOn
                    Button {
                        browser.toggleWithPhoto()
                    } label: {
                        Text("With photo")
                            .font(WurdaTypography.small.weight(.semibold))
                            .foregroundStyle(on ? accent.onAccent : WurdaColor.textPrimary)
                            .padding(.horizontal, WurdaSpace.s2 + 2)
                            .padding(.vertical, 4)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(on ? accent.accent : WurdaColor.bgCard)
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .stroke(on ? accent.accent : WurdaColor.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton])
                    .accessibilityValue(on ? "On" : "Off")
                    .accessibilityIdentifier("inscriptions-with-photo-filter")
                }

                if !hasMapSupport && appState.config.showInscriptionCountryFilter && browser.availableCountries.count > 1 {
                    Menu {
                        Button("All regions") {
                            browser.selectCountry(nil)
                        }
                        ForEach(browser.availableCountries, id: \.self) { code in
                            Button(AppFormatting.countryName(code)) {
                                browser.selectCountry(code)
                            }
                        }
                    } label: {
                        Text(browser.selectedCountry.map { AppFormatting.countryName($0) } ?? "Region")
                            .font(WurdaTypography.small.weight(.semibold))
                            .foregroundStyle(browser.selectedCountry == nil ? WurdaColor.textPrimary : accent.accent)
                            .padding(.horizontal, WurdaSpace.s2 + 2)
                            .padding(.vertical, 4)
                            .background(Capsule(style: .continuous).fill(WurdaColor.bgCard))
                            .overlay(
                                Capsule(style: .continuous)
                                    .stroke(browser.selectedCountry == nil ? WurdaColor.border : accent.accent, lineWidth: 1)
                            )
                    }
                    .accessibilityIdentifier("inscriptions-region-filter")
                }
            }
        }
    }

    private func inscriptionRow(_ item: InscriptionSummary) -> some View {
        let isSelected = macModel.carvedHistory.current == .inscription(item.id)
        let rowFontName = appState.config.inscriptionRunicFontName(runeVariant: item.runeVariant, fallback: defaultRunicFontName)

        return Button {
            macModel.carvedHistory.open(.inscription(item.id))
            if isMapMode {
                macModel.carvedShowingDetailOverMap = true
            }
        } label: {
            InscriptionListRowView(
                item: item,
                thumbnailURL: appState.inscriptionThumbnailURL(for: item.id),
                defaultKind: appState.defaultThumbnailKind(for: item.id),
                isPhotosIndexReady: appState.hasLoadedPhotos,
                hasPhoto: appState.hasBundledPhoto(for: item.id),
                runicFontName: rowFontName,
                thumbnailSize: 48,
                runesFontSize: 13,
                isCompactSidebar: true
            )
            .padding(.horizontal, WurdaSpace.s2)
            .padding(.vertical, WurdaSpace.s2)
            .background {
                if isSelected && (!isMapMode || macModel.carvedShowingDetailOverMap) {
                    RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                        .fill(WurdaColor.bgHover)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if isMapMode {
                browser.highlightedSpotKey = hovering ? browser.spotKey(forInscriptionID: item.id) : nil
            }
        }
    }

    @ViewBuilder
    private var detailPane: some View {
        if isMapMode && !macModel.carvedShowingDetailOverMap {
            mapPane
        } else {
            VStack(spacing: 0) {
                if isMapMode && macModel.carvedShowingDetailOverMap {
                    HStack {
                        Button {
                            macModel.backToCarvedMap()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "chevron.left")
                                Text(WurdaMapCopy.backToMap)
                            }
                            .font(WurdaTypography.bodySemibold)
                            .foregroundStyle(accent.accent)
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("mac-map-back-to-map")
                        Spacer()
                    }
                    .padding(.horizontal, WurdaSpace.s4)
                    .background(WurdaColor.bgPage)
                    .overlay(alignment: .bottom) {
                        Divider().overlay(WurdaColor.border)
                    }
                }

                switch macModel.carvedHistory.current {
                case .inscription(let id):
                    InscriptionPageView(
                        appState: appState,
                        idOrSignum: id,
                        maxWidth: 1060,
                        onOpenWord: { next in
                            macModel.carvedHistory.open(.word(next))
                        },
                        onOpenInscription: { next in
                            macModel.carvedHistory.open(.inscription(next))
                        },
                        onLoadedInscription: { title, runes in
                            macModel.updateLoadedInscription(title: title, runes: runes)
                        }
                    )
                case .word(let id):
                    WordPageView(
                        appState: appState,
                        entryIDOrLemma: id,
                        allowTwoColumns: true,
                        onOpenWord: { next in
                            macModel.carvedHistory.open(.word(next))
                        },
                        onOpenInscription: { next in
                            macModel.carvedHistory.open(.inscription(next))
                        },
                        onOpenDescendants: { desc in
                            macModel.carvedHistory.open(.descendants(desc))
                        },
                        onLoadedDetail: { detail in
                            macModel.updateLoadedWord(detail)
                        }
                    )
                case .descendants(let desc):
                    DescendantsPageView(
                        appState: appState,
                        entryID: desc.entryID,
                        lemma: desc.lemma,
                        gloss: desc.gloss,
                        attested: desc.attested,
                        maxWidth: 920
                    )
                case nil:
                    ProgressView("Loading inscriptions...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private var mapPane: some View {
        Group {
            if let gp = mapGeometryAndPoints {
                WurdaInteractiveMapView(
                    geometry: gp.geometry,
                    spots: browser.spots,
                    inscriptionsById: browser.inputsByID,
                    fitBounds: browser.fitBounds,
                    fitTrigger: browser.fitTrigger,
                    camera: Bindable(browser).camera,
                    selectedSpotKey: browser.selectedSpotKey,
                    highlightedSpotKey: browser.highlightedSpotKey,
                    focusSpotKey: nil,
                    focusBottomOffset: 0,
                    fitBottomInset: 0,
                    findsInViewCount: browser.inViewInscriptions.count,
                    onCameraChange: { cam, size in
                        browser.camera = cam
                        browser.viewportSize = size
                        browser.viewportBottomInset = 0
                    },
                    onSelectSpot: { spot in
                        browser.selectSpot(spot)
                    }
                )
                .onAppear {
                    browser.viewportBottomInset = 0
                }
            } else if appState.mapGeometryLoadFailed {
                Text("Map data unavailable.")
                    .font(WurdaTypography.body)
                    .foregroundStyle(WurdaColor.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(WurdaColor.bgPage)
            } else {
                ProgressView("Loading map...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(WurdaColor.bgPage)
            }
        }
        .task {
            await ensureMapLoaded()
        }
    }

    @discardableResult
    private func ensureMapLoaded() async -> MapDataStore.GeometryAndPoints? {
        guard hasMapSupport else { return nil }
        if mapGeometryAndPoints == nil {
            let loaded = await appState.ensureMapGeometryAndPointsLoaded()
            mapGeometryAndPoints = loaded
            if let loaded {
                browser.updatePoints(loaded.points)
            } else {
                browser.markMapUnavailable()
            }
        }
        let facets = await appState.ensureMapFacetsLoaded()
        browser.updateFacets(facets)
        return mapGeometryAndPoints
    }

    private func consumePendingJumpIfNeeded() async {
        guard let request = appState.consumePendingMapJump() else { return }
        guard let all = try? await appState.ensureAllInscriptionsLoaded() else {
            return
        }
        async let facetsTask = appState.ensureMapFacetsLoaded()
        async let gpTask = ensureMapLoaded()
        let (facets, gp) = await (facetsTask, gpTask)
        browser.configure(
            inscriptions: all,
            packGeneration: appState.packGeneration,
            facets: facets,
            photoIDs: appState.inscriptionIDsWithBundledPhoto,
            points: gp?.points,
            chips: appState.config.inscriptionFilterChips
        )
        macModel.carvedShowingDetailOverMap = false
        browser.applyJumpRequest(request, config: appState.config)
        if gp == nil {
            browser.markMapUnavailable()
        }
    }

    private func loadInscriptions() async {
        let packGen = appState.packGeneration
        if macModel.carvedLoadedPackGeneration == packGen && !macModel.carvedAllInscriptions.isEmpty {
            browser.configure(
                inscriptions: macModel.carvedAllInscriptions,
                packGeneration: packGen,
                facets: appState.mapFacets,
                photoIDs: appState.inscriptionIDsWithBundledPhoto,
                points: appState.mapGeometryAndPoints?.points,
                chips: appState.config.inscriptionFilterChips
            )
            if isMapMode {
                await ensureMapLoaded()
            }
            isLoading = false
            return
        }
        isLoading = true
        loadError = nil
        if appState.config.photosSubdirectory != nil {
            Task { await appState.ensurePhotosLoaded() }
        }
        if hasMapSupport {
            Task {
                let facets = await appState.ensureMapFacetsLoaded()
                browser.updateFacets(facets)
            }
        }
        do {
            let loaded = try await appState.ensureAllInscriptionsLoaded()
            guard !Task.isCancelled else { return }
            macModel.carvedAllInscriptions = loaded
            macModel.carvedLoadedPackGeneration = packGen
            browser.configure(
                inscriptions: loaded,
                packGeneration: packGen,
                facets: appState.mapFacets,
                photoIDs: appState.inscriptionIDsWithBundledPhoto,
                points: appState.mapGeometryAndPoints?.points,
                chips: appState.config.inscriptionFilterChips
            )
            if isMapMode {
                await ensureMapLoaded()
            }
            let pool = browser.filteredInscriptions.isEmpty ? loaded : browser.filteredInscriptions
            let preferred: InscriptionSummary? = {
                if let signum = appState.config.macPreferredInscriptionSignum,
                   let match = pool.first(where: { $0.signum == signum }) {
                    return match
                }
                return pool.first
            }()
            if let preferred {
                macModel.carvedHistory.seedIfEmpty(.inscription(preferred.id))
            }
        } catch {
            guard !Task.isCancelled else { return }
            loadError = appState.engine == nil
                ? "Dictionary engine is unavailable."
                : "Could not load inscriptions."
        }
        isLoading = false
    }
}
#endif

#if os(iOS)
import SwiftUI
import UIKit
import Wurda
import WurdaDesign
import WurdaDesignUI
import WurdaDictionaryCore
import WurdaMapUI

/// Segmented List / Map toggle shown beside the Inscriptions title.
struct InscriptionsViewModeSwitch: View {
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
                        .padding(.horizontal, WurdaSpace.s3)
                        .frame(minHeight: 34)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(isSelected ? WurdaColor.bgCard : Color.clear)
                                .shadow(color: isSelected ? Color.black.opacity(0.08) : .clear, radius: 2, y: 1)
                        )
                        .frame(minHeight: WurdaLayout.minTouchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("inscriptions-view-mode-\(option.rawValue)")
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
                .wurdaPointerHover()
            }
        }
        .padding(.horizontal, 2)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(WurdaColor.bgHover)
                .frame(height: 38)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Show inscriptions as")
    }
}

/// Root Inscriptions tab wrapper (supports phone, narrow/portrait/split iPad, and wide landscape iPad).
public struct InscriptionsTabView: View {
    @Bindable var appState: AppState
    let metadata: LoadedPackMetadata

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.wurdaAccent) private var accent
    @State private var selectedID: String?
    @State private var showingDetailOverMap = false
    @State private var detailPath: [DetailPushRoute] = []
    @State private var compactPath: [DetailPushRoute] = []
    @State private var mapGeometryAndPoints: MapDataStore.GeometryAndPoints?

    public init(appState: AppState, metadata: LoadedPackMetadata) {
        self.appState = appState
        self.metadata = metadata
    }

    private var browser: InscriptionsBrowserState {
        appState.inscriptionsBrowserState()
    }

    private var hasMapSupport: Bool {
        appState.config.mapSubdirectory != nil
    }

    public var body: some View {
        GeometryReader { proxy in
            let isWideLandscapePad = UIDevice.current.userInterfaceIdiom == .pad
                && horizontalSizeClass == .regular
                && proxy.size.width > proxy.size.height
                && proxy.size.width >= 820

            Group {
                if isWideLandscapePad {
                    regularSplitBody
                } else {
                    compactStackBody
                }
            }
        }
        .task {
            await consumePendingJumpIfNeeded()
        }
        .onChange(of: appState.pendingMapJump?.id) { _, newID in
            guard newID != nil else { return }
            Task { await consumePendingJumpIfNeeded() }
        }
        .onChange(of: browser.viewMode) { _, mode in
            if mode == .map && hasMapSupport {
                showingDetailOverMap = false
                Task { await ensureMapLoaded() }
            }
        }
    }

    private func consumePendingJumpIfNeeded() async {
        guard let request = appState.consumePendingMapJump() else { return }
        compactPath = []
        detailPath = []
        showingDetailOverMap = false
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
        browser.applyJumpRequest(request, config: appState.config)
        if gp == nil {
            browser.markMapUnavailable()
        }
    }

    @discardableResult
    private func ensureMapLoaded() async -> MapDataStore.GeometryAndPoints? {
        if let mapGeometryAndPoints { return mapGeometryAndPoints }
        let loaded = await appState.ensureMapGeometryAndPointsLoaded()
        mapGeometryAndPoints = loaded
        if let loaded {
            browser.updatePoints(loaded.points)
        } else {
            browser.markMapUnavailable()
        }
        return loaded
    }

    private var regularSplitBody: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: WurdaSpace.s2) {
                    Text("Inscriptions")
                        .font(WurdaTypography.title)
                        .foregroundStyle(WurdaColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: WurdaSpace.s2)
                    if hasMapSupport {
                        InscriptionsViewModeSwitch(mode: Bindable(browser).viewMode)
                    }
                }
                .padding(.horizontal, WurdaSpace.s4)
                .padding(.top, WurdaSpace.s3)
                .padding(.bottom, WurdaSpace.s1)

                InscriptionsListView(
                    appState: appState,
                    metadata: metadata,
                    selectedInscriptionID: selectedID,
                    isSidebarEmbedded: true,
                    isWideMapMode: hasMapSupport && browser.viewMode == .map,
                    onSelectInscription: { id in
                        selectedID = id
                        detailPath = []
                        if hasMapSupport && browser.viewMode == .map {
                            showingDetailOverMap = true
                        }
                    },
                    onDefaultInscription: { firstID in
                        if selectedID == nil {
                            selectedID = firstID
                        }
                    }
                )
            }
            .background(WurdaColor.bgPage.ignoresSafeArea())
            .toolbar(removing: .sidebarToggle)
            .toolbar(.hidden, for: .navigationBar)
            .navigationSplitViewColumnWidth(min: 320, ideal: 350, max: 390)
        } detail: {
            if hasMapSupport && browser.viewMode == .map && !showingDetailOverMap {
                wideMapPane
            } else {
                NavigationStack(path: $detailPath) {
                    VStack(spacing: 0) {
                        if hasMapSupport && browser.viewMode == .map && showingDetailOverMap {
                            HStack {
                                Button {
                                    showingDetailOverMap = false
                                    detailPath = []
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "chevron.left")
                                        Text(WurdaMapCopy.backToMap)
                                    }
                                    .font(WurdaTypography.bodySemibold)
                                    .foregroundStyle(accent.accent)
                                    .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("map-back-to-map")
                                .wurdaPointerHover()
                                Spacer()
                            }
                            .padding(.horizontal, WurdaSpace.s4)
                            .background(WurdaColor.bgPage)
                            .overlay(alignment: .bottom) {
                                Divider().overlay(WurdaColor.border)
                            }
                        }

                        if let selectedID {
                            InscriptionDetailView(
                                appState: appState,
                                idOrSignum: selectedID,
                                isSplitDetailRoot: true,
                                onOpenWord: { next in detailPath.append(.word(next)) },
                                onOpenInscription: { next in detailPath.append(.inscription(next)) }
                            )
                        } else {
                            ProgressView("Loading inscriptions...")
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(WurdaColor.bgPage.ignoresSafeArea())
                                .toolbar(.hidden, for: .navigationBar)
                        }
                    }
                    .navigationDestination(for: DetailPushRoute.self) { route in
                        switch route {
                        case .word(let id):
                            WordDetailView(
                                appState: appState,
                                entryIDOrLemma: id,
                                onOpenWord: { next in detailPath.append(.word(next)) },
                                onOpenInscription: { next in detailPath.append(.inscription(next)) },
                                onOpenDescendants: { next in detailPath.append(.descendants(next)) }
                            )
                        case .inscription(let id):
                            InscriptionDetailView(
                                appState: appState,
                                idOrSignum: id,
                                onOpenWord: { next in detailPath.append(.word(next)) },
                                onOpenInscription: { next in detailPath.append(.inscription(next)) }
                            )
                        case .descendants(let desc):
                            DescendantsDetailView(
                                appState: appState,
                                entryID: desc.entryID,
                                lemma: desc.lemma,
                                gloss: desc.gloss,
                                attested: desc.attested
                            )
                        }
                    }
                }
                .background(WurdaColor.bgPage.ignoresSafeArea())
            }
        }
        .navigationSplitViewStyle(.balanced)
        .background(WurdaColor.bgPage.ignoresSafeArea())
        .background(PadContainerBackground())
    }

    private var wideMapPane: some View {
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
                .ignoresSafeArea(edges: .bottom)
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

    private var compactStackBody: some View {
        NavigationStack(path: $compactPath) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: WurdaSpace.s2) {
                    Text("Inscriptions")
                        .font(WurdaTypography.title)
                        .foregroundStyle(WurdaColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: WurdaSpace.s2)
                    if hasMapSupport {
                        InscriptionsViewModeSwitch(mode: Bindable(browser).viewMode)
                    }
                }
                .padding(.horizontal, WurdaSpace.s4)
                .padding(.top, WurdaSpace.s3)
                .frame(maxWidth: 700, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)

                InscriptionsListView(
                    appState: appState,
                    metadata: metadata,
                    isTabRoot: true,
                    onSelectInscription: { id in
                        compactPath.append(.inscription(id))
                    }
                )
            }
            .background(WurdaColor.bgPage.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: DetailPushRoute.self) { route in
                switch route {
                case .word(let id):
                    WordDetailView(
                        appState: appState,
                        entryIDOrLemma: id,
                        onOpenWord: { next in compactPath.append(.word(next)) },
                        onOpenInscription: { next in compactPath.append(.inscription(next)) },
                        onOpenDescendants: { next in compactPath.append(.descendants(next)) }
                    )
                case .inscription(let id):
                    InscriptionDetailView(
                        appState: appState,
                        idOrSignum: id,
                        onOpenWord: { next in compactPath.append(.word(next)) },
                        onOpenInscription: { next in compactPath.append(.inscription(next)) }
                    )
                case .descendants(let desc):
                    DescendantsDetailView(
                        appState: appState,
                        entryID: desc.entryID,
                        lemma: desc.lemma,
                        gloss: desc.gloss,
                        attested: desc.attested
                    )
                }
            }
            .navigationDestination(for: InscriptionRoute.self) { route in
                InscriptionDetailView(appState: appState, idOrSignum: route.idOrSignum)
            }
            .navigationDestination(for: WordRoute.self) { route in
                WordDetailView(appState: appState, entryIDOrLemma: route.idOrLemma)
            }
        }
    }
}

public struct InscriptionsListView: View {
    @Bindable var appState: AppState
    let metadata: LoadedPackMetadata
    private let selectedInscriptionID: String?
    private let onSelectInscription: ((String) -> Void)?
    private let onDefaultInscription: ((String) -> Void)?
    private let isSidebarEmbedded: Bool
    private let isTabRoot: Bool
    private let isWideMapMode: Bool
    private let showsOwnHeaderAndSwitch: Bool

    @Environment(\.wurdaAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var loadGate = ScreenLoadGate<Int>()
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var showFiltersSheet = false
    @State private var draftFilters = InscriptionsFilterState()
    @State private var mapGeometryAndPoints: MapDataStore.GeometryAndPoints?
    @State private var sheetDragOffset: CGFloat = 0

    public init(
        appState: AppState,
        metadata: LoadedPackMetadata,
        selectedInscriptionID: String? = nil,
        isSidebarEmbedded: Bool = false,
        isTabRoot: Bool = false,
        isWideMapMode: Bool = false,
        showsOwnHeaderAndSwitch: Bool = false,
        onSelectInscription: ((String) -> Void)? = nil,
        onDefaultInscription: ((String) -> Void)? = nil
    ) {
        self.appState = appState
        self.metadata = metadata
        self.selectedInscriptionID = selectedInscriptionID
        self.isSidebarEmbedded = isSidebarEmbedded
        self.isTabRoot = isTabRoot
        self.isWideMapMode = isWideMapMode
        self.showsOwnHeaderAndSwitch = showsOwnHeaderAndSwitch
        self.onSelectInscription = onSelectInscription
        self.onDefaultInscription = onDefaultInscription
    }

    private var browser: InscriptionsBrowserState {
        appState.inscriptionsBrowserState()
    }

    private var hasMapSupport: Bool {
        appState.config.mapSubdirectory != nil
    }

    private var showsPhotoFilter: Bool {
        appState.config.photosSubdirectory != nil || !appState.inscriptionIDsWithBundledPhoto.isEmpty
    }

    private var defaultRunicFontName: String? {
        let variant = RunicCatalogHelper.variant(
            for: RunicCatalogHelper.defaultPairingId(from: appState.catalog, config: appState.config),
            in: appState.catalog
        )
        return appState.config.customRunicFontName(forScriptId: variant?.scriptId)
    }

    private var visibleListRows: [InscriptionSummary] {
        isWideMapMode ? browser.mapListInscriptions : browser.listInscriptions
    }

    public var body: some View {
        VStack(spacing: 0) {
            if showsOwnHeaderAndSwitch {
                HStack(alignment: .center, spacing: WurdaSpace.s2) {
                    Text("Inscriptions")
                        .font(WurdaTypography.title)
                        .foregroundStyle(WurdaColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: WurdaSpace.s2)
                    if hasMapSupport {
                        InscriptionsViewModeSwitch(mode: Bindable(browser).viewMode)
                    }
                }
                .padding(.horizontal, WurdaSpace.s4)
                .padding(.top, WurdaSpace.s3)
                .frame(maxWidth: 700, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
            }

            sharedControlsHeader

            if hasMapSupport && browser.viewMode == .map && !isSidebarEmbedded {
                compactMapWithSheetBody
            } else {
                listScrollBody
            }
        }
        .background(WurdaColor.bgPage)
        .navigationTitle(isSidebarEmbedded || isTabRoot || showsOwnHeaderAndSwitch ? "" : "Inscriptions")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showFiltersSheet) {
            if isSidebarEmbedded {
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
                .presentationDetents([.medium, .large])
            } else {
                let draftEval = InscriptionsFilterEngine.evaluate(
                    prepared: browser.preparedInscriptions,
                    state: draftFilters,
                    wordIds: browser.wordFilter?.inscriptionIDs,
                    agePredicate: activeChipAgePredicate()
                )
                WurdaMapFilterView(
                    filters: $draftFilters,
                    prepared: browser.preparedInscriptions,
                    counts: draftEval.counts,
                    resultCount: draftEval.filtered.count,
                    hidePhotoInMore: true,
                    showApplyButton: true,
                    onApply: {
                        browser.applyPanelFilters(draftFilters)
                        showFiltersSheet = false
                    }
                )
                .presentationDetents([.medium, .large])
            }
        }
        .task {
            await loadInscriptions()
        }
        .onChange(of: appState.inscriptionIDsWithBundledPhoto) { _, newIDs in
            browser.updatePhotoIDs(newIDs)
        }
        .onChange(of: browser.viewMode) { _, mode in
            if mode == .map && hasMapSupport {
                Task { await ensureMapLoaded() }
            }
        }
        .onDisappear {
            KeyboardDismissal.dismiss()
        }
    }

    private func activeChipAgePredicate() -> ((MapInscriptionInput) -> Bool)? {
        guard let key = browser.selectedChipKey,
              let chip = appState.config.inscriptionFilterChips.first(where: { $0.key == key }),
              let prefix = chip.corpusPrefix, !prefix.isEmpty else {
            return nil
        }
        return { $0.corpus.hasPrefix(prefix) }
    }

    private var sharedControlsHeader: some View {
        VStack(alignment: .leading, spacing: WurdaSpace.s2) {
            SearchField(
                text: Bindable(browser).query,
                prompt: appState.config.inscriptionsSearchPlaceholder,
                onSubmit: {
                    KeyboardDismissal.dismiss()
                }
            )
            .submitLabel(.search)

            if browser.wordFilter != nil
                || hasMapSupport
                || !appState.config.inscriptionFilterChips.isEmpty
                || showsPhotoFilter
                || (!hasMapSupport && appState.config.showInscriptionCountryFilter && browser.availableCountries.count > 1) {
                filterControls
            }
        }
        .padding(.horizontal, isSidebarEmbedded ? WurdaSpace.s3 : WurdaSpace.s4)
        .padding(.top, WurdaSpace.s2)
        .padding(.bottom, WurdaSpace.s2)
        .frame(maxWidth: isSidebarEmbedded ? .infinity : 700, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .center)
        .background(WurdaColor.bgPage)
    }

    private var listScrollBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: WurdaSpace.s3) {
                if browser.showUnmappedOnly {
                    HStack(spacing: WurdaSpace.s2) {
                        Text("Finds that are not on the map.")
                            .font(WurdaTypography.small)
                            .foregroundStyle(WurdaColor.textSecondary)
                        Spacer(minLength: WurdaSpace.s2)
                        Button(WurdaMapCopy.showAllFinds) {
                            browser.showAllFromUnmapped()
                        }
                        .font(WurdaTypography.small.weight(.semibold))
                        .foregroundStyle(accent.accent)
                        .frame(minHeight: WurdaLayout.minTouchTarget)
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("inscriptions-show-all-from-unmapped")
                    }
                } else if isWideMapMode {
                    HStack(alignment: .center) {
                        if let spot = browser.selectedSpot {
                            let title = MapClustering.spotDisplayName(spot: spot, inscriptionsById: browser.inputsByID)
                            Text("\(title): \(WurdaMapCopy.findsHere(spot.activeIds.count))")
                                .font(WurdaTypography.small.weight(.semibold))
                                .foregroundStyle(WurdaColor.textPrimary)
                            Spacer()
                            Button("Clear") {
                                browser.clearSelectedSpot()
                            }
                            .font(WurdaTypography.small.weight(.semibold))
                            .foregroundStyle(accent.accent)
                            .frame(minHeight: WurdaLayout.minTouchTarget)
                            .buttonStyle(.plain)
                        } else {
                            Text(WurdaMapCopy.findsInView(visibleListRows.count))
                                .font(WurdaTypography.small.weight(.semibold))
                                .foregroundStyle(WurdaColor.textPrimary)
                        }
                    }
                } else {
                    Text(InscriptionFilterHelper.countSummary(
                        shown: visibleListRows.count,
                        total: browser.allInscriptions.isEmpty ? metadata.inscriptionCount : browser.scopeTotalCount
                    ))
                    .font(WurdaTypography.small)
                    .foregroundStyle(WurdaColor.textSecondary)
                }

                if isLoading {
                    ProgressView("Loading inscriptions...")
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, WurdaSpace.s6)
                } else if let loadError {
                    Text(loadError)
                        .font(WurdaTypography.body)
                        .foregroundStyle(accent.accent)
                } else if visibleListRows.isEmpty {
                    emptyStateView
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(visibleListRows.enumerated()), id: \.element.id) { idx, item in
                            let isSelected = isSidebarEmbedded && selectedInscriptionID == item.id
                            Group {
                                if let onSelectInscription {
                                    Button {
                                        KeyboardDismissal.dismiss()
                                        onSelectInscription(item.id)
                                    } label: {
                                        inscriptionRow(item)
                                            .padding(.horizontal, isSidebarEmbedded ? WurdaSpace.s2 : 0)
                                            .background {
                                                if isSelected {
                                                    RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                                                        .fill(WurdaColor.bgHover)
                                                }
                                            }
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .onHover { hovering in
                                        if isWideMapMode {
                                            browser.highlightedSpotKey = hovering ? browser.spotKey(forInscriptionID: item.id) : nil
                                        }
                                    }
                                    .wurdaPointerHover()
                                } else {
                                    NavigationLink(value: InscriptionRoute(idOrSignum: item.id)) {
                                        inscriptionRow(item)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            if idx < visibleListRows.count - 1 && !isSidebarEmbedded {
                                Divider().overlay(WurdaColor.border)
                            }
                        }
                    }

                    if isWideMapMode && browser.selectedSpot == nil && !browser.unmappedInscriptions.isEmpty {
                        missingFooterView
                    }
                }

                Text(appState.config.inscriptionsCredit)
                    .font(WurdaTypography.small)
                    .foregroundStyle(WurdaColor.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, WurdaSpace.s2)
            }
            .padding(.horizontal, isSidebarEmbedded ? WurdaSpace.s3 : WurdaSpace.s4)
            .padding(.vertical, WurdaSpace.s2)
            .frame(maxWidth: isSidebarEmbedded ? .infinity : 700, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(WurdaColor.bgPage)
        .scrollDismissesKeyboard(.immediately)
        .dismissKeyboardOnBackgroundTap()
    }

    private var compactMapWithSheetBody: some View {
        GeometryReader { proxy in
            let totalH = max(proxy.size.height, 260)
            let collapsedH: CGFloat = dynamicTypeSize.isAccessibilitySize ? 132 : 104
            let expandedH: CGFloat = max(min(totalH * 0.60, totalH - 80), min(280, totalH - 60))
            let baseH = browser.sheetExpanded ? expandedH : collapsedH
            let currentH = min(max(baseH - sheetDragOffset, collapsedH), expandedH)

            ZStack(alignment: .bottom) {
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
                            focusSpotKey: browser.focusSpotKey,
                            focusBottomOffset: browser.sheetExpanded ? expandedH : 0,
                            fitBottomInset: collapsedH,
                            findsInViewCount: browser.inViewInscriptions.count,
                            onCameraChange: { cam, size in
                                browser.camera = cam
                                browser.viewportSize = size
                                browser.viewportBottomInset = collapsedH
                            },
                            onSelectSpot: { spot in
                                if let spot {
                                    browser.selectSpot(spot)
                                } else {
                                    browser.clearSelectedSpot()
                                }
                            }
                        )
                        .onAppear {
                            browser.viewportBottomInset = collapsedH
                        }
                        .onChange(of: collapsedH) { _, newValue in
                            browser.viewportBottomInset = newValue
                        }
                    } else if appState.mapGeometryLoadFailed {
                        Text("Map data unavailable.")
                            .font(WurdaTypography.body)
                            .foregroundStyle(WurdaColor.textSecondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(WurdaColor.bgPage)
                    } else if isLoading || mapGeometryAndPoints == nil {
                        ProgressView("Loading map...")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(WurdaColor.bgPage)
                    }
                }
                .frame(width: proxy.size.width, height: totalH)

                if browser.filteredInscriptions.isEmpty && !isLoading {
                    VStack(spacing: WurdaSpace.s2) {
                        Text(WurdaMapCopy.noInscriptionsMatch)
                            .font(WurdaTypography.bodySemibold)
                            .foregroundStyle(WurdaColor.textPrimary)
                        Button(WurdaMapCopy.clearAll) {
                            browser.clearAllFiltersAndSearch()
                        }
                        .font(WurdaTypography.small.weight(.semibold))
                        .foregroundStyle(accent.accent)
                        .frame(minHeight: WurdaLayout.minTouchTarget)
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("map-empty-clear-all")
                    }
                    .padding(WurdaSpace.s4)
                    .background(WurdaColor.bgCard)
                    .clipShape(RoundedRectangle(cornerRadius: WurdaRadius.card, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: WurdaRadius.card, style: .continuous)
                            .stroke(WurdaColor.border, lineWidth: 1)
                    )
                    .padding(.bottom, currentH + WurdaSpace.s4)
                }

                bottomSheetView(
                    sheetHeight: currentH,
                    collapsedHeight: collapsedH,
                    expandedHeight: expandedH
                )
            }
            .frame(width: proxy.size.width, height: totalH)
            .clipped()
        }
        .task {
            await ensureMapLoaded()
        }
    }

    private func bottomSheetView(
        sheetHeight: CGFloat,
        collapsedHeight: CGFloat,
        expandedHeight: CGFloat
    ) -> some View {
        let rows = browser.mapListInscriptions
        let selectedSpot = browser.selectedSpot
        let headingText: String = {
            if let spot = selectedSpot {
                return MapClustering.spotDisplayName(spot: spot, inscriptionsById: browser.inputsByID)
            }
            return WurdaMapCopy.findsInView(rows.count)
        }()
        let subtitleText: String = {
            if let spot = selectedSpot {
                return WurdaMapCopy.findsHere(spot.activeIds.count)
            }
            return browser.sheetExpanded ? WurdaMapCopy.listFollowsMap : WurdaMapCopy.tapToSeeList
        }()

        return VStack(spacing: 0) {
            VStack(spacing: 0) {
                Capsule()
                    .fill(WurdaColor.border)
                    .frame(width: 36, height: 4)
                    .padding(.top, 7)
                    .padding(.bottom, 6)

                HStack(alignment: .center, spacing: WurdaSpace.s2) {
                    Button {
                        withAnimation(.easeOut(duration: 0.22)) {
                            if browser.sheetExpanded {
                                browser.sheetExpanded = false
                                if browser.selectedSpotKey != nil {
                                    browser.clearSelectedSpot()
                                }
                            } else {
                                browser.sheetExpanded = true
                            }
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(headingText)
                                .font(WurdaTypography.bodySemibold)
                                .foregroundStyle(WurdaColor.textPrimary)
                                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                            Text(subtitleText)
                                .font(WurdaTypography.small)
                                .foregroundStyle(WurdaColor.textSecondary)
                                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                        }
                        .frame(maxWidth: .infinity, minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("map-sheet-toggle")

                    if selectedSpot != nil {
                        Button {
                            browser.clearSelectedSpot()
                        } label: {
                            Image(systemName: "xmark")
                                .font(WurdaTypography.small.weight(.semibold))
                                .foregroundStyle(WurdaColor.textSecondary)
                                .frame(width: WurdaLayout.minTouchTarget, height: WurdaLayout.minTouchTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Close place list")
                        .accessibilityIdentifier("map-sheet-close-spot")
                    }
                }
                .padding(.horizontal, WurdaSpace.s4)
                .padding(.bottom, WurdaSpace.s2)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { value in
                        sheetDragOffset = value.translation.height
                    }
                    .onEnded { value in
                        let threshold: CGFloat = 36
                        withAnimation(.easeOut(duration: 0.22)) {
                            if value.translation.height < -threshold {
                                browser.sheetExpanded = true
                            } else if value.translation.height > threshold {
                                browser.sheetExpanded = false
                                if browser.selectedSpotKey != nil {
                                    browser.clearSelectedSpot()
                                }
                            }
                            sheetDragOffset = 0
                        }
                    }
            )

            Divider().overlay(WurdaColor.border)

            if browser.sheetExpanded {
                ScrollViewReader { scrollProxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            if rows.isEmpty {
                                Text(WurdaMapCopy.findsInView(0))
                                    .font(WurdaTypography.body)
                                    .foregroundStyle(WurdaColor.textSecondary)
                                    .padding(WurdaSpace.s4)
                            } else {
                                ForEach(Array(rows.enumerated()), id: \.element.id) { idx, item in
                                    Button {
                                        browser.lastSheetScrollID = item.id
                                        KeyboardDismissal.dismiss()
                                        onSelectInscription?(item.id)
                                    } label: {
                                        inscriptionRow(item)
                                            .padding(.horizontal, WurdaSpace.s4)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .id(item.id)
                                    .accessibilityIdentifier("map-sheet-row-\(item.id)")

                                    if idx < rows.count - 1 {
                                        Divider().overlay(WurdaColor.border)
                                    }
                                }
                            }

                            if selectedSpot == nil && !browser.unmappedInscriptions.isEmpty {
                                missingFooterView
                                    .padding(.horizontal, WurdaSpace.s4)
                            }
                        }
                        .padding(.bottom, WurdaSpace.s4)
                    }
                    .onAppear {
                        if let lastID = browser.lastSheetScrollID,
                           rows.contains(where: { $0.id == lastID }) {
                            scrollProxy.scrollTo(lastID, anchor: .top)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: sheetHeight)
        .background(WurdaColor.bgCard)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(WurdaColor.border, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("map-bottom-sheet")
    }

    private var emptyStateView: some View {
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
                .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                .buttonStyle(.plain)
                .accessibilityIdentifier("inscriptions-turn-off-with-photo")
                .wurdaPointerHover()
            }

            if browser.hasAnyFilter {
                Button(WurdaMapCopy.clearAll) {
                    browser.clearAllFiltersAndSearch()
                }
                .font(WurdaTypography.small.weight(.semibold))
                .foregroundStyle(accent.accent)
                .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                .buttonStyle(.plain)
                .accessibilityIdentifier("inscriptions-empty-clear-all")
                .wurdaPointerHover()
            }
        }
        .padding(.vertical, WurdaSpace.s4)
    }

    private var missingFooterView: some View {
        let count = browser.unmappedInscriptions.count
        return VStack(alignment: .leading, spacing: 2) {
            Text(WurdaMapCopy.missingFromMap(count))
                .font(WurdaTypography.small)
                .foregroundStyle(WurdaColor.textMuted)
                .fixedSize(horizontal: false, vertical: true)

            Button(WurdaMapCopy.seeTheList) {
                browser.openUnmappedInList()
            }
            .font(WurdaTypography.small.weight(.semibold))
            .foregroundStyle(accent.accent)
            .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
            .buttonStyle(.plain)
            .accessibilityIdentifier("map-see-unmapped-list")
            .wurdaPointerHover()
        }
        .padding(.vertical, WurdaSpace.s3)
    }

    private var filterControls: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: WurdaSpace.s2) {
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
                        .padding(.horizontal, WurdaSpace.s3)
                        .frame(minHeight: 34)
                        .background(Capsule(style: .continuous).fill(accent.accent))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove \(word.displayLemma)")
                    .accessibilityIdentifier("inscriptions-word-filter-chip")
                    .wurdaPointerHover()
                }

                if hasMapSupport {
                    let count = browser.activePanelFacetCount
                    Button {
                        draftFilters = browser.filterState
                        showFiltersSheet = true
                    } label: {
                        Text(count > 0 ? "Filters (\(count))" : "Filters")
                            .font(WurdaTypography.small.weight(.semibold))
                            .foregroundStyle(count > 0 ? accent.onAccent : WurdaColor.textPrimary)
                            .padding(.horizontal, WurdaSpace.s3)
                            .frame(minHeight: 34)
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
                    .accessibilityIdentifier("inscriptions-filters-button")
                    .wurdaPointerHover()
                }

                ForEach(appState.config.inscriptionFilterChips) { chip in
                    let isSelected = browser.selectedChipKey == chip.key
                    Button {
                        browser.selectChip(chip.key)
                    } label: {
                        Text(chip.title)
                            .font(WurdaTypography.small.weight(.semibold))
                            .foregroundStyle(isSelected ? accent.onAccent : WurdaColor.textPrimary)
                            .padding(.horizontal, WurdaSpace.s3)
                            .frame(minHeight: 34)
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
                    .wurdaPointerHover()
                }

                if showsPhotoFilter {
                    let on = browser.isWithPhotoOn
                    Button {
                        browser.toggleWithPhoto()
                    } label: {
                        Text("With photo")
                            .font(WurdaTypography.small.weight(.semibold))
                            .foregroundStyle(on ? accent.onAccent : WurdaColor.textPrimary)
                            .padding(.horizontal, WurdaSpace.s3)
                            .frame(minHeight: 34)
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
                    .wurdaPointerHover()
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
                        HStack(spacing: 4) {
                            Text(browser.selectedCountry.map { AppFormatting.countryName($0) } ?? "Region")
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.semibold))
                        }
                        .font(WurdaTypography.small.weight(.semibold))
                        .foregroundStyle(browser.selectedCountry == nil ? WurdaColor.textPrimary : accent.accent)
                        .padding(.horizontal, WurdaSpace.s3)
                        .frame(minHeight: 34)
                        .background(Capsule(style: .continuous).fill(WurdaColor.bgCard))
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(browser.selectedCountry == nil ? WurdaColor.border : accent.accent, lineWidth: 1)
                        )
                    }
                    .accessibilityIdentifier("inscriptions-region-filter")
                    .wurdaPointerHover()
                }
            }
        }
    }

    private func inscriptionRow(_ item: InscriptionSummary) -> some View {
        let rowFontName = appState.config.inscriptionRunicFontName(runeVariant: item.runeVariant, fallback: defaultRunicFontName)
        return InscriptionListRowView(
            item: item,
            thumbnailURL: appState.inscriptionThumbnailURL(for: item.id),
            defaultKind: appState.defaultThumbnailKind(for: item.id),
            isPhotosIndexReady: appState.hasLoadedPhotos,
            hasPhoto: appState.hasBundledPhoto(for: item.id),
            runicFontName: rowFontName,
            thumbnailSize: isSidebarEmbedded ? 56 : 66,
            runesFontSize: WurdaFontMetrics.bodySize,
            isCompactSidebar: isSidebarEmbedded
        )
        .padding(.vertical, WurdaSpace.s3)
    }

    private func ensureMapLoaded() async {
        guard hasMapSupport else { return }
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
    }

    private func loadInscriptions() async {
        let packGen = appState.packGeneration
        if !loadGate.shouldLoad(for: packGen) {
            isLoading = false
            if hasMapSupport && browser.viewMode == .map {
                await ensureMapLoaded()
            }
            if let first = browser.filteredInscriptions.first ?? browser.allInscriptions.first {
                onDefaultInscription?(first.id)
            }
            return
        }
        if loadGate.shouldClearExistingContent(for: packGen) {
            loadGate.reset()
            isLoading = true
        } else if browser.allInscriptions.isEmpty {
            isLoading = true
        }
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
            browser.configure(
                inscriptions: loaded,
                packGeneration: packGen,
                facets: appState.mapFacets,
                photoIDs: appState.inscriptionIDsWithBundledPhoto,
                points: appState.mapGeometryAndPoints?.points,
                chips: appState.config.inscriptionFilterChips
            )
            loadGate.markLoaded(for: packGen)
            if hasMapSupport && browser.viewMode == .map {
                await ensureMapLoaded()
            }
            if let first = browser.filteredInscriptions.first ?? loaded.first {
                onDefaultInscription?(first.id)
            }
        } catch {
            guard !Task.isCancelled else { return }
            loadError = appState.engine == nil
                ? "Dictionary engine is unavailable."
                : "Could not load inscriptions."
            loadGate.markFailed(for: packGen)
        }
        isLoading = false
    }
}
#endif

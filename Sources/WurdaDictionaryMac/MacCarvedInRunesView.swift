#if os(macOS)
import SwiftUI
import Wurda
import WurdaDesign
import WurdaDesignUI
import WurdaDictionaryCore

public struct MacCarvedInRunesView: View {
    @Bindable var appState: AppState
    @Bindable var macModel: MacAppModel
    let metadata: LoadedPackMetadata
    let showsFeaturedWords: Bool

    @Environment(\.wurdaAccent) private var accent
    @State private var filteredInscriptions: [InscriptionSummary] = []
    @State private var scopeTotalCount = 0
    @State private var isLoading: Bool
    @State private var loadError: String?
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
        if hasCache {
            let scoped = InscriptionFilterHelper.scopedInscriptions(
                macModel.carvedAllInscriptions,
                selectedChipKey: macModel.carvedSelectedChipKey,
                config: appState.config
            )
            let filtered = InscriptionFilterHelper.filteredInscriptions(
                macModel.carvedAllInscriptions,
                query: macModel.carvedQuery,
                selectedChipKey: macModel.carvedSelectedChipKey,
                selectedCountry: macModel.carvedSelectedCountry,
                config: appState.config,
                withPhotoOnly: macModel.carvedWithPhotoOnly,
                photoIDs: appState.inscriptionIDsWithBundledPhoto
            )
            self._scopeTotalCount = State(initialValue: scoped.count)
            self._filteredInscriptions = State(initialValue: filtered)
        } else {
            self._scopeTotalCount = State(initialValue: 0)
            self._filteredInscriptions = State(initialValue: [])
        }
    }

    private var allInscriptions: [InscriptionSummary] {
        macModel.carvedAllInscriptions
    }

    private var availableCountries: [String] {
        macModel.carvedAvailableCountries
    }

    private var query: String {
        get { macModel.carvedQuery }
        nonmutating set { macModel.carvedQuery = newValue }
    }

    private var selectedChipKey: String? {
        get { macModel.carvedSelectedChipKey }
        nonmutating set { macModel.carvedSelectedChipKey = newValue }
    }

    private var selectedCountry: String? {
        get { macModel.carvedSelectedCountry }
        nonmutating set { macModel.carvedSelectedCountry = newValue }
    }

    private var withPhotoOnly: Bool {
        get { macModel.carvedWithPhotoOnly }
        nonmutating set { macModel.carvedWithPhotoOnly = newValue }
    }

    private var defaultRunicFontName: String? {
        let variant = RunicCatalogHelper.variant(
            for: RunicCatalogHelper.defaultPairingId(from: appState.catalog, config: appState.config),
            in: appState.catalog
        )
        return appState.config.customRunicFontName(forScriptId: variant?.scriptId)
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var showsPhotoFilter: Bool {
        appState.config.photosSubdirectory != nil || !appState.inscriptionIDsWithBundledPhoto.isEmpty
    }

    private var hasActiveFilter: Bool {
        if withPhotoOnly {
            return true
        }
        if let key = selectedChipKey,
           let chip = appState.config.inscriptionFilterChips.first(where: { $0.key == key }),
           let prefix = chip.corpusPrefix, !prefix.isEmpty {
            return true
        }
        return selectedCountry != nil
    }

    private var featuredWords: [WordIndex.Entry] {
        guard showsFeaturedWords else { return [] }
        let byID = appState.wordIndexByID
        return FeaturedContent.carvedInRunes(config: appState.config).compactMap { byID[$0.entryId] }
    }

    private func recomputeFilteredInscriptions() {
        let scoped = InscriptionFilterHelper.scopedInscriptions(
            allInscriptions,
            selectedChipKey: selectedChipKey,
            config: appState.config
        )
        scopeTotalCount = scoped.count
        filteredInscriptions = InscriptionFilterHelper.filteredInscriptions(
            allInscriptions,
            query: query,
            selectedChipKey: selectedChipKey,
            selectedCountry: selectedCountry,
            config: appState.config,
            withPhotoOnly: withPhotoOnly,
            photoIDs: appState.inscriptionIDsWithBundledPhoto
        )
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
        }
        .onChange(of: macModel.carvedQuery) { _, _ in recomputeFilteredInscriptions() }
        .onChange(of: macModel.carvedSelectedChipKey) { _, _ in recomputeFilteredInscriptions() }
        .onChange(of: macModel.carvedSelectedCountry) { _, _ in recomputeFilteredInscriptions() }
        .onChange(of: macModel.carvedWithPhotoOnly) { _, _ in recomputeFilteredInscriptions() }
        .onChange(of: appState.inscriptionIDsWithBundledPhoto) { _, _ in recomputeFilteredInscriptions() }
        .onChange(of: macModel.focusSearchNonce) { _, _ in
            isSearchFocused = true
        }
    }

    private var leftListColumn: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                FocusableSearchField(
                    text: $macModel.carvedQuery,
                    prompt: appState.config.macInscriptionsSearchPlaceholder,
                    isFocused: $isSearchFocused,
                    shortcutHint: "\u{2318}F"
                )
                .accessibilityIdentifier("mac-carved-search-field")

                if !appState.config.inscriptionFilterChips.isEmpty
                    || showsPhotoFilter
                    || (appState.config.showInscriptionCountryFilter && availableCountries.count > 1) {
                    filterControls
                }

                Text(InscriptionFilterHelper.countSummary(
                    shown: filteredInscriptions.count,
                    total: allInscriptions.isEmpty ? metadata.inscriptionCount : scopeTotalCount
                ))
                .font(WurdaTypography.small)
                .foregroundStyle(WurdaColor.textSecondary)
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
                    } else if filteredInscriptions.isEmpty {
                        VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                            Text(InscriptionFilterHelper.emptyStateMessage(
                                query: query,
                                hasActiveFilter: hasActiveFilter,
                                withPhotoOnly: withPhotoOnly
                            ))
                            .font(WurdaTypography.body)
                            .foregroundStyle(WurdaColor.textSecondary)

                            if withPhotoOnly {
                                Button("Turn off With photo") {
                                    withPhotoOnly = false
                                }
                                .font(WurdaTypography.small.weight(.semibold))
                                .foregroundStyle(accent.accent)
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("inscriptions-turn-off-with-photo")
                            }
                        }
                        .padding(WurdaSpace.s2)
                    } else {
                        ForEach(filteredInscriptions, id: \.id) { item in
                            inscriptionRow(item)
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
                        initialOffsetY: macModel.liveScrollOffset(for: "carved-list", fallback: macModel.carvedListScrollOffsetY),
                        isContentReady: !isLoading && !allInscriptions.isEmpty,
                        onOffsetChange: { _, y in
                            macModel.setLiveScrollOffset(y, for: "carved-list")
                        }
                    ),
                    localContentReady: !isLoading && !allInscriptions.isEmpty
                )
            }
        }
    }

    private var filterControls: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: WurdaSpace.s1) {
                ForEach(appState.config.inscriptionFilterChips) { chip in
                    let isSelected = selectedChipKey == chip.key
                    Button {
                        selectedChipKey = chip.key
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
                    Button {
                        withPhotoOnly.toggle()
                    } label: {
                        Text("With photo")
                            .font(WurdaTypography.small.weight(.semibold))
                            .foregroundStyle(withPhotoOnly ? accent.onAccent : WurdaColor.textPrimary)
                            .padding(.horizontal, WurdaSpace.s2 + 2)
                            .padding(.vertical, 4)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(withPhotoOnly ? accent.accent : WurdaColor.bgCard)
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .stroke(withPhotoOnly ? accent.accent : WurdaColor.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(withPhotoOnly ? [.isButton, .isSelected] : [.isButton])
                    .accessibilityValue(withPhotoOnly ? "On" : "Off")
                    .accessibilityIdentifier("inscriptions-with-photo-filter")
                }

                if appState.config.showInscriptionCountryFilter && availableCountries.count > 1 {
                    Menu {
                        Button("All regions") {
                            selectedCountry = nil
                        }
                        ForEach(availableCountries, id: \.self) { code in
                            Button(AppFormatting.countryName(code)) {
                                selectedCountry = code
                            }
                        }
                    } label: {
                        Text(selectedCountry.map { AppFormatting.countryName($0) } ?? "Region")
                            .font(WurdaTypography.small.weight(.semibold))
                            .foregroundStyle(selectedCountry == nil ? WurdaColor.textPrimary : accent.accent)
                            .padding(.horizontal, WurdaSpace.s2 + 2)
                            .padding(.vertical, 4)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(WurdaColor.bgCard)
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .stroke(selectedCountry == nil ? WurdaColor.border : accent.accent, lineWidth: 1)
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
                if isSelected {
                    RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                        .fill(WurdaColor.bgHover)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var detailPane: some View {
        switch macModel.carvedHistory.current {
        case .inscription(let id):
            InscriptionPageView(
                appState: appState,
                idOrSignum: id,
                maxWidth: 1060,
                onOpenWord: { next in
                    macModel.carvedHistory.open(.word(next))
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

    private func loadInscriptions() async {
        let packGen = appState.packGeneration
        if macModel.carvedLoadedPackGeneration == packGen && !macModel.carvedAllInscriptions.isEmpty {
            if filteredInscriptions.isEmpty && !macModel.carvedAllInscriptions.isEmpty {
                recomputeFilteredInscriptions()
            }
            isLoading = false
            return
        }
        isLoading = true
        loadError = nil
        if appState.config.photosSubdirectory != nil {
            Task { await appState.ensurePhotosLoaded() }
        }
        guard let engine = appState.engine else {
            loadError = "Dictionary engine is unavailable."
            isLoading = false
            return
        }
        do {
            let result = try await engine.inscriptions()
            guard !Task.isCancelled else { return }
            macModel.carvedAllInscriptions = result.inscriptions
            macModel.carvedAvailableCountries = InscriptionFilterHelper.availableCountries(in: result.inscriptions)
            macModel.carvedLoadedPackGeneration = packGen
            recomputeFilteredInscriptions()
            let hasFilterConfig = !appState.config.inscriptionFilterChips.isEmpty || appState.config.showInscriptionCountryFilter
            let pool = hasFilterConfig
                ? (filteredInscriptions.isEmpty ? result.inscriptions : filteredInscriptions)
                : result.inscriptions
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
            loadError = "Could not load inscriptions."
        }
        isLoading = false
    }
}
#endif

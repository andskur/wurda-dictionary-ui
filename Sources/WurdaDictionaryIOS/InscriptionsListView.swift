#if os(iOS)
import SwiftUI
import UIKit
import Wurda
import WurdaDesign
import WurdaDesignUI
import WurdaDictionaryCore

/// Root Inscriptions tab wrapper (with iPad split-view support).
public struct InscriptionsTabView: View {
    @Bindable var appState: AppState
    let metadata: LoadedPackMetadata

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var selectedID: String?
    @State private var detailPath: [DetailPushRoute] = []
    @State private var compactPath: [DetailPushRoute] = []

    public init(appState: AppState, metadata: LoadedPackMetadata) {
        self.appState = appState
        self.metadata = metadata
    }

    private var isRegularPad: Bool {
        UIDevice.current.userInterfaceIdiom == .pad && horizontalSizeClass == .regular
    }

    public var body: some View {
        Group {
            if isRegularPad {
                regularSplitBody
            } else {
                compactStackBody
            }
        }
    }

    private var regularSplitBody: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Inscriptions")
                    .font(WurdaTypography.title)
                    .foregroundStyle(WurdaColor.textPrimary)
                    .padding(.horizontal, WurdaSpace.s4)
                    .padding(.top, WurdaSpace.s3)
                    .padding(.bottom, WurdaSpace.s1)
                    .accessibilityAddTraits(.isHeader)

                InscriptionsListView(
                    appState: appState,
                    metadata: metadata,
                    selectedInscriptionID: selectedID,
                    isSidebarEmbedded: true,
                    onSelectInscription: { id in
                        selectedID = id
                        detailPath = []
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
            NavigationStack(path: $detailPath) {
                Group {
                    if let selectedID {
                        InscriptionDetailView(
                            appState: appState,
                            idOrSignum: selectedID,
                            isSplitDetailRoot: true,
                            onOpenWord: { next in detailPath.append(.word(next)) }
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
                            onOpenWord: { next in detailPath.append(.word(next)) }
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
        .navigationSplitViewStyle(.balanced)
        .background(WurdaColor.bgPage.ignoresSafeArea())
        .background(PadContainerBackground())
    }

    private var compactStackBody: some View {
        NavigationStack(path: $compactPath) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Inscriptions")
                    .font(WurdaTypography.title)
                    .foregroundStyle(WurdaColor.textPrimary)
                    .padding(.horizontal, WurdaSpace.s4)
                    .padding(.top, WurdaSpace.s3)
                    .frame(maxWidth: 700, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .accessibilityAddTraits(.isHeader)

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
                        onOpenWord: { next in compactPath.append(.word(next)) }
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

    @Environment(\.wurdaAccent) private var accent
    @State private var allInscriptions: [InscriptionSummary] = []
    @State private var filteredInscriptions: [InscriptionSummary] = []
    @State private var scopeTotalCount = 0
    @State private var availableCountries: [String] = []
    @State private var query = ""
    @State private var selectedChipKey: String?
    @State private var selectedCountry: String?
    @State private var withPhotoOnly = false
    @State private var loadGate = ScreenLoadGate<Int>()
    @State private var isLoading = true
    @State private var loadError: String?

    public init(
        appState: AppState,
        metadata: LoadedPackMetadata,
        selectedInscriptionID: String? = nil,
        isSidebarEmbedded: Bool = false,
        isTabRoot: Bool = false,
        onSelectInscription: ((String) -> Void)? = nil,
        onDefaultInscription: ((String) -> Void)? = nil
    ) {
        self.appState = appState
        self.metadata = metadata
        self.selectedInscriptionID = selectedInscriptionID
        self.isSidebarEmbedded = isSidebarEmbedded
        self.isTabRoot = isTabRoot
        self.onSelectInscription = onSelectInscription
        self.onDefaultInscription = onDefaultInscription
        self._selectedChipKey = State(initialValue: appState.config.inscriptionFilterChips.first?.key)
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
        ScrollView {
            VStack(alignment: .leading, spacing: WurdaSpace.s4) {
                SearchField(
                    text: $query,
                    prompt: appState.config.inscriptionsSearchPlaceholder,
                    onSubmit: {
                        KeyboardDismissal.dismiss()
                    }
                )
                .submitLabel(.search)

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

                if isLoading {
                    ProgressView("Loading inscriptions...")
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, WurdaSpace.s6)
                } else if let loadError {
                    Text(loadError)
                        .font(WurdaTypography.body)
                        .foregroundStyle(accent.accent)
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
                            .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("inscriptions-turn-off-with-photo")
                            .wurdaPointerHover()
                        }
                    }
                    .padding(.vertical, WurdaSpace.s4)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(filteredInscriptions.enumerated()), id: \.element.id) { idx, item in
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
                                    .wurdaPointerHover()
                                } else {
                                    NavigationLink(value: InscriptionRoute(idOrSignum: item.id)) {
                                        inscriptionRow(item)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            if idx < filteredInscriptions.count - 1 && !isSidebarEmbedded {
                                Divider().overlay(WurdaColor.border)
                            }
                        }
                    }
                }

                Text(appState.config.inscriptionsCredit)
                    .font(WurdaTypography.small)
                    .foregroundStyle(WurdaColor.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, WurdaSpace.s2)
            }
            .padding(.horizontal, isSidebarEmbedded ? WurdaSpace.s3 : WurdaSpace.s4)
            .padding(.vertical, WurdaSpace.s3)
            .frame(maxWidth: isSidebarEmbedded ? .infinity : 700, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(WurdaColor.bgPage)
        .scrollDismissesKeyboard(.immediately)
        .dismissKeyboardOnBackgroundTap()
        .navigationTitle(isSidebarEmbedded || isTabRoot ? "" : "Inscriptions")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadInscriptions()
        }
        .onChange(of: query) { _, _ in recomputeFilteredInscriptions() }
        .onChange(of: selectedChipKey) { _, _ in recomputeFilteredInscriptions() }
        .onChange(of: selectedCountry) { _, _ in recomputeFilteredInscriptions() }
        .onChange(of: withPhotoOnly) { _, _ in recomputeFilteredInscriptions() }
        .onChange(of: appState.inscriptionIDsWithBundledPhoto) { _, _ in recomputeFilteredInscriptions() }
        .onDisappear {
            KeyboardDismissal.dismiss()
        }
    }

    private var filterControls: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: WurdaSpace.s2) {
                ForEach(appState.config.inscriptionFilterChips) { chip in
                    let isSelected = selectedChipKey == chip.key
                    Button {
                        selectedChipKey = chip.key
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
                    Button {
                        withPhotoOnly.toggle()
                    } label: {
                        Text("With photo")
                            .font(WurdaTypography.small.weight(.semibold))
                            .foregroundStyle(withPhotoOnly ? accent.onAccent : WurdaColor.textPrimary)
                            .padding(.horizontal, WurdaSpace.s3)
                            .frame(minHeight: 34)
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
                    .wurdaPointerHover()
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
                        HStack(spacing: 4) {
                            Text(selectedCountry.map { AppFormatting.countryName($0) } ?? "Region")
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.semibold))
                        }
                        .font(WurdaTypography.small.weight(.semibold))
                        .foregroundStyle(selectedCountry == nil ? WurdaColor.textPrimary : accent.accent)
                        .padding(.horizontal, WurdaSpace.s3)
                        .frame(minHeight: 34)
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
            thumbnailSize: 66,
            runesFontSize: WurdaFontMetrics.bodySize,
            isCompactSidebar: false
        )
        .padding(.vertical, WurdaSpace.s3)
    }

    private func loadInscriptions() async {
        let packGen = appState.packGeneration
        if !loadGate.shouldLoad(for: packGen) {
            isLoading = false
            if let first = filteredInscriptions.first ?? allInscriptions.first {
                onDefaultInscription?(first.id)
            }
            return
        }
        if loadGate.shouldClearExistingContent(for: packGen) {
            loadGate.reset()
            allInscriptions = []
            filteredInscriptions = []
            availableCountries = []
            scopeTotalCount = 0
            isLoading = true
        } else if allInscriptions.isEmpty {
            isLoading = true
        }
        loadError = nil
        if appState.config.photosSubdirectory != nil {
            Task { await appState.ensurePhotosLoaded() }
        }
        guard let engine = appState.engine else {
            loadError = "Dictionary engine is unavailable."
            loadGate.markFailed(for: packGen)
            isLoading = false
            return
        }
        do {
            let result = try await engine.inscriptions()
            guard !Task.isCancelled else { return }
            allInscriptions = result.inscriptions
            availableCountries = InscriptionFilterHelper.availableCountries(in: result.inscriptions)
            recomputeFilteredInscriptions()
            loadGate.markLoaded(for: packGen)
            if let first = filteredInscriptions.first ?? result.inscriptions.first {
                onDefaultInscription?(first.id)
            }
        } catch {
            guard !Task.isCancelled else { return }
            loadError = "Could not load inscriptions."
            loadGate.markFailed(for: packGen)
        }
        isLoading = false
    }
}
#endif

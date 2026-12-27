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
    @State private var query = ""
    @State private var selectedChipKey: String?
    @State private var selectedCountry: String?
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

    private var availableCountries: [String] {
        var codes = Set<String>()
        for item in allInscriptions {
            if let country = item.findPlace.country, !country.isEmpty {
                codes.insert(country)
            }
        }
        return codes.sorted { AppFormatting.countryName($0) < AppFormatting.countryName($1) }
    }

    private var activeCorpusPrefix: String? {
        guard let key = selectedChipKey else { return nil }
        return appState.config.inscriptionFilterChips.first(where: { $0.key == key })?.corpusPrefix
    }

    private var filteredInscriptions: [InscriptionSummary] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let prefix = activeCorpusPrefix
        return allInscriptions.filter { item in
            if let prefix, !prefix.isEmpty, !item.signum.hasPrefix(prefix) {
                return false
            }
            if let country = selectedCountry, item.findPlace.country != country {
                return false
            }
            guard !trimmed.isEmpty else { return true }
            if item.signum.lowercased().contains(trimmed) { return true }
            if item.transliteration.lowercased().contains(trimmed) { return true }
            if AppFormatting.cleanRundataText(item.transliteration).lowercased().contains(trimmed) { return true }
            if let obj = item.objectTypeEn?.lowercased(), obj.contains(trimmed) { return true }
            if let place = item.findPlace.place?.lowercased(), place.contains(trimmed) { return true }
            if let parish = item.findPlace.parish?.lowercased(), parish.contains(trimmed) { return true }
            if let district = item.findPlace.district?.lowercased(), district.contains(trimmed) { return true }
            if let country = item.findPlace.country, AppFormatting.countryName(country).lowercased().contains(trimmed) {
                return true
            }
            if let runes = item.runes, runes.contains(trimmed) { return true }
            return false
        }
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

                if !appState.config.inscriptionFilterChips.isEmpty || (appState.config.showInscriptionCountryFilter && availableCountries.count > 1) {
                    filterControls
                }

                Text("\(AppFormatting.formatCount(filteredInscriptions.count)) of \(AppFormatting.formatCount(allInscriptions.isEmpty ? metadata.inscriptionCount : allInscriptions.count)) inscriptions")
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
                    Text("No inscriptions matched \u{201C}\(query.trimmingCharacters(in: .whitespacesAndNewlines))\u{201D}.")
                        .font(WurdaTypography.body)
                        .foregroundStyle(WurdaColor.textSecondary)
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

                if appState.config.showInscriptionCountryFilter && availableCountries.count > 1 {
                    Menu {
                        Button("All countries") {
                            selectedCountry = nil
                        }
                        ForEach(availableCountries, id: \.self) { code in
                            Button(AppFormatting.countryName(code)) {
                                selectedCountry = code
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(selectedCountry.map { AppFormatting.countryName($0) } ?? "Country")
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
                    .wurdaPointerHover()
                }
            }
        }
    }

    private func inscriptionRow(_ item: InscriptionSummary) -> some View {
        let title = item.findPlace.place.flatMap { place in
            if let obj = item.objectTypeEn {
                return "\(place) \(obj)"
            }
            return place
        } ?? item.objectTypeEn ?? item.signum
        let place = AppFormatting.formatSummaryFindPlace(signum: item.signum, findPlace: item.findPlace)
        let dating = AppFormatting.formatDatingEn(item.dating.text)
        let meta = [item.signum, place.isEmpty ? nil : place, dating.isEmpty ? nil : dating]
            .compactMap { $0 }
            .joined(separator: " \u{00B7} ")

        let showIncompleteNotice = appState.config.checkInscriptionRuneCompleteness
            && !InscriptionRuneCompleteness.isComplete(transliteration: item.transliteration, runes: item.runes)

        return VStack(alignment: .leading, spacing: WurdaSpace.s1) {
            HStack(alignment: .firstTextBaseline, spacing: WurdaSpace.s2) {
                Text(title)
                    .font(WurdaTypography.bodySemibold)
                    .foregroundStyle(WurdaColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: WurdaSpace.s2)
                LabelPill(.attested)
            }

            if showIncompleteNotice {
                if !item.transliteration.isEmpty {
                    Text(AppFormatting.cleanRundataText(item.transliteration))
                        .font(WurdaTypography.body)
                        .foregroundStyle(WurdaColor.textPrimary)
                        .lineLimit(2)
                }
                Text(InscriptionRuneCompleteness.incompleteNotice)
                    .font(WurdaTypography.small)
                    .foregroundStyle(WurdaColor.textSecondary)
            } else if let runes = item.runes, !runes.isEmpty {
                Text(runes)
                    .wurdaRunicFont(baseSize: WurdaFontMetrics.bodySize, relativeTo: .body)
                    .foregroundStyle(WurdaColor.textPrimary)
                    .lineLimit(2)
            } else if !item.transliteration.isEmpty {
                Text(AppFormatting.cleanRundataText(item.transliteration))
                    .font(WurdaTypography.body)
                    .foregroundStyle(WurdaColor.textPrimary)
                    .lineLimit(2)
            }

            Text(meta)
                .font(WurdaTypography.small)
                .foregroundStyle(WurdaColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
        .padding(.vertical, WurdaSpace.s3)
    }

    private func loadInscriptions() async {
        isLoading = true
        loadError = nil
        guard let engine = appState.engine else {
            loadError = "Dictionary engine is unavailable."
            isLoading = false
            return
        }
        do {
            let result = try await engine.inscriptions()
            allInscriptions = result.inscriptions
            if let first = result.inscriptions.first {
                onDefaultInscription?(first.id)
            }
        } catch {
            loadError = "Could not load inscriptions."
        }
        isLoading = false
    }
}
#endif

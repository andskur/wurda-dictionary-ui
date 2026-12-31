#if os(macOS)
import SwiftUI
import Wurda
import WurdaDesign
import WurdaDesignUI
import WurdaDictionaryCore

public struct MacWordsSectionView: View {
    @Bindable var appState: AppState
    @Bindable var macModel: MacAppModel

    @Environment(\.wurdaAccent) private var accent
    @State private var searchHits: [SearchHit] = []
    @State private var isSearching = false
    @State private var searchError: String?
    @State private var searchTask: Task<Void, Never>?
    @FocusState private var isSearchFocused: Bool

    @State private var cachedSections: [WordIndexBrowsing.LetterSection] = []
    @State private var activeLetter: String = "a"
    @State private var jumpRequest: MacWordsJumpRequest?
    @State private var jumpNonce = 0
    @State private var keyboardFocusedEntryID: String?
    @State private var revealRequest: MacWordsRevealRequest?
    @State private var revealNonce = 0
    @State private var listPickedEntryID: String?

    public init(appState: AppState, macModel: MacAppModel) {
        self.appState = appState
        self.macModel = macModel
    }

    private var selectedFilter: WordIndexBrowsing.KindFilter {
        get { macModel.wordsFilter }
        nonmutating set { macModel.wordsFilter = newValue }
    }

    private var availableFilters: [WordIndexBrowsing.KindFilter] {
        WordIndexBrowsing.KindFilter.availableFilters(includeCarved: appState.config.showCarvedFilter)
    }

    private var trimmedQuery: String {
        macModel.wordsQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var splitSearchResult: DictionarySearchHelper.SplitResult {
        DictionarySearchHelper.splitSearchHits(searchHits, config: appState.config)
    }

    private var filteredCount: Int {
        cachedSections.reduce(0) { $0 + $1.entries.count }
    }

    private var defaultWordOfTheDayID: String? {
        guard let index = appState.wordIndex else { return nil }
        return FeaturedContent.pickWordOfTheDay(from: index, config: appState.config)?.id ?? index.entries.first?.id
    }

    private var activeWordID: String? {
        if case .word(let id) = macModel.wordsHistory.current {
            return id
        }
        return nil
    }

    private var orderedVisibleIDs: [String] {
        if !trimmedQuery.isEmpty {
            return splitSearchResult.orderedEntryIDs
        }
        return cachedSections.flatMap { $0.entries.map(\.id) }
    }

    public var body: some View {
        HSplitView {
            listColumn
                .frame(minWidth: 270, idealWidth: 320, maxWidth: 420)
                .frame(maxHeight: .infinity)
                .background(WurdaColor.bgPage)

            detailPane
                .environment(\.macScrollRestoration, macModel.scrollRestorationContext(forSection: .words))
                .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
                .background(WurdaColor.bgPage)
        }
        .onAppear {
            rebuildSectionsIfNeeded(force: cachedSections.isEmpty)
            if let fallback = defaultWordOfTheDayID {
                macModel.wordsHistory.seedIfEmpty(.word(fallback))
            }
            if !trimmedQuery.isEmpty && searchHits.isEmpty {
                triggerSearch(immediate: true)
            }
            if macModel.pendingFocusSearch {
                macModel.pendingFocusSearch = false
                isSearchFocused = true
            }
            revealActiveWordInListIfExternal()
        }
        .onChange(of: macModel.wordsFilter) { _, _ in
            rebuildSectionsIfNeeded(force: true)
        }
        .onChange(of: appState.wordIndex?.count) { _, _ in
            rebuildSectionsIfNeeded(force: true)
            revealActiveWordInListIfExternal()
        }
        .onChange(of: activeWordID) { _, _ in
            revealActiveWordInListIfExternal()
        }
        .onChange(of: cachedSections.count) { _, _ in
            revealActiveWordInListIfExternal()
        }
        .onChange(of: macModel.wordsQuery) { _, _ in
            keyboardFocusedEntryID = nil
            triggerSearch()
        }
        .onChange(of: macModel.focusSearchNonce) { _, _ in
            macModel.pendingFocusSearch = false
            isSearchFocused = true
        }
    }

    private var listColumn: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                FocusableSearchField(
                    text: $macModel.wordsQuery,
                    prompt: appState.config.macWordsSearchPlaceholder,
                    isFocused: $isSearchFocused,
                    shortcutHint: "\u{2318}F",
                    onSubmit: {
                        triggerSearch(immediate: true)
                    }
                )
                .accessibilityIdentifier("mac-words-search-field")
                .onKeyPress(.downArrow) {
                    moveFocus(delta: 1)
                    return .handled
                }

                if trimmedQuery.isEmpty {
                    HStack(spacing: WurdaSpace.s2) {
                        Picker("Kind", selection: $macModel.wordsFilter) {
                            ForEach(availableFilters) { filter in
                                Text(filter.rawValue).tag(filter)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .accessibilityIdentifier("mac-words-kind-filter")

                        if selectedFilter != .all {
                            Text(AppFormatting.formatCount(filteredCount))
                                .font(WurdaTypography.small)
                                .foregroundStyle(WurdaColor.textMuted)
                        }
                        Spacer()
                    }
                }
            }
            .padding(.horizontal, WurdaSpace.s3)
            .padding(.top, WurdaSpace.s3)
            .padding(.bottom, WurdaSpace.s2)
            .background(WurdaColor.bgPage)
            .overlay(alignment: .bottom) {
                Divider().overlay(WurdaColor.border)
            }

            if trimmedQuery.isEmpty {
                HStack(spacing: 0) {
                    MacWordsTableView(
                        sections: cachedSections,
                        filterKey: selectedFilter.rawValue,
                        jumpRequest: jumpRequest,
                        selectedEntryID: activeWordID,
                        keyboardFocusedEntryID: keyboardFocusedEntryID,
                        revealEntryRequest: revealRequest,
                        badgeMode: appState.config.wordRowBadgeMode,
                        accent: accent,
                        onVisibleLetterChange: { letter in
                            if activeLetter != letter {
                                activeLetter = letter
                            }
                        },
                        onSelectEntry: { entry in
                            listPickedEntryID = entry.id
                            openWord(entry.id)
                        },
                        onMoveFocus: { delta in
                            moveFocus(delta: delta)
                        },
                        onOpenFocused: {
                            openFocusedWord()
                        }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if cachedSections.count > 1 {
                        MacAlphabetRailView(
                            sections: cachedSections,
                            activeLetter: activeLetter,
                            onJump: { letter in
                                jumpTo(letter)
                            }
                        )
                        .frame(width: 24)
                        .frame(maxHeight: .infinity)
                        .background(WurdaColor.bgPage)
                    }
                }
            } else {
                searchResultsList
            }
        }
    }

    private var searchResultsList: some View {
        let split = splitSearchResult
        let lookup = appState.wordIndexByID
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                    if isSearching && searchHits.isEmpty {
                        HStack(spacing: WurdaSpace.s2) {
                            ProgressView()
                                .controlSize(.small)
                            Text("Searching...")
                                .font(WurdaTypography.small)
                                .foregroundStyle(WurdaColor.textSecondary)
                        }
                        .padding(.vertical, WurdaSpace.s4)
                    } else if let searchError {
                        Text(searchError)
                            .font(WurdaTypography.body)
                            .foregroundStyle(accent.accent)
                            .padding(.vertical, WurdaSpace.s2)
                    } else if searchHits.isEmpty {
                        VStack(alignment: .leading, spacing: WurdaSpace.s1) {
                            Text("No words matched \u{201C}\(trimmedQuery)\u{201D}.")
                                .font(WurdaTypography.body)
                                .foregroundStyle(WurdaColor.textPrimary)
                            Text("Try an English meaning, a \(appState.config.languageName) word, or an inflected form.")
                                .font(WurdaTypography.small)
                                .foregroundStyle(WurdaColor.textSecondary)
                        }
                        .padding(.vertical, WurdaSpace.s3)
                    } else {
                        ForEach(split.primaryHits, id: \.entryId) { hit in
                            searchHitButton(hit, isCarved: lookup[hit.entryId]?.carved ?? false)
                                .id(hit.entryId)
                        }

                        ForEach(split.secondarySections, id: \.code) { section in
                            Text(section.title)
                                .wurdaSectionHeadingStyle()
                                .padding(.top, WurdaSpace.s2)
                                .padding(.horizontal, WurdaSpace.s2)

                            ForEach(section.hits, id: \.entryId) { hit in
                                searchHitButton(hit, isCarved: lookup[hit.entryId]?.carved ?? false)
                                    .id(hit.entryId)
                            }
                        }

                        if !split.typoHits.isEmpty {
                            Text("Also spelled like \u{201C}\(trimmedQuery)\u{201D}")
                                .font(WurdaTypography.small)
                                .foregroundStyle(WurdaColor.textMuted)
                                .padding(.top, WurdaSpace.s2)
                                .padding(.horizontal, WurdaSpace.s2)

                            ForEach(split.typoHits, id: \.entryId) { hit in
                                searchHitButton(hit, isCarved: lookup[hit.entryId]?.carved ?? false)
                                    .id(hit.entryId)
                            }
                        }
                    }
                }
                .padding(.horizontal, WurdaSpace.s2)
                .padding(.vertical, WurdaSpace.s2)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .focusable()
            .onKeyPress(.downArrow) {
                moveFocus(delta: 1)
                return .handled
            }
            .onKeyPress(.upArrow) {
                moveFocus(delta: -1)
                return .handled
            }
            .onKeyPress(.return) {
                openFocusedWord()
                return .handled
            }
            .onChange(of: keyboardFocusedEntryID) { _, next in
                if let next {
                    proxy.scrollTo(next, anchor: .center)
                }
            }
        }
    }

    private func searchHitButton(_ hit: SearchHit, isCarved: Bool) -> some View {
        let isSelected = activeWordID == hit.entryId
        let isFocused = keyboardFocusedEntryID == hit.entryId && !isSelected
        let lemma = AppFormatting.displayLemma(hit.lemma, label: hit.label)
        let gloss = hit.glossPreview
        let partOfSpeech = AppFormatting.humanClassLine(pos: hit.pos, gender: hit.gender, wordClass: hit.class, config: appState.config)
        let status = AppFormatting.attestationStatus(for: hit.label)
        let matchNote: String? = (appState.config.showHeadwordVariantMatchNote && hit.matched.kind == .headwordVariant)
            ? AppFormatting.searchMatchLabel(hit.matched)
            : nil

        return Button {
            openWord(hit.entryId)
        } label: {
            Group {
                switch appState.config.wordRowBadgeMode {
                case .attestationStatus:
                    VStack(alignment: .leading, spacing: 2) {
                        ResultRow(lemma: lemma, gloss: gloss, partOfSpeech: partOfSpeech, status: status)
                        if let matchNote, !matchNote.isEmpty {
                            Text(matchNote)
                                .font(WurdaTypography.label)
                                .foregroundStyle(WurdaColor.textMuted)
                        }
                    }
                case .carvedOnly:
                    HStack(alignment: .top, spacing: WurdaSpace.s2) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(WurdaTypography.lemmaDisplayString(lemma))
                                .font(WurdaTypography.lemmaList)
                                .foregroundStyle(WurdaColor.textPrimary)
                            Text(gloss)
                                .font(WurdaTypography.body)
                                .foregroundStyle(WurdaColor.textPrimary)
                            Text(partOfSpeech)
                                .font(WurdaTypography.small)
                                .foregroundStyle(WurdaColor.textMuted)
                            if let matchNote, !matchNote.isEmpty {
                                Text(matchNote)
                                    .font(WurdaTypography.label)
                                    .foregroundStyle(WurdaColor.textMuted)
                            }
                        }
                        Spacer(minLength: WurdaSpace.s2)
                        if isCarved {
                            Text("carved")
                                .font(WurdaTypography.label)
                                .foregroundStyle(WurdaColor.labelAttestedFg)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule(style: .continuous).fill(WurdaColor.labelAttestedBg))
                        }
                    }
                    .padding(.vertical, WurdaSpace.s2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, WurdaSpace.s2)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                        .fill(WurdaColor.bgHover)
                }
            }
            .overlay {
                if isFocused {
                    RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                        .stroke(accent.focus, lineWidth: 1.5)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var detailPane: some View {
        switch macModel.wordsHistory.current {
        case .word(let id):
            WordPageView(
                appState: appState,
                entryIDOrLemma: id,
                allowTwoColumns: true,
                onOpenWord: { next in
                    macModel.wordsHistory.open(.word(next))
                },
                onOpenInscription: { next in
                    macModel.wordsHistory.open(.inscription(next))
                },
                onOpenDescendants: { desc in
                    macModel.wordsHistory.open(.descendants(desc))
                },
                onLoadedDetail: { detail in
                    macModel.updateLoadedWord(detail)
                }
            )
        case .inscription(let id):
            InscriptionPageView(
                appState: appState,
                idOrSignum: id,
                maxWidth: 920,
                onOpenWord: { next in
                    macModel.wordsHistory.open(.word(next))
                },
                onOpenInscription: { next in
                    macModel.wordsHistory.open(.inscription(next))
                },
                onLoadedInscription: { title, runes in
                    macModel.updateLoadedInscription(title: title, runes: runes)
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
            ProgressView("Opening dictionary...")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func openWord(_ id: String) {
        keyboardFocusedEntryID = id
        macModel.wordsHistory.open(.word(id))
    }

    private func moveFocus(delta: Int) {
        let ordered = orderedVisibleIDs
        let anchor = keyboardFocusedEntryID ?? activeWordID
        guard let next = WordsKeyboardNavigator.nextID(current: anchor, in: ordered, delta: delta) else {
            return
        }
        isSearchFocused = false
        keyboardFocusedEntryID = next
        if trimmedQuery.isEmpty {
            revealNonce += 1
            revealRequest = MacWordsRevealRequest(entryID: next, nonce: revealNonce)
        }
    }

    private func openFocusedWord() {
        if let focused = keyboardFocusedEntryID {
            listPickedEntryID = focused
            openWord(focused)
        }
    }

    private func revealActiveWordInListIfExternal() {
        guard let id = activeWordID, trimmedQuery.isEmpty, !cachedSections.isEmpty else {
            return
        }
        if listPickedEntryID == id {
            listPickedEntryID = nil
            return
        }
        listPickedEntryID = nil
        keyboardFocusedEntryID = id
        revealNonce += 1
        revealRequest = MacWordsRevealRequest(entryID: id, nonce: revealNonce, centered: true)
    }

    private func rebuildSectionsIfNeeded(force: Bool) {
        guard force else { return }
        let entries = appState.wordIndex?.entries ?? []
        let rebuilt = WordIndexBrowsing.sections(
            from: entries,
            filter: selectedFilter,
            alphabet: appState.config.alphabetConfig
        )
        cachedSections = rebuilt
        if let first = rebuilt.first?.letter {
            activeLetter = first
        }
    }

    private func jumpTo(_ letter: String) {
        jumpNonce += 1
        activeLetter = letter
        jumpRequest = MacWordsJumpRequest(letter: letter, nonce: jumpNonce)
    }

    private func triggerSearch(immediate: Bool = false) {
        searchTask?.cancel()
        let currentQuery = trimmedQuery
        guard !currentQuery.isEmpty else {
            searchHits = []
            searchError = nil
            isSearching = false
            return
        }
        guard let engine = appState.engine else { return }
        let primaryLanguage = appState.config.languageCode
        let secondaryLanguages = appState.config.secondaryLanguageCodes

        isSearching = true
        searchError = nil
        searchTask = Task {
            if !immediate {
                try? await Task.sleep(for: .milliseconds(120))
            }
            guard !Task.isCancelled else { return }
            do {
                if secondaryLanguages.isEmpty {
                    let res = try await engine.search(SearchRequest(
                        query: currentQuery,
                        language: primaryLanguage,
                        mode: .auto,
                        limit: 40,
                        typos: true,
                        attestedOnly: false
                    ))
                    guard !Task.isCancelled else { return }
                    searchHits = res.hits
                } else {
                    var batches: [[SearchHit]] = []
                    let primaryRes = try await engine.search(SearchRequest(
                        query: currentQuery,
                        language: primaryLanguage,
                        mode: .auto,
                        limit: 40,
                        typos: true,
                        attestedOnly: false
                    ))
                    batches.append(primaryRes.hits)
                    for secondaryCode in secondaryLanguages {
                        if let secRes = try? await engine.search(SearchRequest(
                            query: currentQuery,
                            language: secondaryCode,
                            mode: .auto,
                            limit: 20,
                            typos: true,
                            attestedOnly: false
                        )) {
                            batches.append(secRes.hits)
                        }
                    }
                    guard !Task.isCancelled else { return }
                    searchHits = DictionarySearchHelper.mergeHits(batches)
                }
                isSearching = false
            } catch {
                guard !Task.isCancelled else { return }
                searchError = "Could not search right now."
                isSearching = false
            }
        }
    }
}
#endif

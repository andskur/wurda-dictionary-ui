#if os(iOS)
import SwiftUI
import UIKit
import Wurda
import WurdaDesign
import WurdaDesignUI
import WurdaDictionaryCore

public struct VerseTabView: View {
    public typealias Mode = VerseContentView.Mode

    @Bindable var appState: AppState

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        NavigationStack {
            VerseContentView(appState: appState, showsHeaderTitle: true)
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: WordRoute.self) { route in
                    WordDetailView(appState: appState, entryIDOrLemma: route.idOrLemma)
                }
                .navigationDestination(for: InscriptionRoute.self) { route in
                    InscriptionDetailView(appState: appState, idOrSignum: route.idOrSignum)
                }
                .navigationDestination(for: DescendantsRoute.self) { route in
                    DescendantsDetailView(
                        appState: appState,
                        entryID: route.entryID,
                        lemma: route.lemma,
                        gloss: route.gloss,
                        attested: route.attested
                    )
                }
        }
    }
}

/// Stack-less Verse screen embedded inside `VerseTabView` or pushed from `MoreTabView`.
public struct VerseContentView: View {
    public enum Mode: String, CaseIterable, Identifiable, Sendable {
        case alliterate = "Alliterate"
        case rhyme = "Rhyme"

        public var id: String { rawValue }
    }

    @Bindable var appState: AppState
    let showsHeaderTitle: Bool

    @Environment(\.wurdaAccent) private var accent
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    private struct VerseLookupKey: Equatable, Sendable {
        let query: String
        let mode: Mode
        let languageCode: String
        let packGeneration: Int
    }

    @State private var mode: Mode = .rhyme
    @State private var query: String
    @State private var alliterateResult: AlliterateResult?
    @State private var rhymeResult: RhymeResult?
    @State private var errorMessage: String?
    @State private var lookupGate = ScreenLoadGate<VerseLookupKey>()
    @State private var isLoading = false
    @State private var workTask: Task<Void, Never>?

    public init(appState: AppState, showsHeaderTitle: Bool = false) {
        self.appState = appState
        self.showsHeaderTitle = showsHeaderTitle
        self._query = State(initialValue: appState.config.verseExample)
    }

    private var isRegularPad: Bool {
        UIDevice.current.userInterfaceIdiom == .pad && horizontalSizeClass == .regular
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var examples: [String] {
        appState.config.verseEasyToRhymeLemmas
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: WurdaSpace.s4) {
                if showsHeaderTitle {
                    Text("Verse")
                        .font(WurdaTypography.title)
                        .foregroundStyle(WurdaColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                }

                Picker("Verse mode", selection: $mode) {
                    ForEach(Mode.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)

                SearchField(
                    text: $query,
                    prompt: "Enter a \(appState.config.languageName) word",
                    onSubmit: {
                        KeyboardDismissal.dismiss()
                        runLookup(immediate: true)
                    }
                )
                .submitLabel(.search)

                if trimmedQuery.isEmpty {
                    if !examples.isEmpty {
                        exampleChips
                    }
                } else if isLoading {
                    ProgressView("Searching...")
                        .padding(.vertical, WurdaSpace.s3)
                } else if let errorMessage {
                    Text(errorMessage)
                        .font(WurdaTypography.body)
                        .foregroundStyle(accent.accent)
                } else {
                    resultsContent
                }
            }
            .padding(.horizontal, WurdaSpace.s4)
            .padding(.top, WurdaSpace.s3)
            .padding(.bottom, WurdaSpace.s6)
            .frame(maxWidth: isRegularPad ? 840 : 700, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(WurdaColor.bgPage.ignoresSafeArea())
        .scrollDismissesKeyboard(.immediately)
        .dismissKeyboardOnBackgroundTap()
        .navigationTitle(showsHeaderTitle ? "" : "Verse")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { runLookup() }
        .onChange(of: query) { _, _ in runLookup() }
        .onChange(of: mode) { _, _ in
            KeyboardDismissal.dismiss()
            runLookup()
        }
        .onDisappear {
            KeyboardDismissal.dismiss()
        }
    }

    private var exampleChips: some View {
        VStack(alignment: .leading, spacing: WurdaSpace.s2) {
            Text("Try a word")
                .wurdaSectionHeadingStyle()
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: WurdaSpace.s2)], spacing: WurdaSpace.s2) {
                ForEach(examples, id: \.self) { word in
                    Button {
                        KeyboardDismissal.dismiss()
                        query = word
                    } label: {
                        Text(WurdaTypography.lemmaDisplayString(word))
                            .font(WurdaTypography.lemmaForm)
                            .foregroundStyle(WurdaColor.textPrimary)
                            .frame(maxWidth: .infinity, minHeight: WurdaLayout.minTouchTarget)
                            .background(RoundedRectangle(cornerRadius: WurdaRadius.control).fill(WurdaColor.bgCard))
                            .overlay(RoundedRectangle(cornerRadius: WurdaRadius.control).stroke(WurdaColor.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .wurdaPointerHover()
                }
            }
        }
    }

    @ViewBuilder
    private var resultsContent: some View {
        switch mode {
        case .alliterate:
            if let res = alliterateResult {
                let staveLabel = res.stave.kind == .vowel ? "a vowel" : res.stave.value
                let hidden = res.sameRootHidden > 0 ? ", plus \(res.sameRootHidden) from the same root" : ""
                Text("Alliterates on \(staveLabel). \(AppFormatting.formatCount(res.total)) words\(hidden).")
                    .font(WurdaTypography.small)
                    .foregroundStyle(WurdaColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                hitList(res.hits)
            }
        case .rhyme:
            if let res = rhymeResult {
                let hidden = res.sameRootHidden > 0 ? ", plus \(res.sameRootHidden) from the same root" : ""
                Text("Rhymes on -\(res.rime.nucleus)\(res.rime.coda)-. \(AppFormatting.formatCount(res.total)) words\(hidden).")
                    .font(WurdaTypography.small)
                    .foregroundStyle(WurdaColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                hitList(res.hits)
            }
        }
    }

    private func hitList(_ hits: [ProsodyHit]) -> some View {
        let indexByID = appState.wordIndexByID
        return VStack(spacing: 0) {
            ForEach(Array(hits.enumerated()), id: \.element.entryId) { idx, hit in
                NavigationLink(value: WordRoute(idOrLemma: hit.entryId)) {
                    DictionaryResultRow(
                        lemma: AppFormatting.displayLemma(hit.lemma, label: hit.label),
                        gloss: hit.glossPreview,
                        partOfSpeech: AppFormatting.humanClassLine(pos: hit.pos, gender: hit.gender, wordClass: hit.class, config: appState.config),
                        status: AppFormatting.attestationStatus(for: hit.label),
                        badgeMode: appState.config.wordRowBadgeMode,
                        isCarved: indexByID[hit.entryId]?.carved ?? false
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .wurdaPointerHover()
                if idx < hits.count - 1 {
                    Divider().overlay(WurdaColor.border)
                }
            }
        }
    }

    private func runLookup(immediate: Bool = false) {
        let word = trimmedQuery
        guard !word.isEmpty else {
            workTask?.cancel()
            lookupGate.reset()
            alliterateResult = nil
            rhymeResult = nil
            errorMessage = nil
            isLoading = false
            return
        }
        let key = VerseLookupKey(
            query: word,
            mode: mode,
            languageCode: appState.config.languageCode,
            packGeneration: appState.packGeneration
        )
        if !lookupGate.shouldLoad(for: key) {
            isLoading = false
            return
        }
        guard let engine = appState.engine else { return }

        workTask?.cancel()
        if lookupGate.shouldClearExistingContent(for: key) || (alliterateResult == nil && rhymeResult == nil) {
            isLoading = true
        }
        errorMessage = nil
        workTask = Task {
            if !immediate {
                try? await Task.sleep(for: .milliseconds(120))
            }
            guard !Task.isCancelled else { return }
            do {
                switch mode {
                case .alliterate:
                    let res = try await engine.alliterate(AlliterateRequest(
                        word: word,
                        language: appState.config.languageCode,
                        limit: 50
                    ))
                    guard !Task.isCancelled else { return }
                    alliterateResult = res
                    rhymeResult = nil
                case .rhyme:
                    let res = try await engine.rhyme(RhymeRequest(
                        word: word,
                        language: appState.config.languageCode,
                        limit: 50
                    ))
                    guard !Task.isCancelled else { return }
                    rhymeResult = res
                    alliterateResult = nil
                }
                lookupGate.markLoaded(for: key)
                isLoading = false
            } catch {
                guard !Task.isCancelled else { return }
                alliterateResult = nil
                rhymeResult = nil
                lookupGate.markFailed(for: key)
                errorMessage = "Could not find matches for \u{201C}\(word)\u{201D}."
                isLoading = false
            }
        }
    }
}
#endif

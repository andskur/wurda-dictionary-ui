#if os(macOS)
import SwiftUI
import Wurda
import WurdaDesign
import WurdaDesignUI
import WurdaDictionaryCore

public struct MacVerseView: View {
    public enum Mode: String, CaseIterable, Identifiable, Sendable {
        case alliterate = "Alliterate"
        case rhyme = "Rhyme"

        public var id: String { rawValue }
    }

    @Bindable var appState: AppState
    @Bindable var macModel: MacAppModel

    @Environment(\.wurdaAccent) private var accent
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
    @FocusState private var isSearchFocused: Bool

    public init(appState: AppState, macModel: MacAppModel) {
        self.appState = appState
        self.macModel = macModel
        self._query = State(initialValue: appState.config.verseExample)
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
                Picker("Verse mode", selection: $mode) {
                    ForEach(Mode.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 320)

                FocusableSearchField(
                    text: $query,
                    prompt: "Enter a \(appState.config.languageName) word",
                    isFocused: $isSearchFocused,
                    onSubmit: { runLookup(immediate: true) }
                )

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
            .padding(.horizontal, WurdaSpace.s6)
            .padding(.vertical, WurdaSpace.s5)
            .frame(maxWidth: 880, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(WurdaColor.bgPage)
        .onAppear {
            macModel.activeToolbarTitle = "Verse"
            runLookup(immediate: true)
        }
        .onChange(of: query) { _, _ in runLookup(immediate: false) }
        .onChange(of: mode) { _, _ in runLookup(immediate: true) }
        .onDisappear { workTask?.cancel() }
    }

    private var exampleChips: some View {
        VStack(alignment: .leading, spacing: WurdaSpace.s2) {
            Text("Try a word")
                .wurdaSectionHeadingStyle()
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: WurdaSpace.s2)], spacing: WurdaSpace.s2) {
                ForEach(examples, id: \.self) { word in
                    Button {
                        query = word
                    } label: {
                        Text(WurdaTypography.lemmaDisplayString(word))
                            .font(WurdaTypography.lemmaForm)
                            .foregroundStyle(WurdaColor.textPrimary)
                            .frame(maxWidth: .infinity, minHeight: 36)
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
                    .wurdaSelectableText()
                hitList(res.hits)
            }
        case .rhyme:
            if let res = rhymeResult {
                let hidden = res.sameRootHidden > 0 ? ", plus \(res.sameRootHidden) from the same root" : ""
                Text("Rhymes on -\(res.rime.nucleus)\(res.rime.coda)-. \(AppFormatting.formatCount(res.total)) words\(hidden).")
                    .font(WurdaTypography.small)
                    .foregroundStyle(WurdaColor.textSecondary)
                    .wurdaSelectableText()
                hitList(res.hits)
            }
        }
    }

    private func hitList(_ hits: [ProsodyHit]) -> some View {
        let lookup = appState.wordIndexByID
        return VStack(spacing: 0) {
            ForEach(Array(hits.enumerated()), id: \.element.entryId) { idx, hit in
                let lemma = AppFormatting.displayLemma(hit.lemma, label: hit.label)
                let pos = AppFormatting.humanClassLine(pos: hit.pos, gender: hit.gender, wordClass: hit.class, config: appState.config)
                let isCarved = lookup[hit.entryId]?.carved ?? false

                Button {
                    macModel.openWordInWords(hit.entryId)
                } label: {
                    Group {
                        switch appState.config.wordRowBadgeMode {
                        case .attestationStatus:
                            ResultRow(
                                lemma: lemma,
                                gloss: hit.glossPreview,
                                partOfSpeech: pos,
                                status: AppFormatting.attestationStatus(for: hit.label)
                            )
                        case .carvedOnly:
                            HStack(alignment: .top, spacing: WurdaSpace.s2) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(WurdaTypography.lemmaDisplayString(lemma))
                                        .font(WurdaTypography.lemmaList)
                                        .foregroundStyle(WurdaColor.textPrimary)
                                    Text(hit.glossPreview)
                                        .font(WurdaTypography.body)
                                        .foregroundStyle(WurdaColor.textPrimary)
                                    Text(pos)
                                        .font(WurdaTypography.small)
                                        .foregroundStyle(WurdaColor.textMuted)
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

    private func runLookup(immediate: Bool) {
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

import SwiftUI
import Wurda
import WurdaDesign
import WurdaDesignUI

/// Shared full descendants tree page reusable on iPhone, iPad, and Mac.
public struct DescendantsPageView: View {
    @Environment(\.wurdaAccent) private var accent
    @Environment(\.macScrollRestoration) private var macScrollRestoration

    private struct DescendantsLoadKey: Equatable, Sendable {
        let entryID: String
        let packGeneration: Int
    }

    @Bindable var appState: AppState
    let entryID: String
    let lemma: String
    let gloss: String
    let attested: Bool
    let maxWidth: CGFloat

    @State private var result: DescendantsResult?
    @State private var loadGate = ScreenLoadGate<DescendantsLoadKey>()
    @State private var isLoading = true
    @State private var loadError: String?

    public init(
        appState: AppState,
        entryID: String,
        lemma: String,
        gloss: String,
        attested: Bool,
        maxWidth: CGFloat = 700
    ) {
        self.appState = appState
        self.entryID = entryID
        self.lemma = lemma
        self.gloss = gloss
        self.attested = attested
        self.maxWidth = maxWidth
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: WurdaSpace.s4) {
                Text("Descendants")
                    .font(WurdaTypography.title)
                    .foregroundStyle(WurdaColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)

                if isLoading {
                    ProgressView("Loading descendants...")
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, WurdaSpace.s6)
                } else if let loadError {
                    Text(loadError)
                        .font(WurdaTypography.body)
                        .foregroundStyle(accent.accent)
                } else if let result, !result.nodes.isEmpty {
                    let summary = gloss.isEmpty
                        ? "\(lemma) in \(result.languageCount) later \(result.languageCount == 1 ? "language" : "languages"). Tap a branch to close or open it."
                        : "\(lemma) \u{201C}\(gloss)\u{201D} in \(result.languageCount) later \(result.languageCount == 1 ? "language" : "languages"). Tap a branch to close or open it."
                    Text(summary)
                        .font(WurdaTypography.body)
                        .foregroundStyle(WurdaColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .wurdaSelectableText()

                    SectionCard {
                        DescendantsTree(
                            nodes: AppFormatting.mapMergedDescendants(result.nodes),
                            maxDepth: nil,
                            collapsible: true,
                            initiallyExpanded: true
                        )
                    }

                    Text("Source: Wiktionary, \(lemma.hasPrefix("*") ? String(lemma.dropFirst()) : lemma), \(appState.config.wiktionaryLicenseName)")
                        .font(WurdaTypography.small)
                        .foregroundStyle(WurdaColor.textMuted)
                } else {
                    Text("No descendants listed for this word.")
                        .font(WurdaTypography.body)
                        .foregroundStyle(WurdaColor.textSecondary)
                }
            }
            .padding(.horizontal, WurdaSpace.s4)
            .padding(.vertical, WurdaSpace.s3)
            .frame(maxWidth: maxWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
            .macScrollRestorationBridge(
                context: macScrollRestoration,
                localContentReady: !isLoading && result != nil
            )
        }
        .background(WurdaColor.bgPage)
        .task(id: DescendantsLoadKey(entryID: entryID, packGeneration: appState.packGeneration)) {
            await loadDescendants()
        }
    }

    private func loadDescendants() async {
        let key = DescendantsLoadKey(entryID: entryID, packGeneration: appState.packGeneration)
        if !loadGate.shouldLoad(for: key) {
            isLoading = false
            return
        }
        if loadGate.shouldClearExistingContent(for: key) {
            loadGate.reset()
            result = nil
            isLoading = true
        } else if result == nil {
            isLoading = true
        }
        loadError = nil
        guard let engine = appState.engine else {
            loadError = "Dictionary engine is unavailable."
            loadGate.markFailed(for: key)
            isLoading = false
            return
        }
        do {
            let loaded = try await engine.descendants(entryID)
            guard !Task.isCancelled else { return }
            result = loaded
            loadGate.markLoaded(for: key)
        } catch {
            guard !Task.isCancelled else { return }
            loadError = "Could not load descendants."
            loadGate.markFailed(for: key)
        }
        isLoading = false
    }
}

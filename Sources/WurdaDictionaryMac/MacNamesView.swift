#if os(macOS)
import SwiftUI
import Wurda
import WurdaDesign
import WurdaDesignUI
import WurdaDictionaryCore

public struct MacNamesView: View {
    @Bindable var appState: AppState
    @Bindable var macModel: MacAppModel

    @Environment(\.wurdaAccent) private var accent
    private struct NameBuildKey: Equatable, Sendable {
        let first: String
        let second: String
        let female: Bool
        let packGeneration: Int
    }

    @State private var elements: NameElementsResult?
    @State private var firstSelection: String
    @State private var secondSelection: String
    @State private var isFemale = false
    @State private var nameResult: NameResult?
    @State private var errorMessage: String?
    @State private var nameLoadGate = ScreenLoadGate<NameBuildKey>()
    @State private var showFirstPicker = false
    @State private var showSecondPicker = false
    @State private var pickerQuery = ""
    @State private var rebuildTask: Task<Void, Never>?
    @FocusState private var isPickerSearchFocused: Bool

    public init(appState: AppState, macModel: MacAppModel) {
        self.appState = appState
        self.macModel = macModel
        self._firstSelection = State(initialValue: appState.config.nameBuilderDefaultFirst)
        self._secondSelection = State(initialValue: appState.config.nameBuilderDefaultSecond)
    }

    private var defaultRunicFontName: String? {
        let variant = RunicCatalogHelper.variant(
            for: RunicCatalogHelper.defaultPairingId(from: appState.catalog, config: appState.config),
            in: appState.catalog
        )
        return appState.config.customRunicFontName(forScriptId: variant?.scriptId)
    }

    private var selectedFirstItem: NameElementListItem? {
        guard let elements else { return nil }
        return elements.firstElements.first { item in
            matchesElement(item.forms, lemma: item.lemma, query: firstSelection)
        }
    }

    private var selectedSecondItem: NameSecondElementListItem? {
        guard let elements else { return nil }
        return elements.secondElements.first { item in
            item.endingForm == secondSelection || item.lemma.replacingOccurrences(of: "*", with: "") == secondSelection
        }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: WurdaSpace.s4) {
                HStack(spacing: WurdaSpace.s3) {
                    Button {
                        pickerQuery = ""
                        showFirstPicker = true
                    } label: {
                        elementCard(
                            title: "First part",
                            form: selectedFirstItem.map { "\($0.forms.first ?? $0.lemma)-" } ?? "\(firstSelection)-",
                            gloss: selectedFirstItem?.glossPreview ?? ""
                        )
                    }
                    .buttonStyle(.plain)
                    .wurdaPointerHover()

                    Button {
                        pickerQuery = ""
                        showSecondPicker = true
                    } label: {
                        let displaySecond = selectedSecondItem.map { item in
                            isFemale ? "-\(item.femaleEnding ?? item.endingForm)" : "-\(item.endingForm)"
                        } ?? "-\(secondSelection)"
                        elementCard(
                            title: "Second part",
                            form: displaySecond,
                            gloss: selectedSecondItem?.glossPreview ?? ""
                        )
                    }
                    .buttonStyle(.plain)
                    .wurdaPointerHover()
                }

                Toggle(isOn: $isFemale) {
                    Text("Women\u{2019}s form")
                        .font(WurdaTypography.body)
                        .foregroundStyle(WurdaColor.textPrimary)
                }
                .tint(accent.accent)

                if let errorMessage {
                    RuneAwareText.bodyText(errorMessage)
                        .font(WurdaTypography.body)
                        .foregroundStyle(accent.accent)
                } else if let result = nameResult {
                    let status = mapNameStatus(result.label)
                    RunePanel(
                        runes: result.runes.text,
                        transliteration: result.name,
                        scriptName: result.classLabel,
                        badgeText: status.displayName,
                        badgeTone: status.labelTone,
                        runicFontName: defaultRunicFontName
                    )

                    SectionCard(title: "What it is built from") {
                        VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                            Text(builtFromSummary(result))
                                .font(WurdaTypography.body)
                                .foregroundStyle(WurdaColor.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                                .wurdaSelectableText()

                            ForEach(Array(result.warnings.enumerated()), id: \.offset) { _, warning in
                                RuneAwareText.smallText(warning.message)
                                    .font(WurdaTypography.small)
                                    .foregroundStyle(WurdaColor.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .wurdaSelectableText()
                            }
                        }
                    }

                    if let citation = result.inscriptions.first {
                        Button {
                            macModel.openInscriptionInCarved(
                                citation.inscriptionId,
                                showBackToMap: appState.sharedInscriptionsBrowserState.viewMode == .map
                            )
                        } label: {
                            SectionCard(title: "A name that was carved") {
                                VStack(alignment: .leading, spacing: WurdaSpace.s1) {
                                    Text("\(citation.carvedForm) on \(citation.object ?? "inscription") (\(citation.signum)).")
                                        .font(WurdaTypography.body)
                                        .foregroundStyle(WurdaColor.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .wurdaSelectableText()
                                    if !citation.carvedRunes.isEmpty {
                                        Text(citation.carvedRunes)
                                            .wurdaRunicFont(baseSize: WurdaFontMetrics.bodySize, relativeTo: .body, fontName: defaultRunicFontName)
                                            .foregroundStyle(WurdaColor.textPrimary)
                                            .wurdaSelectableText()
                                    }
                                    Text(appState.config.inscriptionsCredit)
                                        .font(WurdaTypography.small)
                                        .foregroundStyle(WurdaColor.textMuted)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .wurdaPointerHover()
                    } else if !appState.config.nameBuilderFallbackText.isEmpty {
                        Button {
                            macModel.openInscriptionInCarved(
                                appState.config.nameBuilderFallbackSignum,
                                showBackToMap: appState.sharedInscriptionsBrowserState.viewMode == .map
                            )
                        } label: {
                            SectionCard(title: "A name that was carved") {
                                VStack(alignment: .leading, spacing: WurdaSpace.s1) {
                                    Text(appState.config.nameBuilderFallbackText)
                                        .font(WurdaTypography.body)
                                        .foregroundStyle(WurdaColor.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .wurdaSelectableText()
                                    Text(appState.config.inscriptionsCredit)
                                        .font(WurdaTypography.small)
                                        .foregroundStyle(WurdaColor.textMuted)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .wurdaPointerHover()
                    }
                }
            }
            .padding(.horizontal, WurdaSpace.s6)
            .padding(.vertical, WurdaSpace.s5)
            .frame(maxWidth: 880, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(WurdaColor.bgPage)
        .sheet(isPresented: $showFirstPicker) {
            firstPickerSheet
        }
        .sheet(isPresented: $showSecondPicker) {
            secondPickerSheet
        }
        .task {
            macModel.activeToolbarTitle = "Names"
            await loadElementsIfNeeded()
            scheduleRebuildName()
        }
        .onChange(of: firstSelection) { _, _ in scheduleRebuildName() }
        .onChange(of: secondSelection) { _, _ in scheduleRebuildName() }
        .onChange(of: isFemale) { _, _ in scheduleRebuildName() }
        .onDisappear {
            rebuildTask?.cancel()
            rebuildTask = nil
        }
    }

    private func elementCard(title: String, form: String, gloss: String) -> some View {
        VStack(alignment: .leading, spacing: WurdaSpace.s1) {
            Text(title)
                .font(WurdaTypography.small)
                .foregroundStyle(WurdaColor.textSecondary)
            Text(WurdaTypography.lemmaDisplayString(form))
                .font(WurdaTypography.lemmaList)
                .foregroundStyle(WurdaColor.textPrimary)
                .lineLimit(1)
            if !gloss.isEmpty {
                Text(gloss)
                    .font(WurdaTypography.small)
                    .foregroundStyle(WurdaColor.textMuted)
                    .lineLimit(1)
            }
        }
        .padding(WurdaSpace.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: WurdaRadius.card, style: .continuous)
                .fill(WurdaColor.bgCard)
        )
        .overlay(
            RoundedRectangle(cornerRadius: WurdaRadius.card, style: .continuous)
                .stroke(WurdaColor.border, lineWidth: 1)
        )
    }

    private var firstPickerSheet: some View {
        let q = pickerQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let items = (elements?.firstElements ?? []).filter { item in
            if q.isEmpty { return true }
            return item.lemma.lowercased().contains(q)
                || item.glossPreview.lowercased().contains(q)
                || item.forms.contains { $0.lowercased().contains(q) }
        }
        return VStack(alignment: .leading, spacing: WurdaSpace.s3) {
            HStack {
                Text("First part")
                    .font(WurdaTypography.heading)
                Spacer()
                Button("Cancel") { showFirstPicker = false }
            }
            FocusableSearchField(
                text: $pickerQuery,
                prompt: "Search first element",
                isFocused: $isPickerSearchFocused,
                onSubmit: {}
            )
            List(items, id: \.entryId) { item in
                Button {
                    firstSelection = item.forms.first ?? item.lemma.replacingOccurrences(of: "*", with: "")
                    showFirstPicker = false
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(item.forms.first ?? item.lemma)-")
                            .font(WurdaTypography.lemmaList)
                            .foregroundStyle(WurdaColor.textPrimary)
                        Text(item.glossPreview)
                            .font(WurdaTypography.small)
                            .foregroundStyle(WurdaColor.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 2)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(WurdaSpace.s4)
        .frame(width: 440, height: 480)
        .background(WurdaColor.bgPage)
    }

    private var secondPickerSheet: some View {
        let q = pickerQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let items = (elements?.secondElements ?? []).filter { item in
            if q.isEmpty { return true }
            return item.lemma.lowercased().contains(q)
                || item.endingForm.lowercased().contains(q)
                || item.glossPreview.lowercased().contains(q)
        }
        return VStack(alignment: .leading, spacing: WurdaSpace.s3) {
            HStack {
                Text("Second part")
                    .font(WurdaTypography.heading)
                Spacer()
                Button("Cancel") { showSecondPicker = false }
            }
            FocusableSearchField(
                text: $pickerQuery,
                prompt: "Search second element",
                isFocused: $isPickerSearchFocused,
                onSubmit: {}
            )
            List(items, id: \.entryId) { item in
                Button {
                    secondSelection = item.endingForm
                    showSecondPicker = false
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("-\(isFemale ? (item.femaleEnding ?? item.endingForm) : item.endingForm)")
                            .font(WurdaTypography.lemmaList)
                            .foregroundStyle(WurdaColor.textPrimary)
                        Text(item.glossPreview)
                            .font(WurdaTypography.small)
                            .foregroundStyle(WurdaColor.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 2)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(WurdaSpace.s4)
        .frame(width: 440, height: 480)
        .background(WurdaColor.bgPage)
    }

    private func builtFromSummary(_ result: NameResult) -> String {
        let statusLine: String
        switch result.label {
        case .attested:
            statusLine = "This whole name is attested in the runic inscriptions."
        case .known:
            statusLine = "This whole name is known from the dictionary."
        case .new:
            statusLine = "Both parts are attested in names. The whole name is new: no inscription here carries it."
        case .guessed, .unknown:
            statusLine = "This combination is guessed from the selected parts."
        }
        return "\(result.first.form)- \u{201C}\(result.first.glossPreview)\u{201D} + -\(result.second.form) \u{201C}\(result.second.glossPreview)\u{201D}. \(statusLine)"
    }

    private func mapNameStatus(_ kind: NameLabelKind) -> WurdaNameStatus {
        switch kind {
        case .attested: return .attested
        case .known: return .known
        case .new: return .new
        case .guessed, .unknown: return .guessed
        }
    }

    private func matchesElement(_ forms: [String], lemma: String, query: String) -> Bool {
        let q = query.lowercased()
        let cleanLemma = lemma.replacingOccurrences(of: "*", with: "").lowercased()
        return cleanLemma == q || forms.contains { $0.lowercased() == q }
    }

    private func loadElementsIfNeeded() async {
        guard elements == nil, let engine = appState.engine else { return }
        elements = try? await engine.nameElements()
    }

    private func scheduleRebuildName() {
        rebuildTask?.cancel()
        rebuildTask = Task {
            await rebuildName()
        }
    }

    private func rebuildName() async {
        let key = NameBuildKey(
            first: firstSelection,
            second: secondSelection,
            female: isFemale,
            packGeneration: appState.packGeneration
        )
        guard nameLoadGate.shouldLoad(for: key) else {
            if let existing = nameResult {
                macModel.activeToolRunes = existing.runes.text
            }
            return
        }
        guard let engine = appState.engine else { return }
        do {
            let res = try await engine.buildName(
                first: firstSelection,
                second: secondSelection,
                female: isFemale
            )
            guard !Task.isCancelled else { return }
            nameResult = res
            errorMessage = nil
            macModel.activeToolRunes = res.runes.text
            nameLoadGate.markLoaded(for: key)
        } catch {
            guard !Task.isCancelled else { return }
            nameResult = nil
            macModel.activeToolRunes = nil
            nameLoadGate.markFailed(for: key)
            errorMessage = "Could not build a name from these two parts."
        }
    }
}
#endif

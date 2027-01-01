#if os(macOS)
import SwiftUI
import Wurda
import WurdaDesign
import WurdaDesignUI
import WurdaDictionaryCore

public struct MacRunesView: View {
    public enum Mode: String, CaseIterable, Identifiable, Sendable {
        case write = "Write"
        case read = "Read"

        public var id: String { rawValue }
    }

    @Bindable var appState: AppState
    @Bindable var macModel: MacAppModel

    @Environment(\.wurdaAccent) private var accent
    @State private var mode: Mode
    @State private var selectedPairingId: String
    private struct RunesKey: Equatable, Sendable {
        let query: String
        let pairing: String
        let bindrunes: Bool
        let packGeneration: Int
    }

    @State private var writeInput: String
    @State private var useBindrunes = false
    @State private var writeResult: WriteResult?
    @State private var attestations: [Attestation] = []
    @State private var writeError: String?
    @State private var writeGate = ScreenLoadGate<RunesKey>()
    @State private var writeTask: Task<Void, Never>?

    @State private var readInput: String
    @State private var readResult: ReadResult?
    @State private var readError: String?
    @State private var readGate = ScreenLoadGate<RunesKey>()
    @State private var readTask: Task<Void, Never>?

    public init(appState: AppState, macModel: MacAppModel, initialMode: Mode = .write) {
        self.appState = appState
        self.macModel = macModel
        self._mode = State(initialValue: initialMode)
        self._selectedPairingId = State(initialValue: RunicCatalogHelper.defaultPairingId(from: appState.catalog, config: appState.config))
        self._writeInput = State(initialValue: appState.config.runesWriteExample)
        self._readInput = State(initialValue: appState.config.runesReadExample)
    }

    private var variants: [RuneVariantInfo] {
        RunicCatalogHelper.variants(from: appState.catalog, config: appState.config)
    }

    private var activeVariant: RuneVariantInfo? {
        RunicCatalogHelper.variant(for: selectedPairingId, in: appState.catalog)
    }

    private var activeScriptName: String {
        activeVariant?.scriptName ?? appState.config.scriptName
    }

    private var activeRunicFontName: String? {
        appState.config.customRunicFontName(forScriptId: activeVariant?.scriptId)
    }

    private var canUseBindrunes: Bool {
        BindruneHelper.supportsBindrunes(pairingId: selectedPairingId)
    }

    private var effectiveBindrunes: Bool {
        canUseBindrunes && useBindrunes
    }

    private var keyboardKeys: [WurdaRuneKeyItem] {
        RunicCatalogHelper.keyboardKeys(for: selectedPairingId, in: appState.catalog, config: appState.config)
    }

    private var trimmedWriteInput: String {
        writeInput.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedReadInput: String {
        readInput.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: WurdaSpace.s4) {
                    HStack(spacing: WurdaSpace.s3) {
                        modeToggle
                        Spacer()
                    }

                    if variants.count > 1 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: WurdaSpace.s2) {
                                ForEach(variants) { variant in
                                    let isSelected = variant.pairingId == selectedPairingId
                                    Button {
                                        selectedPairingId = variant.pairingId
                                        if mode == .write {
                                            runWrite(immediate: true)
                                        } else {
                                            runRead(immediate: true)
                                        }
                                    } label: {
                                        Text(RunicCatalogHelper.chipTitle(for: variant))
                                            .font(WurdaTypography.small.weight(.semibold))
                                            .foregroundStyle(isSelected ? accent.onAccent : WurdaColor.textPrimary)
                                            .padding(.horizontal, WurdaSpace.s3)
                                            .padding(.vertical, 6)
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
                            }
                        }
                    }

                    switch mode {
                    case .write:
                        writeContent(availableWidth: proxy.size.width - WurdaSpace.s6 * 2)
                    case .read:
                        readContent(availableWidth: proxy.size.width - WurdaSpace.s6 * 2)
                    }
                }
                .padding(.horizontal, WurdaSpace.s6)
                .padding(.vertical, WurdaSpace.s5)
                .frame(maxWidth: 980, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .background(WurdaColor.bgPage)
        .onAppear {
            macModel.activeToolbarTitle = "Runes"
            if !variants.contains(where: { $0.pairingId == selectedPairingId }) {
                selectedPairingId = RunicCatalogHelper.defaultPairingId(from: appState.catalog, config: appState.config)
            }
            if mode == .write {
                runWrite(immediate: true)
            } else {
                runRead(immediate: true)
            }
        }
        .onChange(of: mode) { _, newMode in
            if newMode == .write {
                runWrite(immediate: true)
            } else {
                macModel.activeShareImagePayload = nil
                runRead(immediate: true)
            }
        }
        .onChange(of: writeInput) { _, _ in
            runWrite(immediate: false)
        }
        .onChange(of: useBindrunes) { _, _ in
            runWrite(immediate: true)
        }
        .onChange(of: readInput) { _, _ in
            runRead(immediate: false)
        }
        .onDisappear {
            writeTask?.cancel()
            readTask?.cancel()
        }
    }

    private var modeToggle: some View {
        HStack(spacing: 4) {
            ForEach(Mode.allCases) { item in
                let isSelected = mode == item
                Button {
                    mode = item
                } label: {
                    Text(item.rawValue)
                        .font(WurdaTypography.bodySemibold)
                        .foregroundStyle(isSelected ? WurdaColor.textPrimary : WurdaColor.textSecondary)
                        .padding(.horizontal, WurdaSpace.s4)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: WurdaRadius.control - 2, style: .continuous)
                                .fill(isSelected ? WurdaColor.bgCard : Color.clear)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("mac-runes-mode-\(item.rawValue.lowercased())")
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                .fill(WurdaColor.bgHover)
        )
    }

    public static func runeFontSize(for runes: String, panelInnerWidth: CGFloat) -> CGFloat {
        let trimmed = runes.trimmingCharacters(in: .whitespacesAndNewlines)
        let longestToken = max(1, trimmed.split(whereSeparator: \.isWhitespace).map(\.count).max() ?? trimmed.count)
        let totalCount = max(1, trimmed.count)
        let usableWidth = max(120, panelInnerWidth)
        let glyphAdvanceRatio: CGFloat = 0.72
        let wordFit = usableWidth / (CGFloat(longestToken) * glyphAdvanceRatio)
        let totalFit = (usableWidth * 1.85) / (CGFloat(totalCount) * glyphAdvanceRatio)
        return min(80, max(32, min(wordFit, totalFit)))
    }

    @ViewBuilder
    private func writeContent(availableWidth: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: WurdaSpace.s2) {
            TextField("\(appState.config.languageName) word or name", text: $writeInput)
                .textFieldStyle(.plain)
                .font(WurdaTypography.lemmaList)
                .foregroundStyle(WurdaColor.textPrimary)
                .onSubmit {
                    runWrite(immediate: true)
                }
                .padding(.horizontal, WurdaSpace.s4)
                .frame(minHeight: 46)
                .background(
                    RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                        .fill(WurdaColor.bgCard)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                        .stroke(WurdaColor.textPrimary, lineWidth: 1.5)
                )
                .accessibilityLabel("\(appState.config.languageName) word or name")
                .accessibilityIdentifier("mac-runes-write-input")

            Text(appState.config.runesWriteHintText)
                .font(WurdaTypography.small)
                .foregroundStyle(WurdaColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }

        if let writeError {
            Text(writeError)
                .font(WurdaTypography.body)
                .foregroundStyle(accent.accent)
                .wurdaSelectableText()
        } else if let result = writeResult {
            let panelWidth = min(max(availableWidth, 240), 980)
            MacLargeRunePanel(
                runes: result.text,
                transliteration: result.transliteration,
                scriptName: activeScriptName,
                status: AppFormatting.attestationStatus(for: result.label),
                fontSize: Self.runeFontSize(for: result.text, panelInnerWidth: panelWidth - WurdaSpace.s6 * 2),
                runicFontName: activeRunicFontName
            )

            if effectiveBindrunes {
                Text("Other programs show the runes one by one unless they use our font.")
                    .font(WurdaTypography.small)
                    .foregroundStyle(WurdaColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if canUseBindrunes {
                BindrunesToggleCard(isOn: $useBindrunes)
            }

            let firstAtt = attestations.first
            if availableWidth >= 620, let firstAtt {
                HStack(alignment: .top, spacing: WurdaSpace.s4) {
                    whyRunesCard(result)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    onRealObjectCard(firstAtt)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            } else {
                whyRunesCard(result)
                if let firstAtt {
                    onRealObjectCard(firstAtt)
                }
            }
        }
    }

    private func whyRunesCard(_ result: WriteResult) -> some View {
        SectionCard(title: "Why these runes") {
            VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                let notes = AppFormatting.formatRuneNotes(from: result)
                ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
                    RuneAwareText.bodyText(note)
                        .font(WurdaTypography.body)
                        .foregroundStyle(WurdaColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .wurdaSelectableText()
                }

                if !result.warnings.isEmpty {
                    ForEach(Array(result.warnings.enumerated()), id: \.offset) { _, warning in
                        RuneAwareText.smallText(warning.message)
                            .font(WurdaTypography.small)
                            .foregroundStyle(accent.accent)
                            .fixedSize(horizontal: false, vertical: true)
                            .wurdaSelectableText()
                    }
                }

                Text(appState.config.orthographyNote)
                    .font(WurdaTypography.small)
                    .foregroundStyle(WurdaColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .wurdaSelectableText()
            }
        }
    }

    private func onRealObjectCard(_ first: Attestation) -> some View {
        Button {
            macModel.openInscriptionInCarved(
                first.inscriptionId,
                showBackToMap: appState.sharedInscriptionsBrowserState.viewMode == .map
            )
        } label: {
            SectionCard(title: "On a real object") {
                VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                    let form = AppFormatting.cleanAttestationForm(first)
                    let label = first.kind == .compound ? "in \(form)" : form
                    Text("\(first.objectTypeEn ?? "Inscription") (\(first.signum)) spells this word \(label).")
                        .font(WurdaTypography.body)
                        .foregroundStyle(WurdaColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .wurdaSelectableText()

                    if let runes = first.runes, !runes.isEmpty {
                        Text(runes)
                            .wurdaRunicFont(baseSize: WurdaFontMetrics.bodySize, relativeTo: .body, fontName: activeRunicFontName)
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
    }

    @ViewBuilder
    private func readContent(availableWidth: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: WurdaSpace.s2) {
            TextField("Click runes below or paste runes", text: $readInput)
                .textFieldStyle(.plain)
                .wurdaRunicFont(baseSize: WurdaFontMetrics.headingSize, relativeTo: .title3, fontName: activeRunicFontName)
                .foregroundStyle(WurdaColor.textPrimary)
                .onSubmit {
                    runRead(immediate: true)
                }
                .padding(.horizontal, WurdaSpace.s4)
                .frame(minHeight: 46)
                .background(
                    RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                        .fill(WurdaColor.bgCard)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                        .stroke(WurdaColor.textPrimary, lineWidth: 1.5)
                )
                .accessibilityLabel("\(activeScriptName) runes input")
                .accessibilityIdentifier("mac-runes-read-input")

            HStack(spacing: WurdaSpace.s2) {
                Button("Space") {
                    readInput += " "
                }
                .buttonStyle(.bordered)

                Button {
                    if !readInput.isEmpty { readInput.removeLast() }
                } label: {
                    Label("Delete", systemImage: "delete.left")
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Delete last rune")

                Button("Clear") {
                    readInput = ""
                }
                .buttonStyle(.borderless)
                .foregroundStyle(accent.accent)
            }
        }

        if let readError {
            Text(readError)
                .font(WurdaTypography.body)
                .foregroundStyle(accent.accent)
        } else if let readResult, !trimmedReadInput.isEmpty {
            let panelWidth = min(max(availableWidth, 240), 980)
            MacLargeRunePanel(
                runes: trimmedReadInput,
                transliteration: readResult.transliteration,
                scriptName: activeScriptName,
                status: AppFormatting.attestationStatus(for: readResult.label),
                fontSize: Self.runeFontSize(for: trimmedReadInput, panelInnerWidth: panelWidth - WurdaSpace.s6 * 2),
                runicFontName: activeRunicFontName
            )

            let allCandidates = readResult.words.flatMap { word in
                word.candidates.map { (runes: word.runes, candidate: $0) }
            }
            SectionCard(title: "Possible words") {
                if allCandidates.isEmpty {
                    Text("No dictionary matches found for these runes.")
                        .font(WurdaTypography.body)
                        .foregroundStyle(WurdaColor.textSecondary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(allCandidates.enumerated()), id: \.offset) { idx, item in
                            if let entryID = item.candidate.entryId {
                                Button {
                                    macModel.openWordInWords(entryID)
                                } label: {
                                    candidateRow(item.candidate, runes: item.runes)
                                }
                                .buttonStyle(.plain)
                                .wurdaPointerHover()
                            } else {
                                candidateRow(item.candidate, runes: item.runes)
                            }
                            if idx < allCandidates.count - 1 {
                                Divider().overlay(WurdaColor.border)
                            }
                        }
                    }
                }
            }
        }

        if !keyboardKeys.isEmpty {
            SectionCard(title: "\(activeScriptName) keyboard") {
                RuneKeyboardGrid(
                    scriptName: activeScriptName,
                    keys: keyboardKeys,
                    columns: 8,
                    runicFontName: activeRunicFontName
                ) { key in
                    readInput += key.rune
                }
            }
        }
    }

    private func candidateRow(_ candidate: ReadCandidate, runes: String) -> some View {
        HStack(alignment: .top, spacing: WurdaSpace.s3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(WurdaTypography.lemmaDisplayString(candidate.text))
                    .font(WurdaTypography.lemmaList)
                    .foregroundStyle(WurdaColor.textPrimary)
                    .wurdaSelectableText()
                if let detail = candidate.detail, !detail.isEmpty {
                    Text(detail)
                        .font(WurdaTypography.small)
                        .foregroundStyle(WurdaColor.textSecondary)
                        .wurdaSelectableText()
                }
                Text(runes)
                    .wurdaRunicFont(baseSize: WurdaFontMetrics.smallSize, relativeTo: .footnote, fontName: activeRunicFontName)
                    .foregroundStyle(WurdaColor.textMuted)
                    .wurdaSelectableText()
            }
            Spacer(minLength: WurdaSpace.s2)
            LabelPill(AppFormatting.attestationStatus(for: candidate.label))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, WurdaSpace.s2)
        .contentShape(Rectangle())
    }

    private func runWrite(immediate: Bool) {
        writeTask?.cancel()
        let query = trimmedWriteInput
        guard !query.isEmpty else {
            writeGate.reset()
            writeResult = nil
            attestations = []
            writeError = nil
            macModel.activeToolRunes = nil
            macModel.activeShareImagePayload = nil
            return
        }
        let pairing = selectedPairingId
        let bindrunes = effectiveBindrunes
        let scriptName = activeScriptName
        let fontName = activeRunicFontName
        let key = RunesKey(query: query, pairing: pairing, bindrunes: bindrunes, packGeneration: appState.packGeneration)
        guard writeGate.shouldLoad(for: key) else {
            if let existing = writeResult {
                macModel.activeToolRunes = existing.text
            }
            return
        }
        guard let engine = appState.engine else { return }

        writeTask = Task {
            if !immediate {
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard !Task.isCancelled else { return }
            do {
                let res = try await engine.write(WriteRequest(
                    textOrId: query,
                    pairing: pairing,
                    separator: .space,
                    direction: nil,
                    maxAlternatives: 3,
                    trace: true,
                    bindrunes: bindrunes
                ))
                guard !Task.isCancelled else { return }
                writeResult = res
                writeError = nil
                macModel.activeToolRunes = res.text
                macModel.activeShareImagePayload = MacRuneSharePayload(
                    runes: res.text,
                    transliteration: res.transliteration,
                    labelKind: res.label.kind.rawValue,
                    scriptName: scriptName,
                    runicFontName: fontName
                )

                let attRes = try? await engine.attestations(query)
                guard !Task.isCancelled else { return }
                attestations = attRes?.attestations ?? []
                writeGate.markLoaded(for: key)
            } catch {
                guard !Task.isCancelled else { return }
                writeResult = nil
                attestations = []
                macModel.activeToolRunes = nil
                macModel.activeShareImagePayload = nil
                writeGate.markFailed(for: key)
                writeError = "Could not turn this text into \(scriptName) runes. Enter a \(appState.config.languageName) word or name."
            }
        }
    }

    private func runRead(immediate: Bool) {
        readTask?.cancel()
        let query = trimmedReadInput
        guard !query.isEmpty else {
            readGate.reset()
            readResult = nil
            readError = nil
            macModel.activeToolRunes = nil
            return
        }
        let pairing = selectedPairingId
        let key = RunesKey(query: query, pairing: pairing, bindrunes: false, packGeneration: appState.packGeneration)
        guard readGate.shouldLoad(for: key) else {
            macModel.activeToolRunes = query
            return
        }
        guard let engine = appState.engine else { return }

        macModel.activeToolRunes = query
        readTask = Task {
            if !immediate {
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard !Task.isCancelled else { return }
            do {
                let res = try await engine.read(ReadRequest(
                    runes: query,
                    pairing: pairing,
                    maxCandidates: 10
                ))
                guard !Task.isCancelled else { return }
                readResult = res
                readError = nil
                readGate.markLoaded(for: key)
            } catch {
                guard !Task.isCancelled else { return }
                readResult = nil
                readGate.markFailed(for: key)
                readError = "Could not read these runes."
            }
        }
    }
}

private struct MacLargeRunePanel: View {
    let runes: String
    let transliteration: String
    let scriptName: String
    let status: WurdaAttestationStatus
    let fontSize: CGFloat
    let runicFontName: String?

    var body: some View {
        let runesFont: Font = runicFontName.map { .custom($0, size: fontSize) }
            ?? WurdaTypography.runicFont(WurdaFonts.wurdaRunes, size: fontSize)
        VStack(alignment: .leading, spacing: WurdaSpace.s3) {
            Text(runes)
                .font(runesFont)
                .foregroundStyle(WurdaColor.runePanelFg)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .wurdaSelectableText()
                .accessibilityLabel(Text("\(scriptName) runes: \(transliteration)"))

            Text(transliteration)
                .font(.custom(WurdaFonts.sourceSerifRegular.postScriptName, size: 20))
                .foregroundStyle(WurdaColor.runePanelMeta)
                .fixedSize(horizontal: false, vertical: true)
                .wurdaSelectableText()
                .accessibilityLabel(Text("Transliteration: \(transliteration)"))

            HStack(spacing: WurdaSpace.s2) {
                LabelPill(status)
                Text(scriptName)
                    .font(WurdaTypography.small)
                    .foregroundStyle(WurdaColor.runePanelMeta)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, WurdaSpace.s6)
        .padding(.vertical, WurdaSpace.s5)
        .background(
            RoundedRectangle(cornerRadius: WurdaRadius.runePanel, style: .continuous)
                .fill(WurdaColor.runePanelBg)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("\(scriptName) rune panel, \(transliteration), \(status.displayName)"))
    }
}
#endif

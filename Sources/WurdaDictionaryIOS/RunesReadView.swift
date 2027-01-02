#if os(iOS)
import SwiftUI
import UIKit
import Wurda
import WurdaDesign
import WurdaDesignUI
import WurdaDictionaryCore

public struct RunesReadView: View {
    @Bindable var appState: AppState

    @Environment(\.wurdaAccent) private var accent
    private struct ReadKey: Equatable, Sendable {
        let query: String
        let pairing: String
        let packGeneration: Int
    }

    @State private var selectedPairingId: String
    @State private var runesInput: String
    @State private var readResult: ReadResult?
    @State private var errorMessage: String?
    @State private var loadGate = ScreenLoadGate<ReadKey>()
    @State private var workTask: Task<Void, Never>?

    public init(appState: AppState, initialRunes: String? = nil) {
        self.appState = appState
        self._selectedPairingId = State(initialValue: RunicCatalogHelper.defaultPairingId(from: appState.catalog, config: appState.config))
        self._runesInput = State(initialValue: initialRunes ?? appState.config.runesReadExample)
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

    private var keyboardKeys: [WurdaRuneKeyItem] {
        RunicCatalogHelper.keyboardKeys(for: selectedPairingId, in: appState.catalog, config: appState.config)
    }

    private var trimmedRunes: String {
        runesInput.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: WurdaSpace.s4) {
            if variants.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: WurdaSpace.s2) {
                        ForEach(variants) { variant in
                            let isSelected = variant.pairingId == selectedPairingId
                            Button {
                                selectedPairingId = variant.pairingId
                                runRead(immediate: true)
                            } label: {
                                Text(RunicCatalogHelper.chipTitle(for: variant))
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
                    }
                }
            }

            VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                TextField("Tap runes below", text: $runesInput)
                    .wurdaRunicFont(baseSize: WurdaFontMetrics.headingSize, relativeTo: .title3, fontName: activeRunicFontName)
                    .foregroundStyle(WurdaColor.textPrimary)
                    .textContentType(
                        WurdaRunesInputSignal
                            .contentTypeRawValue(forCustomRunicFontName: activeRunicFontName)
                            .map { UITextContentType(rawValue: $0) }
                    )
                    .id(activeRunicFontName == nil)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit {
                        KeyboardDismissal.dismiss()
                        runRead(immediate: true)
                    }
                    .padding(.horizontal, WurdaSpace.s3)
                    .frame(minHeight: WurdaLayout.minTouchTarget + 4)
                    .background(
                        RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                            .fill(WurdaColor.bgCard)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                            .stroke(WurdaColor.textPrimary, lineWidth: 1.5)
                    )
                    .accessibilityLabel("\(activeScriptName) runes input")

                HStack(spacing: WurdaSpace.s2) {
                    Button {
                        runesInput += " "
                    } label: {
                        Text("Space")
                            .font(WurdaTypography.small.weight(.semibold))
                            .foregroundStyle(WurdaColor.textPrimary)
                            .padding(.horizontal, WurdaSpace.s3)
                            .frame(minHeight: WurdaLayout.minTouchTarget)
                            .background(RoundedRectangle(cornerRadius: WurdaRadius.navPill).fill(WurdaColor.bgSurface))
                            .overlay(RoundedRectangle(cornerRadius: WurdaRadius.navPill).stroke(WurdaColor.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    Button {
                        if !runesInput.isEmpty { runesInput.removeLast() }
                    } label: {
                        Image(systemName: "delete.left")
                            .foregroundStyle(WurdaColor.textPrimary)
                            .frame(minWidth: WurdaLayout.minTouchTarget, minHeight: WurdaLayout.minTouchTarget)
                            .background(RoundedRectangle(cornerRadius: WurdaRadius.navPill).fill(WurdaColor.bgSurface))
                            .overlay(RoundedRectangle(cornerRadius: WurdaRadius.navPill).stroke(WurdaColor.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Delete last rune")

                    Button {
                        runesInput = ""
                    } label: {
                        Text("Clear")
                            .font(WurdaTypography.small.weight(.semibold))
                            .foregroundStyle(accent.accent)
                            .padding(.horizontal, WurdaSpace.s3)
                            .frame(minHeight: WurdaLayout.minTouchTarget)
                    }
                    .buttonStyle(.plain)
                }
            }

            if let errorMessage {
                RuneAwareText.bodyText(errorMessage)
                    .font(WurdaTypography.body)
                    .foregroundStyle(accent.accent)
            } else if let readResult, !trimmedRunes.isEmpty {
                RunePanel(
                    runes: trimmedRunes,
                    transliteration: readResult.transliteration,
                    scriptName: activeScriptName,
                    status: AppFormatting.attestationStatus(for: readResult.label),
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
                                    NavigationLink(value: WordRoute(idOrLemma: entryID)) {
                                        candidateRow(item.candidate, runes: item.runes)
                                    }
                                    .buttonStyle(.plain)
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
                SectionCard {
                    RuneKeyboardGrid(
                        scriptName: activeScriptName,
                        keys: keyboardKeys,
                        columns: 6,
                        runicFontName: activeRunicFontName
                    ) { key in
                        runesInput += key.rune
                    }
                }
            }
        }
        .onAppear {
            if !variants.contains(where: { $0.pairingId == selectedPairingId }) {
                selectedPairingId = RunicCatalogHelper.defaultPairingId(from: appState.catalog, config: appState.config)
            }
            if !trimmedRunes.isEmpty {
                runRead()
            }
        }
        .onChange(of: runesInput) { _, _ in runRead() }
    }

    private func candidateRow(_ candidate: ReadCandidate, runes: String) -> some View {
        HStack(alignment: .top, spacing: WurdaSpace.s3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(WurdaTypography.lemmaDisplayString(candidate.text))
                    .font(WurdaTypography.lemmaList)
                    .foregroundStyle(WurdaColor.textPrimary)
                if let detail = candidate.detail, !detail.isEmpty {
                    Text(detail)
                        .font(WurdaTypography.small)
                        .foregroundStyle(WurdaColor.textSecondary)
                }
                Text(runes)
                    .wurdaRunicFont(baseSize: WurdaFontMetrics.smallSize, relativeTo: .footnote, fontName: activeRunicFontName)
                    .foregroundStyle(WurdaColor.textMuted)
            }
            Spacer(minLength: WurdaSpace.s2)
            LabelPill(AppFormatting.attestationStatus(for: candidate.label))
        }
        .frame(maxWidth: .infinity, minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
        .padding(.vertical, WurdaSpace.s2)
        .contentShape(Rectangle())
    }

    private func runRead(immediate: Bool = false) {
        workTask?.cancel()
        let query = trimmedRunes
        guard !query.isEmpty else {
            loadGate.reset()
            readResult = nil
            errorMessage = nil
            return
        }
        let pairing = selectedPairingId
        let key = ReadKey(query: query, pairing: pairing, packGeneration: appState.packGeneration)
        guard loadGate.shouldLoad(for: key) else { return }
        guard let engine = appState.engine else { return }

        workTask = Task {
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
                errorMessage = nil
                loadGate.markLoaded(for: key)
            } catch {
                guard !Task.isCancelled else { return }
                readResult = nil
                loadGate.markFailed(for: key)
                errorMessage = "Could not read these runes."
            }
        }
    }
}
#endif

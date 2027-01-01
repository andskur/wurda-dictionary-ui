#if os(iOS)
import SwiftUI
import UIKit
import Wurda
import WurdaDesign
import WurdaDesignUI
import WurdaDictionaryCore

public struct RunesWriteView: View {
    @Bindable var appState: AppState

    @Environment(\.wurdaAccent) private var accent
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private struct WriteKey: Equatable, Sendable {
        let query: String
        let pairing: String
        let bindrunes: Bool
        let packGeneration: Int
    }

    @State private var inputText: String
    @State private var selectedPairingId: String
    @State private var useBindrunes = false
    @State private var result: WriteResult?
    @State private var attestations: [Attestation] = []
    @State private var errorMessage: String?
    @State private var copiedNotice = false
    @State private var loadGate = ScreenLoadGate<WriteKey>()
    @State private var workTask: Task<Void, Never>?

    public init(appState: AppState) {
        self.appState = appState
        self._inputText = State(initialValue: appState.config.runesWriteExample)
        self._selectedPairingId = State(initialValue: RunicCatalogHelper.defaultPairingId(from: appState.catalog, config: appState.config))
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

    private var trimmedInput: String {
        inputText.trimmingCharacters(in: .whitespacesAndNewlines)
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
                                copiedNotice = false
                                runWrite(immediate: true)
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
                TextField("\(appState.config.languageName) word or name", text: $inputText)
                    .font(WurdaTypography.lemmaList)
                    .foregroundStyle(WurdaColor.textPrimary)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit {
                        KeyboardDismissal.dismiss()
                        runWrite(immediate: true)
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
                    .accessibilityLabel("\(appState.config.languageName) word or name")

                Text(appState.config.runesWriteHintText)
                    .font(WurdaTypography.small)
                    .foregroundStyle(WurdaColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let errorMessage {
                RuneAwareText.bodyText(errorMessage)
                    .font(WurdaTypography.body)
                    .foregroundStyle(accent.accent)
            } else if let result {
                RunePanel(
                    runes: result.text,
                    transliteration: result.transliteration,
                    scriptName: activeScriptName,
                    status: AppFormatting.attestationStatus(for: result.label),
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

                HStack(spacing: WurdaSpace.s3) {
                    Button {
                        UIPasteboard.general.string = result.text
                        copiedNotice = true
                    } label: {
                        Text(copiedNotice ? "Copied" : "Copy runes")
                            .font(WurdaTypography.bodySemibold)
                            .foregroundStyle(accent.onAccent)
                            .padding(.horizontal, WurdaSpace.s4)
                            .frame(minHeight: WurdaLayout.minTouchTarget)
                            .background(
                                RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                                    .fill(accent.accent)
                            )
                    }
                    .buttonStyle(.plain)
                    .wurdaPointerHover()

                    if let rendered = renderShareImage(result) {
                        ShareLink(
                            item: rendered,
                            preview: SharePreview(result.transliteration, image: rendered)
                        ) {
                            Text("Share image")
                                .font(WurdaTypography.bodySemibold)
                                .foregroundStyle(WurdaColor.textPrimary)
                                .padding(.horizontal, WurdaSpace.s4)
                                .frame(minHeight: WurdaLayout.minTouchTarget)
                                .background(
                                    RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                                        .fill(WurdaColor.bgCard)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                                        .stroke(WurdaColor.border, lineWidth: 1)
                                )
                        }
                        .wurdaPointerHover()
                    }
                }

                let useSideBySide = UIDevice.current.userInterfaceIdiom == .pad
                    && horizontalSizeClass == .regular
                    && !dynamicTypeSize.isAccessibilitySize
                    && attestations.first != nil

                if useSideBySide, let first = attestations.first {
                    HStack(alignment: .top, spacing: WurdaSpace.s4) {
                        whyRunesCard(result)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        onRealObjectCard(first)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                } else {
                    whyRunesCard(result)

                    if let first = attestations.first {
                        onRealObjectCard(first)
                    }
                }
            }
        }
        .onAppear {
            if !variants.contains(where: { $0.pairingId == selectedPairingId }) {
                selectedPairingId = RunicCatalogHelper.defaultPairingId(from: appState.catalog, config: appState.config)
            }
            runWrite()
        }
        .onChange(of: inputText) { _, _ in
            copiedNotice = false
            runWrite()
        }
        .onChange(of: useBindrunes) { _, _ in
            copiedNotice = false
            runWrite(immediate: true)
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
                }

                if !result.warnings.isEmpty {
                    ForEach(Array(result.warnings.enumerated()), id: \.offset) { _, warning in
                        RuneAwareText.smallText(warning.message)
                            .font(WurdaTypography.small)
                            .foregroundStyle(accent.accent)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Text(appState.config.orthographyNote)
                    .font(WurdaTypography.small)
                    .foregroundStyle(WurdaColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func onRealObjectCard(_ first: Attestation) -> some View {
        NavigationLink(value: InscriptionRoute(idOrSignum: first.inscriptionId)) {
            SectionCard(title: "On a real object") {
                VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                    let form = AppFormatting.cleanAttestationForm(first)
                    let label = first.kind == .compound ? "in \(form)" : form
                    Text("\(first.objectTypeEn ?? "Inscription") (\(first.signum)) spells this word \(label).")
                        .font(WurdaTypography.body)
                        .foregroundStyle(WurdaColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let runes = first.runes, !runes.isEmpty {
                        Text(runes)
                            .wurdaRunicFont(baseSize: WurdaFontMetrics.bodySize, relativeTo: .body, fontName: activeRunicFontName)
                            .foregroundStyle(WurdaColor.textPrimary)
                    }
                    Text(appState.config.inscriptionsCredit)
                        .font(WurdaTypography.small)
                        .foregroundStyle(WurdaColor.textMuted)
                }
            }
        }
        .buttonStyle(.plain)
        .wurdaPointerHover()
    }

    private func runWrite(immediate: Bool = false) {
        workTask?.cancel()
        let query = trimmedInput
        guard !query.isEmpty else {
            loadGate.reset()
            result = nil
            attestations = []
            errorMessage = nil
            return
        }
        let pairing = selectedPairingId
        let bindrunes = effectiveBindrunes
        let key = WriteKey(query: query, pairing: pairing, bindrunes: bindrunes, packGeneration: appState.packGeneration)
        guard loadGate.shouldLoad(for: key) else { return }
        guard let engine = appState.engine else { return }

        workTask = Task {
            if !immediate {
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard !Task.isCancelled else { return }
            do {
                let writeRes = try await engine.write(WriteRequest(
                    textOrId: query,
                    pairing: pairing,
                    separator: .space,
                    direction: nil,
                    maxAlternatives: 3,
                    trace: true,
                    bindrunes: bindrunes
                ))
                guard !Task.isCancelled else { return }
                result = writeRes
                errorMessage = nil

                let attRes = try? await engine.attestations(query)
                guard !Task.isCancelled else { return }
                attestations = attRes?.attestations ?? []
                loadGate.markLoaded(for: key)
            } catch {
                guard !Task.isCancelled else { return }
                result = nil
                attestations = []
                loadGate.markFailed(for: key)
                errorMessage = "Could not turn this text into \(activeScriptName) runes. Enter a \(appState.config.languageName) word or name."
            }
        }
    }

    @MainActor
    private func renderShareImage(_ writeResult: WriteResult) -> Image? {
        let runesFont: Font = activeRunicFontName.map { .custom($0, size: 42) }
            ?? Font(WurdaTypography.runicCTFont(WurdaFonts.wurdaRunes, size: 42))
        let card = VStack(alignment: .leading, spacing: 12) {
            Text(writeResult.text)
                .font(runesFont)
                .foregroundStyle(Color(red: 0.96, green: 0.95, blue: 0.92))
            Text(writeResult.transliteration)
                .font(.custom(WurdaFonts.sourceSerifRegular.postScriptName, size: 22))
                .foregroundStyle(Color(red: 0.78, green: 0.75, blue: 0.70))
            Text("\(writeResult.label.kind.rawValue) \u{00B7} \(activeScriptName)")
                .font(.custom(WurdaFonts.interSemiBold.postScriptName, size: 14))
                .foregroundStyle(Color(red: 0.78, green: 0.75, blue: 0.70))
        }
        .padding(32)
        .frame(width: 600, alignment: .leading)
        .background(Color(red: 0.11, green: 0.10, blue: 0.09))

        let renderer = ImageRenderer(content: card)
        renderer.scale = 2.0
        guard let uiImage = renderer.uiImage else { return nil }
        return Image(uiImage: uiImage)
    }
}
#endif

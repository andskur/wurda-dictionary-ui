import SwiftUI
import Wurda
import WurdaDesign
import WurdaDesignUI

/// Shared runic inscription detail view reusable on iPhone, iPad, and Mac.
public struct InscriptionPageView: View {
    @Environment(\.wurdaAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.macScrollRestoration) private var macScrollRestoration

    private struct InscriptionLoadKey: Equatable, Sendable {
        let idOrSignum: String
        let packGeneration: Int
    }

    @Bindable var appState: AppState
    let idOrSignum: String
    let maxWidth: CGFloat
    let onOpenWord: (String) -> Void
    let onOpenInscription: ((String) -> Void)?
    let onLoadedInscription: ((String, String?) -> Void)?

    @State private var inscription: InscriptionResult?
    @State private var bindruneCombinations: [BindruneCombination]?
    @State private var entryLemmasByID: [String: String] = [:]
    @State private var photoContent: InscriptionPhotoContent = .none
    @State private var loadGate = ScreenLoadGate<InscriptionLoadKey>()
    @State private var isLoading = true
    @State private var loadError: String?

    public init(
        appState: AppState,
        idOrSignum: String,
        maxWidth: CGFloat = 700,
        onOpenWord: @escaping (String) -> Void,
        onOpenInscription: ((String) -> Void)? = nil,
        onLoadedInscription: ((String, String?) -> Void)? = nil
    ) {
        self.appState = appState
        self.idOrSignum = idOrSignum
        self.maxWidth = maxWidth
        self.onOpenWord = onOpenWord
        self.onOpenInscription = onOpenInscription
        self.onLoadedInscription = onLoadedInscription
    }

    private var hasPhotos: Bool {
        if case .photos(let items) = photoContent {
            return !items.isEmpty
        }
        return false
    }

    public var body: some View {
        GeometryReader { proxy in
            let useTwoColumns: Bool = {
                #if os(watchOS)
                return false
                #else
                return hasPhotos && proxy.size.width >= 700 && !dynamicTypeSize.isAccessibilitySize
                #endif
            }()
            let containerWidth = useTwoColumns ? max(maxWidth, 1060) : maxWidth

            ScrollView {
                VStack(alignment: .leading, spacing: WurdaSpace.s4) {
                    if isLoading {
                        ProgressView("Loading inscription...")
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, WurdaSpace.s6)
                    } else if let loadError {
                        Text(loadError)
                            .font(WurdaTypography.body)
                            .foregroundStyle(accent.accent)
                    } else if let inscription {
                        content(inscription, useTwoColumns: useTwoColumns, availableWidth: min(proxy.size.width, containerWidth))
                    }
                }
                .padding(.horizontal, useTwoColumns ? WurdaSpace.s5 : WurdaSpace.s4)
                .padding(.vertical, WurdaSpace.s3)
                .frame(maxWidth: containerWidth, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
                .macScrollRestorationBridge(
                    context: macScrollRestoration,
                    localContentReady: !isLoading && inscription != nil
                )
            }
            .scrollDismissesKeyboard(.immediately)
            .background(WurdaColor.bgPage)
        }
        .background(WurdaColor.bgPage)
        .task(id: InscriptionLoadKey(idOrSignum: idOrSignum, packGeneration: appState.packGeneration)) {
            await loadInscription()
        }
    }

    @ViewBuilder
    private func content(_ ins: InscriptionResult, useTwoColumns: Bool, availableWidth: CGFloat) -> some View {
        headerSection(ins)

        if useTwoColumns {
            #if !os(watchOS)
            let columnWidth = max((availableWidth - (WurdaSpace.s5 * 2) - WurdaSpace.s5) / 2, 260)
            HStack(alignment: .top, spacing: WurdaSpace.s5) {
                InscriptionPhotoCardView(
                    signum: ins.signum,
                    content: photoContent,
                    maxImageHeight: 480,
                    availableWidth: columnWidth
                )
                .frame(maxWidth: .infinity, alignment: .topLeading)

                VStack(alignment: .leading, spacing: WurdaSpace.s4) {
                    detailsSections(ins, includeLinkOnlyCard: false)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            #else
            detailsSections(ins, includeLinkOnlyCard: false)
            #endif
        } else {
            #if !os(watchOS)
            if hasPhotos {
                InscriptionPhotoCardView(
                    signum: ins.signum,
                    content: photoContent,
                    maxImageHeight: 210,
                    availableWidth: max(availableWidth - (WurdaSpace.s4 * 2), 240)
                )
            }
            #endif
            detailsSections(ins, includeLinkOnlyCard: true)
        }
    }

    @ViewBuilder
    private func headerSection(_ ins: InscriptionResult) -> some View {
        let title = ins.object.findPlace.place.flatMap { place in
            if let obj = ins.object.objectTypeEn {
                return "\(place) \(obj)"
            }
            return place
        } ?? ins.object.objectTypeEn ?? ins.signum

        Text(title)
            .font(WurdaTypography.title)
            .foregroundStyle(WurdaColor.textPrimary)
            .wurdaSelectableText()
            .accessibilityAddTraits(.isHeader)

        let placeParts = AppFormatting.formatDetailFindPlace(signum: ins.signum, findPlace: ins.object.findPlace)
        let objectText: String? = {
            if let obj = ins.object.objectTypeEn {
                return ins.object.lost ? "\(obj), now lost" : obj
            }
            return ins.object.lost ? "now lost" : nil
        }()
        let dating = AppFormatting.formatDatingEn(ins.dating.text)
        let metaLine = [
            ins.signum,
            objectText,
            placeParts.isEmpty ? nil : placeParts.joined(separator: ", "),
            dating.isEmpty ? nil : dating,
        ].compactMap { $0 }.joined(separator: " \u{00B7} ")

        Text(metaLine)
            .font(WurdaTypography.small)
            .foregroundStyle(WurdaColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .wurdaSelectableText()
    }

    @ViewBuilder
    private func detailsSections(_ ins: InscriptionResult, includeLinkOnlyCard: Bool) -> some View {

        let cleanTranslit = AppFormatting.cleanRundataText(ins.transliteration)
        let trimmedRunes = ins.runes?.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNote = ins.runesNote?.trimmingCharacters(in: .whitespacesAndNewlines)
        let runicFontName = appState.config.inscriptionRunicFontName(runeVariant: ins.runeVariant)
        if let runes = trimmedRunes, !runes.isEmpty {
            VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                #if !os(watchOS)
                if runicFontName == nil && BindruneHelper.hasBindrune(runes) {
                    BindruneInscriptionPanel(
                        runes: runes,
                        transliteration: cleanTranslit,
                        status: .attested,
                        combinations: bindruneCombinations
                    )
                } else {
                    RunePanel(
                        runes: runes,
                        transliteration: cleanTranslit,
                        scriptName: "",
                        status: .attested,
                        runicFontName: runicFontName
                    )
                }
                #else
                RunePanel(
                    runes: runes,
                    transliteration: cleanTranslit,
                    scriptName: "",
                    status: .attested,
                    runicFontName: runicFontName
                )
                #endif
                if let note = trimmedNote, !note.isEmpty {
                    Text(note)
                        .font(WurdaTypography.small)
                        .foregroundStyle(WurdaColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .wurdaSelectableText()
                }
            }
        } else {
            VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                    if !cleanTranslit.isEmpty {
                        Text(cleanTranslit)
                            .font(WurdaTypography.lemmaList)
                            .foregroundStyle(WurdaColor.runePanelFg)
                            .fixedSize(horizontal: false, vertical: true)
                            .wurdaSelectableText()
                    }
                    LabelPill(.attested)
                    Text(AppFormatting.formatNoRunesReason(ins.runesReason))
                        .font(WurdaTypography.small)
                        .foregroundStyle(WurdaColor.runePanelMeta)
                        .fixedSize(horizontal: false, vertical: true)
                        .wurdaSelectableText()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(WurdaSpace.s5)
                .background(
                    RoundedRectangle(cornerRadius: WurdaRadius.runePanel, style: .continuous)
                        .fill(WurdaColor.runePanelBg)
                )
                if let note = trimmedNote, !note.isEmpty {
                    Text(note)
                        .font(WurdaTypography.small)
                        .foregroundStyle(WurdaColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .wurdaSelectableText()
                }
            }
        }

        if let english = ins.readings.first(where: { $0.kind == "english" }) {
            if appState.config.showTranslationCard {
                SectionCard(title: "Translation") {
                    Text(english.text)
                        .font(WurdaTypography.body)
                        .foregroundStyle(WurdaColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .wurdaSelectableText()
                }
            } else {
                Text(english.text)
                    .font(WurdaTypography.body)
                    .foregroundStyle(WurdaColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .wurdaSelectableText()
            }
        }

        if appState.config.showNormalizedReadingCard,
           let normalized = ins.readings.first(where: { $0.kind == "fvn" }) ?? ins.readings.first(where: { $0.kind == "fornspr" }) {
            SectionCard(title: AppFormatting.formatReadingLabel(normalized.kind)) {
                Text(normalized.text)
                    .font(WurdaTypography.lemmaForm)
                    .foregroundStyle(WurdaColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .wurdaSelectableText()
            }
        }

        #if !os(watchOS)
        if appState.config.mapSubdirectory != nil {
            WhereFoundMapCardView(
                appState: appState,
                inscription: ins,
                onOpenInscription: onOpenInscription
            )
        }
        #endif

        let linkedTokens = ins.tokens.filter { !$0.links.isEmpty }
        if !linkedTokens.isEmpty {
            SectionCard(title: "Words in the dictionary") {
                VStack(spacing: 0) {
                    ForEach(Array(linkedTokens.enumerated()), id: \.offset) { idx, token in
                        if let link = token.links.first {
                            Button {
                                onOpenWord(link.entry)
                            } label: {
                                HStack(alignment: .firstTextBaseline, spacing: WurdaSpace.s3) {
                                    Text(AppFormatting.cleanInscriptionToken(token))
                                        .font(WurdaTypography.small)
                                        .foregroundStyle(WurdaColor.textSecondary)
                                        .frame(minWidth: 72, alignment: .leading)
                                    Text(WurdaTypography.lemmaDisplayString(entryLemmasByID[link.entry] ?? link.matchedForm))
                                        .font(WurdaTypography.lemmaList)
                                        .foregroundStyle(accent.accent)
                                    Spacer(minLength: WurdaSpace.s2)
                                }
                                .frame(maxWidth: .infinity, minHeight: WurdaLayout.minTouchTarget)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .wurdaPointerHover()

                            if idx < linkedTokens.count - 1 {
                                Divider().overlay(WurdaColor.border)
                            }
                        }
                    }
                }
            }
        }

        #if !os(watchOS)
        if includeLinkOnlyCard, case .linkOnly = photoContent {
            InscriptionPhotoCardView(signum: ins.signum, content: photoContent)
        }
        #endif

        Text(appState.config.inscriptionsCredit)
            .font(WurdaTypography.small)
            .foregroundStyle(WurdaColor.textMuted)
    }

    private func displayTitle(for loaded: InscriptionResult) -> String {
        loaded.object.findPlace.place.flatMap { place in
            if let obj = loaded.object.objectTypeEn {
                return "\(place) \(obj)"
            }
            return place
        } ?? loaded.object.objectTypeEn ?? loaded.signum
    }

    private func loadInscription() async {
        let key = InscriptionLoadKey(idOrSignum: idOrSignum, packGeneration: appState.packGeneration)
        if !loadGate.shouldLoad(for: key) {
            isLoading = false
            if let inscription {
                onLoadedInscription?(displayTitle(for: inscription), inscription.runes)
            }
            return
        }

        if loadGate.shouldClearExistingContent(for: key) {
            loadGate.reset()
            inscription = nil
            bindruneCombinations = nil
            entryLemmasByID = [:]
            photoContent = .none
            onLoadedInscription?(idOrSignum, nil)
            isLoading = true
        } else if inscription == nil {
            isLoading = true
        }
        loadError = nil

        guard let engine = appState.engine else {
            loadError = "Dictionary engine is unavailable."
            loadGate.markFailed(for: key)
            onLoadedInscription?(idOrSignum, nil)
            isLoading = false
            return
        }
        do {
            let loaded = try await engine.inscription(idOrSignum)
            guard !Task.isCancelled else { return }
            let resolvedPhotos = await appState.photosContent(for: loaded.id)
            guard !Task.isCancelled else { return }
            inscription = loaded
            photoContent = resolvedPhotos
            if BindruneHelper.hasBindrune(loaded.runes),
               let scriptId = BindruneHelper.scriptId(for: loaded) {
                bindruneCombinations = (try? await engine.bindrunes(scriptId))?.combinations
            } else {
                bindruneCombinations = nil
            }
            onLoadedInscription?(displayTitle(for: loaded), loaded.runes)
            if let index = appState.wordIndex {
                var map: [String: String] = [:]
                for entry in index.entries {
                    map[entry.id] = entry.lemma
                }
                entryLemmasByID = map
            }
            loadGate.markLoaded(for: key)
        } catch {
            guard !Task.isCancelled else { return }
            loadGate.markFailed(for: key)
            onLoadedInscription?(idOrSignum, nil)
            loadError = "Could not open this inscription."
        }
        isLoading = false
    }
}

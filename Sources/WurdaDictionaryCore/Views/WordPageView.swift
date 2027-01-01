import SwiftUI
import Wurda
import WurdaDesign
import WurdaDesignUI

/// Shared word detail page rendered in one column on narrow panes (including all iPhones)
/// and two columns on wide iPad and Mac panes.
public struct WordPageView: View {
    @Environment(\.wurdaAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.macScrollRestoration) private var macScrollRestoration

    private struct WordLoadKey: Equatable, Sendable {
        let entryIDOrLemma: String
        let languageCode: String
        let packGeneration: Int
    }

    @Bindable var appState: AppState
    let entryIDOrLemma: String
    let allowTwoColumns: Bool
    let showsInlineSaveButton: Bool
    let onOpenWord: (String) -> Void
    let onOpenInscription: (String) -> Void
    let onOpenDescendants: (DescendantsRoute) -> Void
    let onLoadedDetail: ((EntryDetail?) -> Void)?

    @State private var detail: EntryDetail?
    @State private var ambiguous: [EntrySummary] = []
    @State private var paradigmData: ParadigmGridBuilder.ViewData?
    @State private var descendantsResult: DescendantsResult?
    @State private var loadGate = ScreenLoadGate<WordLoadKey>()
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var showWhyRunes = false
    @State private var showDraftPicker = false
    @State private var draftConfirmation: String?

    public init(
        appState: AppState,
        entryIDOrLemma: String,
        allowTwoColumns: Bool,
        showsInlineSaveButton: Bool = false,
        onOpenWord: @escaping (String) -> Void,
        onOpenInscription: @escaping (String) -> Void,
        onOpenDescendants: @escaping (DescendantsRoute) -> Void,
        onLoadedDetail: ((EntryDetail?) -> Void)? = nil
    ) {
        self.appState = appState
        self.entryIDOrLemma = entryIDOrLemma
        self.allowTwoColumns = allowTwoColumns
        self.showsInlineSaveButton = showsInlineSaveButton
        self.onOpenWord = onOpenWord
        self.onOpenInscription = onOpenInscription
        self.onOpenDescendants = onOpenDescendants
        self.onLoadedDetail = onLoadedDetail
    }

    public var body: some View {
        GeometryReader { proxy in
            let hasLeftCards: Bool = {
                guard let detail else { return false }
                let hasRunes = detail.runes.map { !$0.text.isEmpty } ?? false
                let hasForms = paradigmData.map { !$0.isEmpty } ?? false
                let hasNoTable = detail.noTableReason.map { !$0.isEmpty } ?? false
                let hasGroupedMeanings = appState.config.showGroupedMeaningsCard && !AppFormatting.groupSensesBySource(detail.senses).isEmpty
                return hasRunes || hasForms || hasNoTable || hasGroupedMeanings
            }()
            let useTwoColumns = WordPageLayout.usesTwoColumns(
                availableWidth: proxy.size.width,
                allowTwoColumns: allowTwoColumns,
                isAccessibilitySize: dynamicTypeSize.isAccessibilitySize,
                hasLeftColumnCards: hasLeftCards
            )

            ScrollView {
                VStack(alignment: .leading, spacing: WurdaSpace.s4) {
                    if isLoading {
                        ProgressView("Loading word...")
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, WurdaSpace.s6)
                    } else if let loadError {
                        Text(loadError)
                            .font(WurdaTypography.body)
                            .foregroundStyle(accent.accent)
                    } else if !ambiguous.isEmpty {
                        ambiguousList
                    } else if let detail {
                        if useTwoColumns {
                            wideWordContent(detail)
                        } else {
                            narrowWordContent(detail)
                        }
                    }
                }
                .padding(.horizontal, useTwoColumns ? WurdaSpace.s5 : WurdaSpace.s4)
                .padding(.vertical, useTwoColumns ? WurdaSpace.s4 : WurdaSpace.s3)
                .frame(maxWidth: useTwoColumns ? 1100 : 700, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
                .macScrollRestorationBridge(
                    context: macScrollRestoration,
                    localContentReady: !isLoading && (detail != nil || !ambiguous.isEmpty)
                )
            }
            .scrollDismissesKeyboard(.immediately)
            .background(WurdaColor.bgPage)
        }
        .sheet(isPresented: $showDraftPicker) {
            if let detail, let paradigmData {
                draftFormPickerSheet(detail: detail, paradigmData: paradigmData)
            }
        }
        .task(id: WordLoadKey(
            entryIDOrLemma: entryIDOrLemma,
            languageCode: appState.config.languageCode,
            packGeneration: appState.packGeneration
        )) {
            await loadWord()
        }
    }

    private var ambiguousList: some View {
        VStack(alignment: .leading, spacing: WurdaSpace.s3) {
            Text("Several entries match \u{201C}\(entryIDOrLemma)\u{201D}")
                .font(WurdaTypography.heading)
                .foregroundStyle(WurdaColor.textPrimary)

            ForEach(ambiguous, id: \.id) { item in
                Button {
                    onOpenWord(item.id)
                } label: {
                    ResultRow(
                        lemma: AppFormatting.displayLemma(item.lemma, label: item.label),
                        gloss: item.glossPreview,
                        partOfSpeech: AppFormatting.humanClassLine(
                            pos: item.pos,
                            gender: item.gender,
                            wordClass: item.class,
                            lemma: item.lemma,
                            config: appState.config
                        ),
                        status: AppFormatting.attestationStatus(for: item.label)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .wurdaPointerHover()
                Divider().overlay(WurdaColor.border)
            }
        }
    }

    @ViewBuilder
    private func wideWordContent(_ detail: EntryDetail) -> some View {
        let lemmaText = AppFormatting.displayLemma(detail.lemma, label: detail.label)
        let classLine = AppFormatting.humanClassLine(
            pos: detail.pos,
            gender: detail.gender,
            wordClass: detail.class,
            lemma: detail.lemma,
            config: appState.config
        )
        let status = AppFormatting.attestationStatus(for: detail.label)
        let primaryGloss = AppFormatting.primaryGlossText(from: detail.senses)
        let groupedSenses = AppFormatting.groupSensesBySource(detail.senses)

        VStack(alignment: .leading, spacing: WurdaSpace.s2) {
            HStack(alignment: .firstTextBaseline, spacing: WurdaSpace.s3) {
                Text(WurdaTypography.lemmaDisplayString(lemmaText))
                    .font(WurdaTypography.headword)
                    .foregroundStyle(WurdaColor.textPrimary)
                    .wurdaSelectableText()
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityLabel("\(lemmaText), \(status.displayName)")

                LabelPill(status)

                if showsInlineSaveButton {
                    Spacer(minLength: WurdaSpace.s2)
                    inlineSaveButton(for: detail)
                }
            }

            if !classLine.isEmpty {
                Text(classLine)
                    .font(WurdaTypography.body)
                    .foregroundStyle(WurdaColor.textSecondary)
                    .wurdaSelectableText()
            }

            if !appState.config.showGroupedMeaningsCard || groupedSenses.isEmpty {
                meaningsBlock(detail)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        HStack(alignment: .top, spacing: WurdaSpace.s4) {
            // Left column: Multi-source Meanings (when enabled), Runes, Regional, and Forms
            VStack(alignment: .leading, spacing: WurdaSpace.s4) {
                if appState.config.showGroupedMeaningsCard && !groupedSenses.isEmpty {
                    groupedMeaningsCard(groupedSenses)
                }

                if let runes = detail.runes, !runes.text.isEmpty {
                    runesBlock(runes)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("word-card-runes")
                }

                if let regional = detail.regional, !regional.isEmpty {
                    regionalCards(regional)
                }

                if let paradigmData, !paradigmData.isEmpty {
                    formsCard(detail: detail, lemmaText: lemmaText, paradigmData: paradigmData)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("word-card-forms")
                } else if let reason = detail.noTableReason, !reason.isEmpty {
                    noTableCard(reason)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)

            // Right column: Carved on, Descendants, and Etymology
            VStack(alignment: .leading, spacing: WurdaSpace.s4) {
                if let attestations = detail.attestations, !attestations.isEmpty {
                    carvedOnCard(detail: detail, attestations: attestations, carvedSummary: detail.carvedOn)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("word-card-carved-on")
                }

                if let descendantsResult, !descendantsResult.nodes.isEmpty {
                    descendantsCard(
                        detail: detail,
                        lemmaText: lemmaText,
                        primaryGloss: primaryGloss,
                        descendantsResult: descendantsResult
                    )
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("word-card-descendants")
                }

                etymologyCard(detail)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("word-card-etymology")
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func narrowWordContent(_ detail: EntryDetail) -> some View {
        let lemmaText = AppFormatting.displayLemma(detail.lemma, label: detail.label)
        let classLine = AppFormatting.humanClassLine(
            pos: detail.pos,
            gender: detail.gender,
            wordClass: detail.class,
            lemma: detail.lemma,
            config: appState.config
        )
        let primaryGloss = AppFormatting.primaryGlossText(from: detail.senses)
        let groupedSenses = AppFormatting.groupSensesBySource(detail.senses)

        // 1. Headword and label
        if showsInlineSaveButton {
            HStack(alignment: .top, spacing: WurdaSpace.s2) {
                HeadwordHeader(
                    lemma: detail.lemma,
                    status: AppFormatting.attestationStatus(for: detail.label),
                    classLine: classLine
                )
                Spacer(minLength: WurdaSpace.s2)
                inlineSaveButton(for: detail)
            }
        } else {
            HeadwordHeader(
                lemma: detail.lemma,
                status: AppFormatting.attestationStatus(for: detail.label),
                classLine: classLine
            )
        }

        // 2. Meaning(s)
        if appState.config.showGroupedMeaningsCard && !groupedSenses.isEmpty {
            groupedMeaningsCard(groupedSenses)
        } else {
            meaningsBlock(detail)
        }

        // 3. Runes with optional variants and "Why these runes"
        if let runes = detail.runes, !runes.text.isEmpty {
            runesBlock(runes)
        }

        // 4. Real carvings ("Carved on")
        if let attestations = detail.attestations, !attestations.isEmpty {
            carvedOnCard(detail: detail, attestations: attestations, carvedSummary: detail.carvedOn)
        }

        // 5. All forms (plain selectable text, never buttons)
        if let paradigmData, !paradigmData.isEmpty {
            formsCard(detail: detail, lemmaText: lemmaText, paradigmData: paradigmData)
        } else if let reason = detail.noTableReason, !reason.isEmpty {
            noTableCard(reason)
        }

        // 6. Regional evidence (e.g., Old Gutnish)
        if let regional = detail.regional, !regional.isEmpty {
            regionalCards(regional)
        }

        // 7 & 8. Descendants and Etymology (order configured per app; PGmc default is Descendants first)
        if appState.config.wordPageSectionOrder == .etymologyBeforeDescendants {
            etymologyCard(detail)
            if let descendantsResult, !descendantsResult.nodes.isEmpty {
                descendantsCard(
                    detail: detail,
                    lemmaText: lemmaText,
                    primaryGloss: primaryGloss,
                    descendantsResult: descendantsResult
                )
            }
        } else {
            if let descendantsResult, !descendantsResult.nodes.isEmpty {
                descendantsCard(
                    detail: detail,
                    lemmaText: lemmaText,
                    primaryGloss: primaryGloss,
                    descendantsResult: descendantsResult
                )
            }
            etymologyCard(detail)
        }
    }

    private func inlineSaveButton(for detail: EntryDetail) -> some View {
        let isSaved = appState.isSaved(detail.id)
        return Button {
            appState.toggleSaved(detail.id)
        } label: {
            Label(
                isSaved ? "Saved" : "Save",
                systemImage: isSaved ? "bookmark.fill" : "bookmark"
            )
            .labelStyle(.titleAndIcon)
            .font(WurdaTypography.bodySemibold)
            .foregroundStyle(accent.accent)
            .padding(.horizontal, WurdaSpace.s3)
            .frame(minHeight: WurdaLayout.minTouchTarget)
            .background(
                Capsule()
                    .fill(WurdaColor.bgCard)
            )
            .overlay(
                Capsule()
                    .stroke(WurdaColor.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .wurdaPointerHover()
        .accessibilityIdentifier("word-inline-save-button")
    }

    private func meaningsBlock(_ detail: EntryDetail) -> some View {
        let englishSenses: [(id: String, text: String)] = detail.senses.compactMap { sense in
            let glossText = AppFormatting.senseGlossText(from: sense)
            guard !glossText.isEmpty else { return nil }
            return (id: sense.id, text: glossText)
        }
        return VStack(alignment: .leading, spacing: WurdaSpace.s1) {
            ForEach(Array(englishSenses.enumerated()), id: \.element.id) { idx, sense in
                Text(englishSenses.count > 1 ? "\(idx + 1). \(sense.text)" : sense.text)
                    .font(WurdaTypography.body)
                    .foregroundStyle(WurdaColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .wurdaSelectableText()
            }
        }
    }

    private func groupedMeaningsCard(_ groups: [AppFormatting.GlossSourceGroup]) -> some View {
        SectionCard(title: "Meanings") {
            VStack(alignment: .leading, spacing: WurdaSpace.s3) {
                ForEach(Array(groups.enumerated()), id: \.element.id) { idx, group in
                    if idx > 0 {
                        Divider().overlay(WurdaColor.border)
                    }
                    VStack(alignment: .leading, spacing: WurdaSpace.s1) {
                        Text(group.glosses.joined(separator: "; "))
                            .font(WurdaTypography.body)
                            .foregroundStyle(WurdaColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .wurdaSelectableText()
                        Text(group.label)
                            .font(WurdaTypography.small)
                            .foregroundStyle(WurdaColor.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                            .wurdaSelectableText()
                    }
                }
            }
        }
    }

    private func runesBlock(_ runes: WriteResult) -> some View {
        let primaryVariantScriptId = runes.variants?.first(where: { $0.pairingId == runes.pairing.id })?.scriptId
        let primaryFontName = appState.config.customRunicFontName(forScriptId: primaryVariantScriptId)
        let extraVariants = appState.config.showWordVariantRunes
            ? (runes.variants ?? []).filter { $0.pairingId != runes.pairing.id }
            : []

        return VStack(alignment: .leading, spacing: WurdaSpace.s2) {
            VStack(alignment: .leading, spacing: 0) {
                RunePanel(
                    runes: runes.text,
                    transliteration: runes.transliteration,
                    scriptName: appState.config.scriptName,
                    status: AppFormatting.attestationStatus(for: runes.label),
                    runicFontName: primaryFontName,
                    actionTitle: showWhyRunes ? "Hide rune notes" : "Why these runes",
                    action: { showWhyRunes.toggle() }
                )

                if !extraVariants.isEmpty {
                    VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                        Divider().overlay(WurdaColor.runePanelHover)
                        ForEach(extraVariants, id: \.pairingId) { variant in
                            let variantFont = appState.config.customRunicFontName(forScriptId: variant.scriptId)
                            HStack(alignment: .firstTextBaseline) {
                                Text(variant.scriptName)
                                    .font(WurdaTypography.small)
                                    .foregroundStyle(WurdaColor.runePanelMeta)
                                Spacer(minLength: WurdaSpace.s2)
                                Text(variant.text)
                                    .wurdaRunicFont(
                                        baseSize: WurdaFontMetrics.bodySize,
                                        relativeTo: .body,
                                        fontName: variantFont
                                    )
                                    .foregroundStyle(WurdaColor.runePanelFg)
                                    .wurdaSelectableText()
                            }
                        }
                    }
                    .padding(.horizontal, WurdaSpace.s5)
                    .padding(.bottom, WurdaSpace.s4)
                    .background(
                        RoundedRectangle(cornerRadius: WurdaRadius.runePanel, style: .continuous)
                            .fill(WurdaColor.runePanelBg)
                    )
                    .padding(.top, -WurdaSpace.s3)
                }
            }

            if showWhyRunes {
                SectionCard(title: "Why these runes", isAside: true) {
                    let notes = AppFormatting.formatRuneNotes(from: runes)
                    VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                        ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
                            RuneAwareText.smallText(note)
                                .font(WurdaTypography.small)
                                .foregroundStyle(WurdaColor.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                                .wurdaSelectableText()
                        }
                    }
                }
            }
        }
    }

    private func carvedOnCard(detail: EntryDetail, attestations: [Attestation], carvedSummary: CarvedOnSummary?) -> some View {
        SectionCard(title: "Carved on") {
            VStack(alignment: .leading, spacing: 0) {
                #if !os(watchOS)
                if appState.config.mapSubdirectory != nil {
                    let sampleIDs = Array(Set(attestations.map(\.inscriptionId)))
                    let totalCount = max(carvedSummary?.count ?? 0, sampleIDs.count)
                    WordCarvedOnMapView(
                        appState: appState,
                        entryID: detail.id,
                        displayLemma: AppFormatting.displayLemma(detail.lemma, label: detail.label),
                        sampleInscriptionIDs: sampleIDs,
                        totalInscriptionCount: totalCount
                    )
                }
                #endif

                VStack(alignment: .leading, spacing: WurdaSpace.s3) {
                if let summary = carvedSummary, summary.count > 0 {
                    let heading: String = {
                        var counts: [String] = []
                        if let v = summary.vikingAgeCount, v > 0 { counts.append("\(v) Viking Age") }
                        if let m = summary.medievalCount, m > 0 { counts.append("\(m) medieval") }
                        return counts.isEmpty
                            ? "\(summary.count) \(summary.count == 1 ? "inscription" : "inscriptions")"
                            : "\(summary.count) \(summary.count == 1 ? "inscription" : "inscriptions"): \(counts.joined(separator: ", "))"
                    }()
                    Text(heading)
                        .font(WurdaTypography.small)
                        .foregroundStyle(WurdaColor.textSecondary)
                }

                ForEach(Array(attestations.enumerated()), id: \.offset) { idx, att in
                    let hasPhoto = appState.hasBundledPhoto(for: att.inscriptionId)
                    let showsThumbs = appState.config.photosSubdirectory != nil || !appState.inscriptionIDsWithBundledPhoto.isEmpty
                    let carvedLabel: String = {
                        let form = AppFormatting.cleanAttestationForm(att)
                        return att.kind == .compound
                            ? "Carved: in \(form) (\(att.signum))"
                            : "Carved: \(form) (\(att.signum))"
                    }()
                    let objectLabel = att.objectTypeEn ?? "Inscription"
                    let place = AppFormatting.formatCompactAttestationPlace(signum: att.signum, rawFindPlace: att.findPlace)
                    let dating = AppFormatting.formatDatingEn(att.dating)
                    let metaLine = [
                        "\(objectLabel) (\(att.signum))",
                        place,
                        dating.isEmpty ? nil : dating,
                    ].compactMap { $0 }.joined(separator: ", ")

                    Button {
                        onOpenInscription(att.inscriptionId)
                    } label: {
                        HStack(alignment: .center, spacing: WurdaSpace.s3) {
                            #if !os(watchOS)
                            if showsThumbs {
                                #if os(macOS)
                                let thumbSize: CGFloat = 48
                                #else
                                let thumbSize: CGFloat = 56
                                #endif
                                InscriptionThumbnailView(
                                    thumbnailURL: appState.inscriptionThumbnailURL(for: att.inscriptionId),
                                    defaultKind: appState.defaultThumbnailKind(for: att.inscriptionId),
                                    isPhotosIndexReady: appState.hasLoadedPhotos,
                                    size: thumbSize
                                )
                            }
                            #endif

                            VStack(alignment: .leading, spacing: WurdaSpace.s1) {
                                if let runes = att.runes?.trimmingCharacters(in: .whitespacesAndNewlines), !runes.isEmpty {
                                    Text(runes)
                                        .wurdaRunicFont(baseSize: WurdaFontMetrics.bodySize, relativeTo: .body)
                                        .foregroundStyle(WurdaColor.textPrimary)
                                        .lineLimit(2)
                                } else {
                                    let fallback = AppFormatting.cleanRundataText(att.transliteration ?? att.tokenRaw)
                                    if !fallback.isEmpty {
                                        Text(fallback)
                                            .font(WurdaTypography.lemmaForm)
                                            .foregroundStyle(WurdaColor.textPrimary)
                                            .lineLimit(2)
                                    }
                                    Text(AppFormatting.formatNoRunesReason(att.runesReason))
                                        .font(WurdaTypography.small)
                                        .foregroundStyle(WurdaColor.textMuted)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Text(carvedLabel)
                                    .font(WurdaTypography.small.weight(.semibold))
                                    .foregroundStyle(WurdaColor.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(metaLine)
                                    .font(WurdaTypography.small)
                                    .foregroundStyle(WurdaColor.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxWidth: .infinity, minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(hasPhoto ? "\(carvedLabel), \(metaLine), has a photo" : "\(carvedLabel), \(metaLine)")
                    .wurdaPointerHover()

                    if idx < attestations.count - 1 {
                        Divider().overlay(WurdaColor.border)
                    }
                }

                Text(appState.config.inscriptionsCredit)
                    .font(WurdaTypography.small)
                    .foregroundStyle(WurdaColor.textMuted)
                }
            }
        }
    }

    private func noTableCard(_ reason: String) -> some View {
        SectionCard(title: "Forms") {
            Text(reason)
                .font(WurdaTypography.small)
                .foregroundStyle(WurdaColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .wurdaSelectableText()
        }
    }

    @ViewBuilder
    private func regionalCards(_ regions: [RegionalEvidence]) -> some View {
        ForEach(Array(regions.enumerated()), id: \.offset) { _, region in
            let sectionTitle = appState.config.secondaryLanguageSectionTitles[region.language]
                ?? "\(region.placeLabel) (\(region.languageName))"
            SectionCard(title: sectionTitle) {
                VStack(alignment: .leading, spacing: WurdaSpace.s3) {
                    ForEach(Array(region.words.enumerated()), id: \.element.entry.id) { idx, word in
                        if idx > 0 {
                            Divider().overlay(WurdaColor.border)
                        }
                        VStack(alignment: .leading, spacing: WurdaSpace.s1) {
                            HStack(alignment: .firstTextBaseline, spacing: WurdaSpace.s2) {
                                Text(WurdaTypography.lemmaDisplayString(word.entry.lemma))
                                    .font(WurdaTypography.lemmaList)
                                    .foregroundStyle(WurdaColor.textPrimary)
                                    .wurdaSelectableText()
                                if !word.entry.glossPreview.isEmpty {
                                    Text(word.entry.glossPreview)
                                        .font(WurdaTypography.body)
                                        .foregroundStyle(WurdaColor.textSecondary)
                                        .wurdaSelectableText()
                                }
                            }
                            if let printed = word.evidence.printed, !printed.isEmpty {
                                Text(printed)
                                    .font(WurdaTypography.small)
                                    .foregroundStyle(WurdaColor.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .wurdaSelectableText()
                            } else if !word.evidence.forms.isEmpty {
                                let formsText = word.evidence.forms.map(\.form).joined(separator: ", ")
                                Text(formsText)
                                    .font(WurdaTypography.small)
                                    .foregroundStyle(WurdaColor.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .wurdaSelectableText()
                            }
                        }
                    }
                }
            }
        }
    }

    private func formsCard(
        detail: EntryDetail,
        lemmaText: String,
        paradigmData: ParadigmGridBuilder.ViewData
    ) -> some View {
        SectionCard(title: "Forms") {
            VStack(alignment: .leading, spacing: WurdaSpace.s3) {
                Text("Every form in the table is reconstructed.")
                    .font(WurdaTypography.small)
                    .foregroundStyle(WurdaColor.textSecondary)

                if !paradigmData.summary.isEmpty {
                    VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                        ForEach(paradigmData.summary) { item in
                            HStack(alignment: .firstTextBaseline, spacing: WurdaSpace.s3) {
                                Text(item.label)
                                    .font(WurdaTypography.small)
                                    .fontWeight(.medium)
                                    .foregroundStyle(WurdaColor.textSecondary)
                                    .frame(width: 118, alignment: .leading)
                                plainSelectableForms(detail: detail, lemmaText: lemmaText, slotLabel: item.label, forms: item.forms)
                            }
                        }
                    }
                }

                ForEach(paradigmData.tables) { table in
                    if let title = table.title {
                        Text(title)
                            .font(WurdaTypography.bodySemibold)
                            .foregroundStyle(WurdaColor.textPrimary)
                            .padding(.top, WurdaSpace.s1)
                    }
                    ScrollView(.horizontal, showsIndicators: true) {
                        Grid(alignment: .leading, horizontalSpacing: WurdaSpace.s4, verticalSpacing: WurdaSpace.s2) {
                            GridRow {
                                Text(table.cornerHeader)
                                    .wurdaSectionHeadingStyle()
                                ForEach(table.columns, id: \.self) { col in
                                    Text(col)
                                        .wurdaSectionHeadingStyle()
                                }
                            }
                            Divider().gridCellUnsizedAxes(.horizontal).overlay(WurdaColor.border)
                            ForEach(Array(table.rows.enumerated()), id: \.element.id) { rowIdx, row in
                                GridRow {
                                    Text(row.label)
                                        .font(WurdaTypography.small)
                                        .fontWeight(.medium)
                                        .foregroundStyle(WurdaColor.textSecondary)
                                    ForEach(Array(row.cells.enumerated()), id: \.offset) { colIdx, cellForms in
                                        let colName = colIdx < table.columns.count ? table.columns[colIdx] : ""
                                        let slotLabel = [table.title, row.label, colName].compactMap { $0 }.joined(separator: ", ").lowercased()
                                        plainSelectableForms(detail: detail, lemmaText: lemmaText, slotLabel: slotLabel, forms: cellForms)
                                    }
                                }
                                if rowIdx < table.rows.count - 1 {
                                    Divider().gridCellUnsizedAxes(.horizontal).overlay(WurdaColor.border)
                                }
                            }
                        }
                        .padding(.vertical, WurdaSpace.s1)
                    }
                }

                if !paradigmData.leftover.isEmpty {
                    VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                        ForEach(paradigmData.leftover) { row in
                            HStack(alignment: .firstTextBaseline, spacing: WurdaSpace.s3) {
                                Text(row.label.capitalized)
                                    .font(WurdaTypography.small)
                                    .fontWeight(.medium)
                                    .foregroundStyle(WurdaColor.textSecondary)
                                    .frame(width: 118, alignment: .leading)
                                plainSelectableForms(detail: detail, lemmaText: lemmaText, slotLabel: row.label, forms: row.forms)
                            }
                            Divider().overlay(WurdaColor.border)
                        }
                    }
                }

                if let draftConfirmation {
                    Text(draftConfirmation)
                        .font(WurdaTypography.small)
                        .foregroundStyle(WurdaColor.labelAttestedFg)
                }

                Button {
                    showDraftPicker = true
                } label: {
                    Text("Add a form to a draft")
                        .font(WurdaTypography.bodySemibold)
                        .foregroundStyle(accent.accent)
                        .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                }
                .buttonStyle(.plain)
                .wurdaPointerHover()
            }
        }
    }

    private func descendantsCard(
        detail: EntryDetail,
        lemmaText: String,
        primaryGloss: String,
        descendantsResult: DescendantsResult
    ) -> some View {
        SectionCard(title: "Descendants") {
            VStack(alignment: .leading, spacing: WurdaSpace.s3) {
                DescendantsTree(
                    nodes: AppFormatting.mapMergedDescendants(descendantsResult.nodes),
                    maxDepth: 2,
                    collapsible: false
                )

                Button {
                    onOpenDescendants(DescendantsRoute(
                        entryID: detail.id,
                        lemma: lemmaText,
                        gloss: primaryGloss,
                        attested: detail.label.kind == .attested
                    ))
                } label: {
                    Text("Open the full tree (\(descendantsResult.languageCount) \(descendantsResult.languageCount == 1 ? "language" : "languages"))")
                        .font(WurdaTypography.bodySemibold)
                        .foregroundStyle(accent.accent)
                        .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                }
                .buttonStyle(.plain)
                .wurdaPointerHover()
            }
        }
    }

    private func etymologyCard(_ detail: EntryDetail) -> some View {
        let localLanguages = Set([appState.config.languageCode] + appState.config.secondaryLanguageCodes)
        let externalLinks = appState.config.showExternalWebLinks
            ? detail.etymology.links.filter { link in
                guard let targetId = link.targetId, !targetId.isEmpty else { return false }
                return !localLanguages.contains(link.lang)
            }
            : []

        return SectionCard(title: "Etymology") {
            VStack(alignment: .leading, spacing: WurdaSpace.s3) {
                if let etyText = detail.etymology.text, !etyText.isEmpty {
                    Text(etyText)
                        .font(WurdaTypography.body)
                        .foregroundStyle(WurdaColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .wurdaSelectableText()
                } else {
                    Text("No etymology note in this pack.")
                        .font(WurdaTypography.small)
                        .foregroundStyle(WurdaColor.textSecondary)
                }

                ForEach(Array(externalLinks.enumerated()), id: \.offset) { _, link in
                    if let targetId = link.targetId,
                       let url = appState.config.webEntryURL(for: targetId) {
                        let termText = link.term ?? targetId
                        Link("Open \(termText) on Wurda web", destination: url)
                            .font(WurdaTypography.small.weight(.semibold))
                            .foregroundStyle(accent.accent)
                            .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                            .wurdaPointerHover()
                    }
                }

                let attributions = AppFormatting.entrySourceAttributions(for: detail, config: appState.config)
                if !attributions.isEmpty {
                    VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                        ForEach(attributions) { item in
                            VStack(alignment: .leading, spacing: WurdaSpace.s1) {
                                Text(item.lineText)
                                    .font(WurdaTypography.small)
                                    .foregroundStyle(WurdaColor.textMuted)
                                    .fixedSize(horizontal: false, vertical: true)

                                if let linkTitle = item.linkTitle, let url = item.url {
                                    Link(linkTitle, destination: url)
                                        .font(WurdaTypography.small.weight(.semibold))
                                        .foregroundStyle(accent.accent)
                                        .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                                        .wurdaPointerHover()
                                }
                            }
                        }
                    }
                }

                Divider().overlay(WurdaColor.border)

                Link("Report a mistake", destination: IssueReportURL.build(config: appState.config, entryID: detail.id))
                    .font(WurdaTypography.small.weight(.semibold))
                    .foregroundStyle(accent.accent)
                    .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                    .wurdaPointerHover()
            }
        }
    }

    @ViewBuilder
    private func plainSelectableForms(
        detail: EntryDetail,
        lemmaText: String,
        slotLabel: String,
        forms: [ParadigmForm]
    ) -> some View {
        if forms.isEmpty {
            Text("\u{2013}")
                .font(WurdaTypography.lemmaForm)
                .foregroundStyle(WurdaColor.textMuted)
                .accessibilityLabel("missing")
        } else {
            let joined = forms.map { WurdaTypography.lemmaDisplayString($0.form) }.joined(separator: ", ")
            #if !os(watchOS)
            Text(joined)
                .font(WurdaTypography.lemmaForm)
                .foregroundStyle(WurdaColor.textPrimary)
                .wurdaSelectableText()
                .contextMenu {
                    ForEach(forms, id: \.form) { item in
                        Button {
                            appState.stageFormForDraft(entryID: detail.id, lemma: lemmaText, form: item.form, slot: slotLabel)
                            draftConfirmation = appState.lastDraftNotice
                        } label: {
                            Label("Add \(item.form) to draft", systemImage: "plus.circle")
                        }
                    }
                }
            #else
            Text(joined)
                .font(WurdaTypography.lemmaForm)
                .foregroundStyle(WurdaColor.textPrimary)
            #endif
        }
    }

    private func draftFormPickerSheet(detail: EntryDetail, paradigmData: ParadigmGridBuilder.ViewData) -> some View {
        let lemmaText = AppFormatting.displayLemma(detail.lemma, label: detail.label)
        let choices = paradigmData.allSlots.flatMap { slot in
            slot.forms.map { (slot: slot.label, form: $0.form) }
        }
        return NavigationStack {
            List(Array(choices.enumerated()), id: \.offset) { _, choice in
                Button {
                    appState.stageFormForDraft(entryID: detail.id, lemma: lemmaText, form: choice.form, slot: choice.slot)
                    draftConfirmation = appState.lastDraftNotice
                    showDraftPicker = false
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(WurdaTypography.lemmaDisplayString(choice.form))
                            .font(WurdaTypography.lemmaList)
                            .foregroundStyle(WurdaColor.textPrimary)
                        Text(choice.slot)
                            .font(WurdaTypography.small)
                            .foregroundStyle(WurdaColor.textSecondary)
                    }
                    .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                }
            }
            .navigationTitle("Add a form")
            .wurdaInlineNavigationTitleDisplayMode()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showDraftPicker = false }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 420)
        #endif
    }

    private func loadWord() async {
        let key = WordLoadKey(
            entryIDOrLemma: entryIDOrLemma,
            languageCode: appState.config.languageCode,
            packGeneration: appState.packGeneration
        )
        if !loadGate.shouldLoad(for: key) {
            isLoading = false
            if let detail {
                onLoadedDetail?(detail)
            }
            return
        }

        if loadGate.shouldClearExistingContent(for: key) {
            loadGate.reset()
            ambiguous = []
            detail = nil
            paradigmData = nil
            descendantsResult = nil
            showWhyRunes = false
            showDraftPicker = false
            draftConfirmation = nil
            onLoadedDetail?(nil)
            isLoading = true
        } else if detail == nil && ambiguous.isEmpty {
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
            let lookupLanguage: String? = entryIDOrLemma.contains("/") ? nil : appState.config.languageCode
            let result = try await engine.entry(
                EntryRequest(idOrLemma: entryIDOrLemma, language: lookupLanguage, withRunes: true)
            )
            guard !Task.isCancelled else { return }
            switch result {
            case .found(let found):
                detail = found
                ambiguous = []
                onLoadedDetail?(found)
                async let paradigmTask = try? engine.paradigm(found.id)
                async let descendantsTask = try? engine.descendants(found.id)
                let (paradigm, desc) = await (paradigmTask, descendantsTask)
                guard !Task.isCancelled else { return }
                if let paradigm {
                    paradigmData = ParadigmGridBuilder.build(rows: paradigm.rows)
                }
                descendantsResult = desc
                loadGate.markLoaded(for: key)
            case .ambiguous(let summaries):
                detail = nil
                ambiguous = summaries
                loadGate.markLoaded(for: key)
            case .unknown:
                loadError = "This entry format is not supported by this version of the app."
                loadGate.markFailed(for: key)
            }
        } catch {
            guard !Task.isCancelled else { return }
            loadError = "Could not open this word."
            loadGate.markFailed(for: key)
        }
        isLoading = false
    }
}

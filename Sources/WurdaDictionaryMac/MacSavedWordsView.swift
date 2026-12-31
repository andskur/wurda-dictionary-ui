#if os(macOS)
import SwiftUI
import WurdaDesign
import WurdaDesignUI
import WurdaDictionaryCore

public struct MacSavedWordsView: View {
    @Bindable var appState: AppState
    @Bindable var macModel: MacAppModel

    @Environment(\.wurdaAccent) private var accent
    @State private var statusMessage: String?
    @State private var statusIsError = false

    public init(appState: AppState, macModel: MacAppModel) {
        self.appState = appState
        self.macModel = macModel
    }

    public var body: some View {
        HSplitView {
            listColumn
                .frame(minWidth: 280, idealWidth: 330, maxWidth: 420)
                .frame(maxHeight: .infinity)
                .background(WurdaColor.bgPage)

            detailPane
                .environment(\.macScrollRestoration, macModel.scrollRestorationContext(forSection: .savedWords))
                .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
                .background(WurdaColor.bgPage)
        }
        .onAppear {
            macModel.activeToolbarTitle = "Saved words"
            let lookup = appState.wordIndexByID
            if let first = appState.savedWords.first(where: { lookup[$0.entryId] != nil }) {
                macModel.savedHistory.seedIfEmpty(.word(first.entryId))
            }
        }
        .onChange(of: macModel.requestExportNonce) { _, _ in
            runExport()
        }
        .onChange(of: macModel.requestImportNonce) { _, _ in
            runImport()
        }
    }

    private var listColumn: some View {
        let lookup = appState.wordIndexByID
        return ScrollView {
            VStack(alignment: .leading, spacing: WurdaSpace.s3) {
                HStack(spacing: WurdaSpace.s2) {
                    Button("Export") {
                        runExport()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accent.accent)

                    Button("Import") {
                        runImport()
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.horizontal, WurdaSpace.s2)

                if let statusMessage {
                    Text(statusMessage)
                        .font(WurdaTypography.small)
                        .foregroundStyle(statusIsError ? accent.accent : WurdaColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, WurdaSpace.s2)
                        .wurdaSelectableText()
                }

                if appState.savedWords.isEmpty {
                    Text("No saved words yet. Open any word and press Save or \u{2318}S to keep it here.")
                        .font(WurdaTypography.body)
                        .foregroundStyle(WurdaColor.textSecondary)
                        .padding(.horizontal, WurdaSpace.s2)
                        .padding(.vertical, WurdaSpace.s2)
                } else {
                    VStack(spacing: 2) {
                        ForEach(appState.savedWords) { record in
                            if let entry = lookup[record.entryId] {
                                let isSelected = macModel.savedHistory.current == .word(entry.id)
                                let lemma = AppFormatting.displayLemma(entry.lemma, attested: entry.attested)
                                let pos = AppFormatting.humanClassLine(pos: entry.pos, gender: nil, wordClass: entry.wordClass, config: appState.config)
                                HStack(spacing: WurdaSpace.s1) {
                                    Button {
                                        macModel.savedHistory.open(.word(entry.id))
                                    } label: {
                                        Group {
                                            switch appState.config.wordRowBadgeMode {
                                            case .attestationStatus:
                                                ResultRow(
                                                    lemma: lemma,
                                                    gloss: entry.gloss,
                                                    partOfSpeech: pos,
                                                    status: AppFormatting.attestationStatus(attested: entry.attested)
                                                )
                                            case .carvedOnly:
                                                HStack(alignment: .top, spacing: WurdaSpace.s2) {
                                                    VStack(alignment: .leading, spacing: 2) {
                                                        Text(WurdaTypography.lemmaDisplayString(lemma))
                                                            .font(WurdaTypography.lemmaList)
                                                            .foregroundStyle(WurdaColor.textPrimary)
                                                        Text(entry.gloss)
                                                            .font(WurdaTypography.body)
                                                            .foregroundStyle(WurdaColor.textPrimary)
                                                        Text(pos)
                                                            .font(WurdaTypography.small)
                                                            .foregroundStyle(WurdaColor.textMuted)
                                                    }
                                                    Spacer(minLength: WurdaSpace.s2)
                                                    if entry.carved {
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

                                    Button {
                                        appState.removeSaved(record.entryId)
                                    } label: {
                                        Image(systemName: "trash")
                                            .foregroundStyle(WurdaColor.textMuted)
                                    }
                                    .buttonStyle(.plain)
                                    .help("Remove saved word")
                                }
                                .padding(.horizontal, WurdaSpace.s2)
                                .background {
                                    if isSelected {
                                        RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                                            .fill(WurdaColor.bgHover)
                                    }
                                }
                            }
                        }
                    }

                    let validIDs = appState.savedWords.map(\.entryId).filter { lookup[$0] != nil }
                    if validIDs.count >= 2 {
                        Button("Compare these words") {
                            macModel.compareQueue = Array(validIDs.prefix(8))
                            macModel.selectSection(.compare)
                        }
                        .buttonStyle(.borderless)
                        .font(WurdaTypography.bodySemibold)
                        .foregroundStyle(accent.accent)
                        .padding(.horizontal, WurdaSpace.s2)
                    }
                }

                Text(appState.config.savedWordsPrivacyNoteOther)
                    .font(WurdaTypography.small)
                    .foregroundStyle(WurdaColor.textSecondary)
                    .padding(.horizontal, WurdaSpace.s2)
                    .padding(.top, WurdaSpace.s1)
            }
            .padding(WurdaSpace.s2)
        }
    }

    @ViewBuilder
    private var detailPane: some View {
        switch macModel.savedHistory.current {
        case .word(let id):
            WordPageView(
                appState: appState,
                entryIDOrLemma: id,
                allowTwoColumns: true,
                onOpenWord: { next in macModel.savedHistory.open(.word(next)) },
                onOpenInscription: { next in macModel.savedHistory.open(.inscription(next)) },
                onOpenDescendants: { desc in macModel.savedHistory.open(.descendants(desc)) },
                onLoadedDetail: { detail in macModel.updateLoadedWord(detail) }
            )
        case .inscription(let id):
            InscriptionPageView(
                appState: appState,
                idOrSignum: id,
                maxWidth: 920,
                onOpenWord: { next in macModel.savedHistory.open(.word(next)) },
                onOpenInscription: { next in macModel.savedHistory.open(.inscription(next)) },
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
            Text("Select a saved word to view its full entry.")
                .font(WurdaTypography.body)
                .foregroundStyle(WurdaColor.textSecondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func runExport() {
        if let outcome = MacSavedDataPanels.exportJSON(appState: appState) {
            statusMessage = outcome.message
            statusIsError = outcome.isError
        }
    }

    private func runImport() {
        if let outcome = MacSavedDataPanels.importJSON(appState: appState) {
            statusMessage = outcome.message
            statusIsError = outcome.isError
        }
    }
}
#endif

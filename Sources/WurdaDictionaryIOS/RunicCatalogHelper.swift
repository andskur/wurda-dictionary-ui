#if os(iOS)
import SwiftUI
import Wurda
import WurdaDesign
import WurdaDesignUI
import WurdaDictionaryCore

/// Helpers deriving rune row options and keyboard keys directly from `Catalog`.
enum RunicCatalogHelper {
    @MainActor
    static func variants(from appState: AppState) -> [RuneVariantInfo] {
        guard let catalog = appState.catalog else { return [] }
        if let lang = catalog.language(appState.config.languageCode), !lang.variants.isEmpty {
            return lang.variants
        }
        return catalog.variants
    }

    @MainActor
    static func defaultPairingId(from appState: AppState) -> String {
        let available = variants(from: appState)
        let configured = appState.config.defaultPairingId
        if available.contains(where: { $0.pairingId == configured }) {
            return configured
        }
        return available.first?.pairingId ?? configured
    }

    static func script(for pairingId: String, in catalog: Catalog?) -> ScriptSummary? {
        guard let catalog, let variant = catalog.variant(pairingId: pairingId) else { return nil }
        return catalog.scripts.first(where: { $0.id == variant.scriptId })
    }

    static func variant(for pairingId: String, in catalog: Catalog?) -> RuneVariantInfo? {
        catalog?.variant(pairingId: pairingId)
    }

    static func keyboardKeys(for pairingId: String, in catalog: Catalog?) -> [WurdaRuneKeyItem] {
        guard let catalog,
              let variant = catalog.variant(pairingId: pairingId),
              let script = catalog.scripts.first(where: { $0.id == variant.scriptId }) else {
            return []
        }
        var orderedIDs: [String] = []
        if let family = variant.keyFamily, let rowOrder = script.rowOrders[family] {
            orderedIDs = rowOrder
        } else if let defaultOrder = script.rowOrders["default"] {
            orderedIDs = defaultOrder
        } else if let firstOrder = script.rowOrders.sorted(by: { $0.key < $1.key }).first?.value {
            orderedIDs = firstOrder
        }

        let byID = Dictionary(script.letters.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = Set<String>()
        var items: [WurdaRuneKeyItem] = []

        for id in orderedIDs {
            if let letter = byID[id], let ch = letter.char, !ch.isEmpty, seen.insert(ch).inserted {
                items.append(WurdaRuneKeyItem(rune: ch, letter: letter.translit))
            }
        }
        for letter in script.letters {
            if let ch = letter.char, !ch.isEmpty, seen.insert(ch).inserted {
                items.append(WurdaRuneKeyItem(rune: ch, letter: letter.translit))
            }
        }
        return items
    }

    static func chipTitle(for variant: RuneVariantInfo) -> String {
        if let family = variant.keyFamily, !family.isEmpty {
            let prettyFamily = family
                .replacingOccurrences(of: "-", with: " ")
                .replacingOccurrences(of: "_", with: " ")
                .capitalized
            if !variant.scriptName.localizedCaseInsensitiveContains(prettyFamily) {
                return "\(variant.scriptName) (\(prettyFamily))"
            }
        }
        return variant.scriptName
    }
}

/// Shared word row supporting both `.attestationStatus` and `.carvedOnly` badge modes.
struct DictionaryResultRow: View {
    let lemma: String
    let gloss: String
    let partOfSpeech: String
    let status: WurdaAttestationStatus
    let badgeMode: WordRowBadgeMode
    let isCarved: Bool
    var matchNote: String? = nil

    var body: some View {
        switch badgeMode {
        case .attestationStatus:
            if let matchNote, !matchNote.isEmpty {
                VStack(alignment: .leading, spacing: WurdaSpace.s1) {
                    ResultRow(
                        lemma: lemma,
                        gloss: gloss,
                        partOfSpeech: partOfSpeech,
                        status: status
                    )
                    Text(matchNote)
                        .font(WurdaTypography.label)
                        .foregroundStyle(WurdaColor.textMuted)
                }
            } else {
                ResultRow(
                    lemma: lemma,
                    gloss: gloss,
                    partOfSpeech: partOfSpeech,
                    status: status
                )
            }

        case .carvedOnly:
            HStack(alignment: .top, spacing: WurdaSpace.s3) {
                VStack(alignment: .leading, spacing: WurdaSpace.s1) {
                    Text(WurdaTypography.lemmaDisplayString(lemma))
                        .font(WurdaTypography.lemmaList)
                        .foregroundStyle(WurdaColor.textPrimary)
                    Text(gloss)
                        .font(WurdaTypography.body)
                        .foregroundStyle(WurdaColor.textPrimary)
                    Text(partOfSpeech)
                        .font(WurdaTypography.small)
                        .foregroundStyle(WurdaColor.textMuted)
                    if let matchNote, !matchNote.isEmpty {
                        Text(matchNote)
                            .font(WurdaTypography.label)
                            .foregroundStyle(WurdaColor.textMuted)
                    }
                }
                Spacer(minLength: WurdaSpace.s2)
                if isCarved {
                    Text("carved")
                        .font(WurdaTypography.label)
                        .foregroundStyle(WurdaColor.labelAttestedFg)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule(style: .continuous)
                                .fill(WurdaColor.labelAttestedBg)
                        )
                }
            }
            .padding(.vertical, WurdaSpace.s3)
            .frame(maxWidth: .infinity, minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text(carvedAccessibilityLabel))
        }
    }

    private var carvedAccessibilityLabel: String {
        var parts = [lemma, gloss, partOfSpeech]
        if let matchNote, !matchNote.isEmpty {
            parts.append(matchNote)
        }
        if isCarved {
            parts.append("carved")
        }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
#endif

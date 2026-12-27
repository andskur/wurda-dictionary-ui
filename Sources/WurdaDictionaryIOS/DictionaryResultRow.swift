#if os(iOS)
import SwiftUI
import WurdaDesign
import WurdaDesignUI
import WurdaDictionaryCore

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

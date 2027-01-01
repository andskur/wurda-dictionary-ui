#if !os(watchOS)
import Foundation
import SwiftUI
import Wurda
import WurdaDesign
import WurdaDesignUI

/// Card describing a selected bindrune on an inscription find.
public struct BindruneNoteCardView: View {
    public let note: BindruneHelper.Note
    public let onClose: () -> Void

    public init(note: BindruneHelper.Note, onClose: @escaping () -> Void) {
        self.note = note
        self.onClose = onClose
    }

    public var body: some View {
        HStack(alignment: .center, spacing: WurdaSpace.s3) {
            Text(note.sign)
                .font(WurdaTypography.runicFont(WurdaFonts.wurdaRunes, size: 36))
                .foregroundStyle(WurdaColor.textPrimary)
                .frame(minWidth: 38, alignment: .center)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(note.heading)
                    .font(WurdaTypography.bodySemibold)
                    .foregroundStyle(WurdaColor.textPrimary)
                RuneAwareText.smallText(note.body)
                    .font(WurdaTypography.small)
                    .foregroundStyle(WurdaColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(WurdaColor.textSecondary)
                    #if os(iOS)
                    .frame(width: 44, height: 44)
                    #else
                    .frame(width: 28, height: 28)
                    #endif
                    .background(
                        RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                            .fill(WurdaColor.bgSurface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                            .stroke(WurdaColor.border, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close bindrune note")
            .wurdaPointerHover()
        }
        .padding(WurdaSpace.s3)
        .background(
            RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                .fill(WurdaColor.bgCard)
        )
        .overlay(
            RoundedRectangle(cornerRadius: WurdaRadius.control, style: .continuous)
                .stroke(WurdaColor.border, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(note.heading). \(note.body)")
    }
}

/// Dark runic panel for inscription finds containing bindrunes, allowing tap/click
/// on any bindrune sequence to reveal its breakdown note below the text.
public struct BindruneInscriptionPanel: View {
    @Environment(\.wurdaAccent) private var accent

    public let runes: String
    public let transliteration: String
    public let status: WurdaAttestationStatus
    public let combinations: [BindruneCombination]?

    @State private var selectedIndex: Int?

    public init(
        runes: String,
        transliteration: String,
        status: WurdaAttestationStatus = .attested,
        combinations: [BindruneCombination]? = nil,
        initialSelectedIndex: Int? = nil
    ) {
        self.runes = runes
        self.transliteration = transliteration
        self.status = status
        self.combinations = combinations
        self._selectedIndex = State(initialValue: initialSelectedIndex)
    }

    private var runs: [BindruneHelper.TextRun] {
        BindruneHelper.splitRuns(runes)
    }

    private var attributedRunes: AttributedString {
        var result = AttributedString()
        let baseFont = WurdaTypography.runicFont(WurdaFonts.wurdaRunes, size: 32)
        for (idx, run) in runs.enumerated() {
            var chunk = AttributedString(run.text)
            chunk.font = baseFont
            switch run.kind {
            case .text:
                chunk.foregroundColor = WurdaColor.runePanelFg
            case .bindrune:
                let isSelected = selectedIndex == idx
                chunk.link = URL(string: "wurda-bindrune://\(idx)")
                chunk.foregroundColor = isSelected ? accent.onAccent : WurdaColor.runePanelFg
                if isSelected {
                    chunk.backgroundColor = accent.accent
                }
                chunk.underlineStyle = Text.LineStyle(
                    pattern: isSelected ? .solid : .dot,
                    color: isSelected ? accent.onAccent : WurdaColor.runePanelMeta
                )
            }
            result.append(chunk)
        }
        return result
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: WurdaSpace.s3) {
            Text(attributedRunes)
                .lineSpacing(8)
                .fixedSize(horizontal: false, vertical: true)
                .environment(\.openURL, OpenURLAction { url in
                    guard url.scheme == "wurda-bindrune",
                          let host = url.host,
                          let idx = Int(host),
                          runs.indices.contains(idx),
                          runs[idx].kind == .bindrune else {
                        return .systemAction
                    }
                    selectedIndex = (selectedIndex == idx) ? nil : idx
                    return .handled
                })
                .accessibilityHint("Contains bindrunes. Activate a bindrune to see its letters.")

            if !transliteration.isEmpty {
                Text(transliteration)
                    .font(WurdaTypography.lemmaList)
                    .foregroundStyle(WurdaColor.runePanelMeta)
                    .fixedSize(horizontal: false, vertical: true)
                    .wurdaSelectableText()
            }

            LabelPill(status)

            if let selectedIndex,
               runs.indices.contains(selectedIndex),
               runs[selectedIndex].kind == .bindrune {
                let note = BindruneHelper.formatNote(
                    raw: runs[selectedIndex].text,
                    combinations: combinations
                )
                BindruneNoteCardView(note: note) {
                    self.selectedIndex = nil
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(WurdaSpace.s5)
        .background(
            RoundedRectangle(cornerRadius: WurdaRadius.runePanel, style: .continuous)
                .fill(WurdaColor.runePanelBg)
        )
        .onChange(of: runes) { _, _ in
            selectedIndex = nil
        }
    }
}

private struct BindruneSwitchToggleStyle: ToggleStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                configuration.isOn.toggle()
            }
        } label: {
            HStack(spacing: WurdaSpace.s3) {
                configuration.label
                    .frame(maxWidth: .infinity, alignment: .leading)
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule()
                        .fill(configuration.isOn ? tint : WurdaColor.border)
                        .frame(width: 46, height: 28)
                        .overlay(
                            Capsule()
                                .stroke(configuration.isOn ? Color.clear : WurdaColor.textMuted.opacity(0.35), lineWidth: 1)
                        )
                    Circle()
                        .fill(Color.white)
                        .frame(width: 24, height: 24)
                        .padding(2)
                        .shadow(color: .black.opacity(0.14), radius: 1, y: 1)
                }
                .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
            #if os(iOS)
            .frame(minHeight: 44)
            #endif
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}

/// Shared Bindrunes switch and explanation shown below generated runes on Write views.
public struct BindrunesToggleCard: View {
    @Environment(\.wurdaAccent) private var accent
    @Binding public var isOn: Bool

    public init(isOn: Binding<Bool>) {
        self._isOn = isOn
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: WurdaSpace.s1) {
            Divider().overlay(WurdaColor.border)
                .padding(.bottom, WurdaSpace.s1)
            Toggle(isOn: $isOn) {
                Text("Bindrunes")
                    .font(WurdaTypography.bodySemibold)
                    .foregroundStyle(WurdaColor.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(BindruneSwitchToggleStyle(tint: accent.accent))
            .accessibilityIdentifier("bindrunes-toggle")

            Text("Joins only pairs that occur in finds of that time.")
                .font(WurdaTypography.small)
                .foregroundStyle(WurdaColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Divider().overlay(WurdaColor.border)
                .padding(.top, WurdaSpace.s1)
        }
        .padding(.vertical, WurdaSpace.s1)
    }
}
#endif

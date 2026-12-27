#if os(watchOS)
import SwiftUI
import WurdaDesign
import WurdaDesignUI

/// Dark-mode colors derived from `WurdaColorTokens.*.darkHex` plus the active `WurdaAccent`.
/// On watchOS, asset-catalog `luminosity: dark` variants can fall back to the
/// universal (light) slot, so reading dark hex tokens keeps every Watch surface,
/// divider, accent, and pill matched to the design tokens.
enum WatchPalette {
    static let bgCard = color(hex: WurdaColorTokens.bgCard.darkHex)
    static let border = color(hex: WurdaColorTokens.border.darkHex)
    static let textPrimary = color(hex: WurdaColorTokens.textPrimary.darkHex)
    static let textSecondary = color(hex: WurdaColorTokens.textSecondary.darkHex)
    static let textMuted = color(hex: WurdaColorTokens.textMuted.darkHex)
    static let labelAttestedBg = color(hex: WurdaColorTokens.labelAttestedBg.darkHex)
    static let labelAttestedFg = color(hex: WurdaColorTokens.labelAttestedFg.darkHex)
    static let labelReconstructedBg = color(hex: WurdaColorTokens.labelReconstructedBg.darkHex)
    static let labelReconstructedFg = color(hex: WurdaColorTokens.labelReconstructedFg.darkHex)

    static func accent(_ wurdaAccent: WurdaAccent) -> Color {
        wurdaAccent.darkAccent
    }

    private static func color(hex: String) -> Color {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return Color(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }
}

struct WatchLabelPill: View {
    let status: WurdaAttestationStatus

    init(_ status: WurdaAttestationStatus) {
        self.status = status
    }

    var body: some View {
        let isAttested = status == .attested
        Text(status.displayName)
            .font(WurdaTypography.label)
            .foregroundStyle(isAttested ? WatchPalette.labelAttestedFg : WatchPalette.labelReconstructedFg)
            .padding(.horizontal, WurdaSpace.s2 + 2)
            .padding(.vertical, 3)
            .background(
                Capsule()
                    .fill(isAttested ? WatchPalette.labelAttestedBg : WatchPalette.labelReconstructedBg)
            )
            .accessibilityLabel(Text("Status: \(status.displayName)"))
    }
}
#endif

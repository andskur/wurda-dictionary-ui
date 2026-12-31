import Foundation
import Wurda
import WurdaDesignUI

/// Pure, cross-platform helpers backing shared dictionary screens so macOS `swift test`
/// can verify catalog keyboard ordering, search grouping, inscription filtering, and menu visibility.
public enum RunicCatalogHelper {
    public static func variants(from catalog: Catalog?, config: AppConfig) -> [RuneVariantInfo] {
        guard let catalog else { return [] }
        if let lang = catalog.language(config.languageCode), !lang.variants.isEmpty {
            return lang.variants
        }
        return catalog.variants
    }

    public static func defaultPairingId(from catalog: Catalog?, config: AppConfig) -> String {
        let available = variants(from: catalog, config: config)
        let configured = config.defaultPairingId
        if available.contains(where: { $0.pairingId == configured }) {
            return configured
        }
        return available.first?.pairingId ?? configured
    }

    public static func script(for pairingId: String, in catalog: Catalog?) -> ScriptSummary? {
        guard let catalog, let variant = catalog.variant(pairingId: pairingId) else { return nil }
        return catalog.scripts.first(where: { $0.id == variant.scriptId })
    }

    public static func variant(for pairingId: String, in catalog: Catalog?) -> RuneVariantInfo? {
        catalog?.variant(pairingId: pairingId)
    }

    public static func keyboardKeys(
        for pairingId: String,
        in catalog: Catalog?,
        config: AppConfig
    ) -> [WurdaRuneKeyItem] {
        if pairingId == config.defaultPairingId, !config.runeKeyboardOverrideKeys.isEmpty {
            return config.runeKeyboardOverrideKeys.map {
                WurdaRuneKeyItem(rune: $0.rune, letter: $0.letter)
            }
        }
        guard let catalog,
              let variant = catalog.variant(pairingId: pairingId),
              let script = catalog.scripts.first(where: { $0.id == variant.scriptId }) else {
            return []
        }

        var orderedIDs: [String] = []
        if let configuredOrder = config.runeKeyboardRowOrder,
           let rowOrder = script.rowOrders[configuredOrder] {
            orderedIDs = rowOrder
        } else if let family = variant.keyFamily,
                  let rowOrder = script.rowOrders[family] {
            orderedIDs = rowOrder
        } else if let standardOrder = script.rowOrders["standard"] {
            orderedIDs = standardOrder
        } else if let defaultOrder = script.rowOrders["default"] {
            orderedIDs = defaultOrder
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

    public static func chipTitle(for variant: RuneVariantInfo) -> String {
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

public enum DictionarySearchHelper {
    public struct SecondarySection: Sendable, Equatable {
        public let code: String
        public let title: String
        public let hits: [SearchHit]

        public init(code: String, title: String, hits: [SearchHit]) {
            self.code = code
            self.title = title
            self.hits = hits
        }
    }

    public struct SplitResult: Sendable, Equatable {
        public let primaryHits: [SearchHit]
        public let secondarySections: [SecondarySection]
        public let typoHits: [SearchHit]

        public var orderedEntryIDs: [String] {
            primaryHits.map(\.entryId)
                + secondarySections.flatMap { $0.hits.map(\.entryId) }
                + typoHits.map(\.entryId)
        }
    }

    public static func splitSearchHits(_ hits: [SearchHit], config: AppConfig) -> SplitResult {
        let primaryCode = config.languageCode
        let secondarySet = Set(config.secondaryLanguageCodes)

        let primary = hits.filter { hit in
            guard hit.matched.kind != .headwordTypo else { return false }
            if secondarySet.isEmpty { return true }
            return primaryCode == hit.language || !secondarySet.contains(hit.language)
        }

        let secondary: [SecondarySection] = config.secondaryLanguageCodes.compactMap { code in
            let sectionHits = hits.filter { $0.matched.kind != .headwordTypo && code == $0.language }
            guard !sectionHits.isEmpty else { return nil }
            let title = config.secondaryLanguageSectionTitles[code] ?? code
            return SecondarySection(code: code, title: title, hits: sectionHits)
        }

        let typos = hits.filter { $0.matched.kind == .headwordTypo }
        return SplitResult(primaryHits: primary, secondarySections: secondary, typoHits: typos)
    }

    /// Merges per-language search responses without duplicating entry IDs.
    public static func mergeHits(_ batches: [[SearchHit]]) -> [SearchHit] {
        var seen = Set<String>()
        var merged: [SearchHit] = []
        for batch in batches {
            for hit in batch where seen.insert(hit.entryId).inserted {
                merged.append(hit)
            }
        }
        return merged
    }
}

public enum InscriptionFilterHelper {
    public static func availableCountries(in inscriptions: [InscriptionSummary]) -> [String] {
        var codes = Set<String>()
        for item in inscriptions {
            if let country = item.findPlace.country, !country.isEmpty {
                codes.insert(country)
            }
        }
        return codes.sorted { AppFormatting.countryName($0) < AppFormatting.countryName($1) }
    }

    public static func scopedInscriptions(
        _ inscriptions: [InscriptionSummary],
        selectedChipKey: String?,
        config: AppConfig
    ) -> [InscriptionSummary] {
        let prefix: String? = selectedChipKey.flatMap { key in
            config.inscriptionFilterChips.first(where: { $0.key == key })?.corpusPrefix
        }
        guard let prefix, !prefix.isEmpty else {
            return inscriptions
        }
        return inscriptions.filter { $0.corpus == prefix || $0.signum.hasPrefix(prefix) }
    }

    public static func filteredInscriptions(
        _ inscriptions: [InscriptionSummary],
        query: String,
        selectedChipKey: String?,
        selectedCountry: String?,
        config: AppConfig,
        withPhotoOnly: Bool = false,
        photoIDs: Set<String> = []
    ) -> [InscriptionSummary] {
        let trimmed = BindruneHelper.stripZWJ(query).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let prefix: String? = selectedChipKey.flatMap { key in
            config.inscriptionFilterChips.first(where: { $0.key == key })?.corpusPrefix
        }

        return inscriptions.filter { item in
            if let prefix, !prefix.isEmpty, item.corpus != prefix, !item.signum.hasPrefix(prefix) {
                return false
            }
            if let country = selectedCountry, item.findPlace.country != country {
                return false
            }
            if withPhotoOnly, !photoIDs.contains(item.id) {
                return false
            }
            guard !trimmed.isEmpty else { return true }
            if item.signum.lowercased().contains(trimmed) { return true }
            if item.transliteration.lowercased().contains(trimmed) { return true }
            if AppFormatting.cleanRundataText(item.transliteration).lowercased().contains(trimmed) { return true }
            if let obj = item.objectTypeEn?.lowercased(), obj.contains(trimmed) { return true }
            if let place = item.findPlace.place?.lowercased(), place.contains(trimmed) { return true }
            if let parish = item.findPlace.parish?.lowercased(), parish.contains(trimmed) { return true }
            if let district = item.findPlace.district?.lowercased(), district.contains(trimmed) { return true }
            if let country = item.findPlace.country, AppFormatting.countryName(country).lowercased().contains(trimmed) {
                return true
            }
            if let runes = item.runes, BindruneHelper.stripZWJ(runes).contains(trimmed) { return true }
            return false
        }
    }

    public static func countSummary(shown: Int, total: Int) -> String {
        if shown == total {
            let noun = shown == 1 ? "inscription" : "inscriptions"
            return "\(AppFormatting.formatCount(shown)) \(noun), all attested"
        }
        return "\(AppFormatting.formatCount(shown)) of \(AppFormatting.formatCount(total)) inscriptions, all attested"
    }

    public static func emptyStateMessage(
        query: String,
        hasActiveFilter: Bool,
        withPhotoOnly: Bool = false
    ) -> String {
        if withPhotoOnly {
            return "No inscription with a photo matches."
        }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return "No inscriptions matched \u{201C}\(trimmed)\u{201D}."
        }
        if hasActiveFilter {
            return "No inscriptions matched these filters."
        }
        return "No inscriptions found."
    }
}

public enum InscriptionRowFormatter {
    public static func metadataLine(for item: InscriptionSummary) -> String {
        var parts: [String] = []
        if let rawObject = item.objectTypeEn?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawObject.isEmpty,
           rawObject != "?" {
            parts.append(rawObject.prefix(1).uppercased() + rawObject.dropFirst())
        }
        let place = AppFormatting.formatSummaryFindPlace(signum: item.signum, findPlace: item.findPlace)
        if !place.isEmpty {
            parts.append(place)
        }
        let dating = AppFormatting.formatDatingEn(item.dating.text)
        if !dating.isEmpty {
            parts.append(dating)
        }
        return parts.joined(separator: " \u{00B7} ")
    }

    public static func accessibilityLabel(for item: InscriptionSummary, hasPhoto: Bool) -> String {
        var parts: [String] = [item.signum]
        let meta = metadataLine(for: item)
        if !meta.isEmpty {
            parts.append(meta)
        }
        if let runes = item.runes?.trimmingCharacters(in: .whitespacesAndNewlines), !runes.isEmpty {
            parts.append(runes)
        } else {
            let cleanTranslit = AppFormatting.cleanRundataText(item.transliteration)
            if !cleanTranslit.isEmpty {
                parts.append(cleanTranslit)
            }
            parts.append(AppFormatting.formatNoRunesReason(item.runesReason))
        }
        if hasPhoto {
            parts.append("has a photo")
        }
        return parts.joined(separator: ", ")
    }
}

public enum MoreMenuVisibility {
    public static func showInscriptions(config: AppConfig) -> Bool {
        !config.iosTabs.contains(.inscriptions)
    }

    public static func showVerse(config: AppConfig) -> Bool {
        !config.iosTabs.contains(.verse)
    }
}

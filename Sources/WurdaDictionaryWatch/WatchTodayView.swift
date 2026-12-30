#if os(watchOS)
import SwiftUI
import Wurda
import WurdaDesign
import WurdaDesignUI
import WurdaDictionaryCore

struct WatchTodayView: View {
    @Bindable var appState: AppState
    private struct WatchTodayKey: Equatable, Sendable {
        let dayStart: Date
        let packGeneration: Int
    }

    @State private var wotdEntry: WordIndex.Entry?
    @State private var detail: EntryDetail?
    @State private var loadGate = ScreenLoadGate<WatchTodayKey>()
    @State private var loadError = false

    private var defaultRunicFontName: String? {
        let variant = RunicCatalogHelper.variant(
            for: RunicCatalogHelper.defaultPairingId(from: appState.catalog, config: appState.config),
            in: appState.catalog
        )
        return appState.config.customRunicFontName(forScriptId: variant?.scriptId)
    }

    var body: some View {
        let accentColor = WatchPalette.accent(appState.config.accent)
        ScrollView {
            VStack(alignment: .leading, spacing: WurdaSpace.s2 + 2) {
                if let entry = wotdEntry {
                    NavigationLink(value: WatchRoute.word(entry.id)) {
                        todayWordCard(entry: entry, detail: detail)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("watch-today-word-card")
                } else if loadError {
                    Text("Word of the day is unavailable.")
                        .font(WurdaTypography.small)
                        .foregroundStyle(WatchPalette.textSecondary)
                } else {
                    ProgressView()
                        .tint(accentColor)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, WurdaSpace.s4)
                }

                Divider()
                    .overlay(WatchPalette.border)
                    .padding(.vertical, 2)

                NavigationLink(value: WatchRoute.search) {
                    watchActionRow(title: "Search", systemImage: "magnifyingglass", trailing: nil, accentColor: accentColor)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("watch-today-search-button")

                NavigationLink(value: WatchRoute.saved) {
                    let count = appState.savedWords.count
                    watchActionRow(
                        title: "Saved",
                        systemImage: "bookmark",
                        trailing: count > 0 ? "\(count)" : nil,
                        accentColor: accentColor
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("watch-today-saved-button")

                NavigationLink(value: WatchRoute.about) {
                    watchActionRow(title: "About", systemImage: "info.circle", trailing: nil, accentColor: accentColor)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("watch-today-about-button")
            }
            .padding(.horizontal, WurdaSpace.s2)
            .padding(.bottom, WurdaSpace.s4)
        }
        .background(Color.black)
        .navigationTitle("Today")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadWordOfTheDay()
        }
    }

    @ViewBuilder
    private func todayWordCard(entry: WordIndex.Entry, detail: EntryDetail?) -> some View {
        let attested = detail.map { $0.label.kind == .attested } ?? entry.attested
        let lemmaText = AppFormatting.displayLemma(detail?.lemma ?? entry.lemma, attested: attested)
        let detailGloss = detail.map { AppFormatting.primaryGlossText(from: $0.senses) } ?? ""
        let gloss = detailGloss.isEmpty ? entry.gloss : detailGloss
        let classLine = AppFormatting.humanClassLine(
            pos: detail?.pos ?? entry.pos,
            gender: detail?.gender,
            wordClass: detail?.class ?? entry.wordClass,
            config: appState.config
        )
        let status = detail.map { AppFormatting.attestationStatus(for: $0.label) }
            ?? AppFormatting.attestationStatus(attested: attested)

        VStack(alignment: .leading, spacing: 3) {
            if let runes = detail?.runes?.text, !runes.isEmpty {
                Text(runes)
                    .wurdaRunicFont(baseSize: 19, relativeTo: .title3, fontName: defaultRunicFontName)
                    .foregroundStyle(WatchPalette.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Text(WurdaTypography.lemmaDisplayString(lemmaText))
                .font(WurdaTypography.custom(
                    WurdaFonts.sourceSerifSemibold,
                    size: 19,
                    relativeTo: .title3
                ))
                .foregroundStyle(WatchPalette.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.75)

            if !gloss.isEmpty {
                Text(gloss)
                    .font(WurdaTypography.custom(WurdaFonts.interRegular, size: 14, relativeTo: .footnote))
                    .foregroundStyle(WatchPalette.textPrimary.opacity(0.92))
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }

            if !classLine.isEmpty {
                Text(classLine)
                    .font(WurdaTypography.custom(WurdaFonts.interRegular, size: 11, relativeTo: .caption2))
                    .foregroundStyle(WatchPalette.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }

            WatchLabelPill(status)
                .padding(.top, 3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 1)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(lemmaText), \(gloss), \(status.displayName). Open word.")
    }

    private func watchActionRow(title: String, systemImage: String, trailing: String?, accentColor: Color) -> some View {
        HStack(spacing: WurdaSpace.s2) {
            Image(systemName: systemImage)
                .font(.body)
                .foregroundStyle(accentColor)
                .frame(width: 20)
            Text(title)
                .font(WurdaTypography.bodySemibold)
                .foregroundStyle(WatchPalette.textPrimary)
            Spacer(minLength: 4)
            if let trailing {
                Text(trailing)
                    .font(WurdaTypography.label)
                    .foregroundStyle(WatchPalette.textSecondary)
            }
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(WatchPalette.textMuted)
        }
        .padding(.horizontal, WurdaSpace.s3)
        .padding(.vertical, WurdaSpace.s2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(WatchPalette.bgCard)
        )
    }

    private func loadWordOfTheDay() async {
        let dayStart = Calendar.current.startOfDay(for: Date())
        let key = WatchTodayKey(dayStart: dayStart, packGeneration: appState.packGeneration)
        guard loadGate.shouldLoad(for: key) else { return }
        guard let index = appState.wordIndex else {
            loadError = true
            loadGate.markFailed(for: key)
            return
        }
        guard let picked = FeaturedContent.pickWordOfTheDay(from: index, config: appState.config) else {
            loadError = true
            loadGate.markFailed(for: key)
            return
        }
        wotdEntry = picked
        loadError = false
        guard let engine = appState.engine else {
            loadGate.markFailed(for: key)
            return
        }
        if let result = try? await engine.entry(EntryRequest(
            idOrLemma: picked.id,
            language: picked.id.contains("/") ? nil : appState.config.languageCode,
            withRunes: true
        )), case .found(let found) = result {
            guard !Task.isCancelled else { return }
            detail = found
            loadGate.markLoaded(for: key)
        }
    }
}
#endif

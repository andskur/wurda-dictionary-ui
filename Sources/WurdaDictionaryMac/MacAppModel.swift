#if os(macOS)
import AppKit
import Foundation
import Observation
import SwiftUI
import Wurda
import WurdaDictionaryCore

public extension DictionaryMacItem {
    var systemImageName: String? {
        switch self {
        case .words: return "text.book.closed"
        case .inscriptions: return "oval.portrait"
        case .wordOfTheDay: return "sun.max"
        case .carvedInRunes: return "menucard"
        case .runes: return nil
        case .names: return "person"
        case .verse: return "text.alignleft"
        case .savedWords: return "bookmark"
        case .compare: return "rectangle.split.2x1"
        case .drafts: return "pencil"
        }
    }

    var assetImageName: String? {
        switch self {
        case .runes: return "TabRunes"
        default: return nil
        }
    }
}

public enum MacDetailDestination: Hashable, Sendable {
    case word(String)
    case inscription(String)
    case descendants(DescendantsRoute)
}

public struct MacHistoryEntry: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let destination: MacDetailDestination
    public var scrollOffsetY: CGFloat

    public init(id: UUID = UUID(), destination: MacDetailDestination, scrollOffsetY: CGFloat = 0) {
        self.id = id
        self.destination = destination
        self.scrollOffsetY = scrollOffsetY
    }
}

public struct MacNavigationHistory: Equatable, Sendable {
    public private(set) var backEntries: [MacHistoryEntry]
    public private(set) var currentEntry: MacHistoryEntry?
    public private(set) var forwardEntries: [MacHistoryEntry]

    public var backStack: [MacDetailDestination] {
        backEntries.map(\.destination)
    }

    public var current: MacDetailDestination? {
        currentEntry?.destination
    }

    public var forwardStack: [MacDetailDestination] {
        forwardEntries.map(\.destination)
    }

    public var currentEntryID: String? {
        currentEntry?.id.uuidString
    }

    public var currentScrollOffsetY: CGFloat {
        currentEntry?.scrollOffsetY ?? 0
    }

    public init(
        backStack: [MacDetailDestination] = [],
        current: MacDetailDestination? = nil,
        forwardStack: [MacDetailDestination] = []
    ) {
        self.backEntries = backStack.map { MacHistoryEntry(destination: $0) }
        self.currentEntry = current.map { MacHistoryEntry(destination: $0) }
        self.forwardEntries = forwardStack.map { MacHistoryEntry(destination: $0) }
    }

    public var canGoBack: Bool { !backEntries.isEmpty }
    public var canGoForward: Bool { !forwardEntries.isEmpty }

    public mutating func seedIfEmpty(_ destination: MacDetailDestination) {
        if currentEntry == nil {
            currentEntry = MacHistoryEntry(destination: destination)
        }
    }

    public mutating func open(_ destination: MacDetailDestination) {
        guard currentEntry?.destination != destination else { return }
        if let existing = currentEntry {
            backEntries.append(existing)
        }
        currentEntry = MacHistoryEntry(destination: destination)
        forwardEntries.removeAll()
    }

    @discardableResult
    public mutating func goBack() -> MacDetailDestination? {
        guard let previous = backEntries.popLast() else { return nil }
        if let existing = currentEntry {
            forwardEntries.append(existing)
        }
        currentEntry = previous
        return previous.destination
    }

    @discardableResult
    public mutating func goForward() -> MacDetailDestination? {
        guard let next = forwardEntries.popLast() else { return nil }
        if let existing = currentEntry {
            backEntries.append(existing)
        }
        currentEntry = next
        return next.destination
    }

    public mutating func updateScrollOffset(_ offsetY: CGFloat, forEntryID entryID: String) {
        let clamped = max(0, offsetY)
        if var cur = currentEntry, cur.id.uuidString == entryID {
            cur.scrollOffsetY = clamped
            currentEntry = cur
            return
        }
        if let idx = backEntries.firstIndex(where: { $0.id.uuidString == entryID }) {
            backEntries[idx].scrollOffsetY = clamped
            return
        }
        if let idx = forwardEntries.firstIndex(where: { $0.id.uuidString == entryID }) {
            forwardEntries[idx].scrollOffsetY = clamped
        }
    }
}

public enum MacClipboard {
    @MainActor
    public static func copy(_ string: String, to pasteboard: NSPasteboard = .general) {
        pasteboard.clearContents()
        pasteboard.setString(string, forType: .string)
    }
}

@MainActor
@Observable
public final class MacAppModel {
    private let config: AppConfig
    private let defaults: UserDefaults
    private let sectionDefaultsKey: String
    private let visibilityDefaultsKey: String

    public let availableItems: [DictionaryMacItem]

    public var selectedSection: DictionaryMacItem {
        didSet {
            defaults.set(selectedSection.rawValue, forKey: sectionDefaultsKey)
            syncActiveMetadataForCurrentSection()
        }
    }

    public var columnVisibility: NavigationSplitViewVisibility {
        didSet {
            defaults.set(Self.encodeVisibility(columnVisibility), forKey: visibilityDefaultsKey)
        }
    }

    public var wordsHistory = MacNavigationHistory()
    public var wotdHistory = MacNavigationHistory()
    public var carvedHistory = MacNavigationHistory()
    public var savedHistory = MacNavigationHistory()

    public var activeWordDetail: EntryDetail?
    public var activeInscriptionRunes: String?
    public var activeToolRunes: String?
    public var activeShareImagePayload: MacRuneSharePayload?
    public var activeToolbarTitle: String
    public var copiedRunesNotice = false
    public var compareQueue: [String] = []
    public var selectedDraftID: String?
    public var wordsQuery = ""
    public var wordsFilter: WordIndexBrowsing.KindFilter = .all
    public var carvedQuery = ""
    public var carvedSelectedChipKey: String?
    public var carvedSelectedCountry: String?
    public var carvedWithPhotoOnly = false
    public var carvedAllInscriptions: [InscriptionSummary] = []
    public var carvedAvailableCountries: [String] = []
    public var carvedLoadedPackGeneration: Int = -1
    public var carvedShowingDetailOverMap = false
    @ObservationIgnored private var liveScrollOffsets: [String: CGFloat] = [:]
    public var pendingFocusSearch = false
    public var focusSearchNonce = 0
    public var requestImportNonce = 0
    public var requestExportNonce = 0

    private var copiedResetTask: Task<Void, Never>?

    public init(config: AppConfig, defaults: UserDefaults = .standard) {
        self.config = config
        self.defaults = defaults
        let prefix = config.settingsKeyPrefix
        self.sectionDefaultsKey = "\(prefix)mac.selectedSection"
        self.visibilityDefaultsKey = "\(prefix)mac.columnVisibility"
        self.activeToolbarTitle = config.appDisplayName
        let items = config.macSidebarGroups.flatMap(\.items)
        self.availableItems = items
        self.carvedSelectedChipKey = config.inscriptionFilterChips.first?.key

        if let rawSection = defaults.string(forKey: self.sectionDefaultsKey),
           let section = DictionaryMacItem(rawValue: rawSection),
           items.contains(section) {
            self.selectedSection = section
        } else {
            self.selectedSection = items.first ?? .words
        }

        if let rawVis = defaults.string(forKey: self.visibilityDefaultsKey) {
            self.columnVisibility = Self.decodeVisibility(rawVis)
        } else {
            self.columnVisibility = .all
        }
    }

    public func shortcutCharacter(for item: DictionaryMacItem) -> Character? {
        guard let idx = availableItems.firstIndex(of: item), idx < 9 else { return nil }
        return Character("\(idx + 1)")
    }

    public var currentDestination: MacDetailDestination? {
        switch selectedSection {
        case .words: return wordsHistory.current
        case .wordOfTheDay: return wotdHistory.current
        case .carvedInRunes, .inscriptions: return carvedHistory.current
        case .savedWords: return savedHistory.current
        case .runes, .names, .verse, .compare, .drafts: return nil
        }
    }

    public var supportsHistoryNavigation: Bool {
        switch selectedSection {
        case .words, .wordOfTheDay, .carvedInRunes, .inscriptions, .savedWords: return true
        case .runes, .names, .verse, .compare, .drafts: return false
        }
    }

    public var canGoBack: Bool {
        switch selectedSection {
        case .words: return wordsHistory.canGoBack
        case .wordOfTheDay: return wotdHistory.canGoBack
        case .carvedInRunes, .inscriptions: return carvedHistory.canGoBack || carvedShowingDetailOverMap
        case .savedWords: return savedHistory.canGoBack
        case .runes, .names, .verse, .compare, .drafts: return false
        }
    }

    public var canGoForward: Bool {
        switch selectedSection {
        case .words: return wordsHistory.canGoForward
        case .wordOfTheDay: return wotdHistory.canGoForward
        case .carvedInRunes, .inscriptions: return carvedHistory.canGoForward
        case .savedWords: return savedHistory.canGoForward
        case .runes, .names, .verse, .compare, .drafts: return false
        }
    }

    public var currentRunesText: String? {
        switch selectedSection {
        case .runes, .names, .drafts:
            if let text = activeToolRunes, !text.isEmpty {
                return text
            }
            return nil
        case .verse, .compare:
            return nil
        case .words, .wordOfTheDay, .carvedInRunes, .inscriptions, .savedWords:
            switch currentDestination {
            case .word:
                if let text = activeWordDetail?.runes?.text, !text.isEmpty {
                    return text
                }
                return nil
            case .inscription:
                if let text = activeInscriptionRunes, !text.isEmpty {
                    return text
                }
                return nil
            case .descendants, nil:
                return nil
            }
        }
    }

    public var isViewingWord: Bool {
        if case .word = currentDestination, activeWordDetail != nil {
            return true
        }
        return false
    }

    public func selectSection(_ section: DictionaryMacItem) {
        syncAndPruneScrollOffsets()
        selectedSection = section
    }

    public func openDestination(_ destination: MacDetailDestination, in section: DictionaryMacItem? = nil) {
        syncAndPruneScrollOffsets()
        let target = section ?? selectedSection
        switch target {
        case .words: wordsHistory.open(destination)
        case .wordOfTheDay: wotdHistory.open(destination)
        case .carvedInRunes, .inscriptions: carvedHistory.open(destination)
        case .savedWords: savedHistory.open(destination)
        case .runes, .names, .verse, .compare, .drafts:
            wordsHistory.open(destination)
            selectedSection = .words
        }
        syncAndPruneScrollOffsets()
    }

    public func goBack() {
        syncAndPruneScrollOffsets()
        switch selectedSection {
        case .words: wordsHistory.goBack()
        case .wordOfTheDay: wotdHistory.goBack()
        case .carvedInRunes, .inscriptions:
            if carvedHistory.canGoBack {
                carvedHistory.goBack()
            } else if carvedShowingDetailOverMap {
                carvedShowingDetailOverMap = false
            }
        case .savedWords: savedHistory.goBack()
        case .runes, .names, .verse, .compare, .drafts: break
        }
    }

    public func goForward() {
        syncAndPruneScrollOffsets()
        switch selectedSection {
        case .words: wordsHistory.goForward()
        case .wordOfTheDay: wotdHistory.goForward()
        case .carvedInRunes, .inscriptions: carvedHistory.goForward()
        case .savedWords: savedHistory.goForward()
        case .runes, .names, .verse, .compare, .drafts: break
        }
    }

    public func triggerFind() {
        if selectedSection != .words && selectedSection != .carvedInRunes && selectedSection != .inscriptions {
            selectedSection = .words
        }
        pendingFocusSearch = (selectedSection == .words)
        focusSearchNonce += 1
    }

    public func toggleSaveCurrentWord(in appState: AppState) {
        guard isViewingWord, let detail = activeWordDetail else { return }
        appState.toggleSaved(detail.id)
    }

    public func openWordInWords(_ id: String) {
        wordsQuery = ""
        wordsFilter = .all
        wordsHistory.open(.word(id))
        selectedSection = .words
    }

    public func openInscriptionInCarved(_ id: String) {
        carvedHistory.open(.inscription(id))
        carvedShowingDetailOverMap = true
        if availableItems.contains(.carvedInRunes) {
            selectedSection = .carvedInRunes
        } else if availableItems.contains(.inscriptions) {
            selectedSection = .inscriptions
        } else {
            wordsHistory.open(.inscription(id))
            selectedSection = .words
        }
    }

    public func backToCarvedMap() {
        carvedShowingDetailOverMap = false
    }

    public func requestExportSavedData() {
        guard availableItems.contains(.savedWords) else { return }
        selectedSection = .savedWords
        requestExportNonce += 1
    }

    public func requestImportSavedData() {
        guard availableItems.contains(.savedWords) else { return }
        selectedSection = .savedWords
        requestImportNonce += 1
    }

    public func addToCompareQueue(_ entryID: String) {
        guard !compareQueue.contains(entryID) else { return }
        if compareQueue.count >= 8 {
            compareQueue.removeFirst()
        }
        compareQueue.append(entryID)
    }

    public func compareCurrentWord() {
        guard availableItems.contains(.compare), isViewingWord, let detail = activeWordDetail else { return }
        addToCompareQueue(detail.id)
        selectedSection = .compare
    }

    public func copyCurrentRunes(to pasteboard: NSPasteboard = .general) {
        guard let text = currentRunesText else { return }
        MacClipboard.copy(text, to: pasteboard)
        copiedRunesNotice = true
        copiedResetTask?.cancel()
        copiedResetTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            self?.copiedRunesNotice = false
        }
    }

    public func updateLoadedWord(_ detail: EntryDetail?) {
        activeWordDetail = detail
        if let detail {
            activeToolbarTitle = AppFormatting.displayLemma(detail.lemma, label: detail.label)
        }
    }

    public func updateLoadedInscription(title: String, runes: String?) {
        activeInscriptionRunes = runes
        activeToolbarTitle = title
    }

    public func liveScrollOffset(for key: String, fallback: CGFloat = 0) -> CGFloat {
        liveScrollOffsets[key] ?? fallback
    }

    public func setLiveScrollOffset(_ offsetY: CGFloat, for key: String) {
        liveScrollOffsets[key] = max(0, offsetY)
    }

    /// Flushes non-observable live scroll offsets into `MacNavigationHistory`
    /// entries and drops offsets for entries that are no longer reachable.
    public func syncAndPruneScrollOffsets() {
        var validKeys: Set<String> = ["carved-list"]
        func sync(history: inout MacNavigationHistory, sections: [DictionaryMacItem]) {
            let entries = history.backEntries + (history.currentEntry.map { [$0] } ?? []) + history.forwardEntries
            for entry in entries {
                let rawID = entry.id.uuidString
                for section in sections {
                    let stepKey = "\(section.rawValue):\(rawID)"
                    validKeys.insert(stepKey)
                    if let y = liveScrollOffsets[stepKey] {
                        history.updateScrollOffset(y, forEntryID: rawID)
                    }
                }
            }
        }
        sync(history: &wordsHistory, sections: [.words])
        sync(history: &wotdHistory, sections: [.wordOfTheDay])
        sync(history: &carvedHistory, sections: [.carvedInRunes, .inscriptions])
        sync(history: &savedHistory, sections: [.savedWords])
        liveScrollOffsets = liveScrollOffsets.filter { validKeys.contains($0.key) }
    }

    public func scrollRestorationContext(forSection section: DictionaryMacItem) -> MacScrollRestorationContext? {
        let history: MacNavigationHistory
        switch section {
        case .words: history = wordsHistory
        case .wordOfTheDay: history = wotdHistory
        case .carvedInRunes, .inscriptions: history = carvedHistory
        case .savedWords: history = savedHistory
        case .runes, .names, .verse, .compare, .drafts: return nil
        }
        guard let entryID = history.currentEntryID else { return nil }
        let stepKey = "\(section.rawValue):\(entryID)"
        return MacScrollRestorationContext(
            stepID: stepKey,
            initialOffsetY: liveScrollOffsets[stepKey] ?? history.currentScrollOffsetY,
            isContentReady: true
        ) { [weak self] stepID, y in
            guard let self else { return }
            self.liveScrollOffsets[stepID] = max(0, y)
        }
    }

    private func syncActiveMetadataForCurrentSection() {
        if !isViewingWord {
            activeWordDetail = nil
        }
        if case .inscription = currentDestination {
            // Keep inscription runes if already viewing an inscription
        } else {
            activeInscriptionRunes = nil
        }
        activeToolRunes = nil
        if selectedSection != .words {
            pendingFocusSearch = false
        }
        if selectedSection != .runes {
            activeShareImagePayload = nil
        }
        if currentDestination == nil {
            activeToolbarTitle = selectedSection.defaultTitle
        }
    }

    private static func encodeVisibility(_ visibility: NavigationSplitViewVisibility) -> String {
        switch visibility {
        case .detailOnly: return "detailOnly"
        case .doubleColumn: return "doubleColumn"
        default: return "all"
        }
    }

    private static func decodeVisibility(_ raw: String) -> NavigationSplitViewVisibility {
        switch raw {
        case "detailOnly": return .detailOnly
        case "doubleColumn": return .doubleColumn
        default: return .all
        }
    }
}
#endif

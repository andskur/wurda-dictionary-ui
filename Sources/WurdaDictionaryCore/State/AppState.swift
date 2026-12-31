import Foundation
import Observation
import Wurda
#if os(iOS) || os(macOS)
import WurdaMapUI
#endif

/// Root observable app state coordinating optional platform startup hooks and background pack loading.
@MainActor
@Observable
public final class AppState {
    public enum LoadPhase: Equatable, Sendable {
        case loading
        case ready(LoadedPackMetadata)
        case failed(PackStartupError)
    }

    public let config: AppConfig
    public private(set) var phase: LoadPhase = .loading
    public private(set) var engine: EngineService?
    public private(set) var wordIndex: WordIndex?
    public private(set) var wordIndexByID: [String: WordIndex.Entry] = [:]
    public private(set) var packGeneration: Int = 0
    public private(set) var photoSummary: InscriptionPhotoSummary?
    public private(set) var hasLoadedPhotos: Bool
    public private(set) var inscriptionIDsWithBundledPhoto: Set<String> = []
    public private(set) var inscriptionThumbnailURLs: [String: URL] = [:]
    public private(set) var inscriptionDefaultThumbnailKinds: [String: DefaultThumbnailKind] = [:]
    #if os(iOS) || os(macOS)
    public private(set) var mapFacets: InscriptionsFacetsFile?
    public private(set) var mapGeometryAndPoints: MapDataStore.GeometryAndPoints?
    public private(set) var mapGeometryLoadFailed: Bool = false
    public private(set) var cachedInscriptionsList: [InscriptionSummary] = []
    public var pendingMapJump: InscriptionsMapJumpRequest?
    public let sharedInscriptionsBrowserState: InscriptionsBrowserState
    #endif
    public var catalog: Catalog? {
        if case .ready(let metadata) = phase {
            return metadata.catalog
        }
        return nil
    }
    public var savedWords: [SavedWordRecord] = []
    public var drafts: [DraftRecord] = []
    public private(set) var savedWordsSyncState: SavedWordsSyncState = SavedWordsSyncState()
    public var lastDraftNotice: String?
    public var onSavedWordsSyncStateChanged: (@MainActor (SavedWordsSyncState) -> Void)?

    private var didRunStartup = false
    private var photoLoadTask: Task<InscriptionPhotoStore, Never>?
    private var photoStore: InscriptionPhotoStore?
    #if os(iOS) || os(macOS)
    private var mapFacetsLoadTask: Task<InscriptionsFacetsFile?, Never>?
    private var mapGeometryLoadTask: Task<MapDataStore.GeometryAndPoints?, Never>?
    private var inscriptionsListLoadTask: Task<[InscriptionSummary], Error>?
    private var cachedInscriptionsPackGeneration: Int = -1
    #endif
    private let onBeforeFirstLoad: (@MainActor () -> Void)?
    private let savedDataURL: URL?
    private let syncStateURL: URL?
    private let bundle: Bundle

    public convenience init(
        config: AppConfig,
        bundle: Bundle = .main,
        onBeforeFirstLoad: (@MainActor () -> Void)? = nil
    ) {
        self.init(
            config: config,
            bundle: bundle,
            onBeforeFirstLoad: onBeforeFirstLoad,
            savedDataURL: SavedDataStore.defaultFileURL(fileName: config.savedDataFileName),
            syncStateURL: SavedWordsSyncStore.defaultFileURL(fileName: config.syncStateFileName)
        )
    }

    /// Designated initializer where passing `nil` for `savedDataURL` or `syncStateURL`
    /// disables disk persistence (matching Proto-Germanic 2.1.0 for previews and tests).
    public init(
        config: AppConfig,
        bundle: Bundle = .main,
        onBeforeFirstLoad: (@MainActor () -> Void)? = nil,
        savedDataURL: URL?,
        syncStateURL: URL?
    ) {
        self.config = config
        self.bundle = bundle
        self.onBeforeFirstLoad = onBeforeFirstLoad
        self.savedDataURL = savedDataURL
        self.syncStateURL = syncStateURL
        self.hasLoadedPhotos = (config.photosSubdirectory == nil)
        #if os(iOS) || os(macOS)
        self.sharedInscriptionsBrowserState = InscriptionsBrowserState(config: config)
        #endif

        let loaded = SavedDataStore.load(from: savedDataURL)
        self.savedWords = loaded.savedWords
        self.drafts = loaded.drafts
        let loadedSync = SavedWordsSyncStore.load(from: syncStateURL)
        let reconciled = SavedWordsSyncEngine.reconcileLocal(savedWords: loaded.savedWords, syncState: loadedSync)
        self.savedWordsSyncState = reconciled
        if reconciled != loadedSync {
            SavedWordsSyncStore.save(reconciled, to: syncStateURL)
        }
    }

    private func persistSavedData() {
        SavedDataStore.save(SavedDataStore.PersistedState(savedWords: savedWords, drafts: drafts), to: savedDataURL)
    }

    private func persistSyncState() {
        SavedWordsSyncStore.save(savedWordsSyncState, to: syncStateURL)
        onSavedWordsSyncStateChanged?(savedWordsSyncState)
    }

    public func isSaved(_ entryID: String) -> Bool {
        savedWords.contains { $0.entryId == entryID }
    }

    public func toggleSaved(_ entryID: String) {
        if let idx = savedWords.firstIndex(where: { $0.entryId == entryID }) {
            savedWords.remove(at: idx)
            SavedWordsSyncEngine.recordRemove(entryId: entryID, in: &savedWordsSyncState)
        } else {
            let record = SavedWordRecord(entryId: entryID)
            savedWords.append(record)
            SavedWordsSyncEngine.recordSave(entryId: entryID, savedAt: record.savedAt, in: &savedWordsSyncState)
        }
        persistSavedData()
        persistSyncState()
    }

    public func removeSaved(_ entryID: String) {
        let hadWord = savedWords.contains { $0.entryId == entryID }
        savedWords.removeAll { $0.entryId == entryID }
        if hadWord || savedWordsSyncState.entries[entryID]?.state == .saved {
            SavedWordsSyncEngine.recordRemove(entryId: entryID, in: &savedWordsSyncState)
            persistSavedData()
            persistSyncState()
        }
    }

    /// Merges a remote saved-words sync snapshot using Last-Write-Wins + tombstones.
    /// Drafts are never modified. Returns the resulting merged sync state.
    @discardableResult
    public func applyRemoteSavedWordsSync(_ remote: SavedWordsSyncState) -> SavedWordsSyncState {
        let merged = SavedWordsSyncEngine.merge(local: savedWordsSyncState, remote: remote)
        let nextWords = SavedWordsSyncEngine.materializeSavedWords(from: merged, existingOrder: savedWords)
        let syncChanged = (merged != savedWordsSyncState)
        let wordsChanged = (nextWords != savedWords)
        if syncChanged {
            savedWordsSyncState = merged
            SavedWordsSyncStore.save(merged, to: syncStateURL)
        }
        if wordsChanged {
            savedWords = nextWords
            persistSavedData()
        }
        return merged
    }

    @discardableResult
    public func createDraft(name: String = "New draft") -> DraftRecord {
        let draft = DraftRecord(name: name)
        drafts.insert(draft, at: 0)
        persistSavedData()
        return draft
    }

    public func updateDraft(_ draft: DraftRecord) {
        var updated = draft
        updated.updatedAt = SavedDataStore.isoNow()
        if let idx = drafts.firstIndex(where: { $0.id == draft.id }) {
            drafts[idx] = updated
        } else {
            drafts.insert(updated, at: 0)
        }
        persistSavedData()
    }

    public func removeDraft(_ draftID: String) {
        drafts.removeAll { $0.id == draftID }
        persistSavedData()
    }

    public func stageFormForDraft(entryID: String, lemma: String, form: String, slot: String?) {
        var target = drafts.first ?? createDraft(name: "My draft")
        target.items.append(.entry(
            id: "item-\(UUID().uuidString.lowercased())",
            entryId: entryID,
            form: form,
            slot: slot,
            lineBreakAfter: false
        ))
        updateDraft(target)
        let slotText = slot.map { " (\($0))" } ?? ""
        lastDraftNotice = "Added \(form)\(slotText) from \(lemma) to \u{201C}\(target.name.isEmpty ? "draft" : target.name)\u{201D}."
    }

    public func importJSONData(_ data: Data) -> ImportOutcome {
        let outcome = SavedDataStore.parseAndMergeImport(
            rawData: data,
            currentWords: savedWords,
            currentDrafts: drafts
        )
        if case .success(let nextWords, let nextDrafts, _) = outcome {
            let previousIDs = Set(savedWords.map(\.entryId))
            savedWords = nextWords
            drafts = nextDrafts
            var syncChanged = false
            for word in nextWords where !previousIDs.contains(word.entryId) {
                SavedWordsSyncEngine.recordSave(entryId: word.entryId, savedAt: word.savedAt, in: &savedWordsSyncState)
                syncChanged = true
            }
            persistSavedData()
            if syncChanged {
                persistSyncState()
            }
        }
        return outcome
    }

    public func exportJSONData() throws -> Data {
        try SavedDataStore.serializeExport(savedWords: savedWords, drafts: drafts)
    }

    /// Runs once on first launch, opening and verifying signed data packs off the main thread.
    public func startIfNeeded() async {
        guard !didRunStartup else { return }
        didRunStartup = true
        await loadPacks()
    }

    public func inscriptionThumbnailURL(for inscriptionID: String) -> URL? {
        inscriptionThumbnailURLs[inscriptionID]
    }

    public func defaultThumbnailKind(for inscriptionID: String) -> DefaultThumbnailKind {
        inscriptionDefaultThumbnailKinds[inscriptionID] ?? .other
    }

    public func hasBundledPhoto(for inscriptionID: String) -> Bool {
        inscriptionIDsWithBundledPhoto.contains(inscriptionID)
    }

    /// Triggers or awaits the single background photo index load without blocking inscription text lists.
    public func ensurePhotosLoaded() async {
        guard config.photosSubdirectory != nil else {
            hasLoadedPhotos = true
            return
        }
        if photoStore != nil { return }
        let store = await startPhotoLoadIfNeeded().value
        applyLoadedPhotoStore(store)
    }

    private func applyLoadedPhotoStore(_ store: InscriptionPhotoStore) {
        photoStore = store
        photoSummary = store.summary
        inscriptionIDsWithBundledPhoto = store.bundledPhotoIDs
        inscriptionThumbnailURLs = store.thumbnailURLs
        inscriptionDefaultThumbnailKinds = store.defaultThumbnailKinds
        hasLoadedPhotos = true
    }

    /// Resolves photo content for an inscription ID after the single background
    /// `photos.json` load finishes. Never throws or blocks startup pack readiness.
    public func photosContent(for inscriptionID: String) async -> InscriptionPhotoContent {
        if let photoStore {
            return await photoStore.content(for: inscriptionID)
        }
        if let task = photoLoadTask {
            let store = await task.value
            applyLoadedPhotoStore(store)
            return await store.content(for: inscriptionID)
        }
        guard config.photosSubdirectory != nil else {
            return .none
        }
        let store = await startPhotoLoadIfNeeded().value
        applyLoadedPhotoStore(store)
        return await store.content(for: inscriptionID)
    }

    #if os(iOS) || os(macOS)
    public func ensureMapFacetsLoaded() async -> InscriptionsFacetsFile? {
        guard let subdir = config.mapSubdirectory else { return nil }
        if let mapFacets { return mapFacets }
        if let task = mapFacetsLoadTask {
            let loaded = await task.value
            mapFacets = loaded
            return loaded
        }
        let activeBundle = bundle
        let task = Task.detached(priority: .utility) {
            MapDataStore.loadFacets(from: activeBundle, subdirectory: subdir)
        }
        mapFacetsLoadTask = task
        let loaded = await task.value
        mapFacets = loaded
        return loaded
    }

    public func ensureMapGeometryAndPointsLoaded() async -> MapDataStore.GeometryAndPoints? {
        guard let subdir = config.mapSubdirectory else {
            mapGeometryLoadFailed = true
            return nil
        }
        if let mapGeometryAndPoints { return mapGeometryAndPoints }
        if mapGeometryLoadFailed { return nil }
        if let task = mapGeometryLoadTask {
            let loaded = await task.value
            mapGeometryAndPoints = loaded
            mapGeometryLoadFailed = (loaded == nil)
            return loaded
        }
        let activeBundle = bundle
        let task = Task.detached(priority: .userInitiated) {
            MapDataStore.loadGeometryAndPoints(from: activeBundle, subdirectory: subdir)
        }
        mapGeometryLoadTask = task
        let loaded = await task.value
        mapGeometryAndPoints = loaded
        mapGeometryLoadFailed = (loaded == nil)
        return loaded
    }

    public func ensureAllInscriptionsLoaded() async throws -> [InscriptionSummary] {
        let currentGen = packGeneration
        if cachedInscriptionsPackGeneration == currentGen && !cachedInscriptionsList.isEmpty {
            return cachedInscriptionsList
        }
        guard let engine else {
            throw PackStartupError.packOpenFailed("Dictionary engine is unavailable.")
        }
        let activeTask: Task<[InscriptionSummary], Error>
        if cachedInscriptionsPackGeneration == currentGen, let existing = inscriptionsListLoadTask {
            activeTask = existing
        } else {
            cachedInscriptionsPackGeneration = currentGen
            let created = Task<[InscriptionSummary], Error> {
                try await engine.inscriptions().inscriptions
            }
            inscriptionsListLoadTask = created
            activeTask = created
        }
        do {
            let loaded = try await activeTask.value
            if packGeneration == currentGen {
                cachedInscriptionsList = loaded
            }
            return loaded
        } catch {
            if packGeneration == currentGen {
                inscriptionsListLoadTask = nil
                cachedInscriptionsPackGeneration = -1
            }
            throw error
        }
    }

    public func requestOpenMapForWord(entryID: String, displayLemma: String, inscriptionIDs: Set<String>) {
        pendingMapJump = InscriptionsMapJumpRequest(
            wordFilter: InscriptionsWordFilter(
                entryID: entryID,
                displayLemma: displayLemma,
                inscriptionIDs: inscriptionIDs
            )
        )
    }

    public func requestOpenMapForInscription(_ inscriptionID: String) {
        pendingMapJump = InscriptionsMapJumpRequest(focusInscriptionID: inscriptionID)
    }

    public func consumePendingMapJump() -> InscriptionsMapJumpRequest? {
        defer { pendingMapJump = nil }
        return pendingMapJump
    }

    public func inscriptionsBrowserState() -> InscriptionsBrowserState {
        sharedInscriptionsBrowserState
    }
    #endif

    @discardableResult
    private func startPhotoLoadIfNeeded() -> Task<InscriptionPhotoStore, Never> {
        if let existing = photoLoadTask {
            return existing
        }
        let subdirectory = config.photosSubdirectory
        let activeBundle = bundle
        let task = Task.detached(priority: .utility) {
            InscriptionPhotoStore.loadFromBundle(subdirectory: subdirectory, bundle: activeBundle)
        }
        photoLoadTask = task
        Task { @MainActor [weak self] in
            let store = await task.value
            guard let self else { return }
            self.applyLoadedPhotoStore(store)
        }
        return task
    }

    /// Retries pack verification and loading off the main thread.
    public func loadPacks() async {
        phase = .loading
        onBeforeFirstLoad?()
        if config.photosSubdirectory != nil {
            startPhotoLoadIfNeeded()
        }

        let activeConfig = config
        let activeBundle = bundle
        let result: Result<EngineService, PackStartupError> = await Task.detached(priority: .userInitiated) {
            do {
                let service = try EngineService.loadFromBundle(config: activeConfig, bundle: activeBundle)
                return .success(service)
            } catch let error as PackStartupError {
                return .failure(error)
            } catch {
                return .failure(.packOpenFailed(error.localizedDescription))
            }
        }.value

        switch result {
        case .success(let service):
            let bundle = await service.startupBundle()
            engine = service
            wordIndex = bundle.wordIndex
            wordIndexByID = Dictionary(
                bundle.wordIndex.entries.map { ($0.id, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            packGeneration += 1
            #if os(iOS) || os(macOS)
            mapFacets = nil
            mapFacetsLoadTask = nil
            mapGeometryAndPoints = nil
            mapGeometryLoadTask = nil
            mapGeometryLoadFailed = false
            cachedInscriptionsList = []
            inscriptionsListLoadTask = nil
            cachedInscriptionsPackGeneration = -1
            #endif
            phase = .ready(bundle.metadata)
        case .failure(let error):
            engine = nil
            wordIndex = nil
            wordIndexByID = [:]
            phase = .failed(error)
        }
    }
}

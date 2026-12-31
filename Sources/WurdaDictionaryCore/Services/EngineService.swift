import Foundation
import Wurda

/// Errors returned when bundled packs or the word index cannot be opened safely.
public enum PackStartupError: Error, Equatable, Sendable {
    case missingLexiconPack(String)
    case missingLexiconSignature(String)
    case missingInscriptionsPack(String)
    case missingInscriptionsSignature(String)
    case signatureFailed(String)
    case packOpenFailed(String)
    case missingWordIndex
    case invalidWordIndex(String)

    public var title: String {
        switch self {
        case .missingLexiconPack, .missingInscriptionsPack:
            return "Dictionary data is missing"
        case .missingLexiconSignature, .missingInscriptionsSignature, .signatureFailed:
            return "Dictionary data could not be verified"
        case .packOpenFailed:
            return "Dictionary data could not be opened"
        case .missingWordIndex, .invalidWordIndex:
            return "Word index is unavailable"
        }
    }

    public var message: String {
        switch self {
        case .missingLexiconPack(let label):
            return "This build does not include the \(label) lexicon pack. Reinstall the app or run the pack fetch script before building."
        case .missingLexiconSignature(let label):
            return "The signature file for the \(label) lexicon pack is missing. The app will not open unsigned data."
        case .missingInscriptionsPack(let label):
            return "This build does not include the \(label) inscriptions pack. Reinstall the app or run the pack fetch script before building."
        case .missingInscriptionsSignature(let label):
            return "The signature file for the \(label) inscriptions pack is missing. The app will not open unsigned data."
        case .signatureFailed(let detail):
            return "Signature verification failed (\(detail)). The app refuses to open unverified data."
        case .packOpenFailed(let detail):
            return "The verified data pack could not be opened (\(detail))."
        case .missingWordIndex:
            return "The bundled A to Z word index is missing. Run the word index build script before building."
        case .invalidWordIndex(let detail):
            return "The bundled word index does not match the installed lexicon pack (\(detail))."
        }
    }
}

/// Summary metadata exposed to the UI after startup verification succeeds.
public struct LoadedPackMetadata: Equatable, Sendable {
    public let lexiconVersion: String
    public let inscriptionsVersion: String
    public let lexiconPackVersions: [String]
    public let inscriptionsPackVersions: [String]
    public let entryCount: Int
    public let inscriptionCount: Int
    public let wurdaVersion: String
    public let attributions: [String]
    public let catalog: Catalog?

    public init(
        lexiconVersion: String,
        inscriptionsVersion: String,
        lexiconPackVersions: [String] = [],
        inscriptionsPackVersions: [String] = [],
        entryCount: Int,
        inscriptionCount: Int,
        wurdaVersion: String,
        attributions: [String],
        catalog: Catalog? = nil
    ) {
        self.lexiconVersion = lexiconVersion
        self.inscriptionsVersion = inscriptionsVersion
        self.lexiconPackVersions = lexiconPackVersions.isEmpty ? [lexiconVersion] : lexiconPackVersions
        self.inscriptionsPackVersions = inscriptionsPackVersions.isEmpty ? [inscriptionsVersion] : inscriptionsPackVersions
        self.entryCount = entryCount
        self.inscriptionCount = inscriptionCount
        self.wurdaVersion = wurdaVersion
        self.attributions = attributions
        self.catalog = catalog
    }
}

/// Actor owning the immutable `Wurda` engine handle so every engine call runs
/// off the main thread.
public actor EngineService {
    public struct StartupBundle: Sendable {
        public let metadata: LoadedPackMetadata
        public let wordIndex: WordIndex
    }

    private let engine: Wurda
    public let metadata: LoadedPackMetadata
    public let wordIndex: WordIndex
    public let catalog: Catalog?
    private var bindrunesCache: [String: BindrunesResult] = [:]

    public init(engine: Wurda, metadata: LoadedPackMetadata, wordIndex: WordIndex, catalog: Catalog? = nil) {
        self.engine = engine
        self.metadata = metadata
        self.wordIndex = wordIndex
        self.catalog = catalog ?? metadata.catalog
    }

    /// Loads, signature-verifies, and opens all bundled lexicon and inscriptions
    /// packs matching `config` alongside the build-time word index off the main thread.
    public static func loadFromBundle(
        config: AppConfig,
        bundle: Bundle = .main,
        subdirectory: String? = nil
    ) throws -> EngineService {
        let dir = subdirectory ?? config.packsSubdirectory
        var lexiconURLs: [URL] = []
        var seenLexiconPaths = Set<String>()
        for prefix in config.lexiconPackPrefixes {
            guard let url = bundle.url(
                forResource: nil,
                withExtension: "wpk",
                subdirectory: dir,
                prefix: prefix
            ) else {
                throw PackStartupError.missingLexiconPack(prefix)
            }
            let standardized = url.standardizedFileURL.path
            guard seenLexiconPaths.insert(standardized).inserted else {
                throw PackStartupError.packOpenFailed("Overlapping lexicon pack prefix matched \(url.lastPathComponent) more than once.")
            }
            let sigURL = url.appendingPathExtension("minisig")
            guard FileManager.default.fileExists(atPath: sigURL.path) else {
                throw PackStartupError.missingLexiconSignature(url.lastPathComponent)
            }
            lexiconURLs.append(url)
        }

        var inscriptionsURLs: [URL] = []
        var seenInscriptionsPaths = Set<String>()
        for prefix in config.inscriptionsPackPrefixes {
            guard let url = bundle.url(
                forResource: nil,
                withExtension: "wpk",
                subdirectory: dir,
                prefix: prefix
            ) else {
                throw PackStartupError.missingInscriptionsPack(prefix)
            }
            let standardized = url.standardizedFileURL.path
            guard seenInscriptionsPaths.insert(standardized).inserted else {
                throw PackStartupError.packOpenFailed("Overlapping inscriptions pack prefix matched \(url.lastPathComponent) more than once.")
            }
            let sigURL = url.appendingPathExtension("minisig")
            guard FileManager.default.fileExists(atPath: sigURL.path) else {
                throw PackStartupError.missingInscriptionsSignature(url.lastPathComponent)
            }
            inscriptionsURLs.append(url)
        }

        return try loadFromFiles(
            lexiconURLs: lexiconURLs,
            inscriptionsURLs: inscriptionsURLs,
            wordIndexURL: bundle.url(
                forResource: config.wordIndexResourceName,
                withExtension: config.wordIndexExtension,
                subdirectory: dir
            )
        )
    }

    /// Opens signed packs from single URLs (convenience overload for single-pack apps and tests).
    public static func loadFromFiles(
        lexiconURL: URL,
        inscriptionsURL: URL,
        wordIndexURL: URL?
    ) throws -> EngineService {
        try loadFromFiles(
            lexiconURLs: [lexiconURL],
            inscriptionsURLs: [inscriptionsURL],
            wordIndexURL: wordIndexURL
        )
    }

    /// Opens one or more signed lexicon packs and one or more signed inscriptions
    /// packs from explicit URLs, checking that the word index matches the primary
    /// lexicon pack SHA-256 digest.
    public static func loadFromFiles(
        lexiconURLs: [URL],
        inscriptionsURLs: [URL],
        wordIndexURL: URL?
    ) throws -> EngineService {
        guard let primaryLexiconURL = lexiconURLs.first else {
            throw PackStartupError.missingLexiconPack("primary")
        }

        let engine: Wurda
        do {
            engine = try Wurda(
                lexicons: lexiconURLs,
                inscriptions: inscriptionsURLs,
                verify: .signed
            )
        } catch let error as WurdaError {
            if error.code == .signature {
                throw PackStartupError.signatureFailed(error.message)
            }
            throw PackStartupError.packOpenFailed(error.message)
        } catch {
            throw PackStartupError.packOpenFailed(error.localizedDescription)
        }

        guard let wordIndexURL else {
            throw PackStartupError.missingWordIndex
        }

        let packSHA: String
        let indexBytes: Data
        do {
            packSHA = try WordIndex.sha256Hex(ofFileAt: primaryLexiconURL)
            indexBytes = try Data(contentsOf: wordIndexURL)
        } catch {
            throw PackStartupError.invalidWordIndex(error.localizedDescription)
        }

        let wordIndex: WordIndex
        do {
            wordIndex = try WordIndex.decode(data: indexBytes, expectedPackSHA256: packSHA)
        } catch let error as WordIndex.LoadError {
            throw PackStartupError.invalidWordIndex(String(describing: error))
        }

        let info = try mapPackError { try engine.info() }
        let loadedCatalog = try mapPackError { try engine.catalog() }

        let lexiconVersions = info.packs.map(\.dataVersion)
        let lexiconVersion = lexiconVersions.first ?? "unknown"
        let entryCount = info.packs.reduce(0) { $0 + Int($1.counts.entries) }

        let inscriptionsList: [InscriptionsPackSummary]
        if let multi = info.inscriptionsPacks, !multi.isEmpty {
            inscriptionsList = multi
        } else if let single = info.inscriptionsPack {
            inscriptionsList = [single]
        } else {
            inscriptionsList = []
        }
        let inscriptionsVersions = inscriptionsList.map(\.dataVersion)
        let inscriptionsVersion = inscriptionsVersions.first ?? "unknown"
        let inscriptionCount = inscriptionsList.reduce(0) { $0 + Int($1.counts.inscriptions) }

        let metadata = LoadedPackMetadata(
            lexiconVersion: lexiconVersion,
            inscriptionsVersion: inscriptionsVersion,
            lexiconPackVersions: lexiconVersions,
            inscriptionsPackVersions: inscriptionsVersions,
            entryCount: entryCount,
            inscriptionCount: inscriptionCount,
            wurdaVersion: info.sdkVersion,
            attributions: info.attribution,
            catalog: loadedCatalog
        )

        return EngineService(
            engine: engine,
            metadata: metadata,
            wordIndex: wordIndex,
            catalog: loadedCatalog
        )
    }

    public func startupBundle() -> StartupBundle {
        StartupBundle(metadata: metadata, wordIndex: wordIndex)
    }

    public func info() throws -> InfoResult {
        try engine.info()
    }

    public func search(_ request: SearchRequest) throws -> SearchResult {
        try engine.search(request)
    }

    public func entry(_ request: EntryRequest) throws -> EntryResult {
        try engine.entry(request)
    }

    public func paradigm(_ id: String) throws -> ParadigmResult {
        try engine.paradigm(id)
    }

    public func etymology(_ request: EtymologyRequest) throws -> EtymologyResult {
        try engine.etymology(request)
    }

    public func descendants(_ id: String) throws -> DescendantsResult {
        try engine.descendants(id)
    }

    public func analyse(_ request: AnalyseRequest) throws -> AnalyseResult {
        try engine.analyse(request)
    }

    public func write(_ request: WriteRequest) throws -> WriteResult {
        try engine.write(request)
    }

    public func bindrunes(_ script: String) throws -> BindrunesResult {
        if let cached = bindrunesCache[script] {
            return cached
        }
        let fetched = try engine.bindrunes(script)
        bindrunesCache[script] = fetched
        return fetched
    }

    public func read(_ request: ReadRequest) throws -> ReadResult {
        try engine.read(request)
    }

    public func alliterate(_ request: AlliterateRequest) throws -> AlliterateResult {
        try engine.alliterate(request)
    }

    public func rhyme(_ request: RhymeRequest) throws -> RhymeResult {
        try engine.rhyme(request)
    }

    public func compare(_ request: CompareRequest) throws -> CompareResult {
        try engine.compare(request)
    }

    public func attestations(_ idOrLemma: String) throws -> AttestsResult {
        try engine.attestations(idOrLemma)
    }

    public func inscription(_ idOrSignum: String) throws -> InscriptionResult {
        try engine.inscription(idOrSignum)
    }

    public func inscriptions() throws -> InscriptionsListResult {
        try engine.inscriptions()
    }

    public func buildName(first: String, second: String, female: Bool) throws -> NameResult {
        try engine.buildName(NameRequest(first: first, second: second, female: female))
    }

    public func nameElements(_ language: String? = nil) throws -> NameElementsResult {
        try engine.nameElements(language)
    }

    public func scripts() throws -> [ScriptSummary] {
        try engine.scripts()
    }

    public func pairings() throws -> [PairingSummary] {
        try engine.pairings()
    }

    private static func mapPackError<T>(_ body: () throws -> T) throws -> T {
        do {
            return try body()
        } catch let error as WurdaError {
            throw PackStartupError.packOpenFailed(error.message)
        } catch {
            throw PackStartupError.packOpenFailed(error.localizedDescription)
        }
    }
}

private extension Bundle {
    func url(
        forResource resourceName: String?,
        withExtension ext: String,
        subdirectory: String?,
        prefix: String
    ) -> URL? {
        guard let urls = urls(forResourcesWithExtension: ext, subdirectory: subdirectory) else {
            return nil
        }
        return urls
            .filter { url in
                let base = url.lastPathComponent
                if let resourceName {
                    return base == "\(resourceName).\(ext)"
                }
                return base.hasPrefix(prefix)
            }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .first
    }
}

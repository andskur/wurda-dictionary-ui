#if os(watchOS)
import SwiftUI
import WurdaDesign
import WurdaDesignUI
import WurdaDictionaryCore

public struct WatchRunesData: Hashable, Sendable {
    public let runes: String
    public let transliteration: String
    public let status: WurdaAttestationStatus
    public let runicFontName: String?

    public init(
        runes: String,
        transliteration: String,
        status: WurdaAttestationStatus,
        runicFontName: String? = nil
    ) {
        self.runes = runes
        self.transliteration = transliteration
        self.status = status
        self.runicFontName = runicFontName
    }
}

public enum WatchRoute: Hashable {
    case search
    case saved
    case word(String)
    case runes(WatchRunesData)
    case about
}

/// Shared root view for watchOS Wurda dictionary apps.
public struct WurdaDictionaryWatchRootView: View {
    @Bindable var appState: AppState
    @State private var syncBridge: WatchSavedWordsSyncBridge?

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        Group {
            switch appState.phase {
            case .loading:
                VStack(spacing: 8) {
                    ProgressView()
                        .tint(WatchPalette.accent(appState.config.accent))
                    Text("Opening dictionary...")
                        .font(WurdaTypography.small)
                        .foregroundStyle(WatchPalette.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)

            case .ready(let metadata):
                WatchRootView(appState: appState, metadata: metadata)

            case .failed(let error):
                PackErrorView(error: error) {
                    Task {
                        await appState.loadPacks()
                    }
                }
                .preferredColorScheme(.dark)
            }
        }
        .wurdaAppConfig(appState.config)
        .task {
            if syncBridge == nil {
                let bridge = WatchSavedWordsSyncBridge(appState: appState)
                bridge.start()
                syncBridge = bridge
            }
            await appState.startIfNeeded()
        }
    }
}

public struct WatchRootView: View {
    @Bindable var appState: AppState
    let metadata: LoadedPackMetadata
    @State private var path: [WatchRoute] = []

    public init(appState: AppState, metadata: LoadedPackMetadata) {
        self.appState = appState
        self.metadata = metadata
    }

    public var body: some View {
        NavigationStack(path: $path) {
            WatchTodayView(appState: appState)
                .navigationDestination(for: WatchRoute.self) { route in
                    switch route {
                    case .search:
                        WatchSearchView(appState: appState)
                    case .saved:
                        WatchSavedView(appState: appState)
                    case .word(let entryID):
                        WatchWordView(appState: appState, entryID: entryID)
                    case .runes(let data):
                        WatchRunesView(data: data)
                    case .about:
                        WatchAboutView(config: appState.config, metadata: metadata)
                    }
                }
        }
        .preferredColorScheme(.dark)
        .tint(WatchPalette.accent(appState.config.accent))
    }
}
#endif

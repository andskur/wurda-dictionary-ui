#if os(iOS)
import SwiftUI
import WurdaDesign
import WurdaDesignUI
import WurdaDictionaryCore

/// Configurable root tab shell driven by `appState.config.iosTabs`.
public struct RootTabView: View {
    @Bindable var appState: AppState
    let metadata: LoadedPackMetadata
    @Environment(\.wurdaAccent) private var accent
    @State private var selectedTab: DictionaryTab

    public init(appState: AppState, metadata: LoadedPackMetadata) {
        self.appState = appState
        self.metadata = metadata
        self._selectedTab = State(initialValue: appState.config.iosTabs.first ?? .words)
    }

    public var body: some View {
        TabView(selection: $selectedTab) {
            ForEach(appState.config.iosTabs) { tab in
                tabContent(for: tab)
                    .tabItem {
                        tabLabel(for: tab)
                    }
                    .tag(tab)
            }
        }
        .tint(accent.accent)
        .onChange(of: selectedTab) { _, _ in
            KeyboardDismissal.dismiss()
        }
        .onChange(of: appState.pendingMapJump?.id) { _, newID in
            guard newID != nil else { return }
            if appState.config.iosTabs.contains(.inscriptions) {
                selectedTab = .inscriptions
            } else if appState.config.iosTabs.contains(.more) {
                selectedTab = .more
            }
        }
    }

    @ViewBuilder
    private func tabContent(for tab: DictionaryTab) -> some View {
        switch tab {
        case .words:
            WordsTabView(appState: appState, metadata: metadata)
        case .runes:
            RunesTabView(appState: appState)
        case .verse:
            VerseTabView(appState: appState)
        case .inscriptions:
            InscriptionsTabView(appState: appState, metadata: metadata)
        case .saved:
            SavedTabView(appState: appState)
        case .more:
            MoreTabView(appState: appState, metadata: metadata)
        }
    }

    @ViewBuilder
    private func tabLabel(for tab: DictionaryTab) -> some View {
        switch tab {
        case .words:
            Label(tab.title, systemImage: "text.book.closed")
        case .runes:
            Label {
                Text(tab.title)
            } icon: {
                Image("TabRunes", bundle: .module)
            }
        default:
            Label(tab.title, systemImage: tab.systemImage)
        }
    }
}
#endif

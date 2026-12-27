#if os(macOS)
import AppKit
import SwiftUI
import WurdaDesign
import WurdaDictionaryCore

/// Shared root view for the main macOS dictionary window.
public struct WurdaDictionaryMacRootView: View {
    @Bindable var appState: AppState
    @Bindable var macModel: MacAppModel

    public init(appState: AppState, macModel: MacAppModel) {
        self.appState = appState
        self.macModel = macModel
    }

    public var body: some View {
        Group {
            switch appState.phase {
            case .loading:
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(appState.config.accent.accent)
                    Text("Opening dictionary...")
                        .font(WurdaTypography.body)
                        .foregroundStyle(WurdaColor.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(WurdaColor.bgPage)

            case .ready(let metadata):
                MacMainWindowView(appState: appState, macModel: macModel, metadata: metadata)

            case .failed(let error):
                PackErrorView(error: error) {
                    Task {
                        await appState.loadPacks()
                    }
                }
            }
        }
        .wurdaAppConfig(appState.config)
        .task {
            await appState.startIfNeeded()
        }
    }
}
#endif

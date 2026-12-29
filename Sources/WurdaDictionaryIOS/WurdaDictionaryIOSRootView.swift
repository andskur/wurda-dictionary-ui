#if os(iOS)
import SwiftUI
import UIKit
import WurdaDesign
import WurdaDesignUI
import WurdaDictionaryCore

/// Shared root view for iOS and iPadOS Wurda dictionary apps.
public struct WurdaDictionaryIOSRootView: View {
    @Bindable var appState: AppState
    @State private var watchSyncBridge: WatchSavedWordsSyncBridge?

    public init(appState: AppState) {
        self.appState = appState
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
                .background(WurdaColor.bgPage.ignoresSafeArea())

            case .ready(let metadata):
                RootTabView(appState: appState, metadata: metadata)

            case .failed(let error):
                PackErrorView(error: error) {
                    Task {
                        await appState.loadPacks()
                    }
                }
            }
        }
        .wurdaAppConfig(appState.config)
        .environment(\.wurdaDefaultThumbnailBundle, .module)
        .task {
            if watchSyncBridge == nil {
                let bridge = WatchSavedWordsSyncBridge(appState: appState)
                bridge.start()
                watchSyncBridge = bridge
            }
            await appState.startIfNeeded()
        }
    }
}

public enum PadAppearance {
    @MainActor
    public static func applyIfNeeded(accent: WurdaAccent = .red) {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return }
        guard let bgPage = UIColor(
            named: WurdaColorTokens.bgPage.assetName,
            in: WurdaColor.bundle,
            compatibleWith: nil
        ) else { return }
        let primary = UIColor(
            named: WurdaColorTokens.textPrimary.assetName,
            in: WurdaColor.bundle,
            compatibleWith: nil
        )

        let nav = UINavigationBarAppearance()
        nav.configureWithOpaqueBackground()
        nav.backgroundColor = bgPage
        nav.shadowColor = .clear
        if let primary {
            nav.titleTextAttributes = [.foregroundColor: primary]
            nav.largeTitleTextAttributes = [.foregroundColor: primary]
        }
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
        UINavigationBar.appearance().tintColor = accent.accentUIColor
    }
}

/// Paints `WurdaColor.bgPage` on enclosing UIKit container views (window, tab bar,
/// split view, and navigation controller) on iPad so the top strip behind the
/// floating tab bar never shows pure white or pure black.
public struct PadContainerBackground: UIViewControllerRepresentable {
    public init() {}

    public func makeUIViewController(context: Context) -> PadContainerBackgroundController {
        PadContainerBackgroundController()
    }

    public func updateUIViewController(_ uiViewController: PadContainerBackgroundController, context: Context) {
        uiViewController.applyBackground()
    }
}

public final class PadContainerBackgroundController: UIViewController {
    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
    }

    public override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        applyBackground()
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        applyBackground()
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        applyBackground()
    }

    func applyBackground() {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return }
        guard let bgPage = UIColor(
            named: WurdaColorTokens.bgPage.assetName,
            in: WurdaColor.bundle,
            compatibleWith: nil
        ) else { return }
        view.window?.backgroundColor = bgPage
        tabBarController?.view.backgroundColor = bgPage
        splitViewController?.view.backgroundColor = bgPage
        navigationController?.view.backgroundColor = bgPage
        var cursor: UIViewController? = parent
        while let current = cursor {
            current.view.backgroundColor = bgPage
            cursor = current.parent
        }
    }
}
#endif

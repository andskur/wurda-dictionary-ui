#if os(macOS)
import AppKit
import SwiftUI
import WurdaDesign
import WurdaDictionaryCore

/// Shared root view for the main macOS dictionary window.
public struct WurdaDictionaryMacRootView: View {
    public static let defaultWindowSize = CGSize(width: 1320, height: 840)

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
        .environment(\.wurdaDefaultThumbnailBundle, .module)
        .task {
            await appState.startIfNeeded()
        }
    }
}

/// Shared macOS menu commands (About, Save Word, Export/Import, Find, Copy Runes, Go, Help).
public struct WurdaDictionaryMacCommands: Commands {
    @Bindable var appState: AppState
    @Bindable var macModel: MacAppModel
    private let openAbout: () -> Void
    private let openLabelsGuide: () -> Void
    private let openDataLicences: () -> Void

    public init(
        appState: AppState,
        macModel: MacAppModel,
        openAbout: @escaping () -> Void,
        openLabelsGuide: @escaping () -> Void,
        openDataLicences: @escaping () -> Void
    ) {
        self.appState = appState
        self.macModel = macModel
        self.openAbout = openAbout
        self.openLabelsGuide = openLabelsGuide
        self.openDataLicences = openDataLicences
    }

    public var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About \(appState.config.appDisplayName)") {
                openAbout()
            }
        }

        CommandGroup(replacing: .saveItem) {
            Button(
                macModel.activeWordDetail.map { appState.isSaved($0.id) ? "Remove Saved Word" : "Save Word" } ?? "Save Word"
            ) {
                macModel.toggleSaveCurrentWord(in: appState)
            }
            .keyboardShortcut("s", modifiers: .command)
            .disabled(!macModel.isViewingWord)
        }

        CommandGroup(after: .saveItem) {
            Divider()
            Button("Export Saved Words and Drafts...") {
                macModel.requestExportSavedData()
            }
            .disabled(!macModel.availableItems.contains(.savedWords))
            Button("Import Saved Words and Drafts...") {
                macModel.requestImportSavedData()
            }
            .disabled(!macModel.availableItems.contains(.savedWords))
        }

        CommandGroup(after: .textEditing) {
            Button("Find Words") {
                macModel.triggerFind()
            }
            .keyboardShortcut("f", modifiers: .command)

            Button("Copy Runes") {
                macModel.copyCurrentRunes()
            }
            .keyboardShortcut("c", modifiers: [.command, .shift])
            .disabled(macModel.currentRunesText == nil)
        }

        CommandMenu("Go") {
            Button("Back") {
                macModel.goBack()
            }
            .keyboardShortcut("[", modifiers: .command)
            .disabled(!macModel.canGoBack)

            Button("Forward") {
                macModel.goForward()
            }
            .keyboardShortcut("]", modifiers: .command)
            .disabled(!macModel.canGoForward)

            Divider()

            ForEach(macModel.availableItems) { item in
                if let key = macModel.shortcutCharacter(for: item) {
                    Button(item.defaultTitle) {
                        macModel.selectSection(item)
                    }
                    .keyboardShortcut(KeyEquivalent(key), modifiers: .command)
                } else {
                    Button(item.defaultTitle) {
                        macModel.selectSection(item)
                    }
                }
            }
        }

        CommandGroup(replacing: .help) {
            Button("How to read the labels") {
                openLabelsGuide()
            }
            Button("Data and licences") {
                openDataLicences()
            }
            Divider()
            Button("Get the data files") {
                NSWorkspace.shared.open(appState.config.dataReleasesURL)
            }
            Button("Report a mistake") {
                NSWorkspace.shared.open(
                    IssueReportURL.build(config: appState.config, entryID: macModel.activeWordDetail?.id)
                )
            }
        }
    }
}
#endif

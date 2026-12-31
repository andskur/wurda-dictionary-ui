#if os(iOS)
import SwiftUI
import UIKit
import WurdaDesign
import WurdaDictionaryCore

public struct InscriptionDetailView: View {
    @Bindable var appState: AppState
    let idOrSignum: String
    private let isSplitDetailRoot: Bool
    private let onOpenWord: ((String) -> Void)?
    private let onOpenInscription: ((String) -> Void)?
    @State private var pushWordRoute: WordRoute?
    @State private var pushInscriptionRoute: InscriptionRoute?

    public init(
        appState: AppState,
        idOrSignum: String,
        isSplitDetailRoot: Bool = false,
        onOpenWord: ((String) -> Void)? = nil,
        onOpenInscription: ((String) -> Void)? = nil
    ) {
        self.appState = appState
        self.idOrSignum = idOrSignum
        self.isSplitDetailRoot = isSplitDetailRoot
        self.onOpenWord = onOpenWord
        self.onOpenInscription = onOpenInscription
    }

    public var body: some View {
        Group {
            if isSplitDetailRoot {
                baseView
                    .toolbar(.hidden, for: .navigationBar)
            } else {
                baseView
                    .navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    private var baseView: some View {
        InscriptionPageView(
            appState: appState,
            idOrSignum: idOrSignum,
            maxWidth: UIDevice.current.userInterfaceIdiom == .pad ? 1060 : 700,
            onOpenWord: { entryID in
                KeyboardDismissal.dismiss()
                if let onOpenWord {
                    onOpenWord(entryID)
                } else {
                    pushWordRoute = WordRoute(idOrLemma: entryID)
                }
            },
            onOpenInscription: { nextID in
                KeyboardDismissal.dismiss()
                if let onOpenInscription {
                    onOpenInscription(nextID)
                } else {
                    pushInscriptionRoute = InscriptionRoute(idOrSignum: nextID)
                }
            }
        )
        .background(WurdaColor.bgPage.ignoresSafeArea())
        .navigationDestination(item: $pushWordRoute) { route in
            WordDetailView(appState: appState, entryIDOrLemma: route.idOrLemma)
        }
        .navigationDestination(item: $pushInscriptionRoute) { route in
            InscriptionDetailView(appState: appState, idOrSignum: route.idOrSignum)
        }
        .onAppear {
            KeyboardDismissal.dismiss()
        }
    }
}
#endif

#if os(iOS)
import SwiftUI
import UIKit
import WurdaDesign
import WurdaDictionaryCore

public struct DataLicencesView: View {
    let config: AppConfig
    let metadata: LoadedPackMetadata
    let photoSummary: InscriptionPhotoSummary?
    private let isSplitDetailRoot: Bool

    public init(
        config: AppConfig,
        metadata: LoadedPackMetadata,
        photoSummary: InscriptionPhotoSummary? = nil,
        isSplitDetailRoot: Bool = false
    ) {
        self.config = config
        self.metadata = metadata
        self.photoSummary = photoSummary
        self.isSplitDetailRoot = isSplitDetailRoot
    }

    public var body: some View {
        Group {
            if isSplitDetailRoot {
                DataLicencesContentView(
                    config: config,
                    metadata: metadata,
                    photoSummary: photoSummary,
                    maxWidth: UIDevice.current.userInterfaceIdiom == .pad ? 840 : 700,
                    headerTitle: "Data and licences"
                )
                .background(WurdaColor.bgPage.ignoresSafeArea())
                .toolbar(.hidden, for: .navigationBar)
            } else {
                DataLicencesContentView(
                    config: config,
                    metadata: metadata,
                    photoSummary: photoSummary,
                    maxWidth: UIDevice.current.userInterfaceIdiom == .pad ? 840 : 700
                )
                .background(WurdaColor.bgPage.ignoresSafeArea())
                .navigationTitle("Data and licences")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }
}
#endif

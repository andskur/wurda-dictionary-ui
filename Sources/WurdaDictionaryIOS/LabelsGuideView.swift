#if os(iOS)
import SwiftUI
import UIKit
import WurdaDesign
import WurdaDictionaryCore

public struct LabelsGuideView: View {
    let config: AppConfig
    private let isSplitDetailRoot: Bool

    public init(config: AppConfig, isSplitDetailRoot: Bool = false) {
        self.config = config
        self.isSplitDetailRoot = isSplitDetailRoot
    }

    public var body: some View {
        Group {
            if isSplitDetailRoot {
                LabelsGuideContentView(
                    config: config,
                    maxWidth: UIDevice.current.userInterfaceIdiom == .pad ? 840 : 700,
                    headerTitle: "How to read the labels"
                )
                .background(WurdaColor.bgPage.ignoresSafeArea())
                .toolbar(.hidden, for: .navigationBar)
            } else {
                LabelsGuideContentView(
                    config: config,
                    maxWidth: UIDevice.current.userInterfaceIdiom == .pad ? 840 : 700
                )
                .background(WurdaColor.bgPage.ignoresSafeArea())
                .navigationTitle("How to read the labels")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }
}
#endif

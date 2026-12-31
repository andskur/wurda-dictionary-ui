#if os(macOS)
import AppKit
import SwiftUI
import WurdaDesign
import WurdaDictionaryCore

public struct MacAboutWindowView: View {
    let config: AppConfig
    let metadata: LoadedPackMetadata?
    let photoSummary: InscriptionPhotoSummary?

    public init(config: AppConfig, metadata: LoadedPackMetadata?, photoSummary: InscriptionPhotoSummary? = nil) {
        self.config = config
        self.metadata = metadata
        self.photoSummary = photoSummary
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    private var buildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: WurdaSpace.s4) {
                HStack(spacing: WurdaSpace.s4) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 64, height: 64)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(config.appDisplayName)
                            .font(WurdaTypography.title)
                            .foregroundStyle(WurdaColor.textPrimary)
                        Text("Version \(appVersion) (\(buildNumber))")
                            .font(WurdaTypography.body)
                            .foregroundStyle(WurdaColor.textSecondary)
                    }
                }

                if let metadata {
                    Divider().overlay(WurdaColor.border)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("DATA VERSIONS")
                            .wurdaSectionHeadingStyle()
                        Text("Lexicon: \(metadata.lexiconVersion) (\(AppFormatting.formatCount(metadata.entryCount)) words)")
                            .font(WurdaTypography.body)
                            .foregroundStyle(WurdaColor.textPrimary)
                            .wurdaSelectableText()
                        Text("Inscriptions: \(metadata.inscriptionsVersion) (\(AppFormatting.formatCount(metadata.inscriptionCount)) inscriptions)")
                            .font(WurdaTypography.body)
                            .foregroundStyle(WurdaColor.textPrimary)
                            .wurdaSelectableText()
                        if let photoSummary, photoSummary.photoCount > 0 {
                            Text("Inscription photos: \(photoSummary.version) (\(AppFormatting.formatCount(photoSummary.photoCount)) photos)")
                                .font(WurdaTypography.body)
                                .foregroundStyle(WurdaColor.textPrimary)
                                .wurdaSelectableText()
                        }
                        Text("Engine: \(metadata.wurdaVersion)")
                            .font(WurdaTypography.small)
                            .foregroundStyle(WurdaColor.textSecondary)
                            .wurdaSelectableText()
                    }
                }

                Divider().overlay(WurdaColor.border)

                VStack(alignment: .leading, spacing: 6) {
                    Text("CREDITS AND LICENCES")
                        .wurdaSectionHeadingStyle()
                    Text(config.wiktionaryCreditFull)
                        .font(WurdaTypography.small)
                        .foregroundStyle(WurdaColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .wurdaSelectableText()
                    Text(config.inscriptionsCredit)
                        .font(WurdaTypography.small)
                        .foregroundStyle(WurdaColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .wurdaSelectableText()
                    if config.mapSubdirectory != nil {
                        Text(config.mapOutlineCredit)
                            .font(WurdaTypography.small)
                            .foregroundStyle(WurdaColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .wurdaSelectableText()
                        Text(config.mapPlacesCredit)
                            .font(WurdaTypography.small)
                            .foregroundStyle(WurdaColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .wurdaSelectableText()
                        Text(config.mapFacetsCredit)
                            .font(WurdaTypography.small)
                            .foregroundStyle(WurdaColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .wurdaSelectableText()
                    }
                    ForEach(config.additionalDictionaryCredits) { credit in
                        Text("\(credit.title): \(credit.body)")
                            .font(WurdaTypography.small)
                            .foregroundStyle(WurdaColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .wurdaSelectableText()
                    }
                    Text(config.appLicenseSummary)
                        .font(WurdaTypography.small)
                        .foregroundStyle(WurdaColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .wurdaSelectableText()

                    ForEach(config.fontCredits) { credit in
                        Text("\(credit.name): \(credit.copyright)")
                            .font(WurdaTypography.small)
                            .foregroundStyle(WurdaColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .wurdaSelectableText()
                    }
                }

                Text("Offline. No account. No tracking. No ads.")
                    .font(WurdaTypography.small)
                    .foregroundStyle(WurdaColor.textMuted)
            }
            .padding(WurdaSpace.s5)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 480, height: 550)
        .background(WurdaColor.bgPage)
    }
}

public struct MacLabelsGuideWindowView: View {
    let config: AppConfig

    public init(config: AppConfig) {
        self.config = config
    }

    public var body: some View {
        LabelsGuideContentView(config: config, maxWidth: 720)
            .frame(minWidth: 520, minHeight: 480)
    }
}

public struct MacDataLicencesWindowView: View {
    let config: AppConfig
    let metadata: LoadedPackMetadata?
    let photoSummary: InscriptionPhotoSummary?

    public init(config: AppConfig, metadata: LoadedPackMetadata?, photoSummary: InscriptionPhotoSummary? = nil) {
        self.config = config
        self.metadata = metadata
        self.photoSummary = photoSummary
    }

    public var body: some View {
        if let metadata {
            DataLicencesContentView(
                config: config,
                metadata: metadata,
                photoSummary: photoSummary,
                maxWidth: 720
            )
            .frame(minWidth: 520, minHeight: 500)
        } else {
            Text("Dictionary data is still loading.")
                .font(WurdaTypography.body)
                .foregroundStyle(WurdaColor.textSecondary)
                .frame(minWidth: 420, minHeight: 240)
                .background(WurdaColor.bgPage)
        }
    }
}
#endif

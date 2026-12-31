import SwiftUI
import WurdaDesign
import WurdaDesignUI

/// Shared data versions, source attributions, and licence notices view.
public struct DataLicencesContentView: View {
    @Environment(\.wurdaAccent) private var accent
    let config: AppConfig
    let metadata: LoadedPackMetadata
    let photoSummary: InscriptionPhotoSummary?
    let maxWidth: CGFloat
    let headerTitle: String?
    @State private var showFullOFL = false

    public init(
        config: AppConfig,
        metadata: LoadedPackMetadata,
        photoSummary: InscriptionPhotoSummary? = nil,
        maxWidth: CGFloat = 700,
        headerTitle: String? = nil
    ) {
        self.config = config
        self.metadata = metadata
        self.photoSummary = photoSummary
        self.maxWidth = maxWidth
        self.headerTitle = headerTitle
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: WurdaSpace.s4) {
                if let headerTitle {
                    Text(headerTitle)
                        .font(WurdaTypography.title)
                        .foregroundStyle(WurdaColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                }

                SectionCard(title: "Installed data packs") {
                    VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                        LabeledContent("Lexicon", value: metadata.lexiconPackVersions.joined(separator: ", "))
                        LabeledContent("Words", value: AppFormatting.formatCount(metadata.entryCount))
                        LabeledContent("Inscriptions", value: "\(metadata.inscriptionsPackVersions.joined(separator: ", ")) (\(AppFormatting.formatCount(metadata.inscriptionCount)))")
                        if let photoSummary, photoSummary.photoCount > 0 {
                            LabeledContent(
                                "Inscription photos",
                                value: "\(photoSummary.version) (\(AppFormatting.formatCount(photoSummary.photoCount)) photos)"
                            )
                        }
                        LabeledContent("Engine", value: metadata.wurdaVersion)
                        Text("Every data pack is signed and checked offline before the app opens it.")
                            .font(WurdaTypography.small)
                            .foregroundStyle(WurdaColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, WurdaSpace.s1)
                    }
                    .font(WurdaTypography.body)
                    .wurdaSelectableText()
                }

                SectionCard(title: "Dictionary data (\(config.wiktionaryLicenseName))") {
                    VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                        Text(config.wiktionaryCreditFull)
                            .font(WurdaTypography.body)
                            .foregroundStyle(WurdaColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .wurdaSelectableText()
                        Link("Read \(config.wiktionaryLicenseName)", destination: config.wiktionaryLicenseURL)
                            .font(WurdaTypography.small.weight(.semibold))
                            .foregroundStyle(accent.accent)
                            .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                            .wurdaPointerHover()
                    }
                }

                ForEach(config.additionalDictionaryCredits) { credit in
                    SectionCard(title: credit.title) {
                        VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                            Text(credit.body)
                                .font(WurdaTypography.body)
                                .foregroundStyle(WurdaColor.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                                .wurdaSelectableText()
                            if let licenseName = credit.licenseName, let url = credit.licenseURL {
                                Link("Read \(licenseName)", destination: url)
                                    .font(WurdaTypography.small.weight(.semibold))
                                    .foregroundStyle(accent.accent)
                                    .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                                    .wurdaPointerHover()
                            }
                        }
                    }
                }

                SectionCard(title: "Runic inscriptions (ODbL)") {
                    VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                        Text(config.inscriptionsCredit)
                            .font(WurdaTypography.body)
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
                        HStack(spacing: WurdaSpace.s4) {
                            Link("Read \(config.inscriptionsLicenseName)", destination: config.inscriptionsLicenseURL)
                                .font(WurdaTypography.small.weight(.semibold))
                                .foregroundStyle(accent.accent)
                                .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                                .wurdaPointerHover()
                            Link(config.inscriptionsSourceLinkTitle, destination: config.inscriptionsSourceURL)
                                .font(WurdaTypography.small.weight(.semibold))
                                .foregroundStyle(accent.accent)
                                .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                                .wurdaPointerHover()
                        }
                    }
                }

                if let photosCredit = config.photosCredit, let photoSummary, photoSummary.photoCount > 0 {
                    SectionCard(title: "Inscription photos") {
                        VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                            Text("\(AppFormatting.formatCount(photoSummary.photoCount)) photos of \(AppFormatting.formatCount(photoSummary.inscriptionsWithPhotosCount)) inscriptions.")
                                .font(WurdaTypography.body)
                                .foregroundStyle(WurdaColor.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                                .wurdaSelectableText()
                            if !photoSummary.licences.isEmpty {
                                Text("Licences: \(photoSummary.licences.joined(separator: ", ")).")
                                    .font(WurdaTypography.small)
                                    .foregroundStyle(WurdaColor.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .wurdaSelectableText()
                            }
                            Text(photosCredit.summary)
                                .font(WurdaTypography.small)
                                .foregroundStyle(WurdaColor.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .wurdaSelectableText()
                            ForEach(photosCredit.sources) { source in
                                Link(source.name, destination: source.url)
                                    .font(WurdaTypography.small.weight(.semibold))
                                    .foregroundStyle(accent.accent)
                                    .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                                    .wurdaPointerHover()
                            }
                            Link(photosCredit.collectionTitle, destination: photosCredit.collectionURL)
                                .font(WurdaTypography.small.weight(.semibold))
                                .foregroundStyle(accent.accent)
                                .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                                .wurdaPointerHover()
                        }
                    }
                }

                if !metadata.attributions.isEmpty {
                    SectionCard(title: "Pack attribution notices") {
                        VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                            ForEach(Array(metadata.attributions.enumerated()), id: \.offset) { idx, line in
                                if idx > 0 {
                                    Divider().overlay(WurdaColor.border)
                                }
                                Text(line)
                                    .font(WurdaTypography.small)
                                    .foregroundStyle(WurdaColor.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .wurdaSelectableText()
                            }
                        }
                    }
                }

                SectionCard(title: "Bundled fonts") {
                    VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                        Text("All fonts are bundled locally. None are fetched from a network.")
                            .font(WurdaTypography.small)
                            .foregroundStyle(WurdaColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        ForEach(Array(config.fontCredits.enumerated()), id: \.element.id) { idx, credit in
                            if idx > 0 {
                                Divider().overlay(WurdaColor.border)
                            }
                            fontRow(name: credit.name, copyright: credit.copyright, licenseName: credit.licenseName)
                        }

                        Button {
                            showFullOFL.toggle()
                        } label: {
                            Text(showFullOFL ? "Hide SIL OFL 1.1 text" : "Show SIL OFL 1.1 text")
                                .font(WurdaTypography.small.weight(.semibold))
                                .foregroundStyle(accent.accent)
                                .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        .wurdaPointerHover()

                        if showFullOFL {
                            Text(Self.silOFLNotice)
                                .font(WurdaTypography.small)
                                .foregroundStyle(WurdaColor.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .wurdaSelectableText()
                        }

                        Link("SIL Open Font License 1.1", destination: config.silOFLLicenseURL)
                            .font(WurdaTypography.small.weight(.semibold))
                            .foregroundStyle(accent.accent)
                            .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                            .wurdaPointerHover()
                    }
                }

                SectionCard(title: "App code and libraries") {
                    VStack(alignment: .leading, spacing: WurdaSpace.s2) {
                        Text(config.appLicenseSummary)
                            .font(WurdaTypography.body)
                            .foregroundStyle(WurdaColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .wurdaSelectableText()
                        Link("Source code on GitHub", destination: config.appSourceURL)
                            .font(WurdaTypography.small.weight(.semibold))
                            .foregroundStyle(accent.accent)
                            .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                            .wurdaPointerHover()
                        Link("Download signed data packs", destination: config.dataReleasesURL)
                            .font(WurdaTypography.small.weight(.semibold))
                            .foregroundStyle(accent.accent)
                            .frame(minHeight: WurdaLayout.minTouchTarget, alignment: .leading)
                            .wurdaPointerHover()
                    }
                }
            }
            .padding(.horizontal, WurdaSpace.s4)
            .padding(.vertical, WurdaSpace.s3)
            .frame(maxWidth: maxWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(WurdaColor.bgPage)
    }

    private func fontRow(name: String, copyright: String, licenseName: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(name) (\(licenseName))")
                .font(WurdaTypography.bodySemibold)
                .foregroundStyle(WurdaColor.textPrimary)
            Text(copyright)
                .font(WurdaTypography.small)
                .foregroundStyle(WurdaColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private static let silOFLNotice = """
SIL OPEN FONT LICENSE Version 1.1 - 26 February 2007

Permission is hereby granted, free of charge, to any person obtaining a copy of the Font Software, to use, study, copy, merge, embed, modify, redistribute, and sell modified and unmodified copies of the Font Software, subject to the following conditions:

1) Neither the Font Software nor any of its individual components, in Original or Modified Versions, may be sold by itself.

2) Original or Modified Versions of the Font Software may be bundled, redistributed and/or sold with any software, provided that each copy contains the above copyright notice and this license.

3) No Modified Version of the Font Software may use the Reserved Font Name(s) unless explicit written permission is granted by the corresponding Copyright Holder.

4) The name(s) of the Copyright Holder(s) or the Author(s) of the Font Software shall not be used to promote, endorse or advertise any Modified Version, except to acknowledge the contribution(s) of the Copyright Holder(s) and the Author(s) or with their explicit written permission.

5) The Font Software, modified or unmodified, in part or in whole, must be distributed entirely under this license, and must not be distributed under any other license.

THE FONT SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED.
"""
}

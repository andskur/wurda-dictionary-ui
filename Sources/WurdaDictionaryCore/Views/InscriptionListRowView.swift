#if !os(watchOS)
import SwiftUI
import Wurda
import WurdaDesign
import WurdaDesignUI

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Fixed-size rounded square thumbnail for inscription list rows.
/// Always stays decorative for accessibility and shows a quiet empty surface tile
/// when no local thumbnail exists or while decoding off the main thread.
public struct InscriptionThumbnailView: View {
    @Environment(\.displayScale) private var displayScale

    let thumbnailURL: URL?
    let size: CGFloat
    let cornerRadius: CGFloat

    @State private var cgImage: CGImage?
    @State private var loadedTaskID: String = ""

    public init(
        thumbnailURL: URL?,
        size: CGFloat = 66,
        cornerRadius: CGFloat = WurdaRadius.control
    ) {
        self.thumbnailURL = thumbnailURL
        self.size = size
        self.cornerRadius = cornerRadius
    }

    private var pixelSize: Int {
        InscriptionThumbnailImageCache.bucketedPixelSize(size * displayScale)
    }

    private var taskID: String {
        guard let thumbnailURL else { return "" }
        return "\(thumbnailURL.path)#\(pixelSize)"
    }

    public var body: some View {
        let cached = thumbnailURL.flatMap {
            InscriptionThumbnailImageCache.shared.cachedImage(for: $0, maxPixelSize: pixelSize)
        }
        let activeImage = cached ?? (loadedTaskID == taskID ? cgImage : nil)

        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(WurdaColor.bgSurface)

            if let activeImage {
                #if os(iOS)
                Image(uiImage: UIImage(cgImage: activeImage))
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipped()
                #else
                Image(nsImage: NSImage(
                    cgImage: activeImage,
                    size: NSSize(width: activeImage.width, height: activeImage.height)
                ))
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipped()
                #endif
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .accessibilityHidden(true)
        .onChange(of: taskID) { _, newID in
            if loadedTaskID != newID {
                cgImage = nil
                loadedTaskID = ""
            }
        }
        .task(id: taskID) {
            guard let url = thumbnailURL, !taskID.isEmpty else {
                cgImage = nil
                loadedTaskID = ""
                return
            }
            if let existing = InscriptionThumbnailImageCache.shared.cachedImage(for: url, maxPixelSize: pixelSize) {
                cgImage = existing
                loadedTaskID = taskID
                return
            }
            let currentID = taskID
            let decoded = await InscriptionThumbnailImageCache.shared.image(for: url, maxPixelSize: pixelSize)
            if !Task.isCancelled && taskID == currentID {
                cgImage = decoded
                loadedTaskID = currentID
            }
        }
    }
}

/// Shared language-agnostic inscription row used on iPhone, iPad, and Mac.
/// Shows a square thumbnail (or empty tile), signum, metadata line, and one line of runes.
public struct InscriptionListRowView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let item: InscriptionSummary
    let thumbnailURL: URL?
    let hasPhoto: Bool
    let runicFontName: String?
    let thumbnailSize: CGFloat
    let runesFontSize: CGFloat
    let isCompactSidebar: Bool

    public init(
        item: InscriptionSummary,
        thumbnailURL: URL?,
        hasPhoto: Bool,
        runicFontName: String? = nil,
        thumbnailSize: CGFloat = 66,
        runesFontSize: CGFloat = WurdaFontMetrics.bodySize,
        isCompactSidebar: Bool = false
    ) {
        self.item = item
        self.thumbnailURL = thumbnailURL
        self.hasPhoto = hasPhoto
        self.runicFontName = runicFontName
        self.thumbnailSize = thumbnailSize
        self.runesFontSize = runesFontSize
        self.isCompactSidebar = isCompactSidebar
    }

    public var body: some View {
        let meta = InscriptionRowFormatter.metadataLine(for: item)
        let trimmedRunes = item.runes?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        HStack(alignment: .center, spacing: WurdaSpace.s3) {
            InscriptionThumbnailView(
                thumbnailURL: thumbnailURL,
                size: thumbnailSize
            )

            VStack(alignment: .leading, spacing: 3) {
                Text(item.signum)
                    .font(WurdaTypography.bodySemibold)
                    .foregroundStyle(WurdaColor.textPrimary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)

                if !meta.isEmpty {
                    Text(meta)
                        .font(WurdaTypography.small)
                        .foregroundStyle(WurdaColor.textSecondary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 2)
                }

                if !trimmedRunes.isEmpty {
                    Text(trimmedRunes)
                        .wurdaRunicFont(
                            baseSize: runesFontSize,
                            relativeTo: .body,
                            fontName: runicFontName
                        )
                        .foregroundStyle(WurdaColor.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                } else {
                    let cleanTranslit = AppFormatting.cleanRundataText(item.transliteration)
                    if !cleanTranslit.isEmpty {
                        Text(cleanTranslit)
                            .font(isCompactSidebar ? WurdaTypography.small : WurdaTypography.body)
                            .foregroundStyle(WurdaColor.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    Text(AppFormatting.formatNoRunesReason(item.runesReason))
                        .font(isCompactSidebar ? WurdaTypography.label : WurdaTypography.small)
                        .foregroundStyle(WurdaColor.textSecondary)
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(
            maxWidth: .infinity,
            minHeight: max(WurdaLayout.minTouchTarget, thumbnailSize),
            alignment: .leading
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(InscriptionRowFormatter.accessibilityLabel(for: item, hasPhoto: hasPhoto))
    }
}
#endif

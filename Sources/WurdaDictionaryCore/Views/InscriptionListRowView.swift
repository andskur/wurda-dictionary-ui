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

private struct WurdaDefaultThumbnailBundleKey: EnvironmentKey {
    static let defaultValue: Bundle? = nil
}

public extension EnvironmentValues {
    /// Bundle holding the `DefaultThumbStone`, `DefaultThumbWood`, `DefaultThumbMetal`,
    /// and `DefaultThumbOther` vector imagesets for iOS and macOS targets.
    var wurdaDefaultThumbnailBundle: Bundle? {
        get { self[WurdaDefaultThumbnailBundleKey.self] }
        set { self[WurdaDefaultThumbnailBundleKey.self] = newValue }
    }
}

private enum DefaultThumbnailAssets {
    static let bundleName: String = {
        #if os(iOS)
        return "WurdaDictionaryUI_WurdaDictionaryIOS"
        #elseif os(macOS)
        return "WurdaDictionaryUI_WurdaDictionaryMac"
        #else
        return ""
        #endif
    }()

    static let fallbackBundle: Bundle? = {
        guard !bundleName.isEmpty else { return nil }
        if let url = Bundle.main.resourceURL?.appendingPathComponent("\(bundleName).bundle"),
           let found = Bundle(url: url) {
            return found
        }
        return Bundle.allBundles.first { $0.bundleURL.deletingPathExtension().lastPathComponent == bundleName }
    }()
}

/// Fixed-size rounded square thumbnail for inscription list rows.
/// Shows the real photo when bundled and decoded, an empty surface tile while
/// loading so nothing flashes, and the matching default vector drawing when no
/// local photo exists or if decoding fails. Always decorative for accessibility.
public struct InscriptionThumbnailView: View {
    @Environment(\.displayScale) private var displayScale
    @Environment(\.wurdaDefaultThumbnailBundle) private var assetBundle

    let thumbnailURL: URL?
    let defaultKind: DefaultThumbnailKind
    let isPhotosIndexReady: Bool
    let size: CGFloat
    let cornerRadius: CGFloat

    @State private var cgImage: CGImage?
    @State private var didFailLoad: Bool = false
    @State private var loadedTaskID: String = ""

    public init(
        thumbnailURL: URL?,
        defaultKind: DefaultThumbnailKind = .other,
        isPhotosIndexReady: Bool = true,
        size: CGFloat = 66,
        cornerRadius: CGFloat = WurdaRadius.control
    ) {
        self.thumbnailURL = thumbnailURL
        self.defaultKind = defaultKind
        self.isPhotosIndexReady = isPhotosIndexReady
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

    private var resolvedAssetBundle: Bundle? {
        assetBundle ?? DefaultThumbnailAssets.fallbackBundle
    }

    @ViewBuilder
    private var defaultDrawingView: some View {
        if let bundle = resolvedAssetBundle {
            Image(defaultKind.assetName, bundle: bundle)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size, height: size)
                .clipped()
        }
    }

    public var body: some View {
        let cached = thumbnailURL.flatMap {
            InscriptionThumbnailImageCache.shared.cachedImage(for: $0, maxPixelSize: pixelSize)
        }
        let activeImage = cached ?? (loadedTaskID == taskID ? cgImage : nil)
        let failed = (thumbnailURL != nil && loadedTaskID == taskID && didFailLoad && activeImage == nil)
        let showsDefaultDrawing = isPhotosIndexReady && (thumbnailURL == nil || failed)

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
            } else if showsDefaultDrawing {
                defaultDrawingView
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .accessibilityHidden(true)
        .onChange(of: taskID) { _, newID in
            if loadedTaskID != newID {
                cgImage = nil
                didFailLoad = false
                loadedTaskID = ""
            }
        }
        .task(id: taskID) {
            guard let url = thumbnailURL, !taskID.isEmpty else {
                cgImage = nil
                didFailLoad = false
                loadedTaskID = ""
                return
            }
            if let existing = InscriptionThumbnailImageCache.shared.cachedImage(for: url, maxPixelSize: pixelSize) {
                cgImage = existing
                didFailLoad = false
                loadedTaskID = taskID
                return
            }
            let currentID = taskID
            let decoded = await InscriptionThumbnailImageCache.shared.image(for: url, maxPixelSize: pixelSize)
            if !Task.isCancelled && taskID == currentID {
                cgImage = decoded
                didFailLoad = (decoded == nil)
                loadedTaskID = currentID
            }
        }
    }
}

/// Shared language-agnostic inscription row used on iPhone, iPad, and Mac.
/// Shows a square thumbnail (or default drawing), signum, metadata line, and one line of runes.
public struct InscriptionListRowView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let item: InscriptionSummary
    let thumbnailURL: URL?
    let defaultKind: DefaultThumbnailKind
    let isPhotosIndexReady: Bool
    let hasPhoto: Bool
    let runicFontName: String?
    let thumbnailSize: CGFloat
    let runesFontSize: CGFloat
    let isCompactSidebar: Bool

    public init(
        item: InscriptionSummary,
        thumbnailURL: URL?,
        defaultKind: DefaultThumbnailKind = .other,
        isPhotosIndexReady: Bool = true,
        hasPhoto: Bool,
        runicFontName: String? = nil,
        thumbnailSize: CGFloat = 66,
        runesFontSize: CGFloat = WurdaFontMetrics.bodySize,
        isCompactSidebar: Bool = false
    ) {
        self.item = item
        self.thumbnailURL = thumbnailURL
        self.defaultKind = defaultKind
        self.isPhotosIndexReady = isPhotosIndexReady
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
                defaultKind: defaultKind,
                isPhotosIndexReady: isPhotosIndexReady,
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

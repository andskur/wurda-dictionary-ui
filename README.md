# wurda-dictionary-ui

Shared SwiftUI screens, services, and data models for Wurda dictionary apps on iPhone, iPad, Mac, and Apple Watch.

Each dictionary app configures this package once at launch with its language settings, packs, tabs, alphabet, featured entries, accent color, credits, and interface text. The package contains no language-specific branches and makes no network requests.

## Inscription lists

Every inscription list shows the thumbnail row (`InscriptionListRowView`) and the "With photo" filter.

- Each row shows a square rounded thumbnail on the left (66 pt on iPhone and iPad, 48 pt on the Mac sidebar) and an empty surface tile when no bundled photo exists.
- The "With photo" filter matches only photos bundled inside the app, never remote links, and works with search, collection chips, and the Region menu.
- Thumbnails decode off the main thread in `InscriptionThumbnailImageCache`, separate from `InscriptionPhotoImageCache`, which holds full page photos.

## Licence

MIT. See [LICENSE](LICENSE).

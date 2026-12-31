# wurda-dictionary-ui

Shared SwiftUI screens, services, and data models for Wurda dictionary apps on iPhone, iPad, Mac, and Apple Watch.

Each dictionary app configures this package once at launch with its language settings, packs, tabs, alphabet, featured entries, accent color, credits, and interface text. The package contains no language-specific branches and makes no network requests.

## Inscription lists

Every inscription list shows the thumbnail row (`InscriptionListRowView`) and the "With photo" filter.

- Each row shows a square rounded thumbnail on the left (66 pt on iPhone and iPad, 48 pt on the Mac sidebar). While a photo is loading it shows a quiet empty surface tile; when no bundled photo exists (or decoding fails), it shows a quiet default drawing (`stone`, `wood`, `metal`, or `other`) for light and dark mode.
- The "With photo" filter matches only photos bundled inside the app, never remote links or default drawings, and works with search, collection chips, and the multi-facet Filters panel.
- When `AppConfig.mapSubdirectory` is set (iOS and macOS only; never linked into watchOS or `WordIndexGenerator`), Inscriptions shows a List / Map switch backed by `WurdaMapUI` and offline `outline.json`, `points.json`, and `facets.json` files bundled in the app.
- Find pages show a "Where it was found" small map with up to four nearby finds, and Word pages show a small map inside "Carved on" with an "Open the map" button.
- Map outline: Natural Earth (public domain). Find places: Rundata (ODbL 1.0 / DbCL 1.0); towns and sites: Wikidata (CC0). Filter data: derived from Rundata (ODbL 1.0 / DbCL 1.0) and RuneS (CC BY-SA 4.0).
- Thumbnails decode off the main thread in `InscriptionThumbnailImageCache`, separate from `InscriptionPhotoImageCache`, which holds full page photos.
- When updating an app to this version, pass `--inscription-metadata-out <path>` to `WordIndexGenerator` and `--inscription-metadata <path>` to `scripts/prepare-photos.py`. Without `default_thumbs` in `photos.json`, every find without a bundled photo falls back to the `other` drawing.

## Going back and screen state

Going back returns to the exact same place, and a screen does not load again just because it comes back.

- Use `ScreenLoadGate` to track the last loaded key (id, query, mode, and `appState.packGeneration`). When a screen reappears with the same loaded key, skip reloading and keep existing content, selection, filters, and scroll position.
- Clear existing content only when the requested key actually changes, never on return from a pushed screen.
- On macOS, `MacNavigationHistory` stores a unique entry id and scroll offset for each history entry. `MacAppModel` writes live scroll offsets without triggering view redraws, syncs them into `MacNavigationHistory`, and prunes unreachable entries when forward history is discarded. `MacAppModel` also retains the inscriptions list cache, filters, search, and scroll offset across sidebar switches. Note that `MacNavigationHistory` `Equatable` now compares entry IDs and offsets.

## Licence

MIT. See [LICENSE](LICENSE).

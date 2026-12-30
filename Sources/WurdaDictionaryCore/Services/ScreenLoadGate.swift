import Foundation

/// Tracks whether a screen has already loaded content for a given input key
/// so returning via Back navigation does not clear or reload unchanged content.
///
/// A screen should call ``shouldLoad(for:)`` when its appearance or input task fires:
/// - Returns `false` when content for `key` already loaded successfully.
/// - Returns `true` on first load, when `key` changed, or after a failed load.
///
/// Call ``shouldClearExistingContent(for:)`` before starting a load to clear
/// existing content only when the requested key actually changed.
public struct ScreenLoadGate<Key: Equatable & Sendable>: Equatable, Sendable {
    public private(set) var loadedKey: Key?
    public private(set) var hasLoadedSuccessfully: Bool = false

    public init() {}

    /// Returns `true` when the screen should fetch data for `key`.
    public func shouldLoad(for key: Key) -> Bool {
        !hasLoadedSuccessfully || loadedKey != key
    }

    /// Returns `true` only when previously loaded state belongs to a different key
    /// and should be cleared before loading `key`.
    public func shouldClearExistingContent(for key: Key) -> Bool {
        loadedKey != nil && loadedKey != key
    }

    /// Records a successful load for `key`.
    public mutating func markLoaded(for key: Key) {
        loadedKey = key
        hasLoadedSuccessfully = true
    }

    /// Records a failed load for `key` so the next appearance or retry can try again.
    public mutating func markFailed(for key: Key) {
        if loadedKey != key {
            loadedKey = nil
        }
        hasLoadedSuccessfully = false
    }

    /// Clears all tracking state.
    public mutating func reset() {
        loadedKey = nil
        hasLoadedSuccessfully = false
    }
}

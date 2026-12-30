import SwiftUI

/// Optional per-pane scroll restoration hooks used on macOS where Back/Forward
/// replaces the detail view inside the same split pane.
@MainActor
public struct MacScrollRestorationContext {
    public let stepID: String
    public let initialOffsetY: CGFloat
    public let isContentReady: Bool
    public let onOffsetChange: @MainActor (String, CGFloat) -> Void

    public init(
        stepID: String,
        initialOffsetY: CGFloat,
        isContentReady: Bool,
        onOffsetChange: @escaping @MainActor (String, CGFloat) -> Void
    ) {
        self.stepID = stepID
        self.initialOffsetY = initialOffsetY
        self.isContentReady = isContentReady
        self.onOffsetChange = onOffsetChange
    }
}

private struct MacScrollRestorationKey: EnvironmentKey {
    static let defaultValue: MacScrollRestorationContext? = nil
}

public extension EnvironmentValues {
    /// Set by macOS split panes so shared detail pages save and restore their scroll offset per history step.
    var macScrollRestoration: MacScrollRestorationContext? {
        get { self[MacScrollRestorationKey.self] }
        set { self[MacScrollRestorationKey.self] = newValue }
    }
}

#if os(macOS)
import AppKit

/// Observes and restores vertical scroll offset for an enclosing `NSScrollView`
/// on macOS. Stops restoring immediately once the user scrolls or interacts.
public struct MacScrollViewPositionBridge: NSViewRepresentable {
    public let stepID: String
    public let targetOffsetY: CGFloat
    public let isContentReady: Bool
    public let onOffsetChange: @MainActor (String, CGFloat) -> Void

    public init(
        stepID: String,
        targetOffsetY: CGFloat,
        isContentReady: Bool,
        onOffsetChange: @escaping @MainActor (String, CGFloat) -> Void
    ) {
        self.stepID = stepID
        self.targetOffsetY = targetOffsetY
        self.isContentReady = isContentReady
        self.onOffsetChange = onOffsetChange
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    public func makeNSView(context: Context) -> BridgeView {
        let view = BridgeView()
        view.coordinator = context.coordinator
        context.coordinator.attach(to: view)
        return view
    }

    public func updateNSView(_ nsView: BridgeView, context: Context) {
        let coord = context.coordinator
        coord.onOffsetChange = onOffsetChange
        coord.configure(stepID: stepID, targetOffsetY: targetOffsetY, isContentReady: isContentReady)
        coord.attach(to: nsView)
    }

    public static func dismantleNSView(_ nsView: BridgeView, coordinator: Coordinator) {
        coordinator.detach()
    }

    public final class BridgeView: NSView {
        weak var coordinator: Coordinator?

        public override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            coordinator?.attach(to: self)
        }

        public override func viewDidMoveToSuperview() {
            super.viewDidMoveToSuperview()
            coordinator?.attach(to: self)
        }
    }

    @MainActor
    public final class Coordinator: NSObject {
        var onOffsetChange: (@MainActor (String, CGFloat) -> Void)?

        private weak var bridgeView: NSView?
        private weak var scrollView: NSScrollView?
        private var currentStepID: String?
        private var pendingRestoreStepID: String?
        private var targetOffsetY: CGFloat = 0
        private var isContentReady: Bool = false
        private var isApplyingProgrammaticScroll: Bool = false
        private var hasRestoredCurrentStep: Bool = false
        private var restoreAttemptsRemaining: Int = 0
        private var scheduledAttempt: Bool = false

        private var boundsObserver: NSObjectProtocol?
        private var frameObserver: NSObjectProtocol?
        private var willStartLiveScrollObserver: NSObjectProtocol?
        private var inputEventMonitor: Any?

        func configure(stepID: String, targetOffsetY: CGFloat, isContentReady: Bool) {
            let stepChanged = currentStepID != stepID
            if stepChanged {
                currentStepID = stepID
                self.targetOffsetY = max(0, targetOffsetY)
                pendingRestoreStepID = stepID
                hasRestoredCurrentStep = false
                restoreAttemptsRemaining = 12
                installInputEventMonitorIfNeeded()
            }
            self.isContentReady = isContentReady
            if isContentReady && pendingRestoreStepID == currentStepID && !hasRestoredCurrentStep {
                scheduleRestoreAttempt()
            }
        }

        func attach(to view: NSView) {
            bridgeView = view
            guard let enclosing = view.enclosingScrollView else { return }
            if scrollView === enclosing {
                if isContentReady && pendingRestoreStepID == currentStepID && !hasRestoredCurrentStep {
                    scheduleRestoreAttempt()
                }
                return
            }
            detachObservers()
            scrollView = enclosing
            let clipView = enclosing.contentView
            clipView.postsBoundsChangedNotifications = true
            enclosing.documentView?.postsFrameChangedNotifications = true

            boundsObserver = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: clipView,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.handleBoundsChanged()
                }
            }

            if let docView = enclosing.documentView {
                frameObserver = NotificationCenter.default.addObserver(
                    forName: NSView.frameDidChangeNotification,
                    object: docView,
                    queue: .main
                ) { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        if self.isContentReady && self.pendingRestoreStepID == self.currentStepID && !self.hasRestoredCurrentStep {
                            self.scheduleRestoreAttempt()
                        }
                    }
                }
            }

            willStartLiveScrollObserver = NotificationCenter.default.addObserver(
                forName: NSScrollView.willStartLiveScrollNotification,
                object: enclosing,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.cancelPendingRestore()
                }
            }

            if isContentReady && pendingRestoreStepID == currentStepID && !hasRestoredCurrentStep {
                scheduleRestoreAttempt()
            }
        }

        func detach() {
            detachObservers()
            scrollView = nil
            bridgeView = nil
        }

        private func detachObservers() {
            if let obs = boundsObserver {
                NotificationCenter.default.removeObserver(obs)
                boundsObserver = nil
            }
            if let obs = frameObserver {
                NotificationCenter.default.removeObserver(obs)
                frameObserver = nil
            }
            if let obs = willStartLiveScrollObserver {
                NotificationCenter.default.removeObserver(obs)
                willStartLiveScrollObserver = nil
            }
            removeInputEventMonitor()
        }

        private func installInputEventMonitorIfNeeded() {
            guard inputEventMonitor == nil, pendingRestoreStepID != nil else { return }
            inputEventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .keyDown]) { [weak self] event in
                MainActor.assumeIsolated {
                    guard let self, let scrollWindow = self.scrollView?.window, event.window === scrollWindow else {
                        return
                    }
                    self.cancelPendingRestore()
                }
                return event
            }
        }

        private func removeInputEventMonitor() {
            if let monitor = inputEventMonitor {
                NSEvent.removeMonitor(monitor)
                inputEventMonitor = nil
            }
        }

        private func cancelPendingRestore() {
            pendingRestoreStepID = nil
            hasRestoredCurrentStep = true
            restoreAttemptsRemaining = 0
            removeInputEventMonitor()
        }

        private func handleBoundsChanged() {
            guard !isApplyingProgrammaticScroll,
                  let scrollView,
                  let stepID = currentStepID else { return }
            let y = max(0, scrollView.contentView.bounds.origin.y)
            // Ignore saves while we are still waiting for the initial restore of this step.
            if pendingRestoreStepID == stepID && !hasRestoredCurrentStep {
                if !isContentReady {
                    return
                }
                if abs(y - targetOffsetY) > 2 {
                    return
                }
            }
            onOffsetChange?(stepID, y)
        }

        private func scheduleRestoreAttempt() {
            guard !scheduledAttempt, restoreAttemptsRemaining > 0 else { return }
            scheduledAttempt = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.scheduledAttempt = false
                self.performRestoreAttempt()
            }
        }

        private func performRestoreAttempt() {
            guard let scrollView,
                  let stepID = currentStepID,
                  pendingRestoreStepID == stepID,
                  !hasRestoredCurrentStep,
                  isContentReady else { return }

            let clipView = scrollView.contentView
            let docHeight = scrollView.documentView?.bounds.height ?? 0
            let viewHeight = clipView.bounds.height
            let maxOffset = max(0, docHeight - viewHeight)
            let desired = max(0, targetOffsetY)
            let clamped = min(desired, maxOffset)

            isApplyingProgrammaticScroll = true
            clipView.scroll(to: NSPoint(x: clipView.bounds.origin.x, y: clamped))
            scrollView.reflectScrolledClipView(clipView)
            isApplyingProgrammaticScroll = false

            let actual = max(0, clipView.bounds.origin.y)
            if desired <= 0.5 || (abs(actual - desired) <= 2 && maxOffset >= desired - 2) {
                cancelPendingRestore()
                return
            }

            restoreAttemptsRemaining -= 1
            if restoreAttemptsRemaining > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
                    self?.performRestoreAttempt()
                }
            } else {
                cancelPendingRestore()
            }
        }
    }
}
#endif

public extension View {
    /// Attaches macOS per-step scroll restoration inside a `ScrollView` content hierarchy.
    /// No-op on iOS and watchOS.
    @ViewBuilder
    func macScrollRestorationBridge(
        context: MacScrollRestorationContext?,
        localContentReady: Bool
    ) -> some View {
        #if os(macOS)
        if let context {
            self.background(
                MacScrollViewPositionBridge(
                    stepID: context.stepID,
                    targetOffsetY: context.initialOffsetY,
                    isContentReady: context.isContentReady && localContentReady,
                    onOffsetChange: context.onOffsetChange
                )
                .frame(width: 0, height: 0)
            )
        } else {
            self
        }
        #else
        self
        #endif
    }
}

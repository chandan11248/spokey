import AppKit

/// Notices right Option being held, in any app. Between recordings it only hears about modifier keys, so it costs nothing.
@MainActor
public final class KeyWatcher {
    /// macOS calls this permission Accessibility, in 27.0 "Device Control and Data Access", and since 27.3 "System & App Protection Override".
    public static var isAllowed: Bool { AXIsProcessTrusted() }

    /// Shows the macOS question, and adds the app to the list in System Settings.
    public static func askForPermission() {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        // Since macOS 27.3 the line above may not add the app to the list, but this does, other developers report.
        if #available(macOS 27.3, *) { _ = CGRequestPostEventAccess() }
    }

    // Tells right Option from left Option (NX_DEVICERALTKEYMASK and NX_DEVICELALTKEYMASK).
    private static let rightOption: UInt = 0x40
    private static let leftOption: UInt = 0x20

    private var key = HoldKey()
    private let onAction: (HoldKey.Action) -> Void
    private var modifierMonitor: Any?
    private var keyMonitor: Any?
    private var releaseCheck: Timer?

    public init(onAction: @escaping (HoldKey.Action) -> Void) {
        self.onAction = onAction
    }

    /// Call this once permission is given: macOS ignores a watcher that was set up earlier.
    public func start() {
        if let modifierMonitor { NSEvent.removeMonitor(modifierMonitor) }
        modifierMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            MainActor.assumeIsolated { self?.modifiersChanged(event.modifierFlags) }
        }
    }

    private func modifiersChanged(_ flags: NSEvent.ModifierFlags) {
        let others = flags.rawValue & Self.leftOption != 0 || !flags.isDisjoint(with: [.command, .control, .shift, .function])
        perform(key.modifiersChanged(keyDown: flags.rawValue & Self.rightOption != 0, otherModifiers: others))
    }

    private func perform(_ action: HoldKey.Action?) {
        guard let action else { return }
        if action == .start { watchWhileHeld() } else { stopWatchingWhileHeld() }
        onAction(action)
    }

    private func watchWhileHeld() {
        keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // Text we type ourselves arrives here too, and must not cancel the next recording.
            guard event.cgEvent?.getIntegerValueField(.eventSourceUserData) != TextTyper.marker else { return }
            MainActor.assumeIsolated { self?.perform(self?.key.otherKeyPressed()) }
        }
        // Makes sure the microphone never stays open after you let go.
        releaseCheck = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            let keyDown = CGEventSource.flagsState(.hidSystemState).contains(.maskAlternate)
            MainActor.assumeIsolated { self?.perform(self?.key.keyboardReports(keyDown: keyDown)) }
        }
    }

    private func stopWatchingWhileHeld() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        releaseCheck?.invalidate()
        releaseCheck = nil
    }
}

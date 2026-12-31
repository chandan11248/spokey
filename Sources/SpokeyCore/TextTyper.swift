import CoreGraphics

/// Types text wherever the cursor is, as one key press that carries all of it.
/// The clipboard is never touched, and Undo removes the text in one step.
public enum TextTyper {
    /// Marks our own key presses, so the key watcher can ignore them.
    public static let marker: Int64 = 0x53_50_4B

    public static func type(_ text: String) {
        for event in events(for: text) { event.post(tap: .cgSessionEventTap) }
    }

    public static func events(for text: String) -> [CGEvent] {
        let source = CGEventSource(stateID: .privateState)
        let characters = Array(text.utf16)
        return [true, false].compactMap { isDown in
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: isDown) else { return nil }
            event.flags = []
            event.keyboardSetUnicodeString(stringLength: characters.count, unicodeString: characters)
            event.setIntegerValueField(.eventSourceUserData, value: marker)
            return event
        }
    }
}

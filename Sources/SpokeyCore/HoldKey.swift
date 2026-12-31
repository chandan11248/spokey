/// Decides what holding the key means. It makes no system calls, so it can be tested on its own.
///
/// Holding the key by itself starts a recording, and letting go finishes it. If another key joins in,
/// you were typing a shortcut or a special character, so the recording is thrown away.
public struct HoldKey {
    public enum Action: Equatable { case start, finish, cancel }

    private var isDown = false
    private var isRecording = false
    private var keyboardSawIt = false

    public init() {}

    /// Call when any modifier key goes down or up.
    public mutating func modifiersChanged(keyDown: Bool, otherModifiers: Bool) -> Action? {
        let wasDown = isDown
        isDown = keyDown
        if isRecording {
            if otherModifiers { return end(.cancel) }
            if !keyDown { return end(.finish) }
        } else if keyDown, !wasDown, !otherModifiers {
            isRecording = true
            keyboardSawIt = false
            return .start
        }
        return nil
    }

    /// Call when any ordinary key is pressed.
    public mutating func otherKeyPressed() -> Action? {
        isRecording ? end(.cancel) : nil
    }

    /// Call now and then while recording, with what the keyboard itself reports.
    ///
    /// macOS hides key events while a password field is active, so letting go can go unseen. This ends the recording anyway.
    /// The keyboard is only believed once it has also reported the key as down, so a wrong report can't cut you off.
    public mutating func keyboardReports(keyDown: Bool) -> Action? {
        guard isRecording else { return nil }
        if keyDown { keyboardSawIt = true }
        return !keyDown && keyboardSawIt ? modifiersChanged(keyDown: false, otherModifiers: false) : nil
    }

    private mutating func end(_ action: Action) -> Action {
        isRecording = false
        return action
    }
}

import AppKit
import CoreAudio
import FluidAudio
import Testing
@testable import SpokeyCore

// MARK: The key

@Test func holdingTheKeyRecordsUntilYouLetGo() {
    var key = HoldKey()
    #expect(key.modifiersChanged(keyDown: true, otherModifiers: false) == .start)
    #expect(key.modifiersChanged(keyDown: true, otherModifiers: false) == nil)
    #expect(key.modifiersChanged(keyDown: false, otherModifiers: false) == .finish)
    #expect(key.modifiersChanged(keyDown: false, otherModifiers: false) == nil)
}

@Test func typingASpecialCharacterThrowsTheRecordingAway() {
    var key = HoldKey()
    #expect(key.otherKeyPressed() == nil)
    #expect(key.modifiersChanged(keyDown: true, otherModifiers: false) == .start)
    #expect(key.otherKeyPressed() == .cancel)
    #expect(key.otherKeyPressed() == nil)
    #expect(key.modifiersChanged(keyDown: false, otherModifiers: false) == nil)
    #expect(key.modifiersChanged(keyDown: true, otherModifiers: false) == .start)
}

@Test func shortcutsWithOtherModifiersNeverRecord() {
    var key = HoldKey()
    #expect(key.modifiersChanged(keyDown: false, otherModifiers: true) == nil)
    #expect(key.modifiersChanged(keyDown: true, otherModifiers: true) == nil)
    // Command goes up first while the key is still down: still part of the shortcut.
    #expect(key.modifiersChanged(keyDown: true, otherModifiers: false) == nil)
    #expect(key.modifiersChanged(keyDown: false, otherModifiers: false) == nil)

    #expect(key.modifiersChanged(keyDown: true, otherModifiers: false) == .start)
    #expect(key.modifiersChanged(keyDown: true, otherModifiers: true) == .cancel)
}

@Test func aMissedReleaseStillEndsTheRecording() {
    var key = HoldKey()
    #expect(key.keyboardReports(keyDown: false) == nil)
    #expect(key.modifiersChanged(keyDown: true, otherModifiers: false) == .start)
    #expect(key.keyboardReports(keyDown: true) == nil)
    #expect(key.keyboardReports(keyDown: false) == .finish)
    #expect(key.keyboardReports(keyDown: false) == nil)
}

@Test func aWrongKeyboardReportNeverCutsYouOff() {
    var key = HoldKey()
    for _ in 1...2 {
        #expect(key.modifiersChanged(keyDown: true, otherModifiers: false) == .start)
        #expect(key.keyboardReports(keyDown: false) == nil)
        #expect(key.modifiersChanged(keyDown: false, otherModifiers: false) == .finish)
    }
}

// MARK: The microphone

@Test func theIPhoneIsNeverUsed() {
    #expect(Microphone.isPhone(transportType: Int32(bitPattern: kAudioDeviceTransportTypeContinuityCaptureWired)))
    #expect(Microphone.isPhone(transportType: Int32(bitPattern: kAudioDeviceTransportTypeContinuityCaptureWireless)))
    #expect(!Microphone.isPhone(transportType: Int32(bitPattern: kAudioDeviceTransportTypeBuiltIn)))
    #expect(!Microphone.isPhone(transportType: Int32(bitPattern: kAudioDeviceTransportTypeBluetooth)))
    // Looks the microphone up without opening it.
    if let microphone = Microphone.choose() { #expect(!Microphone.isPhone(transportType: microphone.transportType)) }
}

/// Feeds a recording 20 ms at a time, as a microphone does, with the sound arriving `delay` seconds late.
private func feed(_ recording: Recording, delay: Double) -> Task<Void, Never> {
    Task {
        while !Task.isCancelled {
            recording.audio.sync { recording.add([Float](repeating: 0.1, count: 320), spokenUntil: Recording.now - delay) }
            try? await Task.sleep(for: .milliseconds(20))
        }
    }
}

@Test(arguments: [0.005, 0.3]) func theLastWordIsKeptEvenWhenSoundArrivesLate(delay: Double) async throws {
    let recording = Recording()
    let microphone = feed(recording, delay: delay)
    defer { microphone.cancel() }
    try await Task.sleep(for: .milliseconds(200))
    let released = Recording.now
    let samples = try await recording.finish()
    let waited = Recording.now - released
    #expect(!samples.isEmpty)
    #expect(waited >= delay + Recording.extraTime - 0.02)
    #expect(waited < delay + Recording.extraTime + 0.25)
}

@Test func aSilentMicrophoneCannotKeepTheAppWaiting() async throws {
    let released = Recording.now
    #expect(try await Recording().finish().isEmpty)
    #expect(Recording.now - released < Recording.longestWait + 0.3)
}

// MARK: Typing

@MainActor private func textView(_ string: String, cursor: Int) -> (NSWindow, NSTextView) {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 200), styleMask: .titled, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    let view = NSTextView(frame: window.contentLayoutRect)
    window.contentView = view
    window.makeFirstResponder(view)
    view.string = string
    view.setSelectedRange(NSRange(location: cursor, length: 0))
    return (window, view)
}

@MainActor private func type(_ text: String, into view: NSTextView) throws {
    for event in TextTyper.events(for: text) {
        let event = try #require(NSEvent(cgEvent: event))
        if event.type == .keyDown { view.keyDown(with: event) } else { view.keyUp(with: event) }
    }
}

@MainActor @Test func theWholeTextIsTypedAtTheCursor() throws {
    let text = "Naïve café, ₹500 — “quotes” 😀👩‍👩‍👧. " + String(repeating: "Every word arrives. ", count: 300)
    let (window, view) = textView("before after", cursor: 7)
    defer { window.close() }
    try type(text, into: view)
    #expect(view.string == "before " + text + "after")
}

@Test func typedTextCarriesNoShortcutKeysAndIsMarkedAsOurs() {
    let events = TextTyper.events(for: "hello")
    #expect(events.map(\.type) == [.keyDown, .keyUp])
    #expect(events.allSatisfy { $0.flags.isDisjoint(with: [.maskCommand, .maskAlternate, .maskControl, .maskShift]) })
    #expect(events.allSatisfy { $0.getIntegerValueField(.eventSourceUserData) == TextTyper.marker })
}

// MARK: A whole dictation, with a stand-in for the microphone

private final class FakeClip: Clip {
    let samples: [Float], delay: Duration
    private(set) var wasCancelled = false
    init(_ samples: [Float] = [Float](repeating: 0.1, count: 16_000), delay: Duration = .zero) { (self.samples, self.delay) = (samples, delay) }
    func finish() async throws -> [Float] { try await Task.sleep(for: delay); return samples }
    func cancel() { wasCancelled = true }
}

@MainActor private final class Bench {
    var clips: [FakeClip] = [], typed: [String] = [], states: [Dictation.State] = [], recordingError: Error?
    var transcribe: ([Float]) async throws -> String = { " \($0.count) samples " }
    lazy var dictation = Dictation(
        record: { [unowned self] in if let recordingError { throw recordingError }; return clips.removeFirst() },
        transcribe: { [unowned self] in try await transcribe($0) }, type: { [unowned self] in typed.append($0) }, onState: { [unowned self] in states.append($0) })

    func say(_ clip: FakeClip) { clips.append(clip); dictation.handle(.start); dictation.handle(.finish) }
}

@MainActor @Test func speechIsTypedOnceAndRemembered() async {
    let bench = Bench()
    bench.say(FakeClip())
    await bench.dictation.finishWriting()
    #expect(bench.typed == ["16000 samples"])
    #expect(bench.dictation.lastText == "16000 samples")
    #expect(bench.states == [.listening, .writing, .idle])
}

@MainActor @Test func quickDictationsAreTypedInOrder() async {
    let bench = Bench()
    bench.say(FakeClip([Float](repeating: 0, count: 5_000), delay: .milliseconds(200)))
    bench.say(FakeClip([Float](repeating: 0, count: 6_000)))
    await bench.dictation.finishWriting()
    #expect(bench.typed == ["5000 samples", "6000 samples"])
}

@MainActor @Test func tapsSilenceAndShortcutsTypeNothing() async {
    let bench = Bench()
    bench.say(FakeClip([Float](repeating: 0, count: 4_000)))
    await bench.dictation.finishWriting()
    #expect(bench.states.last == .idle)

    bench.transcribe = { _ in "  " }
    bench.say(FakeClip())
    await bench.dictation.finishWriting()
    #expect(bench.states.last == .heardNothing)

    let clip = FakeClip()
    bench.clips.append(clip)
    bench.dictation.handle(.start)
    bench.dictation.handle(.cancel)
    bench.dictation.handle(.finish)
    await bench.dictation.finishWriting()
    #expect(clip.wasCancelled)
    #expect(bench.typed.isEmpty)
}

@MainActor @Test func listeningStaysOnShowWhileEarlierSpeechIsTyped() async {
    let bench = Bench()
    bench.say(FakeClip(delay: .milliseconds(100)))
    bench.clips.append(FakeClip())
    bench.dictation.handle(.start)
    await bench.dictation.finishWriting()
    #expect(bench.typed.count == 1)
    #expect(bench.states.last == .listening)
}

@MainActor @Test func aFailureIsShownAndTheNextDictationWorks() async {
    struct Broken: LocalizedError { var errorDescription: String? { "broken" } }
    let bench = Bench()
    bench.recordingError = Broken()
    bench.dictation.handle(.start)
    bench.dictation.handle(.finish)
    #expect(bench.states == [.failed("broken")])
    bench.recordingError = nil
    bench.transcribe = { _ in throw Broken() }
    bench.say(FakeClip())
    await bench.dictation.finishWriting()
    #expect(bench.states.last == .failed("broken"))
    bench.transcribe = { _ in "works" }
    bench.say(FakeClip())
    await bench.dictation.finishWriting()
    #expect(bench.typed == ["works"])
}

@Test func unsureNoiseWordsAreDroppedAndSpeechIsKept() {
    #expect(Transcriber.isInvented("Yeah.", confidence: 0.7))
    #expect(Transcriber.isInvented("Mm-hmm.", confidence: 0.6))
    #expect(Transcriber.isInvented("Now.", confidence: 0.5))
    #expect(!Transcriber.isInvented("Yeah.", confidence: 0.9))
    #expect(!Transcriber.isInvented("Oh nice.", confidence: 0.61))
    #expect(!Transcriber.isInvented("Travel.", confidence: 0.7))
}

@Test func lettersFollowTheLanguagesOfTheMac() {
    #expect(Transcriber.letters(for: ["en-US", "de-DE", "hi-IN"]) == .english)
    #expect(Transcriber.letters(for: ["en-US", "ru-RU"]) == nil)
    #expect(Transcriber.letters(for: ["el-GR"]) == nil)
}

// MARK: The real speech model (skipped until the app has installed it)

/// Fetches the real model into an empty folder (about 460 MB), so it only runs when asked: `TEST_DOWNLOAD=1 swift test`.
@Test(.enabled(if: ProcessInfo.processInfo.environment["TEST_DOWNLOAD"] != nil)) func aNewMacDownloadsTheModel() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "Spokey-\(UUID().uuidString)/parakeet-tdt-0.6b-v3", directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
    let transcriber = Transcriber(folder: folder)
    #expect(!transcriber.isInstalled)
    try await transcriber.install { _ in }
    #expect(transcriber.isInstalled)
    #expect(words(try await transcriber.text(from: try spoken("Yes, please."))) == ["yes", "please"])
}

private func words(_ text: String) -> [String] {
    text.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "'" }.map(String.init)
}

/// Sound made by the Mac's own voice, straight into a file, so nothing is played aloud.
private func spoken(_ text: String) throws -> [Float] {
    let file = FileManager.default.temporaryDirectory.appending(path: "Spokey-\(UUID().uuidString).wav")
    defer { try? FileManager.default.removeItem(at: file) }
    let say = Process()
    say.executableURL = URL(filePath: "/usr/bin/say")
    say.arguments = ["-o", file.path, "--data-format=LEI16@16000", text]
    try say.run()
    say.waitUntilExit()
    return try AudioConverter().resampleAudioFile(file)
}

@Suite(.serialized, .enabled(if: Transcriber().isInstalled, "the speech model isn't installed")) struct SpeechModel {
    @MainActor @Test func speechEndsUpInTheTextField() async throws {
        let sentence = "Please send the report to the team by Friday, and tell them the meeting has moved to the afternoon."
        let transcriber = Transcriber()
        let bench = Bench()
        bench.transcribe = { try await transcriber.text(from: $0) }
        bench.say(FakeClip(try spoken(sentence)))
        await bench.dictation.finishWriting()
        let (window, view) = textView("", cursor: 0)
        defer { window.close() }
        try type(try #require(bench.typed.first), into: view)
        #expect(words(view.string) == words(sentence))
    }

    @Test func longSpeechIsKeptWhole() async throws {
        let sentence = "The first train leaves the station early in the morning, and the last one comes back late at night. "
        let samples = try spoken(String(repeating: sentence, count: 8))
        #expect(samples.count > 16_000 * 35)
        let heard = words(try await Transcriber().text(from: samples)), said = words(String(repeating: sentence, count: 8))
        #expect(abs(heard.count - said.count) <= 3)
        #expect(heard.count { $0 == "station" } == 8)
    }

    @Test func silenceGivesNoText() async throws {
        #expect(try await Transcriber().text(from: [Float](repeating: 0, count: 32_000)).isEmpty)
    }

    @Test func theModelIsDroppedWhenIdleAndComesBack() async throws {
        let transcriber = Transcriber(idleTime: .milliseconds(300))
        try await transcriber.prepare()
        #expect(await transcriber.isLoaded)
        try await Task.sleep(for: .milliseconds(900))
        #expect(await !transcriber.isLoaded)
        #expect(words(try await transcriber.text(from: try spoken("Yes, please."))) == ["yes", "please"])
    }

    @Test func aMissingModelIsReportedNotHidden() async {
        let transcriber = Transcriber(folder: URL(filePath: "/nonexistent/parakeet-tdt-0.6b-v3"))
        #expect(!transcriber.isInstalled)
        await #expect(throws: (any Error).self) { try await transcriber.text(from: [Float](repeating: 0, count: 16_000)) }
        #expect(await !transcriber.isLoaded)
    }
}

import AVFoundation
import AppKit
import SpokeyCore
import ServiceManagement
import os

/// The menu bar icon, the permissions, and the wiring between the key, the microphone, the speech model and the typing.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private enum Problem: LocalizedError {
        case microphoneNotAllowed, noMicrophone, downloading

        var errorDescription: String? {
            switch self {
            case .microphoneNotAllowed: "Allow the microphone from the menu bar icon first"
            case .noMicrophone: "No microphone to use"
            case .downloading: "Downloading the speech model. The menu bar icon shows how far it is"
            }
        }
    }

    /// Timings only. What you say is never written to the log.
    private let log = Logger(subsystem: "io.github.chandan11248.spokey", category: "app")
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let overlay = Overlay()
    private let transcriber = Transcriber()
    private lazy var keys = KeyWatcher { [weak self] in self?.dictation.handle($0) }
    private lazy var dictation = Dictation(
        record: { [unowned self] in try record() },
        transcribe: { [unowned self] in try await transcribe($0) },
        type: { [unowned self] in type($0) },
        onState: { [unowned self] in show($0) })

    /// Shown at the top of the menu until the speech model can be used.
    private var modelStatus: String? = "Getting the speech model ready…"
    private var isDownloading = false
    private var waitingForPermission: Task<Void, Never>?
    private var activity: NSObjectProtocol?
    private var lastTyped: (app: pid_t, time: TimeInterval)?

    // MARK: Starting up

    func applicationDidFinishLaunching(_ notification: Notification) {
        let copies = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
        if copies.count > 1 { return NSApp.terminate(nil) }  // Two copies would type everything twice.

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        statusItem.menu = menu
        show(.idle)
        waitForPermission(asking: true)
        Task { await prepareModel() }
    }

    /// Opening the app again while it runs would otherwise seem to do nothing.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        overlay.flash(KeyWatcher.isAllowed ? modelStatus ?? "Hold right Option and talk" : "Allow Spokey from the menu bar icon first")
        return false
    }

    private func waitForPermission(asking: Bool) {
        waitingForPermission?.cancel()
        waitingForPermission = Task {
            if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
                _ = await AVCaptureDevice.requestAccess(for: .audio)
            }
            if AVCaptureDevice.authorizationStatus(for: .audio) == .authorized { Recording.warmUp() }
            if asking, !KeyWatcher.isAllowed { KeyWatcher.askForPermission() }
            while !KeyWatcher.isAllowed {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            keys.start()
            log.notice("Watching right Option")
            overlay.flash(modelStatus ?? "Ready. Hold right Option and talk")
        }
    }

    /// The first run on a new Mac or macOS version takes several seconds, because macOS prepares the model for the Neural Engine.
    /// Doing it now means you don't wait for it later.
    private func prepareModel() async {
        let isNew = !transcriber.isInstalled
        do {
            if isNew {
                isDownloading = true
                modelStatus = "Downloading the speech model…"
                try await transcriber.install { [weak self] fraction in
                    Task { @MainActor in self?.modelStatus = "Downloading the speech model: \(Int(fraction * 100))%" }
                }
                isDownloading = false
            }
            let start = Date.now
            _ = try await transcriber.text(from: [Float](repeating: 0, count: 16_000))
            modelStatus = nil
            if isNew, KeyWatcher.isAllowed { overlay.flash("Ready. Hold right Option and talk") }
            log.notice("Speech model ready in \(Date.now.timeIntervalSince(start), format: .fixed(precision: 2)) s")
        } catch {
            isDownloading = false
            modelStatus = "The speech model isn't ready: \(error.localizedDescription)"
            overlay.flash(isNew ? "Couldn't download the speech model. Hold right Option to try again" : "The speech model isn't ready")
            log.error("Speech model failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: Dictating

    private func record() throws -> any Clip {
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { throw Problem.microphoneNotAllowed }
        guard !isDownloading, transcriber.isInstalled else {
            if !isDownloading { Task { await prepareModel() } }  // An earlier download failed, so try again.
            throw Problem.downloading
        }
        guard let microphone = Microphone.choose() else { throw Problem.noMicrophone }
        Task { try? await transcriber.prepare() }  // Load the model while you speak.
        let recording = Recording { [weak self] level in
            Task { @MainActor in self?.overlay.level = level }
        }
        recording.start(with: microphone)
        return recording
    }

    private func transcribe(_ samples: [Float]) async throws -> String {
        let start = Date.now
        let text = try await transcriber.text(from: samples)
        log.notice("\(Double(samples.count) / Recording.samplesPerSecond, format: .fixed(precision: 1)) s of speech turned into text in \(Date.now.timeIntervalSince(start) * 1000, format: .fixed(precision: 0)) ms")
        return text
    }

    private func type(_ text: String) {
        let app = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
        let now = ProcessInfo.processInfo.systemUptime
        // Right after your last dictation in the same place, start with a space so the sentences don't run together.
        let continues = lastTyped.map { $0.app == app && !usedKeyboardOrMouse(inLast: now - $0.time) } ?? false
        TextTyper.type(continues ? " " + text : text)
        lastTyped = (app, now)
    }

    /// Counts only real keys and clicks, not the text this app types.
    private func usedKeyboardOrMouse(inLast seconds: TimeInterval) -> Bool {
        [CGEventType.keyDown, .leftMouseDown, .rightMouseDown].contains {
            CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) < seconds
        }
    }

    // MARK: Showing what's going on

    private func show(_ state: Dictation.State) {
        let listening = state == .listening
        let icon = NSImage(systemSymbolName: listening ? "mic.fill" : "mic", accessibilityDescription: listening ? "Spokey, listening" : "Spokey")
        statusItem.button?.image = icon
        statusItem.button?.contentTintColor = listening ? .systemRed : nil

        switch state {
        case .idle: overlay.hide()
        case .listening: overlay.show("Listening", withLevel: true)
        case .writing: overlay.show("Writing…")
        case .heardNothing: overlay.flash("Didn't hear anything")
        case .failed(let message): overlay.flash(message)
        }

        // Ask macOS not to slow the app down while it's working for you.
        if listening || state == .writing {
            activity = activity ?? ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Dictating")
        } else if let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector?) -> NSMenuItem {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.target = self
            item.isEnabled = action != nil
            return item
        }
        _ = add(modelStatus ?? "Hold right Option and talk", nil)
        if AVCaptureDevice.authorizationStatus(for: .audio) != .authorized { _ = add("Allow Microphone…", #selector(allowMicrophone)) }
        if !KeyWatcher.isAllowed { _ = add("Allow Typing Into Other Apps…", #selector(allowTyping)) }
        menu.addItem(.separator())
        add("Copy Last Text", #selector(copyLastText)).isEnabled = dictation.lastText != nil
        add("Start at Login", #selector(toggleStartAtLogin)).state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        _ = add("Quit Spokey", #selector(quit))
    }

    @objc private func allowMicrophone() { openSettings("Privacy_Microphone") }

    @objc private func allowTyping() {
        openSettings("Privacy_Accessibility")
        waitForPermission(asking: false)
    }

    private func openSettings(_ page: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(page)")!)
    }

    @objc private func copyLastText() {
        guard let text = dictation.lastText else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    @objc private func toggleStartAtLogin() {
        do {
            let login = SMAppService.mainApp
            if login.status == .enabled { try login.unregister() } else { try login.register() }
        } catch {
            overlay.flash("Couldn't change Start at Login: \(error.localizedDescription)")
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }
}

import FluidAudio
import Foundation

/// Turns speech into text with Parakeet v3 on the Neural Engine. Everything happens on this Mac.
///
/// The model takes about 500 MB of memory, so it is loaded when you press the key (about 0.1 s)
/// and dropped again after a minute without use.
public actor Transcriber {
    public static let defaultFolder = URL.applicationSupportDirectory.appending(path: "Spokey/parakeet-tdt-0.6b-v3", directoryHint: .isDirectory)

    private let folder: URL
    private let idleTime: Duration
    private var model: Task<AsrManager, Error>?
    private var unloading: Task<Void, Never>?

    public init(folder: URL = Transcriber.defaultFolder, idleTime: Duration = .seconds(60)) {
        self.folder = folder
        self.idleTime = idleTime
    }

    public var isLoaded: Bool { model != nil }

    public nonisolated var isInstalled: Bool { AsrModels.modelsExist(at: folder, version: .v3) }

    /// Downloads the model (about 470 MB). This is the only thing that ever uses the internet.
    public func install(progress: @escaping @Sendable (Double) -> Void) async throws {
        _ = try await AsrModels.download(to: folder, version: .v3, progressHandler: { progress($0.fractionCompleted) })
    }

    /// Loads the model, if it isn't loaded already.
    public func prepare() async throws {
        _ = try await loadedModel()
        unloadLater()
    }

    /// `samples` is 16 kHz mono sound of at least 0.3 s. The text is empty if nobody spoke.
    public func text(from samples: [Float]) async throws -> String {
        let manager = try await loadedModel()
        defer { unloadLater() }
        var state = TdtDecoderState.make(decoderLayers: AsrModelVersion.v3.decoderLayers)
        let result = try await manager.transcribe(samples, decoderState: &state, language: Self.letters(for: Locale.preferredLanguages))
        return Self.isInvented(result.text, confidence: result.confidence) ? "" : result.text
    }

    /// The model knows 25 European languages and works out for itself which one you speak.
    /// If this Mac is only set up for languages with Latin letters, it is held to those, which stops the odd Cyrillic or Greek one.
    static func letters(for languages: [String]) -> Language? {
        let otherLetters: Set = ["be", "bg", "el", "mk", "ru", "sr", "uk"]
        return languages.contains { otherLetters.contains(String($0.prefix(2))) } ? nil : .english
    }

    /// Room noise sometimes comes out as an unsure "Yeah." or "Uh", which shouldn't be typed.
    /// The limits come from recordings of everyday sounds and of real conversations: the few real words they stop were mostly wrong anyway.
    static func isInvented(_ text: String, confidence: Float) -> Bool {
        let fillers: Set<Substring> = ["yeah", "uh", "um", "mm", "hmm", "mhm", "oh", "ah", "huh"]
        let words = text.lowercased().split { !$0.isLetter }
        return confidence < (words.allSatisfy(fillers.contains) ? 0.75 : 0.55)
    }

    private func loadedModel() async throws -> AsrManager {
        unloading?.cancel()
        let loading = model ?? Task.detached(priority: .userInitiated) { [folder] in
            let manager = AsrManager(config: .default)
            try await manager.loadModels(AsrModels.loadLocal(from: folder, version: .v3))
            return manager
        }
        model = loading
        do {
            return try await loading.value
        } catch {
            model = nil
            throw error
        }
    }

    private func unloadLater() {
        unloading?.cancel()
        unloading = Task { [idleTime] in
            try? await Task.sleep(for: idleTime)
            if !Task.isCancelled { model = nil }
        }
    }
}

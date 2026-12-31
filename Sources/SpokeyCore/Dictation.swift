import Foundation

/// A recording in progress. The tests use a sound file in its place.
public protocol Clip: AnyObject {
    /// You let go of the key: returns everything you said, as 16 kHz mono sound.
    func finish() async throws -> [Float]
    /// Stops, and throws the sound away.
    func cancel()
}

/// Runs each dictation: record while the key is held, turn the sound into text, type it.
@MainActor
public final class Dictation {
    public enum State: Equatable { case idle, listening, writing, heardNothing, failed(String) }

    /// The speech model needs at least 0.3 s. Anything shorter is an accidental tap.
    static let fewestSamples = 4_800

    public private(set) var lastText: String?

    private let record: () throws -> any Clip
    private let transcribe: ([Float]) async throws -> String
    private let type: (String) -> Void
    private let onState: (State) -> Void
    private var clip: (any Clip)?
    private var writing: Task<Void, Never>?

    public init(
        record: @escaping () throws -> any Clip, transcribe: @escaping ([Float]) async throws -> String,
        type: @escaping (String) -> Void, onState: @escaping (State) -> Void
    ) {
        self.record = record
        self.transcribe = transcribe
        self.type = type
        self.onState = onState
    }

    public func handle(_ action: HoldKey.Action) {
        switch action {
        case .start:
            do {
                clip = try record()
                onState(.listening)
            } catch {
                onState(.failed(error.localizedDescription))
            }
        case .cancel:
            clip?.cancel()
            clip = nil
            onState(.idle)
        case .finish:
            guard let clip else { return }
            self.clip = nil
            let earlier = writing
            writing = Task { await write(clip, after: earlier) }
        }
    }

    /// Waits until everything you've said so far has been typed.
    public func finishWriting() async {
        await writing?.value
    }

    private func write(_ clip: any Clip, after earlier: Task<Void, Never>?) async {
        do {
            let samples = try await clip.finish()
            await earlier?.value  // Type things in the order you said them.
            guard samples.count >= Self.fewestSamples else { return show(.idle) }
            show(.writing)
            let text = try await transcribe(samples).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return show(.heardNothing) }
            lastText = text
            type(text)
            show(.idle)
        } catch {
            show(.failed(error.localizedDescription))
        }
    }

    /// If you've already started talking again, "listening" stays on show.
    private func show(_ state: State) {
        if clip == nil { onState(state) }
    }
}

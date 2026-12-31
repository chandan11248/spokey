import AVFoundation

/// One recording, from pressing the key to letting go. The microphone is open only in between.
/// macOS converts the sound to 16 kHz mono, which is what the speech model wants.
///
/// Safe to use from any thread: everything that changes is only touched on the `audio` queue.
public final class Recording: NSObject, Clip, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    public static let samplesPerSecond = 16_000.0
    /// People tend to let go while still finishing the last word.
    static let extraTime = 0.1
    /// Sound can arrive late, so `finish` waits for it, but never longer than this.
    static let longestWait = 1.0

    private let session = AVCaptureSession()
    private let control = DispatchQueue(label: "Spokey.microphone", qos: .userInitiated)
    let audio = DispatchQueue(label: "Spokey.audio", qos: .userInitiated)
    private let onLevel: (Float) -> Void

    private var samples: [Float] = []
    private var heardUntil = 0.0
    private var samplesAtLastLevel = 0
    private var stopAt = Double.infinity
    private var reply: CheckedContinuation<[Float], Error>?
    private var failure: Error?

    /// `onLevel` gets the loudness from 0 to 1 about 15 times a second, on a background thread.
    public init(onLevel: @escaping (Float) -> Void = { _ in }) {
        self.onLevel = onLevel
    }

    public func start(with microphone: AVCaptureDevice) {
        control.async { [self] in
            do {
                try connect(to: microphone)
                session.startRunning()
            } catch {
                audio.async { self.failure = error }
            }
        }
    }

    /// The first recording after the app opens would start about 0.3 s late, because macOS is still loading its audio code.
    /// This gets that out of the way without opening the microphone.
    public static func warmUp() {
        let recording = Recording()
        recording.control.async {
            if let microphone = Microphone.choose() { try? recording.connect(to: microphone) }
        }
    }

    private func connect(to microphone: AVCaptureDevice) throws {
        let output = AVCaptureAudioDataOutput()
        output.audioSettings = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: Self.samplesPerSecond, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
        output.setSampleBufferDelegate(self, queue: audio)
        session.addInput(try AVCaptureDeviceInput(device: microphone))
        session.addOutput(output)
    }

    public func finish() async throws -> [Float] {
        let released = Self.now
        return try await withCheckedThrowingContinuation { continuation in
            audio.async { [self] in
                reply = continuation
                stopAt = released + Self.extraTime
                replyIfComplete()
            }
            audio.asyncAfter(deadline: .now() + Self.longestWait) { self.complete() }
        }
    }

    public func cancel() {
        control.async { self.session.stopRunning() }
    }

    public func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let data = CMSampleBufferGetDataBuffer(buffer) else { return }
        let count = CMBlockBufferGetDataLength(data) / MemoryLayout<Float>.size
        let chunk = [Float](unsafeUninitializedCapacity: count) { memory, filled in
            let status = CMBlockBufferCopyDataBytes(data, atOffset: 0, dataLength: count * MemoryLayout<Float>.size, destination: memory.baseAddress!)
            filled = status == kCMBlockBufferNoErr ? count : 0
        }
        var start = CMSampleBufferGetPresentationTimeStamp(buffer)
        if let clock = session.synchronizationClock { start = CMSyncConvertTime(start, from: clock, to: CMClockGetHostTimeClock()) }
        add(chunk, spokenUntil: start.seconds + Double(count) / Self.samplesPerSecond)
    }

    /// Runs on `audio`. `spokenUntil` is when the last of these samples was spoken, which can be a while before it arrives.
    func add(_ chunk: [Float], spokenUntil: Double) {
        samples += chunk
        heardUntil = spokenUntil
        if samples.count - samplesAtLastLevel >= 1_000 {
            onLevel(Self.loudness(samples[samplesAtLastLevel...]))
            samplesAtLastLevel = samples.count
        }
        replyIfComplete()
    }

    private func replyIfComplete() {
        if heardUntil >= stopAt { complete() }
    }

    private func complete() {
        guard let reply else { return }
        self.reply = nil
        cancel()
        if let failure { reply.resume(throwing: failure) } else { reply.resume(returning: samples) }
    }

    static var now: Double { CMClockGetTime(CMClockGetHostTimeClock()).seconds }

    /// Quiet room (-50 dB) is 0 and loud speech (-10 dB) is 1.
    static func loudness(_ samples: ArraySlice<Float>) -> Float {
        let power = samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1))
        return min(1, max(0, (10 * log10(max(power, 1e-12)) + 50) / 40))
    }
}

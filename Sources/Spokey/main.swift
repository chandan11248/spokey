import AppKit
import FluidAudio
import SpokeyCore

// `Spokey --transcribe file.wav` prints the text of a sound file, to check the speech model without the microphone.
if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--transcribe" {
    do {
        let samples = try AudioConverter().resampleAudioFile(URL(fileURLWithPath: CommandLine.arguments[2]))
        let transcriber = Transcriber()
        if !transcriber.isInstalled {
            FileHandle.standardError.write(Data("Downloading the speech model (about 460 MB)…\n".utf8))
            try await transcriber.install { _ in }
        }
        print(try await transcriber.text(from: samples))
        exit(0)
    } catch {
        print("Could not transcribe the file: \(error.localizedDescription)")
        exit(1)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

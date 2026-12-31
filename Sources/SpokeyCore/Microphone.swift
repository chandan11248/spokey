import AVFoundation
import CoreAudio
import IOKit

public enum Microphone {
    /// The Mac's own microphone. It hears you within about 0.1 s, while a Bluetooth headset can miss the first second.
    ///
    /// With the lid closed the Mac's microphone is switched off, so the one chosen in System Settings is used.
    /// An iPhone is never used, even if it is the one chosen there.
    public static func choose() -> AVCaptureDevice? {
        if !lidIsClosed, let own = AVCaptureDevice(uniqueID: "BuiltInMicrophoneDevice") { return own }
        guard let chosen = AVCaptureDevice.default(for: .audio), !isPhone(transportType: chosen.transportType) else { return nil }
        return chosen
    }

    /// True for an iPhone or iPad that macOS offers as a microphone, by cable or wirelessly.
    public static func isPhone(transportType: Int32) -> Bool {
        [kAudioDeviceTransportTypeContinuityCaptureWired, kAudioDeviceTransportTypeContinuityCaptureWireless]
            .contains(UInt32(bitPattern: transportType))
    }

    private static var lidIsClosed: Bool {
        let power = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        defer { IOObjectRelease(power) }
        return IORegistryEntryCreateCFProperty(power, "AppleClamshellState" as CFString, nil, 0)?.takeRetainedValue() as? Bool ?? false
    }
}

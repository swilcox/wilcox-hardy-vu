import AVFoundation
import CoreAudio
import Foundation

/// `VUMeter --diag [device-name-substring] [--tone]`: capture for a few
/// seconds using the app's real capture path and print RMS levels, bypassing
/// the GUI. With --tone, also plays a sine into the same device's output side
/// to prove a loopback device end to end.
enum Diagnostics {
    static func runIfRequested() {
        let args = CommandLine.arguments
        guard let flagIndex = args.firstIndex(of: "--diag") else { return }
        let nameFilter = args.indices.contains(flagIndex + 1) && !args[flagIndex + 1].hasPrefix("--")
            ? args[flagIndex + 1].lowercased() : nil

        print("Mic authorization: \(describe(AVCaptureDevice.authorizationStatus(for: .audio)))")

        let devices = CaptureEngine.inputDevices()
        print("Input devices (\(devices.count)):")
        for device in devices {
            print("  [\(device.id)] \(device.name)")
        }

        let chosen = devices.first { device in
            nameFilter.map { device.name.lowercased().contains($0) }
                ?? device.name.lowercased().contains("blackhole")
        } ?? devices.first
        guard let target = chosen else {
            print("No input devices found.")
            exit(1)
        }
        print("Capturing from: \(target.name)")

        let semaphore = DispatchSemaphore(value: 0)
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            print("Mic access granted: \(granted)")
            semaphore.signal()
        }
        semaphore.wait()

        var toneEngine: AVAudioEngine?
        if args.contains("--tone") {
            toneEngine = startTone(deviceID: target.id)
        }
        defer { toneEngine?.stop() }

        let mailbox = LevelMailbox()
        let tap = DeviceLevelTap(device: target.id, mailbox: mailbox)
        do {
            try tap.start()
            print("Capture started. Sampling for 5 seconds…")
        } catch {
            print("Capture failed: \(error.localizedDescription)")
            exit(1)
        }

        for _ in 0..<10 {
            Thread.sleep(forTimeInterval: 0.5)
            let (left, right) = mailbox.read()
            let leftDB = left > 0 ? 20 * log10(Double(left)) : -120
            let rightDB = right > 0 ? 20 * log10(Double(right)) : -120
            print(String(format: "L: %8.5f (%6.1f dBFS)   R: %8.5f (%6.1f dBFS)",
                         left, leftDB, right, rightDB))
        }
        tap.stop()
        exit(0)
    }

    private static func startTone(deviceID: AudioDeviceID) -> AVAudioEngine? {
        let engine = AVAudioEngine()
        var device = deviceID
        guard let unit = engine.outputNode.audioUnit else { return nil }
        let err = AudioUnitSetProperty(
            unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global,
            0, &device, UInt32(MemoryLayout<AudioDeviceID>.size)
        )
        print("Tone output device set: err=\(err)")

        let sampleRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        var phase = 0.0
        let increment = 2.0 * Double.pi * 440.0 / sampleRate
        let source = AVAudioSourceNode { _, _, frameCount, buffers -> OSStatus in
            let bufferList = UnsafeMutableAudioBufferListPointer(buffers)
            for frame in 0..<Int(frameCount) {
                let sample = Float(sin(phase)) * 0.5
                phase += increment
                for buffer in bufferList {
                    buffer.mData?.assumingMemoryBound(to: Float.self)[frame] = sample
                }
            }
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.outputNode, format: nil)
        do {
            try engine.start()
            print("Tone playing at 440 Hz, -6 dBFS")
            return engine
        } catch {
            print("Tone engine failed: \(error)")
            return nil
        }
    }

    private static func describe(_ status: AVAuthorizationStatus) -> String {
        switch status {
        case .authorized: return "authorized"
        case .denied: return "denied"
        case .restricted: return "restricted"
        case .notDetermined: return "not determined"
        @unknown default: return "unknown"
        }
    }
}

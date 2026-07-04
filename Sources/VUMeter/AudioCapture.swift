import AVFoundation
import Accelerate
import CoreAudio
import Foundation

struct AudioInputDevice: Identifiable, Hashable {
    let id: AudioDeviceID
    let name: String
}

/// Lock-protected mailbox the audio thread writes RMS levels into and the
/// display timer reads from.
final class LevelMailbox {
    private let lock = NSLock()
    private var left: Float = 0
    private var right: Float = 0

    func set(left: Float, right: Float) {
        lock.lock()
        self.left = left
        self.right = right
        lock.unlock()
    }

    func read() -> (left: Float, right: Float) {
        lock.lock()
        defer { lock.unlock() }
        return (left, right)
    }
}

/// Captures from one CoreAudio device via a HAL IOProc and publishes RMS
/// levels for the first two channels into a mailbox.
///
/// Deliberately not AVAudioEngine: pointing an engine's input node at a
/// non-default device with kAudioOutputUnitProperty_CurrentDevice makes the
/// engine start "successfully" but never deliver buffers.
final class DeviceLevelTap {
    let device: AudioDeviceID
    private let mailbox: LevelMailbox
    private var procID: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "vumeter.capture", qos: .userInteractive)

    init(device: AudioDeviceID, mailbox: LevelMailbox) {
        self.device = device
        self.mailbox = mailbox
    }

    func start() throws {
        let mailbox = self.mailbox
        var procID: AudioDeviceIOProcID?
        var err = AudioDeviceCreateIOProcIDWithBlock(&procID, device, queue) {
            _, inputData, _, _, _ in
            let (left, right) = Self.rmsPerChannel(inputData)
            mailbox.set(left: left, right: right)
        }
        guard err == noErr, let procID else {
            throw CaptureError.osStatus("create IO proc", err)
        }
        self.procID = procID

        err = AudioDeviceStart(device, procID)
        guard err == noErr else {
            AudioDeviceDestroyIOProcID(device, procID)
            self.procID = nil
            throw CaptureError.osStatus("start device", err)
        }
    }

    func stop() {
        if let procID {
            AudioDeviceStop(device, procID)
            AudioDeviceDestroyIOProcID(device, procID)
            self.procID = nil
        }
        mailbox.set(left: 0, right: 0)
    }

    deinit { stop() }

    /// RMS of the first two channels across the input streams. HAL delivers
    /// Float32; a stream's buffer may carry several interleaved channels.
    private static func rmsPerChannel(_ list: UnsafePointer<AudioBufferList>) -> (Float, Float) {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
        var levels: [Float] = [0, 0]
        var found = 0
        var channelBase = 0

        for buffer in buffers where found < 2 {
            let channels = max(Int(buffer.mNumberChannels), 1)
            defer { channelBase += channels }
            guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
            let frames = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size / channels
            guard frames > 0 else { continue }

            for channel in 0..<channels {
                let global = channelBase + channel
                guard global < 2 else { break }
                var value: Float = 0
                vDSP_rmsqv(data + channel, vDSP_Stride(channels), &value, vDSP_Length(frames))
                levels[global] = value
                found = global + 1
            }
        }

        // Mono source: mirror the single channel onto both meters.
        if found == 1 { levels[1] = levels[0] }
        return (levels[0], levels[1])
    }

    enum CaptureError: LocalizedError {
        case osStatus(String, OSStatus)

        var errorDescription: String? {
            if case let .osStatus(step, code) = self {
                return "Could not \(step) (error \(code))."
            }
            return nil
        }
    }
}

final class CaptureEngine: ObservableObject {
    let mailbox = LevelMailbox()

    @Published private(set) var devices: [AudioInputDevice] = []
    @Published private(set) var selectedDeviceID: AudioDeviceID = 0
    @Published private(set) var statusMessage: String?

    private var tap: DeviceLevelTap?
    private var deviceListListener: AudioObjectPropertyListenerBlock?

    // MARK: - Lifecycle

    func begin() {
        refreshDevices()
        installDeviceListListener()

        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            startCapture()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        self?.startCapture()
                    } else {
                        self?.statusMessage = "Microphone access denied — enable it in System Settings › Privacy & Security."
                    }
                }
            }
        default:
            statusMessage = "Microphone access denied — enable it in System Settings › Privacy & Security."
        }
    }

    func select(deviceID: AudioDeviceID) {
        guard deviceID != selectedDeviceID else { return }
        selectedDeviceID = deviceID
        startCapture()
    }

    // MARK: - Capture

    private func startCapture() {
        tap?.stop()
        tap = nil

        if selectedDeviceID == 0 {
            selectedDeviceID = preferredInitialDevice()
        }
        guard selectedDeviceID != 0 else {
            statusMessage = "No audio input devices found."
            return
        }

        let tap = DeviceLevelTap(device: selectedDeviceID, mailbox: mailbox)
        do {
            try tap.start()
            self.tap = tap
            statusMessage = nil
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    /// Prefer a virtual loopback device if one is present, since that is the
    /// whole point of this app; otherwise fall back to the system default.
    private func preferredInitialDevice() -> AudioDeviceID {
        let loopbackNames = ["blackhole", "loopback", "soundflower", "audio hijack"]
        if let loopback = devices.first(where: { device in
            loopbackNames.contains { device.name.lowercased().contains($0) }
        }) {
            return loopback.id
        }
        if let systemDefault = Self.systemDefaultInputID(),
           devices.contains(where: { $0.id == systemDefault }) {
            return systemDefault
        }
        return devices.first?.id ?? 0
    }

    // MARK: - Device enumeration

    private func refreshDevices() {
        devices = Self.inputDevices()
        if selectedDeviceID != 0, !devices.contains(where: { $0.id == selectedDeviceID }) {
            // The device we were capturing from went away.
            selectedDeviceID = 0
            startCapture()
        }
    }

    private func installDeviceListListener() {
        guard deviceListListener == nil else { return }
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.refreshDevices()
        }
        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject), &address, .main, listener
        )
        deviceListListener = listener
    }

    static func inputDevices() -> [AudioInputDevice] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size
        ) == noErr else { return [] }

        let count = Int(size) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids
        ) == noErr else { return [] }

        return ids.compactMap { id in
            guard inputChannelCount(of: id) > 0, let name = deviceName(of: id) else {
                return nil
            }
            return AudioInputDevice(id: id, name: name)
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func inputChannelCount(of id: AudioDeviceID) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr,
              size > 0 else { return 0 }

        let listPtr = UnsafeMutableRawPointer.allocate(
            byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer { listPtr.deallocate() }
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, listPtr) == noErr else {
            return 0
        }
        let buffers = UnsafeMutableAudioBufferListPointer(
            listPtr.assumingMemoryBound(to: AudioBufferList.self)
        )
        return buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    private static func deviceName(of id: AudioDeviceID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var name: CFString = "" as CFString
        var size = UInt32(MemoryLayout<CFString>.size)
        let err = withUnsafeMutablePointer(to: &name) { ptr in
            AudioObjectGetPropertyData(id, &address, 0, nil, &size, ptr)
        }
        return err == noErr ? (name as String) : nil
    }

    private static func systemDefaultInputID() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var id: AudioDeviceID = 0
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id
        ) == noErr, id != 0 else { return nil }
        return id
    }
}

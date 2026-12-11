import AppKit
import Combine
import CoreAudio

struct BassRMS {
    let coefficient: Double
    private(set) var filtered = 0.0
    private var squares = 0.0
    private var count = 0

    init(sampleRate: Double) {
        coefficient = 1 - exp(-2 * .pi * 150 / sampleRate)
    }

    mutating func add<S: Sequence>(_ samples: S) where S.Element == Float {
        for sample in samples {
            filtered += coefficient * (Double(sample) - filtered)
            squares += filtered * filtered
            count += 1
        }
    }

    mutating func takeLevel() -> Double {
        let rms = count == 0 ? 0 : sqrt(squares / Double(count))
        squares = 0
        count = 0
        return rms
    }
}

@MainActor
final class MusicRhythm: ObservableObject {
    enum Status { case idle, listening, unavailable }

    @Published private(set) var status: Status = .idle
    let levels = PassthroughSubject<Double, Never>()
    private var capture: AnyObject?
    private var timeout: Timer?
    private var lastSignal = ContinuousClock.now
    private var session = UUID()
    private var terminated = false

    func update(enabled: Bool, pid: pid_t?) {
        stop()
        guard enabled, !terminated else { return }
        setStatus(.idle)
        guard #available(macOS 14.2, *), let pid else {
            setStatus(.unavailable)
            return
        }

        let current = session
        do {
            capture = try MusicProcessTap(pid: pid) { [weak self] rms in
                guard let self, self.session == current else { return }
                if rms > 0.000_01 {
                    self.lastSignal = .now
                    self.setStatus(.listening)
                }
                self.levels.send(rms)
            }
            lastSignal = .now
        } catch {
            setStatus(.unavailable)
            return
        }

        // HAL, izin verilmediğinde hata yerine sessiz tamponlar da döndürebilir.
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.lastSignal.duration(to: .now) >= .seconds(10) else { return }
                self.stop()
                self.setStatus(.unavailable)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        timeout = timer
    }

    func shutdown() {
        terminated = true
        stop()
    }

    private func stop() {
        session = UUID()
        timeout?.invalidate()
        timeout = nil
        capture = nil
        if status == .listening { setStatus(.idle) }
    }

    private func setStatus(_ next: Status) {
        if status != next { status = next }
    }
}

@available(macOS 14.2, *)
private final class MusicProcessTap {
    private enum Failure: Error { case audio(OSStatus), unsupportedFormat }
    private var tap: AudioObjectID = kAudioObjectUnknown
    private var device: AudioObjectID = kAudioObjectUnknown
    private var io: AudioDeviceIOProcID?

    init(pid: pid_t, receive: @escaping @MainActor (Double) -> Void) throws {
        do {
            try start(pid: pid, receive: receive)
        } catch {
            stop()
            throw error
        }
    }

    deinit { stop() }

    private func start(pid: pid_t, receive: @escaping @MainActor (Double) -> Void) throws {
        var pid = pid
        var process = AudioObjectID(kAudioObjectUnknown)
        var processSize = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = Self.address(kAudioHardwarePropertyTranslatePIDToProcessObject)
        try Self.check(AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address,
                                                  UInt32(MemoryLayout<pid_t>.size), &pid, &processSize, &process))
        guard process != kAudioObjectUnknown else { throw Failure.unsupportedFormat }

        let description = CATapDescription(monoMixdownOfProcesses: [process])
        description.name = "Cubby"
        description.isPrivate = true
        description.muteBehavior = .unmuted
        try Self.check(AudioHardwareCreateProcessTap(description, &tap))

        var format = AudioStreamBasicDescription()
        var formatSize = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        address = Self.address(kAudioTapPropertyFormat)
        try Self.check(AudioObjectGetPropertyData(tap, &address, 0, nil, &formatSize, &format))
        guard format.mFormatID == kAudioFormatLinearPCM,
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              format.mFormatFlags & kAudioFormatFlagIsBigEndian == 0,
              format.mBitsPerChannel == 32, format.mChannelsPerFrame == 1,
              format.mBytesPerFrame == MemoryLayout<Float>.size,
              format.mSampleRate.isFinite, format.mSampleRate > 0 else { throw Failure.unsupportedFormat }

        let composition: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Cubby",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapListKey: [
                [kAudioSubTapUIDKey: description.uuid.uuidString, kAudioSubTapDriftCompensationKey: true],
            ],
        ]
        try Self.check(AudioHardwareCreateAggregateDevice(composition as CFDictionary, &device))
        var bass = BassRMS(sampleRate: format.mSampleRate)
        var lastDelivery = DispatchTime.now().uptimeNanoseconds
        try Self.check(AudioDeviceCreateIOProcIDWithBlock(&io, device, nil) { _, input, _, _, _ in
            // Tek mono girişin tamponu yalnız HAL çağrısı boyunca okunur.
            let buffer = input.pointee.mBuffers
            guard let data = buffer.mData, buffer.mNumberChannels == 1, buffer.mDataByteSize > 0 else { return }
            let samples = UnsafeBufferPointer(start: data.assumingMemoryBound(to: Float.self),
                                              count: Int(buffer.mDataByteSize) / MemoryLayout<Float>.size)
            bass.add(samples)
            let now = DispatchTime.now().uptimeNanoseconds
            guard now - lastDelivery >= 33_333_334 else { return }
            lastDelivery = now
            let rms = bass.takeLevel()
            DispatchQueue.main.async { receive(rms) }
        })
        guard let io else { throw Failure.unsupportedFormat }
        try Self.check(AudioDeviceStart(device, io))
    }

    private func stop() {
        if let io {
            AudioDeviceStop(device, io)
            AudioDeviceDestroyIOProcID(device, io)
            self.io = nil
        }
        if device != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(device)
            device = kAudioObjectUnknown
        }
        if tap != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tap)
            tap = kAudioObjectUnknown
        }
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    private static func check(_ status: OSStatus) throws {
        if status != noErr { throw Failure.audio(status) }
    }
}

import AppKit
import CoreAudio
import CoreMediaIO

enum MuteNotice {
    case muted, unmuted, attemptedInput

    var duration: Double { self == .attemptedInput ? 4 : 1.5 }

    var title: String {
        switch self {
        case .muted: L("Mikrofon kapandı")
        case .unmuted: L("Mikrofon açıldı")
        case .attemptedInput: L("Mikrofon kapalı")
        }
    }
}

/// Kamera ve mikrofon durumunu aygıt ve CoreAudio süreç olaylarından alır.
@MainActor
final class PrivacyWatch: ObservableObject {
    @Published private(set) var cameraOn = false
    @Published private(set) var micOn = false
    @Published private(set) var micMuted = false
    @Published private(set) var cameraLabel = false
    @Published private(set) var micLabel = false
    @Published private(set) var muteFailed = false
    @Published private(set) var muteNotice: MuteNotice?

    var flash: (String, Double) -> Void = { _, _ in }
    var ownMicInUse: () -> Bool = { false }
    var onMeetingApps: (Set<String>) -> Void = { _ in }
    private var watchMeetingApps = false
    private var meetingApps = Set<String>()
    var muteTitle: String { micMuted ? L("Mikrofonu aç") : L("Mikrofonu kapat") }

    private static let audioSystem = AudioObjectID(kAudioObjectSystemObject)
    private static let cameraSystem = CMIOObjectID(kCMIOObjectSystemObject)
    private var alerts = false
    private var watchCamera = false
    private var cameras: Set<CMIOObjectID> = []
    private var processes: Set<AudioObjectID> = []
    private var watchedInputDevices: Set<AudioDeviceID> = []
    private var runningProcesses: Set<AudioObjectID> = []
    private var input: AudioDeviceID = 0
    private var inputUID: String?
    private var muteElements: [UInt32] = []
    private var watchedMuteElements: [AudioDeviceID: Set<UInt32>] = [:]
    private struct OwnedMute {
        var device: AudioDeviceID
        let elements: Set<UInt32>
    }
    private var ownedMutes: [String: OwnedMute] = [:]
    private var cameraExpiry: DispatchWorkItem?
    private var micExpiry: DispatchWorkItem?
    private var muteNoticeExpiry: DispatchWorkItem?
    private var muteErrorExpiry: DispatchWorkItem?

    // Kaldırırken aynı C işlevi ve bağlam adresi kullanılır.
    nonisolated private static let cameraListener: CMIOObjectPropertyListenerProc = { _, _, _, context in
        guard let context else { return noErr }
        let watch = Unmanaged<PrivacyWatch>.fromOpaque(context).takeUnretainedValue()
        DispatchQueue.main.async { watch.readCameras(announce: true) }
        return noErr
    }

    nonisolated private static let audioListener: AudioObjectPropertyListenerProc = { device, count, addresses, context in
        guard let context, count > 0 else { return noErr }
        let watch = Unmanaged<PrivacyWatch>.fromOpaque(context).takeUnretainedValue()
        let changed = UnsafeBufferPointer(start: addresses, count: Int(count))
        let selectors = Set(changed.map(\.mSelector))
        let muteElements = Set(changed.filter { $0.mSelector == kAudioDevicePropertyMute }.map(\.mElement))
        DispatchQueue.main.async {
            if selectors.contains(kAudioHardwarePropertyDefaultInputDevice) { watch.rewatchInput() }
            if !muteElements.isEmpty { watch.muteChanged(on: device, elements: muteElements) }
            if selectors.contains(where: { $0 != kAudioHardwarePropertyDefaultInputDevice && $0 != kAudioDevicePropertyMute }) {
                watch.readProcesses(announce: true)
            }
        }
        return noErr
    }

    private var listenerContext: UnsafeMutableRawPointer { Unmanaged.passUnretained(self).toOpaque() }

    func startMuteWatch() {
        listen(Self.audioSystem, Self.audio(kAudioHardwarePropertyDefaultInputDevice), add: true)
        rewatchInput()
    }

    func stop() {
        configure(alerts: false, eyeBreaks: false)
        listen(Self.audioSystem, Self.audio(kAudioHardwarePropertyDefaultInputDevice), add: false)
        for (device, elements) in watchedMuteElements {
            for element in elements { listen(device, Self.mute(element), add: false) }
        }
        watchedMuteElements.removeAll()
    }

    /// Göz molası da kameranın açık olup olmadığını bilmek ister.
    func configure(alerts: Bool, eyeBreaks: Bool, meeting: Bool = false) {
        let cameraEnabled = alerts || eyeBreaks
        let cameraChanged = cameraEnabled != watchCamera
        let alertsChanged = alerts != self.alerts
        let watchProcesses = alerts || meeting
        let processesChanged = watchProcesses != (self.alerts || watchMeetingApps)
        guard cameraChanged || alertsChanged || meeting != watchMeetingApps else { return }
        watchMeetingApps = meeting
        watchCamera = cameraEnabled
        self.alerts = alerts
        if cameraChanged {
            listenCamera(Self.cameraSystem, Self.camera(kCMIOHardwarePropertyDevices), add: cameraEnabled)
        }
        if #available(macOS 14.2, *) {
            if processesChanged {
                listen(Self.audioSystem, Self.audio(kAudioHardwarePropertyProcessObjectList), add: watchProcesses)
            }
        } else if alertsChanged, input != 0 {
            listen(input, Self.audio(kAudioDevicePropertyDeviceIsRunningSomewhere), add: alerts)
        }
        readCameras(announce: false)
        readProcesses(announce: false)
    }

    private func readCameras(announce: Bool) {
        let current = watchCamera ? Set(Self.cameraIDs()) : []
        var address = Self.camera(kCMIODevicePropertyDeviceIsRunningSomewhere, device: true)
        for id in cameras.subtracting(current) { listenCamera(id, address, add: false) }
        for id in current.subtracting(cameras) { listenCamera(id, address, add: true) }
        cameras = current
        let running = cameras.contains { id in
            var value: UInt32 = 0
            let size = UInt32(MemoryLayout<UInt32>.size)
            var used: UInt32 = 0
            return CMIOObjectGetPropertyData(id, &address, 0, nil, size, &used, &value) == noErr && value != 0
        }
        guard running != cameraOn || !announce else { return }
        let changed = running != cameraOn
        cameraOn = running
        cameraExpiry?.cancel()
        cameraLabel = alerts && running
        if cameraLabel {
            let work = DispatchWorkItem { [weak self] in self?.cameraLabel = false }
            cameraExpiry = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: work)
        }
        if announce && changed && alerts { flash(running ? L("Kamera açıldı") : L("Kamera kapandı"), 6) }
    }

    private func readProcesses(announce: Bool) {
        var running = false
        var started: Set<AudioObjectID> = []
        if #available(macOS 14.2, *) {
            let current = alerts || watchMeetingApps ? Set(Self.objectIDs(Self.audioSystem, Self.audio(kAudioHardwarePropertyProcessObjectList))) : []
            let runningInput = Self.audio(kAudioProcessPropertyIsRunningInput)
            let inputDevices = Self.audio(kAudioProcessPropertyDevices, scope: kAudioObjectPropertyScopeInput)
            let deviceRunning = Self.audio(kAudioDevicePropertyDeviceIsRunningSomewhere)
            for address in [runningInput, inputDevices] {
                for id in processes.subtracting(current) { listen(id, address, add: false) }
                for id in current.subtracting(processes) { listen(id, address, add: true) }
            }
            processes = current
            var devices: Set<AudioDeviceID> = []
            var apps = Set<String>()
            let ownPID = UInt32(getpid())
            let active = current.filter { id in
                guard Self.uint(id, runningInput) == 1,
                      let pid = Self.uint(id, Self.audio(kAudioProcessPropertyPID)), pid != ownPID else { return false }
                let inputs = Self.objectIDs(id, inputDevices).filter {
                    Self.uint($0, Self.audio(kAudioObjectPropertyClass)) == kAudioDeviceClassID
                }
                for device in inputs where devices.insert(device).inserted && !watchedInputDevices.contains(device) {
                    listen(device, deviceRunning, add: true)
                }
                guard inputs.contains(where: { Self.uint($0, deviceRunning) == 1 }) else { return false }
                let path = Self.executablePath(pid_t(bitPattern: pid))
                if watchMeetingApps, let app = MeetingMusic.microphoneApp(path: path) { apps.insert(app) }
                return Self.countsAsMicrophoneUse(executablePath: path, hasRunningInputDevice: true)
            }
            for id in watchedInputDevices.subtracting(devices) { listen(id, deviceRunning, add: false) }
            watchedInputDevices = devices
            started = active.subtracting(runningProcesses)
            runningProcesses = active
            running = alerts && !active.isEmpty
            if apps != meetingApps {
                meetingApps = apps
                onMeetingApps(apps)
            }
        } else if alerts, input != 0 {
            running = Self.uint(input, Self.audio(kAudioDevicePropertyDeviceIsRunningSomewhere)) == 1 && !ownMicInUse()
        }
        let changed = running != micOn
        if changed || !announce {
            if changed { micOn = running }
            micExpiry?.cancel()
            micLabel = running
            if running {
                let work = DispatchWorkItem { [weak self] in self?.micLabel = false }
                micExpiry = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: work)
            }
        }
        if !running, muteNotice == .attemptedInput { clearMuteNotice() }
        guard announce, alerts, running else { return }
        if micMuted {
            if muteNotice != .attemptedInput, changed || !started.isEmpty {
                showMuteNotice(.attemptedInput)
            }
        } else if changed {
            let name: String?
            if #available(macOS 14.2, *) {
                name = started.sorted().lazy.compactMap(Self.applicationName).first
            } else {
                name = nil
            }
            flash(name.map { L("%@ mikrofonu kullanıyor", $0) } ?? L("Mikrofon açıldı"), 6)
        }
    }

    private func rewatchInput() {
        let next = Self.uint(Self.audioSystem, Self.audio(kAudioHardwarePropertyDefaultInputDevice)) ?? 0
        if input != next {
            let address = Self.audio(kAudioDevicePropertyDeviceIsRunningSomewhere)
            if #unavailable(macOS 14.2) {
                if alerts, input != 0 { listen(input, address, add: false) }
            }
            input = next
            inputUID = Self.string(input, kAudioDevicePropertyDeviceUID)
            if let inputUID { ownedMutes[inputUID]?.device = input }
            muteElements = input == 0 ? [] : [0, 1, 2].filter { element in
                var address = Self.mute(element)
                return AudioObjectHasProperty(input, &address)
            }
            updateMuteListeners()
            if #unavailable(macOS 14.2) {
                if alerts, input != 0 { listen(input, address, add: true) }
            }
        }
        readMute()
        if #unavailable(macOS 14.2) { readProcesses(announce: false) }
    }

    private func updateMuteListeners() {
        var desired: [AudioDeviceID: Set<UInt32>] = input == 0 ? [:] : [input: Set(muteElements)]
        for owned in ownedMutes.values {
            desired[owned.device, default: []].formUnion(owned.elements)
        }
        for device in Set(desired.keys).union(watchedMuteElements.keys) {
            let old = watchedMuteElements[device] ?? []
            let new = desired[device] ?? []
            for element in old.subtracting(new) { listen(device, Self.mute(element), add: false) }
            for element in new.subtracting(old) { listen(device, Self.mute(element), add: true) }
        }
        watchedMuteElements = desired
    }

    private func writableMuteElements(to muted: Bool) -> [UInt32] {
        let writable = muteElements.filter { element in
            var address = Self.mute(element)
            var settable = DarwinBoolean(false)
            return AudioObjectIsPropertySettable(input, &address, &settable) == noErr && settable.boolValue
        }
        let target: UInt32 = muted ? 1 : 0
        if writable.contains(0), Self.uint(input, Self.mute(0)) != target { return [0] }
        return writable.filter { $0 != 0 }
    }

    private func readMute() {
        let main = Self.uint(input, Self.mute(0))
        let channels = muteElements.filter { $0 != 0 }
        let muted = main == 1 || (!channels.isEmpty && channels.allSatisfy { Self.uint(input, Self.mute($0)) == 1 })
        if muted != micMuted { micMuted = muted }
        if !muted, muteNotice == .attemptedInput { clearMuteNotice() }
    }

    private func muteChanged(on device: AudioDeviceID, elements: Set<UInt32>) {
        if input == device { readMute() }
        guard let uid = Self.string(device, kAudioDevicePropertyDeviceUID), let owned = ownedMutes[uid] else { return }
        let stillMuted = owned.elements.filter { !elements.contains($0) || Self.uint(device, Self.mute($0)) != 0 }
        guard stillMuted != owned.elements else { return }
        recordMute(stillMuted, uid: uid, device: device)
    }

    private func recordMute(_ elements: Set<UInt32>, uid: String, device: AudioDeviceID) {
        ownedMutes[uid] = elements.isEmpty ? nil : OwnedMute(device: device, elements: elements)
        updateMuteListeners()
    }

    func toggleMute() {
        muteErrorExpiry?.cancel()
        if muteFailed { muteFailed = false }
        readMute()
        let turnOff = !micMuted
        guard let uid = inputUID else {
            reportMuteError()
            return
        }
        var changed = Set<UInt32>()
        let target: UInt32 = turnOff ? 1 : 0
        var success = true
        for element in writableMuteElements(to: turnOff) {
            guard let value = Self.uint(input, Self.mute(element)) else { success = false; break }
            guard value != target else { continue }
            guard Self.writeMute(input, element, turnOff) else { success = false; break }
            changed.insert(element)
        }
        let owned = ownedMutes[uid]?.elements ?? []
        // Aygıt değişikliği eşzamansız uygulayabilir; durumu Mute dinleyicisi günceller.
        if success && !changed.isEmpty {
            recordMute(turnOff ? owned.union(changed) : owned.subtracting(changed), uid: uid, device: input)
            readMute()
            showMuteNotice(turnOff ? .muted : .unmuted)
            return
        }
        // Çok kanallı aygıtta kısmi değişikliği geri al.
        let unrestored = changed.filter { !Self.writeMute(input, $0, !turnOff) }
        recordMute(turnOff ? owned.union(unrestored) : owned.subtracting(unrestored), uid: uid, device: input)
        readMute()
        reportMuteError()
    }

    private func showMuteNotice(_ notice: MuteNotice) {
        muteNoticeExpiry?.cancel()
        muteNotice = notice
        let work = DispatchWorkItem { [weak self] in self?.clearMuteNotice() }
        muteNoticeExpiry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + notice.duration, execute: work)
    }

    private func clearMuteNotice() {
        muteNoticeExpiry?.cancel()
        muteNoticeExpiry = nil
        muteNotice = nil
    }

    private func reportMuteError() {
        muteFailed = true
        flash(L("Bu mikrofon susturulamıyor"), 6)
        let work = DispatchWorkItem { [weak self] in self?.muteFailed = false }
        muteErrorExpiry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: work)
    }

    func restoreOwnedMutes() {
        for (uid, owned) in ownedMutes {
            let device = Self.device(withUID: uid)
            guard device != 0 else { continue }
            for element in owned.elements {
                _ = Self.writeMute(device, element, false)
            }
        }
    }

    private func listen(_ id: AudioObjectID, _ property: AudioObjectPropertyAddress, add: Bool) {
        var address = property
        if add {
            AudioObjectAddPropertyListener(id, &address, Self.audioListener, listenerContext)
        } else {
            AudioObjectRemovePropertyListener(id, &address, Self.audioListener, listenerContext)
        }
    }

    private func listenCamera(_ id: CMIOObjectID, _ property: CMIOObjectPropertyAddress, add: Bool) {
        var address = property
        if add {
            CMIOObjectAddPropertyListener(id, &address, Self.cameraListener, listenerContext)
        } else {
            CMIOObjectRemovePropertyListener(id, &address, Self.cameraListener, listenerContext)
        }
    }

    private static func camera(_ selector: Int, device: Bool = false) -> CMIOObjectPropertyAddress {
        CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(selector),
            mScope: device ? kCMIOObjectPropertyScopeWildcard : CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: device ? kCMIOObjectPropertyElementWildcard : CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
    }

    private static func cameraIDs() -> [CMIOObjectID] {
        var address = camera(kCMIOHardwarePropertyDevices)
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(cameraSystem, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(cameraSystem, &address, 0, nil, size, &used, &ids) == noErr else { return [] }
        return Array(ids.prefix(Int(used) / MemoryLayout<CMIOObjectID>.size))
    }

    private static func audio(_ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func mute(_ element: UInt32) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeInput, mElement: element)
    }

    private static func uint(_ id: AudioObjectID, _ property: AudioObjectPropertyAddress) -> UInt32? {
        guard id != 0 else { return nil }
        var address = property
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func writeMute(_ id: AudioDeviceID, _ element: UInt32, _ muted: Bool) -> Bool {
        var address = mute(element)
        var value: UInt32 = muted ? 1 : 0
        return AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr
    }

    private static func objectIDs(_ id: AudioObjectID, _ property: AudioObjectPropertyAddress) -> [AudioObjectID] {
        var address = property
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    private static func executablePath(_ pid: pid_t) -> String? {
        // PROC_PIDPATHINFO_MAXSIZE makrosu Swift'e aktarılmıyor.
        var path = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(pid, &path, UInt32(path.count)) > 0 else { return nil }
        return String(cString: path)
    }

    nonisolated static func countsAsMicrophoneUse(executablePath: String?, hasRunningInputDevice: Bool) -> Bool {
        guard hasRunningInputDevice else { return false }
        guard let executablePath,
              ["/System/", "/usr/libexec/", "/usr/sbin/"].contains(where: { executablePath.hasPrefix($0) }) else { return true }
        return executablePath.split(separator: "/").dropLast().contains { $0.lowercased().hasSuffix(".app") }
    }

    private static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        guard id != 0 else { return nil }
        var address = audio(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout.size(ofValue: value))
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    private static func device(withUID uid: String) -> AudioDeviceID {
        var address = audio(kAudioHardwarePropertyTranslateUIDToDevice)
        let uidString = uid as CFString
        var identifier = Unmanaged.passUnretained(uidString)
        var device: AudioDeviceID = 0
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let qualifierSize = UInt32(MemoryLayout.size(ofValue: identifier))
        let status = withExtendedLifetime(uidString) {
            AudioObjectGetPropertyData(audioSystem, &address, qualifierSize, &identifier, &size, &device)
        }
        guard status == noErr else { return 0 }
        return device
    }

    @available(macOS 14.2, *)
    private static func applicationName(_ id: AudioObjectID) -> String? {
        if let bundleID = string(id, kAudioProcessPropertyBundleID), !bundleID.isEmpty,
           let name = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.localizedName {
            return name
        }
        guard let pid = uint(id, audio(kAudioProcessPropertyPID)) else { return nil }
        return NSRunningApplication(processIdentifier: pid_t(bitPattern: pid))?.localizedName
    }
}

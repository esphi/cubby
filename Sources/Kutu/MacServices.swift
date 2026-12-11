import AppKit
import CoreAudio
import CoreLocation
import IOKit
import IOKit.pwr_mgt
import IOKit.ps
import Network

// MARK: - Konum (hava için; izin verilmezse elle yazılan şehir)

@MainActor
final class Location: NSObject, ObservableObject, CLLocationManagerDelegate {
    struct Fix: Codable, Equatable {
        let lat: Double
        let lon: Double
        let checked: Date
        var place: String?
        var language: String?
    }

    @Published private(set) var fix: Fix?
    @Published private(set) var denied = false
    @Published private(set) var failedAt: Date?
    @Published private(set) var checking = false
    @Published private(set) var authorizationStatus: CLAuthorizationStatus = .notDetermined

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private let fixKey = "havaKonumu"
    private let failureKey = "havaKonumuSonHata"
    private var enabled = false
    private var seen = false
    private var awaitingPermission = false
    private var geocoding = false

    /// Geçici hata son bilinen konumu silmez; yedek şehir yalnız konum hiç yoksa ya da izin kapalıysa.
    var usableFix: Fix? { denied ? nil : fix }

    override init() {
        super.init()
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: fixKey) { fix = try? JSONDecoder().decode(Fix.self, from: data) }
        failedAt = defaults.object(forKey: failureKey) as? Date
        authorizationStatus = manager.authorizationStatus
        denied = Self.isDenied(authorizationStatus)
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.delegate = self
    }

    nonisolated static func shouldCheck(now: Date, checked: Date?, failed: Date?, manually: Bool = false) -> Bool {
        if manually { return true }
        if let failed { return now.timeIntervalSince(failed) >= 30 * 60 }
        return (checked.map { now.timeIntervalSince($0) >= 24 * 60 * 60 } ?? true)
    }

    nonisolated static func rounded(_ value: Double) -> Double { (value * 100).rounded() / 100 }

    func configure(enabled: Bool) {
        self.enabled = enabled
        guard !enabled else { return }
        cancelCheck()
        geocoder.cancelGeocode()
        if fix != nil { fix = nil }
        if failedAt != nil { failedAt = nil }
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: fixKey)
        defaults.removeObject(forKey: failureKey)
    }

    func showWeather(manually: Bool = false) {
        seen = true
        check(manually: manually)
    }

    func requestPermission() {
        manager.requestWhenInUseAuthorization()
    }

    func check(manually: Bool = false) {
        guard enabled, !checking else { return }
        let status = manager.authorizationStatus
        let permissionNeeded = status == .notDetermined
        denied = Self.isDenied(status)
        guard !denied, !permissionNeeded || seen else { return }
        if Self.shouldCheck(now: Date(), checked: fix?.checked, failed: failedAt, manually: manually) {
            checking = true
            awaitingPermission = permissionNeeded
            if awaitingPermission { requestPermission() }
            else { manager.requestLocation() }
        } else {
            localizePlace()
        }
    }

    private func cancelCheck() {
        guard checking else { return }
        awaitingPermission = false
        checking = false
        manager.stopUpdatingLocation()
    }

    private func save(_ value: Fix) {
        fix = value
        if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: fixKey) }
    }

    private func localizePlace() {
        let language = Lang.code
        guard enabled, !geocoding, let fix = usableFix, fix.language != language else { return }
        geocoding = true
        Task {
            let locale = Locale(identifier: language == "tr" ? "tr_TR" : "en_US")
            let place = try? await geocoder.reverseGeocodeLocation(CLLocation(latitude: fix.lat, longitude: fix.lon),
                                                                  preferredLocale: locale).first
            geocoding = false
            guard enabled, !denied else { return }
            if self.fix == fix, language == Lang.code {
                var translated = fix
                translated.place = place?.locality ?? place?.subAdministrativeArea ?? place?.administrativeArea
                translated.language = language
                save(translated)
            } else {
                localizePlace()
            }
        }
    }

    nonisolated private static func isDenied(_ status: CLAuthorizationStatus) -> Bool {
        status == .denied || status == .restricted
    }

    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        let status = m.authorizationStatus
        Task { @MainActor in
            authorizationStatus = status
            let wasDenied = denied
            denied = Self.isDenied(status)
            if denied {
                cancelCheck()
            } else if enabled, awaitingPermission, status != .notDetermined {
                awaitingPermission = false
                manager.requestLocation()
            } else if wasDenied {
                check()
            }
        }
    }

    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate else { return }
        Task { @MainActor in
            guard enabled, checking, !awaitingPermission, !denied else { return }
            checking = false
            failedAt = nil
            UserDefaults.standard.removeObject(forKey: failureKey)
            let lat = Self.rounded(coordinate.latitude)
            let lon = Self.rounded(coordinate.longitude)
            let samePlace = fix?.lat == lat && fix?.lon == lon
            save(Fix(lat: lat, lon: lon, checked: Date(), place: samePlace ? fix?.place : nil,
                     language: samePlace ? fix?.language : nil))
            localizePlace()
        }
    }

    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            guard enabled, checking, !awaitingPermission else { return }
            checking = false
            let now = Date()
            failedAt = now
            UserDefaults.standard.set(now, forKey: failureKey)
        }
    }
}

// MARK: - Diskler (dahili + harici, çıkarılabilir olanı çıkar)

@MainActor
final class Volumes: ObservableObject {
    struct Volume: Identifiable, Equatable {
        let id: URL
        let name: String
        let total: Int64
        let free: Int64
        let internalDisk: Bool
        let ejectable: Bool
        var used: Int64 { total - free }
    }

    @Published private(set) var list: [Volume] = []
    @Published private(set) var message: String?

    init() {
        reload()
        let nc = NSWorkspace.shared.notificationCenter
        for n in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didRenameVolumeNotification] {
            nc.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reload() }
            }
        }
    }

    func reload() {
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
                                      .volumeAvailableCapacityKey, .volumeIsInternalKey, .volumeIsEjectableKey, .volumeIsRemovableKey, .volumeIsBrowsableKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []
        var out: [Volume] = []
        for u in urls {
            guard let v = try? u.resourceValues(forKeys: Set(keys)), v.volumeIsBrowsable != false else { continue }
            let total = Int64(v.volumeTotalCapacity ?? 0)
            guard total > 1_000_000_000 else { continue }
            // Sistem dışı disklerde "önemli kullanım" değeri 0 gelebiliyor; büyük olanı al.
            let free = max(v.volumeAvailableCapacityForImportantUsage ?? 0, Int64(v.volumeAvailableCapacity ?? 0))
            let internalDisk = v.volumeIsInternal ?? false
            // Dahili diskin sistem bölümlerini tek "Macintosh HD" olarak göster.
            if internalDisk && u.path != "/" { continue }
            out.append(Volume(id: u, name: v.volumeName ?? u.lastPathComponent, total: total, free: free,
                              internalDisk: internalDisk, ejectable: (v.volumeIsEjectable ?? false) || (v.volumeIsRemovable ?? false) || !internalDisk))
        }
        list = out.sorted { ($0.internalDisk ? 0 : 1, $0.name) < ($1.internalDisk ? 0 : 1, $1.name) }
    }

    func eject(_ v: Volume) {
        do {
            try NSWorkspace.shared.unmountAndEjectDevice(at: v.id)
            message = L("%@ çıkarıldı", v.name)
        } catch {
            message = L("%@ çıkarılamadı: kullanımda olabilir", v.name)
        }
        reload()
    }

    func open(_ v: Volume) { NSWorkspace.shared.open(v.id) }
}

// MARK: - Uyanık tut (Amphetamine gibi)

@MainActor
final class KeepAwake: ObservableObject {
    @Published private(set) var until: Date?
    @Published private(set) var forever = false
    private var assertion: IOPMAssertionID = 0
    private var timer: Timer?

    var active: Bool { forever || until != nil }

    /// `minutes == nil` → kapatana kadar.
    func start(minutes: Int?) {
        stop()
        let reason = "Cubby: kullanıcı Mac'i uyanık tutmak istedi" as CFString
        guard IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                          IOPMAssertionLevel(kIOPMAssertionLevelOn), reason, &assertion) == kIOReturnSuccess else { return }
        if let m = minutes {
            until = Date().addingTimeInterval(TimeInterval(m * 60))
            let t = Timer(timeInterval: 15, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let u = self.until else { return }
                    if u <= Date() { self.stop() } else { self.objectWillChange.send() }
                }
            }
            if t.tolerance == 0 { t.tolerance = min(2, t.timeInterval * 0.2) }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        } else {
            forever = true
        }
    }

    func stop() {
        if assertion != 0 { IOPMAssertionRelease(assertion); assertion = 0 }
        timer?.invalidate()
        timer = nil
        until = nil
        forever = false
    }

    var remainingText: String {
        if forever { return L("Kapatana kadar") }
        guard let u = until else { return "" }
        let m = max(0, Int(ceil(u.timeIntervalSinceNow / 60)))
        return m >= 60 ? L("%ld sa %ld dk", m / 60, m % 60) : L("%ld dk", m)
    }
}

// MARK: - Ses çıkışı (hoparlör / kulaklık / AirPods)

@MainActor
final class AudioOutputs: ObservableObject {
    struct Device: Identifiable, Equatable { let id: AudioDeviceID; let name: String; let icon: String }
    @Published private(set) var devices: [Device] = []
    @Published private(set) var current: AudioDeviceID = 0

    init() {
        reload()
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        var def = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &def, .main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.reload() }
        }
    }

    func reload() {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr else { return }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return }
        devices = ids.compactMap { id in
            guard Self.hasOutput(id), let name = Self.name(id) else { return nil }
            return Device(id: id, name: name, icon: Self.icon(id, name: name))
        }
        var cur = AudioDeviceID(0)
        var s = UInt32(MemoryLayout<AudioDeviceID>.size)
        var d = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        if AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &d, 0, nil, &s, &cur) == noErr { current = cur }
    }

    func select(_ dev: Device) {
        var id = dev.id
        var d = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &d, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &id)
        reload()
    }

    private static func hasOutput(_ id: AudioDeviceID) -> Bool {
        var a = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &a, 0, nil, &size) == noErr && size > 0
    }

    private static func name(_ id: AudioDeviceID) -> String? {
        var a = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var n: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, &n) == noErr, let s = n?.takeRetainedValue() else { return nil }
        return s as String
    }

    private static func icon(_ id: AudioDeviceID, name: String) -> String {
        var a = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyTransportType, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var t: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(id, &a, 0, nil, &size, &t)
        let lower = name.lowercased()
        if lower.contains("airpods") { return "airpodspro" }
        if t == kAudioDeviceTransportTypeBluetooth || t == kAudioDeviceTransportTypeBluetoothLE { return "headphones" }
        if t == kAudioDeviceTransportTypeHDMI || t == kAudioDeviceTransportTypeDisplayPort { return "tv" }
        if t == kAudioDeviceTransportTypeBuiltIn { return lower.contains("head") || lower.contains("kulak") ? "headphones" : "laptopcomputer" }
        if t == kAudioDeviceTransportTypeAirPlay { return "airplayaudio" }
        return "hifispeaker"
    }
}

// MARK: - İnternet

@MainActor
final class NetworkWatch: ObservableObject {
    @Published private(set) var online = true
    @Published private(set) var downSince: Date?
    private let monitor = NWPathMonitor()

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let ok = path.status == .satisfied
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, ok != self.online else { return }
                    self.online = ok
                    self.downSince = ok ? nil : Date()
                }
            }
        }
        monitor.start(queue: DispatchQueue(label: "kutu.ag"))
    }
}

// MARK: - Pil sağlığı (okunabiliyorsa)

enum BatteryHealth {
    struct Info { let healthPercent: Int?; let cycles: Int? }

    static func read() -> Info {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return Info(healthPercent: nil, cycles: nil) }
        defer { IOObjectRelease(service) }
        func int(_ key: String) -> Int? {
            (IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSNumber)?.intValue
        }
        let maxCap = int("AppleRawMaxCapacity") ?? int("NominalChargeCapacity")
        let design = int("DesignCapacity")
        var health: Int?
        if let m = maxCap, let d = design, d > 0 { health = min(100, Int((Double(m) / Double(d) * 100).rounded())) }
        return Info(healthPercent: health, cycles: int("CycleCount"))
    }

    /// Dakika cinsinden kalan süre (hesaplanıyorsa nil).
    static func minutesRemaining() -> Int? {
        let t = IOPSGetTimeRemainingEstimate()
        if t == kIOPSTimeRemainingUnknown || t == kIOPSTimeRemainingUnlimited { return nil }
        return Int(t / 60)
    }
}
